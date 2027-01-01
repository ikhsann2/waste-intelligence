import { BadRequestException, Body, ConflictException, Controller, Get, HttpCode, NotFoundException, Param, ParseUUIDPipe, Patch, Post, Query } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { Prisma, ReportKind, ReportStatus } from '@prisma/client';
import { Type } from 'class-transformer';
import { ArrayMaxSize, ArrayMinSize, IsArray, IsDate, IsIn, IsInt, IsNumber, IsOptional, IsString, IsUUID, Matches, Max, MaxLength, Min, MinLength } from 'class-validator';
import { AuthUser, Me, orgScope, Perm, Roles } from '../../common/auth';
import { readableCode } from '../../common/crypto';
import { HHMM, PAGE, paged, PageQuery, PointDto, YMD } from '../../common/dto';
import { PrismaService } from '../../common/prisma.service';
import { DAY, dbDate } from '../../common/time';
import { RealtimeGateway } from '../../websocket/realtime.gateway';
import { AuditService } from '../audit/audit';
import { FileService } from '../files/files';
import { NotificationService } from '../notifications/notifications';
import { DETAIL as PICKUP, PickupService } from '../pickups/pickups.service';

export const KIND_TEXT: Record<ReportKind, string> = { MENUMPUK: 'Sampah menumpuk', LIAR: 'Sampah liar', PEMBUANGAN_ILEGAL: 'Pembuangan ilegal', TEMPAT_PENUH: 'Tempat sampah penuh', SUNGAI: 'Sampah di sungai', FASILITAS_UMUM: 'Sampah di fasilitas umum', LAINNYA: 'Masalah kebersihan lain' };
export const REPORT_TEXT: Record<ReportStatus, string> = { BARU: 'Menunggu verifikasi', TERVERIFIKASI: 'Terverifikasi', DITUGASKAN: 'Petugas ditugaskan', DITANGANI: 'Sedang ditangani', SELESAI: 'Selesai', DITOLAK: 'Tidak dapat diproses' };
const DETAIL = { user: { include: { profile: true } }, village: { include: { district: true } }, org: { select: { id: true, name: true } }, images: true, pickup: { include: PICKUP } } satisfies Prisma.WasteReportInclude;
type Detail = Prisma.WasteReportGetPayload<{ include: typeof DETAIL }>;

class CreateReportDto extends PointDto {
  @IsIn(Object.values(ReportKind), { message: 'Pilih jenis masalah' }) kind: ReportKind;
  @IsString() @MinLength(10, { message: 'Jelaskan minimal 10 huruf' }) @MaxLength(1000) description: string;
  @IsOptional() @IsString() @MaxLength(250) address?: string;
  @Matches(/^\d{2}\.\d{2}\.\d{2}\.\d{4}$/, { message: 'Pilih kelurahan' }) villageId: string;
  @Type(() => Date) @IsDate({ message: 'Waktu kejadian tidak valid' }) occurredAt: Date;
  @IsArray() @ArrayMinSize(1, { message: 'Lampirkan minimal satu foto' }) @ArrayMaxSize(5) @IsUUID(undefined, { each: true }) imageIds: string[];
}
class ListQuery extends PageQuery { @IsOptional() @IsIn(Object.values(ReportStatus)) status?: ReportStatus; @IsOptional() @IsIn(Object.values(ReportKind)) kind?: ReportKind; }
class StatusDto { @IsIn(['TERVERIFIKASI', 'DITOLAK', 'SELESAI']) status: ReportStatus; @IsOptional() @IsString() @MaxLength(500) note?: string; @IsOptional() @IsInt() @Min(0) @Max(3) priority?: number; }
class AssignDto { @IsUUID() employeeId: string; @IsOptional() @IsUUID() vehicleId?: string; @Matches(YMD, { message: 'Tanggal tidak valid' }) date: string; @Matches(HHMM, { message: 'Jam tidak valid' }) time: string; @IsNumber() @Min(1, { message: 'Isi perkiraan volume' }) @Max(100_000) volumeLiters: number; }

@ApiTags('Laporan warga') @Controller('reports')
export class ReportsController {
  constructor(private db: PrismaService, private files: FileService, private pickups: PickupService, private notes: NotificationService, private audit: AuditService, private rt: RealtimeGateway) {}
  private view(r: Detail, me: AuthUser) {
    const staff = me.permissions.includes('report.view');
    return {
      id: r.id, code: r.code, kind: r.kind, kindText: KIND_TEXT[r.kind], status: r.status, statusText: REPORT_TEXT[r.status], description: r.description, lat: r.lat, lng: r.lng, address: r.address, village: r.village.name, district: r.village.district.name, occurredAt: r.occurredAt, createdAt: r.createdAt, closedAt: r.closedAt,
      priority: r.priority, adminNote: r.adminNote, org: r.org, reporter: staff || r.userId === me.id ? { name: r.user.profile?.fullName ?? '-', phone: r.user.phone } : null, images: r.images.map((i) => ({ id: i.id, kind: i.kind, url: this.files.url(i.fileId) })),
      proof: (r.pickup?.images ?? []).filter((i) => i.kind !== 'PERMINTAAN').map((i) => ({ id: i.id, kind: i.kind, url: this.files.url(i.fileId) })), pickup: r.pickup && { id: r.pickup.id, code: r.pickup.code, status: r.pickup.status, worker: staff ? r.pickup.assignment?.employee.user.profile?.fullName ?? null : null },
    };
  }
  private async managed(me: AuthUser, id: string) {
    const r = await this.db.wasteReport.findFirst({ where: { id, orgId: orgScope(me) }, include: DETAIL });
    if (!r) throw new NotFoundException('Laporan tidak ditemukan');
    return r;
  }
  private async done(me: AuthUser, id: string) { const r = await this.db.wasteReport.findUniqueOrThrow({ where: { id }, include: DETAIL }); this.rt.toOrg(r.orgId, 'report', { id, status: r.status }); this.rt.toUser(r.userId, 'report', { id, status: r.status }); return this.view(r, me); }

  @Post() @Roles('CITIZEN') async create(@Me() me: AuthUser, @Body() d: CreateReportDto) {
    if (d.occurredAt > new Date() || d.occurredAt.getTime() < Date.now() - 30 * DAY) throw new BadRequestException('Waktu kejadian harus dalam 30 hari terakhir');
    const org = await this.pickups.serving(d.villageId);
    await this.files.owned(me, d.imageIds, ['laporan']);
    if ((await this.db.wasteReport.count({ where: { userId: me.id, createdAt: { gt: new Date(Date.now() - DAY) } } })) >= 10) throw new ConflictException('Maksimal 10 laporan per hari');
    const r = await this.db.wasteReport.create({ data: { code: `LP-${readableCode(7)}`, orgId: org.id, userId: me.id, kind: d.kind, description: d.description.trim(), lat: d.lat, lng: d.lng, address: d.address?.trim() || null, villageId: d.villageId, occurredAt: d.occurredAt, images: { create: d.imageIds.map((fileId) => ({ fileId })) } } });
    await this.notes.send(await this.notes.staff(org.id, 'report.manage'), { title: 'Laporan baru perlu verifikasi', body: `${KIND_TEXT[d.kind]}: ${d.description.slice(0, 90)}`, kind: 'LAPORAN', refId: r.id });
    return this.done(me, r.id);
  }
  @Get() list(@Me() me: AuthUser, @Query() q: ListQuery) {
    const where: Prisma.WasteReportWhereInput = { ...(me.permissions.includes('report.view') ? { orgId: orgScope(me, q.orgId) } : { userId: me.id }), status: q.status, kind: q.kind, ...(q.q && { OR: [{ code: { contains: q.q, mode: 'insensitive' } }, { description: { contains: q.q, mode: 'insensitive' } }] }) };
    return paged(this.db.wasteReport.findMany({ where, include: DETAIL, orderBy: [{ createdAt: 'desc' }], take: PAGE, skip: (q.page - 1) * PAGE }).then((r) => r.map((x) => this.view(x, me))), this.db.wasteReport.count({ where }), q.page);
  }
  @Get(':id') async one(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    const r = await this.db.wasteReport.findFirst({ where: { id, OR: [{ userId: me.id }, ...(me.permissions.includes('report.view') ? [{ orgId: orgScope(me) }] : [])] }, include: DETAIL });
    if (!r) throw new NotFoundException('Laporan tidak ditemukan');
    await this.audit.access(me, r.userId, 'report', r.id);
    return this.view(r, me);
  }
  @Patch(':id/status') @Perm('report.manage') async status(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: StatusDto) {
    const r = await this.managed(me, id);
    const ok: Record<string, ReportStatus[]> = { TERVERIFIKASI: ['BARU', 'TERVERIFIKASI'], DITOLAK: ['BARU', 'TERVERIFIKASI'], SELESAI: ['DITANGANI', 'DITUGASKAN'] };
    if (!ok[d.status].includes(r.status)) throw new ConflictException(`Laporan berstatus "${REPORT_TEXT[r.status]}" tidak bisa diubah menjadi "${REPORT_TEXT[d.status]}"`);
    if (d.status === 'DITOLAK' && !d.note?.trim()) throw new BadRequestException('Tulis alasan penolakan');
    if (d.status === 'SELESAI' && !(r.pickup?.status === 'SELESAI' && r.pickup.images.some((i) => i.kind === 'SESUDAH'))) throw new BadRequestException('Laporan ditutup setelah petugas mengirim foto bukti pembersihan');
    await this.db.wasteReport.update({ where: { id }, data: { status: d.status, adminNote: d.note?.trim() ?? r.adminNote, priority: d.priority ?? r.priority, closedAt: d.status === 'TERVERIFIKASI' ? null : new Date() } });
    await this.notes.send([r.userId], { title: { TERVERIFIKASI: 'Laporan diverifikasi', DITOLAK: 'Laporan tidak dapat diproses', SELESAI: 'Laporan selesai ditangani' }[d.status as string]!, body: `${r.code}: ${d.note?.trim() || KIND_TEXT[r.kind]}`, kind: 'LAPORAN', refId: id, dedupe: `laporan:${id}:${d.status}` });
    await this.audit.log(me, `LAPORAN_${d.status}`, 'report', id, { code: r.code, note: d.note }, r.orgId);
    return this.done(me, id);
  }
  /** Laporan dikerjakan lewat alur tugas yang sama dengan pengangkutan, jadi petugas cukup punya satu daftar. */
  @Post(':id/assign') @HttpCode(200) @Perm('report.manage') async assign(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: AssignDto) {
    const r = await this.managed(me, id);
    if (!['TERVERIFIKASI', 'DITUGASKAN'].includes(r.status)) throw new ConflictException('Verifikasi laporan dulu sebelum menugaskan petugas');
    let p = r.pickup;
    if (!p || ['DIBATALKAN', 'DITOLAK'].includes(p.status)) {
      const cat = await this.db.wasteCategory.findUniqueOrThrow({ where: { code: 'RESIDU' } });
      if (p) await this.db.pickupRequest.update({ where: { id: p.id }, data: { reportId: null } });
      p = await this.db.pickupRequest.create({ data: { code: `WI-${readableCode(7)}`, orgId: r.orgId, userId: r.userId, serviceType: 'SAMPAH_LIAR', categoryCode: 'RESIDU', reportId: r.id, volumeLiters: d.volumeLiters, estimatedKg: d.volumeLiters * cat.density, lat: r.lat, lng: r.lng, address: r.address ?? `${r.village.name}, ${r.village.district.name}`, villageId: r.villageId, note: `${KIND_TEXT[r.kind]}: ${r.description}`.slice(0, 500), preferredDate: dbDate(d.date), preferredTime: d.time, priority: Math.max(1, r.priority), images: { create: r.images.map((i) => ({ fileId: i.fileId, kind: 'PERMINTAAN' as const })) }, logs: { create: { to: 'MENUNGGU', byUserId: me.id } } }, include: PICKUP });
    }
    await this.pickups.assign(me, p, { employeeId: d.employeeId, vehicleId: d.vehicleId, date: d.date, time: d.time });
    await this.notes.send([r.userId], { title: 'Laporan sedang ditindaklanjuti', body: `Petugas dijadwalkan menangani ${r.code}.`, kind: 'LAPORAN', refId: id });
    await this.audit.log(me, 'LAPORAN_DITUGASKAN', 'report', id, { code: r.code, employeeId: d.employeeId }, r.orgId);
    return this.done(me, id);
  }
}
