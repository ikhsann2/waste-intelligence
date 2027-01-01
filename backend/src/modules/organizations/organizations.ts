import { BadRequestException, Body, ConflictException, Controller, Delete, ForbiddenException, Get, NotFoundException, Param, ParseUUIDPipe, Patch, Post, Put, Query } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { FacilityType, OrgType, Prisma, PrismaClient, RoleCode } from '@prisma/client';
import { Type } from 'class-transformer';
import { ArrayMaxSize, IsArray, IsBoolean, IsEmail, IsIn, IsInt, IsOptional, IsString, IsUUID, Matches, Max, MaxLength, Min, MinLength } from 'class-validator';
import * as fs from 'fs';
import * as path from 'path';
import { gunzipSync } from 'zlib';
import { AuthUser, Me, orgScope, Perm, Public, targetOrg, assertOrg } from '../../common/auth';
import { readableCode, sha256 } from '../../common/crypto';
import { HHMM, OrgQuery, PageQuery, PointDto } from '../../common/dto';
import { PrismaService } from '../../common/prisma.service';
import { DAY } from '../../common/time';
import { AuditService } from '../audit/audit';
import { lower } from '../auth/auth';
import { Mailer } from '../notifications/mailer';

/** Aturan pengangkutan yang bisa diatur tiap organisasi. */
export const DEFAULT_POLICY = { minDaysAhead: 0, maxDaysAhead: 30, serviceStart: '07:00', serviceEnd: '17:00', cancelUntil: 'DITUGASKAN' as 'DISETUJUI' | 'DITUGASKAN', maxActivePerUser: 5, citizenSeesWorker: true };
export type Policy = typeof DEFAULT_POLICY;
export const policyOf = (o: { policy: Prisma.JsonValue }): Policy => ({ ...DEFAULT_POLICY, ...(o.policy as object) });

// ---- Data wilayah resmi Kemendagri (cahyadsn/wilayah, MIT) ----
let cache: [string, string][] | undefined;
const official = () => (cache ??= gunzipSync(fs.readFileSync(path.join(process.cwd(), 'prisma/data/wilayah.tsv.gz'))).toString().split('\n').map((l) => l.split('\t') as [string, string]));
export async function importRegion(db: PrismaClient, code: string) {
  const rows = official().filter(([c]) => c === code || c.startsWith(`${code}.`)), head = rows.find(([c]) => c === code);
  if (!/^\d{2}\.\d{2}$/.test(code) || !head) throw new BadRequestException('Kode kabupaten/kota tidak ditemukan');
  const province = official().find(([c]) => c === code.slice(0, 2))?.[1] ?? '', d = rows.filter(([c]) => c.length === 8), v = rows.filter(([c]) => c.length === 13);
  await db.region.upsert({ where: { code }, create: { code, name: head[1], province }, update: { active: true } });
  await db.district.createMany({ data: d.map(([c, name]) => ({ code: c, name, regionCode: code })), skipDuplicates: true });
  await db.village.createMany({ data: v.map(([c, name]) => ({ code: c, name, districtCode: c.slice(0, 8) })), skipDuplicates: true });
  cache = undefined;
  return { code, name: head[1], districts: d.length, villages: v.length };
}

class OrgDto {
  @IsString() @MinLength(3) @MaxLength(120) name: string;
  @IsIn(Object.values(OrgType)) type: OrgType;
  @IsOptional() @IsUUID() parentId?: string;
  @IsOptional() @IsString() @MaxLength(30) phone?: string;
  @IsOptional() @IsString() @MaxLength(250) address?: string;
}
class OrgPatch { @IsOptional() @IsString() @MinLength(3) @MaxLength(120) name?: string; @IsOptional() @IsString() @MaxLength(30) phone?: string; @IsOptional() @IsString() @MaxLength(250) address?: string; @IsOptional() @IsBoolean() active?: boolean; }
class PolicyDto {
  @IsInt() @Min(0) @Max(14) minDaysAhead: number;
  @IsInt() @Min(1) @Max(90) maxDaysAhead: number;
  @Matches(HHMM, { message: 'Jam tidak valid' }) serviceStart: string;
  @Matches(HHMM, { message: 'Jam tidak valid' }) serviceEnd: string;
  @IsIn(['DISETUJUI', 'DITUGASKAN']) cancelUntil: 'DISETUJUI' | 'DITUGASKAN';
  @IsInt() @Min(1) @Max(50) maxActivePerUser: number;
  @IsBoolean() citizenSeesWorker: boolean;
}
class AreaDto extends OrgQuery { @IsArray() @ArrayMaxSize(200) @Matches(/^\d{2}\.\d{2}\.\d{2}$/, { each: true }) districts: string[]; }
class RegionDto { @Matches(/^\d{2}\.\d{2}$/, { message: 'Kode kabupaten/kota tidak valid' }) code: string; }
class FacilityDto extends PointDto {
  @IsOptional() @IsUUID() orgId?: string;
  @IsString() @MinLength(3) @MaxLength(120) name: string;
  @IsIn(Object.values(FacilityType)) type: FacilityType;
  @IsOptional() @IsString() @MaxLength(250) address?: string;
}
class InviteDto {
  @lower() @IsEmail({}, { message: 'Alamat email tidak valid' }) email: string;
  @IsIn(['ADMIN', 'GOVERNMENT', 'BANK_OPERATOR']) role: RoleCode;
  @IsOptional() @IsUUID() orgId?: string;
  @IsOptional() @IsUUID() bankId?: string;
}
class SearchDto { @IsOptional() @IsString() @MaxLength(60) q?: string; }
class DistrictQuery { @IsOptional() @Matches(/^\d{2}\.\d{2}$/) region?: string; }

@ApiTags('Organisasi dan wilayah') @Controller()
export class OrganizationsController {
  constructor(private db: PrismaService, private audit: AuditService, private mail: Mailer) {}

  // Dipakai di formulir pendaftaran, jadi terbuka.
  @Public() @Get('regions') regions() { return this.db.region.findMany({ where: { active: true }, orderBy: { name: 'asc' } }); }
  @Public() @Get('regions/districts') async districts(@Query() q: DistrictQuery) {
    return (await this.db.district.findMany({ where: { region: { active: true }, regionCode: q.region }, include: { areas: { include: { org: { select: { id: true, name: true } } } } }, orderBy: { name: 'asc' } })).map((d) => ({ code: d.code, name: d.name, regionCode: d.regionCode, served: !!d.areas[0], org: d.areas[0]?.org ?? null }));
  }
  @Public() @Get('regions/districts/:code/villages') villages(@Param('code') code: string) { return this.db.village.findMany({ where: { districtCode: code }, select: { code: true, name: true }, orderBy: { name: 'asc' } }); }
  @Get('regions/search') @Perm('region.manage') search(@Query() q: SearchDto) {
    const s = (q.q ?? '').toLowerCase(), rows = official();
    return rows.filter(([c, n]) => c.length === 5 && n.toLowerCase().includes(s)).slice(0, 30).map(([code, name]) => ({ code, name, province: rows.find(([c]) => c === code.slice(0, 2))?.[1] }));
  }
  @Post('regions') @Perm('region.manage') async addRegion(@Me() me: AuthUser, @Body() d: RegionDto) { const r = await importRegion(this.db, d.code); await this.audit.log(me, 'WILAYAH_DITAMBAH', 'region', d.code); return r; }

  @Get('organizations') async list(@Me() me: AuthUser, @Query() q: PageQuery) {
    const where: Prisma.OrganizationWhereInput = { deletedAt: null, ...(me.role !== 'SUPER_ADMIN' && { id: { in: me.orgIds } }), ...(q.q && { name: { contains: q.q, mode: 'insensitive' } }) };
    return (await this.db.organization.findMany({ where, include: { parent: { select: { name: true } }, areas: { include: { district: true } }, _count: { select: { members: true, employees: true, vehicles: true, banks: true } } }, orderBy: { name: 'asc' }, take: 500 }))
      .map(({ _count, areas, policy, ...o }) => ({ ...o, policy: policyOf({ policy }), parent: o.parent?.name ?? null, districts: areas.map((a) => ({ code: a.districtCode, name: a.district.name })), counts: _count }));
  }
  @Post('organizations') @Perm('org.manage') async create(@Me() me: AuthUser, @Body() d: OrgDto) {
    if (d.parentId) {
      const p = await this.db.organization.findFirst({ where: { id: d.parentId, deletedAt: null } });
      if (!p || p.parentId) throw new BadRequestException('Organisasi induk tidak valid. Hanya satu tingkat induk yang didukung');
    }
    const o = await this.db.organization.create({ data: d });
    await this.audit.log(me, 'ORGANISASI_DIBUAT', 'organization', o.id, { name: o.name, type: o.type }, o.id);
    return o;
  }
  @Patch('organizations/:id') @Perm('org.manage') async update(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: OrgPatch) {
    const o = await this.db.organization.update({ where: { id }, data: d });
    await this.audit.log(me, 'ORGANISASI_DIUBAH', 'organization', id, d, id);
    return o;
  }
  @Put('organizations/:id/policy') @Perm('pickup.manage') async policy(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: PolicyDto) {
    assertOrg(me, id);
    if (d.serviceEnd <= d.serviceStart || d.maxDaysAhead < d.minDaysAhead) throw new BadRequestException('Rentang waktu tidak valid');
    await this.db.organization.update({ where: { id }, data: { policy: { ...d } } });
    await this.audit.log(me, 'KEBIJAKAN_DIUBAH', 'organization', id, d, id);
    return d;
  }
  @Put('service-areas') @Perm('area.manage') async areas(@Me() me: AuthUser, @Body() d: AreaDto) {
    const orgId = targetOrg(me, d.orgId), taken = await this.db.serviceArea.findMany({ where: { districtCode: { in: d.districts }, orgId: { not: orgId } }, include: { district: true, org: true } });
    if (taken.length) throw new ConflictException(`Sudah dilayani organisasi lain: ${taken.map((t) => `${t.district.name} (${t.org.name})`).join(', ')}`);
    const old = (await this.db.serviceArea.findMany({ where: { orgId } })).map((a) => a.districtCode);
    await this.db.$transaction(async (tx) => {
      await tx.serviceArea.deleteMany({ where: { orgId, districtCode: { notIn: d.districts } } });
      await tx.serviceArea.createMany({ data: d.districts.filter((c) => !old.includes(c)).map((districtCode) => ({ districtCode, orgId })) });
      // Warga yang mendaftar sebelum wilayahnya dilayani langsung terhubung.
      const users = await tx.user.findMany({ where: { membership: null, role: { roleCode: 'CITIZEN' }, addresses: { some: { isPrimary: true, village: { districtCode: { in: d.districts } } } } }, select: { id: true } });
      await tx.organizationMember.createMany({ data: users.map((u) => ({ userId: u.id, orgId })), skipDuplicates: true });
    });
    await this.audit.log(me, 'WILAYAH_LAYANAN_DIUBAH', 'organization', orgId, { districts: d.districts }, orgId);
    return { districts: d.districts.length };
  }

  /** Lokasi fasilitas boleh dilihat semua pengguna yang masuk; hanya pengelola yang mengubah. */
  @Get('facilities') facilities(@Me() me: AuthUser, @Query() q: OrgQuery) { return this.db.wasteFacility.findMany({ where: { deletedAt: null, active: true, ...(me.role !== 'SUPER_ADMIN' || q.orgId ? { orgId: orgScope(me, q.orgId) } : {}) }, orderBy: { name: 'asc' } }); }
  @Post('facilities') @Perm('facility.manage') async addFacility(@Me() me: AuthUser, @Body() { orgId, ...d }: FacilityDto) {
    const f = await this.db.wasteFacility.create({ data: { ...d, orgId: targetOrg(me, orgId) } });
    await this.audit.log(me, 'FASILITAS_DITAMBAH', 'facility', f.id, { name: f.name }, f.orgId);
    return f;
  }
  @Delete('facilities/:id') @Perm('facility.manage') async delFacility(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    const r = await this.db.wasteFacility.updateMany({ where: { id, orgId: orgScope(me) }, data: { deletedAt: new Date() } });
    if (!r.count) throw new NotFoundException('Fasilitas tidak ditemukan');
    await this.audit.log(me, 'FASILITAS_DIHAPUS', 'facility', id);
    return { ok: true };
  }

  @Get('invitations') @Perm('user.manage') async invitations(@Me() me: AuthUser) {
    return (await this.db.invitation.findMany({ where: { orgId: orgScope(me) }, include: { org: { select: { name: true } } }, orderBy: { createdAt: 'desc' }, take: 100 })).map(({ codeHash: _, ...i }) => ({ ...i, status: i.acceptedAt ? 'DITERIMA' : i.expiresAt < new Date() ? 'KEDALUWARSA' : 'MENUNGGU' }));
  }
  @Post('invitations') @Perm('user.manage') async invite(@Me() me: AuthUser, @Body() d: InviteDto) {
    const orgId = targetOrg(me, d.orgId);
    if (d.role === 'GOVERNMENT' && me.role !== 'SUPER_ADMIN') throw new ForbiddenException('Akun pemerintah daerah diundang oleh Super Admin');
    if (await this.db.user.count({ where: { email: d.email } })) throw new ConflictException('Email sudah terdaftar');
    if (d.role === 'BANK_OPERATOR' && !(d.bankId && (await this.db.wasteBank.count({ where: { id: d.bankId, orgId, deletedAt: null } })))) throw new BadRequestException('Pilih bank sampah yang akan dikelola');
    const code = readableCode(12);
    await this.db.invitation.deleteMany({ where: { email: d.email, acceptedAt: null } });
    await this.db.invitation.create({ data: { email: d.email, roleCode: d.role, orgId, wasteBankId: d.role === 'BANK_OPERATOR' ? d.bankId : null, codeHash: sha256(code), expiresAt: new Date(Date.now() + 7 * DAY), createdBy: me.id } });
    await this.audit.log(me, 'UNDANGAN_DIBUAT', 'invitation', null, { email: d.email, role: d.role }, orgId);
    const sent = await this.mail.send(d.email, 'Undangan Waste Intelligence', `Anda diundang sebagai pengelola di Waste Intelligence.\n\nBuka aplikasi, pilih "Punya kode undangan", lalu masukkan email ini dan kode: ${code}\n\nBerlaku 7 hari.`).catch(() => false);
    return { code, email: d.email, emailSent: sent, expiresInDays: 7 };
  }
}
