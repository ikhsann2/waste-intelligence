import { BadRequestException, Body, ConflictException, Controller, Delete, ForbiddenException, Get, HttpCode, NotFoundException, Param, ParseUUIDPipe, Patch, Post, Query } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { Prisma, RoleCode } from '@prisma/client';
import { verify } from '@node-rs/argon2';
import { Type } from 'class-transformer';
import { IsBoolean, IsIn, IsLatitude, IsLongitude, IsOptional, IsString, IsUUID, Matches, MaxLength, MinLength } from 'class-validator';
import { AllowUnready, AuthUser, Me, orgScope, Perm } from '../../common/auth';
import { readableCode } from '../../common/crypto';
import { PAGE, paged, PageQuery } from '../../common/dto';
import { PrismaService } from '../../common/prisma.service';
import { ROLE_NAMES } from '../../common/permissions';
import { DAY } from '../../common/time';
import { AuditService } from '../audit/audit';
import { AuthService, phone } from '../auth/auth';
import { FileService } from '../files/files';

class ProfileDto {
  @IsOptional() @IsString() @MinLength(3) @MaxLength(100) fullName?: string;
  @IsOptional() @phone() @Matches(/^62\d{8,13}$/, { message: 'Nomor telepon tidak valid' }) phone?: string;
  @IsOptional() @IsUUID() photoId?: string;
}
class AddressDto {
  @IsOptional() @IsString() @MaxLength(40) label?: string;
  @IsString() @MinLength(5, { message: 'Alamat minimal 5 huruf' }) @MaxLength(250) street: string;
  @Matches(/^\d{2}\.\d{2}\.\d{2}\.\d{4}$/, { message: 'Pilih kelurahan' }) villageId: string;
  @IsOptional() @Type(() => Number) @IsLatitude() lat?: number;
  @IsOptional() @Type(() => Number) @IsLongitude() lng?: number;
  @IsOptional() @IsBoolean() isPrimary?: boolean;
}
class UserQuery extends PageQuery { @IsOptional() @IsIn(Object.keys(ROLE_NAMES)) role?: RoleCode; }
class ActiveDto { @IsBoolean() active: boolean; }
class DeleteMeDto { @IsString() @MaxLength(200) password: string; }
class ConsentDto { @IsIn(['LOKASI', 'NOTIFIKASI', 'PRIVASI']) kind: string; @IsBoolean() granted: boolean; @IsString() @MaxLength(20) version: string; }

const ADDRESS = { village: { include: { district: { include: { region: true } } } } } as const;
const address = (a: Prisma.UserAddressGetPayload<{ include: typeof ADDRESS }>) => ({ id: a.id, label: a.label, street: a.street, lat: a.lat, lng: a.lng, isPrimary: a.isPrimary, villageId: a.villageId, village: a.village.name, districtId: a.village.districtCode, district: a.village.district.name, region: a.village.district.region.name });

@ApiTags('Pengguna') @Controller('users')
export class UsersController {
  constructor(private db: PrismaService, private files: FileService, private auth: AuthService, private audit: AuditService) {}

  @AllowUnready() @Get('me') async me(@Me() me: AuthUser) {
    const u = await this.db.user.findUniqueOrThrow({ where: { id: me.id }, include: { profile: true, membership: { include: { org: true } }, employee: { include: { vehicle: { include: { vehicle: true } } } }, addresses: { where: { deletedAt: null }, include: ADDRESS, orderBy: [{ isPrimary: 'desc' }, { createdAt: 'asc' }] } } });
    const bank = me.bankId ? await this.db.wasteBank.findUnique({ where: { id: me.bankId }, select: { id: true, name: true } }) : null;
    return {
      id: u.id, email: u.email, phone: u.phone, fullName: u.profile?.fullName, photoUrl: this.files.url(u.profile?.photoId), role: me.role, roleName: ROLE_NAMES[me.role], permissions: me.permissions,
      emailVerified: !!u.emailVerifiedAt, mustChangePassword: u.mustChangePass, org: u.membership && { id: u.membership.orgId, name: u.membership.org.name, type: u.membership.org.type, phone: u.membership.org.phone }, bank,
      employee: u.employee && { id: u.employee.id, employeeNo: u.employee.employeeNo, position: u.employee.position, active: u.employee.active, vehicle: u.employee.vehicle && { name: u.employee.vehicle.vehicle.name, plate: u.employee.vehicle.vehicle.plate } },
      addresses: u.addresses.map(address),
    };
  }
  @Patch('me') async update(@Me() me: AuthUser, @Body() d: ProfileDto) {
    if (d.photoId) await this.files.owned(me, [d.photoId], ['profil']);
    if (d.phone && (await this.db.user.count({ where: { phone: d.phone, id: { not: me.id } } }))) throw new ConflictException('Nomor telepon sudah dipakai akun lain');
    const old = await this.db.userProfile.findUnique({ where: { userId: me.id } });
    await this.db.user.update({ where: { id: me.id }, data: { phone: d.phone, profile: { update: { fullName: d.fullName?.trim(), photoId: d.photoId } } } });
    if (d.photoId && old?.photoId && old.photoId !== d.photoId) await this.files.remove([old.photoId]);
    return this.me(me);
  }
  @Post('me/consents') async consent(@Me() me: AuthUser, @Body() d: ConsentDto) { await this.db.consentRecord.create({ data: { userId: me.id, ...d } }); return { ok: true }; }

  /** Hak menghapus data pribadi (UU 27/2022). Data layanan tetap ada untuk laporan, tetapi tidak lagi menunjuk ke orangnya. */
  @Post('me/delete') @HttpCode(200) async remove(@Me() me: AuthUser, @Body() d: DeleteMeDto) {
    if (me.role !== 'CITIZEN') throw new ForbiddenException('Akun petugas dan pengelola dihapus oleh pengelola organisasi');
    const u = await this.db.user.findUniqueOrThrow({ where: { id: me.id }, include: { profile: true } });
    if (!(await verify(u.passwordHash, d.password))) throw new BadRequestException('Kata sandi salah');
    if (await this.db.pickupRequest.count({ where: { userId: me.id, status: { in: ['MENUNGGU', 'DISETUJUI', 'DITUGASKAN', 'MENUJU_LOKASI', 'TIBA', 'PROSES', 'JADWAL_ULANG'] } } })) throw new ConflictException('Masih ada permintaan berjalan. Batalkan atau tunggu selesai dulu');
    if (await this.db.wasteBankCustomer.count({ where: { userId: me.id, balance: { gt: 0 } } })) throw new ConflictException('Masih ada saldo bank sampah. Tarik saldo dulu di bank sampah Anda');
    const photos = await this.db.storedFile.findMany({ where: { ownerId: me.id }, select: { id: true } });
    await this.db.$transaction([
      this.db.pickupRequest.updateMany({ where: { userId: me.id }, data: { address: 'Dihapus atas permintaan pemilik', note: null } }),
      this.db.wasteReport.updateMany({ where: { userId: me.id }, data: { address: null } }),
      this.db.userAddress.deleteMany({ where: { userId: me.id } }), this.db.wasteClassification.deleteMany({ where: { userId: me.id } }), this.db.notification.deleteMany({ where: { userId: me.id } }), this.db.verificationCode.deleteMany({ where: { userId: me.id } }),
      this.db.userProfile.update({ where: { userId: me.id }, data: { fullName: 'Pengguna dihapus', photoId: null } }),
      this.db.user.update({ where: { id: me.id }, data: { email: `${me.id}@dihapus.invalid`, phone: null, active: false, deletedAt: new Date(), passwordHash: '-' } }),
    ]);
    await this.auth.revoke(me.id);
    await this.files.remove(photos.map((p) => p.id));
    await this.audit.log({ id: me.id, orgId: me.orgId }, 'AKUN_DIHAPUS_PEMILIK', 'user', me.id);
    return { ok: true };
  }

  @Get('me/addresses') async addresses(@Me() me: AuthUser) { return (await this.db.userAddress.findMany({ where: { userId: me.id, deletedAt: null }, include: ADDRESS, orderBy: [{ isPrimary: 'desc' }, { createdAt: 'asc' }] })).map(address); }
  @Post('me/addresses') async addAddress(@Me() me: AuthUser, @Body() d: AddressDto) {
    if ((await this.db.userAddress.count({ where: { userId: me.id, deletedAt: null } })) >= 10) throw new BadRequestException('Maksimal 10 alamat');
    return this.saveAddress(me, null, d);
  }
  @Patch('me/addresses/:id') async editAddress(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: AddressDto) {
    if (!(await this.db.userAddress.count({ where: { id, userId: me.id, deletedAt: null } }))) throw new NotFoundException('Alamat tidak ditemukan');
    return this.saveAddress(me, id, d);
  }
  @Delete('me/addresses/:id') async delAddress(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    await this.db.userAddress.deleteMany({ where: { id, userId: me.id } });
    return { ok: true };
  }
  private async saveAddress(me: AuthUser, id: string | null, d: AddressDto) {
    const v = await this.db.village.findUnique({ where: { code: d.villageId }, include: { district: { include: { areas: true } } } });
    if (!v) throw new BadRequestException('Kelurahan tidak ditemukan');
    const first = !(await this.db.userAddress.count({ where: { userId: me.id, deletedAt: null, ...(id && { id: { not: id } }) } })), isPrimary = first || !!d.isPrimary;
    if (isPrimary) await this.db.userAddress.updateMany({ where: { userId: me.id }, data: { isPrimary: false } });
    const data = { label: d.label || 'Rumah', street: d.street.trim(), villageId: d.villageId, lat: d.lat ?? null, lng: d.lng ?? null, isPrimary };
    const a = id ? await this.db.userAddress.update({ where: { id }, data, include: ADDRESS }) : await this.db.userAddress.create({ data: { ...data, userId: me.id }, include: ADDRESS });
    // Warga mengikuti pengelola di wilayah alamat utamanya.
    if (isPrimary && me.role === 'CITIZEN' && v.district.areas[0]) await this.db.organizationMember.upsert({ where: { userId: me.id }, create: { userId: me.id, orgId: v.district.areas[0].orgId }, update: { orgId: v.district.areas[0].orgId } });
    return address(a);
  }

  @Get() @Perm('user.manage') async list(@Me() me: AuthUser, @Query() q: UserQuery) {
    const where: Prisma.UserWhereInput = {
      deletedAt: null, role: { roleCode: q.role }, ...((me.role !== 'SUPER_ADMIN' || q.orgId) && { membership: { orgId: orgScope(me, q.orgId) } }),
      ...(q.q && { OR: [{ email: { contains: q.q, mode: 'insensitive' } }, { phone: { contains: q.q } }, { profile: { fullName: { contains: q.q, mode: 'insensitive' } } }] }),
    };
    const rows = this.db.user.findMany({ where, include: { profile: true, role: true, membership: { include: { org: { select: { id: true, name: true } } } }, _count: { select: { pickups: true, reports: true } } }, orderBy: { createdAt: 'desc' }, take: PAGE, skip: (q.page - 1) * PAGE })
      .then((r) => r.map((u) => ({ id: u.id, email: u.email, phone: u.phone, fullName: u.profile?.fullName, role: u.role?.roleCode, roleName: u.role && ROLE_NAMES[u.role.roleCode], active: u.active, org: u.membership?.org ?? null, pickups: u._count.pickups, reports: u._count.reports, createdAt: u.createdAt })));
    return paged(rows, this.db.user.count({ where }), q.page);
  }
  /** Pengelola hanya boleh mengatur akun di organisasinya dan tidak pernah akun yang setara atau lebih tinggi. */
  private async target(me: AuthUser, id: string) {
    const u = await this.db.user.findFirst({ where: { id, deletedAt: null }, include: { role: true, membership: true } });
    if (!u) throw new NotFoundException('Pengguna tidak ditemukan');
    if (u.id === me.id) throw new ForbiddenException('Tidak dapat mengubah akun sendiri di sini');
    if (me.role !== 'SUPER_ADMIN') {
      if (!u.membership || !me.orgIds.includes(u.membership.orgId)) throw new NotFoundException('Pengguna tidak ditemukan');
      if (['SUPER_ADMIN', 'ADMIN', 'GOVERNMENT'].includes(u.role?.roleCode ?? '')) throw new ForbiddenException('Hanya Super Admin yang dapat mengatur akun ini');
    }
    return u;
  }
  @Patch(':id/active') @Perm('user.manage') async active(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: ActiveDto) {
    const u = await this.target(me, id);
    await this.db.user.update({ where: { id }, data: { active: d.active } });
    if (!d.active) await this.auth.revoke(id);
    await this.audit.log(me, d.active ? 'AKUN_DIAKTIFKAN' : 'AKUN_DINONAKTIFKAN', 'user', id, undefined, u.membership?.orgId);
    return { ok: true };
  }
  /** Dipakai bila pengiriman email belum aktif: pengelola memberikan kode ini langsung kepada orangnya. */
  @Post(':id/reset-code') @Perm('user.manage') async resetCode(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    const u = await this.target(me, id), code = readableCode(10);
    await this.auth.newCode(id, 'RESET', code, DAY);
    await this.audit.log(me, 'KODE_RESET_DIBUAT', 'user', id, undefined, u.membership?.orgId);
    return { code, email: u.email, expiresInHours: 24 };
  }
}
