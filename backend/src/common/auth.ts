import { applyDecorators, CanActivate, createParamDecorator, ExecutionContext, ForbiddenException, Injectable, SetMetadata, UnauthorizedException } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { JwtService } from '@nestjs/jwt';
import { ApiBearerAuth, ApiForbiddenResponse } from '@nestjs/swagger';
import type { RoleCode } from '@prisma/client';
import { Permission } from './permissions';
import { PrismaService } from './prisma.service';

export interface AuthUser {
  id: string; email: string; name: string; role: RoleCode; orgId: string | null;
  /** Organisasi yang boleh dilihat: miliknya dan organisasi di bawahnya. Kosong untuk Super Admin, yang melihat semua. */
  orgIds: string[]; employeeId: string | null; bankId: string | null; sessionId: string; mustChangePass: boolean; permissions: string[];
}
export const Public = () => SetMetadata('public', true);
export const Perm = (...p: Permission[]) => applyDecorators(SetMetadata('perm', p), ApiBearerAuth(), ApiForbiddenResponse({ description: `Butuh izin: ${p.join(', ')}` }));
export const Roles = (...r: RoleCode[]) => applyDecorators(SetMetadata('roles', r), ApiBearerAuth());
export const AllowUnready = () => SetMetadata('unready', true);
export const Me = createParamDecorator((_: unknown, c: ExecutionContext) => c.switchToHttp().getRequest().user as AuthUser);

@Injectable()
export class SessionReader {
  constructor(private jwt: JwtService, private db: PrismaService) {}
  /** Token, sesi, dan akun diperiksa langsung ke database agar pencabutan akses berlaku seketika. */
  async read(token: string): Promise<AuthUser> {
    let p: { sub: string; sid: string };
    try { p = await this.jwt.verifyAsync(token, { algorithms: ['HS256'] }); } catch { throw new UnauthorizedException('Sesi berakhir'); }
    const s = await this.db.userSession.findUnique({
      where: { id: p.sid ?? '' },
      include: { user: { include: { profile: true, employee: true, role: { include: { role: { include: { permissions: true } } } }, membership: { include: { org: { include: { children: { where: { deletedAt: null }, select: { id: true } } } } } } } } },
    });
    const u = s?.user;
    if (!s || !u || s.userId !== p.sub || s.revokedAt || s.expiresAt < new Date() || !u.active || u.deletedAt || !u.role) throw new UnauthorizedException('Sesi berakhir');
    const role = u.role.roleCode, org = u.membership?.org;
    if (org && (!org.active || org.deletedAt) && role !== 'CITIZEN') throw new UnauthorizedException('Organisasi Anda tidak aktif');
    const bank = role === 'BANK_OPERATOR' ? await this.db.wasteBankOperator.findUnique({ where: { userId: u.id } }) : null;
    return {
      id: u.id, email: u.email, name: u.profile?.fullName ?? u.email, role, orgId: org?.id ?? null, orgIds: org ? [org.id, ...org.children.map((c) => c.id)] : [],
      employeeId: u.employee?.active ? u.employee.id : null, bankId: bank?.bankId ?? null, sessionId: s.id, mustChangePass: u.mustChangePass, permissions: u.role.role.permissions.map((x) => x.permissionCode),
    };
  }
}

@Injectable()
export class AuthGuard implements CanActivate {
  constructor(private reflector: Reflector, private sessions: SessionReader) {}
  async canActivate(ctx: ExecutionContext) {
    const get = <T>(k: string) => this.reflector.getAllAndOverride<T>(k, [ctx.getHandler(), ctx.getClass()]);
    if (get('public')) return true;
    const req = ctx.switchToHttp().getRequest(), [kind, token] = (req.headers.authorization ?? '').split(' ');
    if (kind !== 'Bearer' || !token) throw new UnauthorizedException('Silakan masuk');
    const user = await this.sessions.read(token);
    req.user = user;
    if (user.mustChangePass && !get('unready')) throw new ForbiddenException('Ganti kata sandi awal terlebih dahulu');
    const need = get<string[]>('perm'), roles = get<string[]>('roles');
    if ((need && !need.every((p) => user.permissions.includes(p))) || (roles && !roles.includes(user.role))) throw new ForbiddenException('Anda tidak memiliki hak akses');
    return true;
  }
}

/** Pagar data antarorganisasi. Hasilnya dipakai sebagai syarat `orgId` di setiap kueri pengelola. */
export function orgScope(me: AuthUser, requested?: string | null): { in: string[] } | string | undefined {
  if (me.role === 'SUPER_ADMIN') return requested || undefined;
  if (!me.orgIds.length) throw new ForbiddenException('Akun belum terhubung ke organisasi');
  if (requested && !me.orgIds.includes(requested)) throw new ForbiddenException('Data organisasi lain tidak dapat diakses');
  return requested || { in: me.orgIds };
}
export function assertOrg(me: AuthUser, orgId: string) { orgScope(me, orgId); }
/** Organisasi tujuan untuk data baru. */
export function targetOrg(me: AuthUser, requested?: string | null): string {
  if (requested) { assertOrg(me, requested); return requested; }
  if (!me.orgId) throw new ForbiddenException('Pilih organisasi terlebih dahulu');
  return me.orgId;
}
