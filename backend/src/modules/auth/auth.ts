import { BadRequestException, Body, ConflictException, Controller, Delete, ForbiddenException, Get, Headers, HttpCode, Injectable, Param, ParseUUIDPipe, Post, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { hash, verify } from '@node-rs/argon2';
import type { RoleCode, User } from '@prisma/client';
import { Transform } from 'class-transformer';
import { Equals, IsEmail, IsOptional, IsString, Matches, MaxLength, MinLength } from 'class-validator';
import { AllowUnready, AuthUser, Me, Public } from '../../common/auth';
import { otp, randomToken, safeEqual, sha256 } from '../../common/crypto';
import { PrismaService } from '../../common/prisma.service';
import { DAY, MINUTE } from '../../common/time';
import { RealtimeGateway } from '../../websocket/realtime.gateway';
import { AuditService } from '../audit/audit';
import { Mailer } from '../notifications/mailer';

/** Argon2id (bawaan @node-rs/argon2), parameter sesuai rekomendasi OWASP. */
export const hashPassword = (p: string) => hash(p, { memoryCost: 19456, timeCost: 2, parallelism: 1 });
export const PRIVACY_VERSION = '2027-01';
/** Masa sesi dihitung dari pemakaian terakhir; akun pengelola lebih pendek. */
const sessionEnd = (role: RoleCode) => new Date(Date.now() + (role === 'CITIZEN' || role === 'WORKER' ? 60 : 7) * DAY);

export const lower = () => Transform(({ value }) => (typeof value === 'string' ? value.trim().toLowerCase() : value));
/** 08xx, 62xx, atau +62xx menjadi 62xxx. */
export const phone = () => Transform(({ value }) => (typeof value === 'string' ? value.replace(/[^\d]/g, '').replace(/^0/, '62') : value));
const PW = 'Kata sandi minimal 10 karakter', PHONE = /^62\d{8,13}$/;
class LoginDto {
  @lower() @IsString() @MaxLength(160) email: string;
  @IsString() @MaxLength(200) password: string;
}
class RegisterDto {
  @IsString() @MinLength(3, { message: 'Nama minimal 3 huruf' }) @MaxLength(100) fullName: string;
  @phone() @Matches(PHONE, { message: 'Nomor telepon tidak valid' }) phone: string;
  @lower() @IsEmail({}, { message: 'Alamat email tidak valid' }) @MaxLength(160) email: string;
  @IsString() @MinLength(10, { message: PW }) @MaxLength(200) password: string;
  @IsString() @MinLength(5, { message: 'Alamat minimal 5 huruf' }) @MaxLength(250) address: string;
  @Matches(/^\d{2}\.\d{2}\.\d{2}\.\d{4}$/, { message: 'Pilih kelurahan' }) villageId: string;
  @Equals(true, { message: 'Persetujuan kebijakan privasi diperlukan' }) acceptPrivacy: boolean;
}
class RefreshDto { @IsString() @MaxLength(200) refreshToken: string; }
class PasswordDto { @IsString() @MaxLength(200) currentPassword: string; @IsString() @MinLength(10, { message: PW }) @MaxLength(200) newPassword: string; }
class EmailDto { @lower() @IsEmail({}, { message: 'Alamat email tidak valid' }) email: string; }
class CodeDto { @Matches(/^\d{6}$/, { message: 'Kode harus 6 angka' }) code: string; }
class ResetDto extends EmailDto { @IsString() @MaxLength(20) code: string; @IsString() @MinLength(10, { message: PW }) @MaxLength(200) newPassword: string; }
class AcceptDto extends EmailDto {
  @IsString() @MaxLength(60) code: string;
  @IsString() @MinLength(3, { message: 'Nama minimal 3 huruf' }) @MaxLength(100) fullName: string;
  @IsOptional() @phone() @Matches(PHONE, { message: 'Nomor telepon tidak valid' }) phone?: string;
  @IsString() @MinLength(10, { message: PW }) @MaxLength(200) password: string;
}

@Injectable()
export class AuthService {
  private dummy = hashPassword(randomToken());
  constructor(private db: PrismaService, private jwt: JwtService, private audit: AuditService, private mail: Mailer, private rt: RealtimeGateway) {}

  async login(d: LoginDto, device?: string) {
    // Satu kolom menerima email atau nomor telepon.
    const key = d.email.includes('@') ? { email: d.email } : { phone: d.email.replace(/[^\d]/g, '').replace(/^0/, '62') };
    const u = await this.db.user.findFirst({ where: { ...key, deletedAt: null }, include: { role: true } });
    const ok = await verify(u?.passwordHash ?? (await this.dummy), d.password);
    if (u?.lockedUntil && u.lockedUntil > new Date()) throw new ForbiddenException('Terlalu banyak percobaan. Coba lagi dalam 15 menit');
    if (!u || !ok || !u.active || !u.role) {
      if (u && !ok) await this.fail(u);
      throw new UnauthorizedException('Email, nomor telepon, atau kata sandi salah');
    }
    await this.db.user.update({ where: { id: u.id }, data: { failedLogins: 0, lockedUntil: null } });
    return this.open(u.id, u.role.roleCode, device);
  }
  async open(userId: string, role: RoleCode, device?: string) {
    const secret = randomToken();
    const s = await this.db.userSession.create({ data: { userId, tokenHash: sha256(secret), expiresAt: sessionEnd(role), device: device?.slice(0, 120) } });
    return this.tokens(userId, s.id, secret);
  }
  private async fail(u: User) {
    const r = await this.db.user.update({ where: { id: u.id }, data: { failedLogins: { increment: 1 } } });
    if (r.failedLogins < 5) return;
    await this.db.user.update({ where: { id: u.id }, data: { failedLogins: 0, lockedUntil: new Date(Date.now() + 15 * MINUTE) } });
    await this.audit.security('AKUN_TERKUNCI', u.id);
  }
  private async tokens(userId: string, sid: string, secret: string) {
    return { accessToken: await this.jwt.signAsync({ sub: userId, sid }, { expiresIn: '15m' }), refreshToken: `${sid}.${secret}` };
  }
  /**
   * Rotasi: tiap refresh menghasilkan token baru. Token tepat sebelumnya masih diterima sekali lagi supaya sinyal putus
   * tidak mengeluarkan pemiliknya. Token yang lebih lama berarti salinan curian: sesi dicabut.
   */
  async refresh(token: string) {
    const [sid, secret] = token.split('.');
    const s = /^[0-9a-f-]{36}$/.test(sid) ? await this.db.userSession.findUnique({ where: { id: sid }, include: { user: { include: { role: true } } } }) : null;
    if (!s || !secret || s.revokedAt || s.expiresAt < new Date() || !s.user.active || s.user.deletedAt || !s.user.role) throw new UnauthorizedException('Silakan masuk kembali');
    const h = sha256(secret), next = randomToken();
    if (!safeEqual(h, s.tokenHash) && !(s.prevHash && safeEqual(h, s.prevHash))) {
      await this.db.userSession.update({ where: { id: s.id }, data: { revokedAt: new Date() } });
      await this.audit.security('TOKEN_DIPAKAI_ULANG', s.userId, s.id);
      throw new UnauthorizedException('Silakan masuk kembali');
    }
    const r = await this.db.userSession.updateMany({ where: { id: s.id, tokenHash: s.tokenHash, revokedAt: null }, data: { tokenHash: sha256(next), prevHash: h, lastUsedAt: new Date(), expiresAt: sessionEnd(s.user.role.roleCode) } });
    if (!r.count) throw new ConflictException('Sesi sedang diperbarui. Coba lagi');
    return this.tokens(s.userId, s.id, next);
  }

  async register(d: RegisterDto, device?: string) {
    const app = (await this.db.appSetting.findUnique({ where: { key: 'app' } }))?.value as { registrationOpen?: boolean } | undefined;
    if (app?.registrationOpen === false) throw new ForbiddenException('Pendaftaran sedang ditutup');
    const village = await this.db.village.findUnique({ where: { code: d.villageId }, include: { district: { include: { areas: { include: { org: true } } } } } });
    if (!village) throw new BadRequestException('Kelurahan tidak ditemukan');
    if (await this.db.user.count({ where: { OR: [{ email: d.email }, { phone: d.phone }] } })) throw new ConflictException('Email atau nomor telepon sudah terdaftar');
    const org = village.district.areas.find((a) => a.org.active && !a.org.deletedAt)?.org;
    const u = await this.db.user.create({
      data: {
        email: d.email, phone: d.phone, passwordHash: await hashPassword(d.password), profile: { create: { fullName: d.fullName.trim() } }, role: { create: { roleCode: 'CITIZEN' } },
        addresses: { create: { street: d.address.trim(), villageId: village.code, isPrimary: true } }, consents: { create: { kind: 'PRIVASI', version: PRIVACY_VERSION, granted: true } },
        ...(org && { membership: { create: { orgId: org.id } } }),
      },
    });
    await this.audit.log({ id: u.id, name: d.fullName, orgId: org?.id }, 'DAFTAR', 'user', u.id);
    const sent = await this.sendCode(u, 'VERIFIKASI').catch(() => false);
    return { ...(await this.open(u.id, 'CITIZEN', device)), served: !!org, verificationSent: sent };
  }

  async newCode(userId: string, purpose: string, code: string, ttl: number) {
    await this.db.verificationCode.deleteMany({ where: { userId, purpose } });
    await this.db.verificationCode.create({ data: { userId, purpose, codeHash: sha256(`${userId}:${code}`), expiresAt: new Date(Date.now() + ttl) } });
  }
  async sendCode(u: Pick<User, 'id' | 'email'>, purpose: 'VERIFIKASI' | 'RESET') {
    if (!this.mail.enabled) return false;
    const code = otp();
    await this.newCode(u.id, purpose, code, 15 * MINUTE);
    return this.mail.send(u.email, purpose === 'RESET' ? 'Atur ulang kata sandi Waste Intelligence' : 'Kode verifikasi Waste Intelligence', `Kode Anda: ${code}\n\nBerlaku 15 menit. Jangan berikan kode ini kepada siapa pun. Abaikan pesan ini bila Anda tidak memintanya.`);
  }
  /** Maksimal 5 kali salah, lalu kode hangus. */
  async useCode(userId: string, purpose: string, code: string) {
    const c = await this.db.verificationCode.findFirst({ where: { userId, purpose, usedAt: null, expiresAt: { gt: new Date() } } });
    if (c) {
      const r = await this.db.verificationCode.updateMany({ where: { id: c.id, attempts: { lt: 5 }, usedAt: null }, data: { attempts: { increment: 1 } } });
      if (r.count && safeEqual(c.codeHash, sha256(`${userId}:${code}`)) && (await this.db.verificationCode.updateMany({ where: { id: c.id, usedAt: null }, data: { usedAt: new Date() } })).count) return;
    }
    throw new BadRequestException('Kode salah atau sudah kedaluwarsa');
  }
  async setPassword(userId: string, password: string, keepSession?: string) {
    await this.db.user.update({ where: { id: userId }, data: { passwordHash: await hashPassword(password), mustChangePass: false, failedLogins: 0, lockedUntil: null } });
    await this.revoke(userId, keepSession);
  }
  async revoke(userId: string, except?: string) {
    await this.db.userSession.updateMany({ where: { userId, revokedAt: null, ...(except && { id: { not: except } }) }, data: { revokedAt: new Date() } });
    await this.db.deviceToken.deleteMany({ where: { userId, ...(except && { NOT: { sessionId: except } }) } });
    this.rt.dropUser(userId);
  }
  async reset(d: ResetDto) {
    const u = await this.db.user.findFirst({ where: { email: d.email, active: true, deletedAt: null } });
    if (!u) throw new BadRequestException('Kode salah atau sudah kedaluwarsa');
    await this.useCode(u.id, 'RESET', d.code.trim().toUpperCase());
    await this.setPassword(u.id, d.newPassword);
    await this.audit.security('SANDI_DIATUR_ULANG', u.id);
    return { ok: true };
  }
  async accept(d: AcceptDto, device?: string) {
    const i = await this.db.invitation.findFirst({ where: { email: d.email, codeHash: sha256(d.code.trim().toUpperCase()), acceptedAt: null, expiresAt: { gt: new Date() } } });
    if (!i) throw new BadRequestException('Undangan tidak ditemukan atau sudah kedaluwarsa');
    if (await this.db.user.count({ where: { OR: [{ email: d.email }, ...(d.phone ? [{ phone: d.phone }] : [])] } })) throw new ConflictException('Email atau nomor telepon sudah terdaftar');
    const passwordHash = await hashPassword(d.password);
    const u = await this.db.$transaction(async (tx) => {
      if (!(await tx.invitation.updateMany({ where: { id: i.id, acceptedAt: null }, data: { acceptedAt: new Date() } })).count) throw new BadRequestException('Undangan sudah dipakai');
      const u = await tx.user.create({ data: { email: d.email, phone: d.phone, passwordHash, profile: { create: { fullName: d.fullName.trim() } }, role: { create: { roleCode: i.roleCode } }, membership: { create: { orgId: i.orgId } } } });
      if (i.wasteBankId) await tx.wasteBankOperator.create({ data: { userId: u.id, bankId: i.wasteBankId } });
      return u;
    });
    await this.audit.log({ id: u.id, name: d.fullName, orgId: i.orgId }, 'UNDANGAN_DITERIMA', 'user', u.id, { role: i.roleCode });
    return this.open(u.id, i.roleCode, device);
  }
}

@ApiTags('Autentikasi') @Controller('auth')
export class AuthController {
  constructor(private auth: AuthService, private db: PrismaService, private audit: AuditService, private mail: Mailer) {}
  @Public() @Throttle({ default: { limit: 30, ttl: MINUTE } }) @HttpCode(200) @Post('login') login(@Body() d: LoginDto, @Headers('x-device') dev?: string) { return this.auth.login(d, dev); }
  @Public() @Throttle({ default: { limit: 10, ttl: MINUTE } }) @Post('register') register(@Body() d: RegisterDto, @Headers('x-device') dev?: string) { return this.auth.register(d, dev); }
  @Public() @Throttle({ default: { limit: 120, ttl: MINUTE } }) @HttpCode(200) @Post('refresh') refresh(@Body() d: RefreshDto) { return this.auth.refresh(d.refreshToken); }
  @Public() @Throttle({ default: { limit: 10, ttl: MINUTE } }) @Post('invitation/accept') accept(@Body() d: AcceptDto, @Headers('x-device') dev?: string) { return this.auth.accept(d, dev); }
  @Public() @Throttle({ default: { limit: 5, ttl: MINUTE } }) @HttpCode(200) @Post('forgot-password') async forgot(@Body() d: EmailDto) {
    const u = this.mail.enabled ? await this.db.user.findFirst({ where: { email: d.email, active: true, deletedAt: null } }) : null;
    // Tidak ditunggu dan tidak memberi tahu apakah email terdaftar.
    if (u) void this.auth.sendCode(u, 'RESET').catch(() => undefined);
    return { emailEnabled: this.mail.enabled, message: this.mail.enabled ? 'Bila email terdaftar, kode sudah dikirim.' : 'Pengiriman email belum aktif. Minta kode atur ulang kepada pengelola di wilayah Anda.' };
  }
  @Public() @Throttle({ default: { limit: 10, ttl: MINUTE } }) @HttpCode(200) @Post('reset-password') reset(@Body() d: ResetDto) { return this.auth.reset(d); }

  @AllowUnready() @HttpCode(200) @Post('logout') async logout(@Me() me: AuthUser) {
    await this.db.userSession.update({ where: { id: me.sessionId }, data: { revokedAt: new Date() } });
    await this.db.deviceToken.deleteMany({ where: { sessionId: me.sessionId } });
    return { ok: true };
  }
  @AllowUnready() @Throttle({ default: { limit: 10, ttl: MINUTE } }) @HttpCode(200) @Post('password') async password(@Me() me: AuthUser, @Body() d: PasswordDto) {
    const u = await this.db.user.findUniqueOrThrow({ where: { id: me.id } });
    if (!(await verify(u.passwordHash, d.currentPassword))) throw new BadRequestException('Kata sandi lama salah');
    if (d.currentPassword === d.newPassword) throw new BadRequestException('Kata sandi baru harus berbeda');
    await this.auth.setPassword(me.id, d.newPassword, me.sessionId);
    await this.audit.log(me, 'SANDI_DIGANTI', 'user', me.id);
    return { ok: true };
  }
  @Throttle({ default: { limit: 3, ttl: MINUTE } }) @HttpCode(200) @Post('verify/send') async sendVerify(@Me() me: AuthUser) { return { sent: await this.auth.sendCode(me, 'VERIFIKASI') }; }
  @Throttle({ default: { limit: 10, ttl: MINUTE } }) @HttpCode(200) @Post('verify') async verify(@Me() me: AuthUser, @Body() d: CodeDto) {
    await this.auth.useCode(me.id, 'VERIFIKASI', d.code);
    await this.db.user.update({ where: { id: me.id }, data: { emailVerifiedAt: new Date() } });
    return { ok: true };
  }
  @Get('sessions') async sessions(@Me() me: AuthUser) {
    return (await this.db.userSession.findMany({ where: { userId: me.id, revokedAt: null, expiresAt: { gt: new Date() } }, orderBy: { lastUsedAt: 'desc' }, take: 30 })).map((s) => ({ id: s.id, device: s.device, lastUsedAt: s.lastUsedAt, createdAt: s.createdAt, current: s.id === me.sessionId }));
  }
  @Delete('sessions/:id') async revoke(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    await this.db.userSession.updateMany({ where: { id, userId: me.id }, data: { revokedAt: new Date() } });
    await this.db.deviceToken.deleteMany({ where: { sessionId: id, userId: me.id } });
    return { ok: true };
  }
}
