import { Body, ConflictException, Controller, ForbiddenException, Get, HttpCode, Param, ParseUUIDPipe, Patch, Post, Query } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { CategoryCode, PickupStatus, Prisma, ServiceType } from '@prisma/client';
import { Type } from 'class-transformer';
import { ArrayMaxSize, IsArray, IsBoolean, IsDate, IsIn, IsInt, IsNumber, IsOptional, IsString, IsUUID, Matches, Max, MaxLength, Min, MinLength } from 'class-validator';
import { AuthUser, Me, orgScope, Perm, Roles } from '../../common/auth';
import { HHMM, NoteDto, PAGE, paged, PageQuery, PointDto, YMD } from '../../common/dto';
import { PrismaService } from '../../common/prisma.service';
import { dbDate, localDate } from '../../common/time';
import { AuditService } from '../audit/audit';
import { NotificationService } from '../notifications/notifications';
import { DETAIL, PickupService } from './pickups.service';
import { ON_DUTY, OPEN, WORKER_STEPS } from './rules';

const DATE = { message: 'Tanggal tidak valid' }, TIME = { message: 'Jam tidak valid' };
class CreatePickupDto extends PointDto {
  @IsIn(Object.values(ServiceType), { message: 'Pilih jenis layanan' }) serviceType: ServiceType;
  @IsIn(Object.values(CategoryCode), { message: 'Pilih kategori sampah' }) category: CategoryCode;
  @IsOptional() @IsUUID() classificationId?: string;
  @IsArray() @ArrayMaxSize(5, { message: 'Maksimal 5 foto' }) @IsUUID(undefined, { each: true }) imageIds: string[];
  @IsNumber() @Min(0.1, { message: 'Isi perkiraan volume' }) @Max(50_000) volumeLiters: number;
  @IsString() @MinLength(5, { message: 'Alamat minimal 5 huruf' }) @MaxLength(250) address: string;
  @Matches(/^\d{2}\.\d{2}\.\d{2}\.\d{4}$/, { message: 'Pilih kelurahan' }) villageId: string;
  @IsOptional() @IsString() @MaxLength(500) note?: string;
  @Matches(YMD, DATE) date: string;
  @Matches(HHMM, TIME) time: string;
  @IsOptional() @IsString() @MaxLength(60) clientKey?: string;
}
class ListQuery extends PageQuery {
  @IsOptional() @IsIn([...Object.values(PickupStatus), 'BERJALAN', 'TERBUKA']) status?: PickupStatus | 'BERJALAN' | 'TERBUKA';
  @IsOptional() @Matches(YMD, DATE) date?: string;
  @IsOptional() @IsIn(Object.values(CategoryCode)) category?: CategoryCode;
  @IsOptional() @Matches(/^\d{2}\.\d{2}\.\d{2}$/) district?: string;
  @IsOptional() @IsUUID() employeeId?: string;
}
class ApproveDto { @Matches(YMD, DATE) date: string; @Matches(HHMM, TIME) time: string; @IsOptional() @IsInt() @Min(0) @Max(3) priority?: number; }
class SlotDto extends NoteDto { @Matches(YMD, DATE) date: string; @Matches(HHMM, TIME) time: string; }
class ReasonDto { @IsString() @MinLength(3, { message: 'Tulis alasannya' }) @MaxLength(500) note: string; }
class AssignDto { @IsUUID() employeeId: string; @IsOptional() @IsUUID() vehicleId?: string; @IsOptional() @IsBoolean() force?: boolean; @IsOptional() @Matches(YMD, DATE) date?: string; @IsOptional() @Matches(HHMM, TIME) time?: string; }
class StepDto extends NoteDto {
  @IsIn(WORKER_STEPS, { message: 'Status tidak valid' }) status: PickupStatus;
  @IsOptional() @IsString() @MaxLength(60) eventKey?: string;
  @IsOptional() @Type(() => Date) @IsDate() at?: Date;
  @IsOptional() @IsArray() @ArrayMaxSize(5) @IsUUID(undefined, { each: true }) beforeIds?: string[];
  @IsOptional() @IsArray() @ArrayMaxSize(5) @IsUUID(undefined, { each: true }) afterIds?: string[];
}
class CompleteDto extends NoteDto {
  @IsOptional() @IsString() @MaxLength(60) eventKey?: string;
  @IsOptional() @Type(() => Date) @IsDate() at?: Date;
  @IsOptional() @IsArray() @ArrayMaxSize(5) @IsUUID(undefined, { each: true }) beforeIds?: string[];
  @IsArray() @ArrayMaxSize(5) @IsUUID(undefined, { each: true }) afterIds: string[];
  @IsOptional() @IsNumber() @Min(0) @Max(100_000) actualKg?: number;
  @IsOptional() @IsNumber() @Min(0) @Max(200_000) actualLiters?: number;
}
class IssueDto {
  @IsIn(['AKSES_TERTUTUP', 'ALAMAT_SALAH', 'SAMPAH_TIDAK_SESUAI', 'KENDARAAN', 'CUACA', 'LAINNYA']) kind: string;
  @IsString() @MinLength(3, { message: 'Jelaskan kendalanya' }) @MaxLength(500) note: string;
  @IsOptional() @IsArray() @ArrayMaxSize(3) @IsUUID(undefined, { each: true }) imageIds?: string[];
  @IsOptional() @IsString() @MaxLength(60) eventKey?: string;
}
class RateDto { @IsInt() @Min(1) @Max(5) stars: number; @IsOptional() @IsString() @MaxLength(400) comment?: string; }

@ApiTags('Pengangkutan') @Controller('pickups')
export class PickupsController {
  constructor(private db: PrismaService, private svc: PickupService, private audit: AuditService, private notes: NotificationService) {}

  @Post() @Roles('CITIZEN') async create(@Me() me: AuthUser, @Body() d: CreatePickupDto) { return this.svc.view(await this.svc.create(me, d), me); }

  /** Warga melihat miliknya, petugas melihat tugasnya, pengelola melihat organisasinya. */
  @Get() async list(@Me() me: AuthUser, @Query() q: ListQuery) {
    const mine: Prisma.PickupRequestWhereInput = me.permissions.includes('pickup.view') ? { orgId: orgScope(me, q.orgId), ...(q.employeeId && { assignment: { employeeId: q.employeeId } }) } : me.role === 'WORKER' ? { assignment: { employeeId: me.employeeId ?? '00000000-0000-0000-0000-000000000000' } } : { userId: me.id, reportId: null };
    const where: Prisma.PickupRequestWhereInput = {
      ...mine, ...(q.status && { status: q.status === 'BERJALAN' ? { in: ON_DUTY } : q.status === 'TERBUKA' ? { in: OPEN } : q.status }), ...(q.date && { scheduledDate: dbDate(q.date) }), ...(q.category && { categoryCode: q.category }), ...(q.district && { village: { districtCode: q.district } }),
      ...(q.q && { OR: [{ code: { contains: q.q, mode: 'insensitive' } }, { address: { contains: q.q, mode: 'insensitive' } }, { user: { profile: { fullName: { contains: q.q, mode: 'insensitive' } } } }] }),
    };
    return paged(this.db.pickupRequest.findMany({ where, include: DETAIL, orderBy: [{ createdAt: 'desc' }], take: PAGE, skip: (q.page - 1) * PAGE }).then((r) => r.map((p) => this.svc.view(p, me))), this.db.pickupRequest.count({ where }), q.page);
  }
  /** Tugas petugas: yang belum selesai sampai hari ini, yang akan datang, dan yang selesai hari ini. */
  @Get('tasks') @Perm('task.work') async tasks(@Me() me: AuthUser) {
    const today = localDate(), base = { assignment: { employeeId: me.employeeId ?? '00000000-0000-0000-0000-000000000000' } };
    const [open, done, upcoming] = await Promise.all([
      this.db.pickupRequest.findMany({ where: { ...base, status: { in: ['DITUGASKAN', ...ON_DUTY] }, scheduledDate: { lte: dbDate(today) } }, include: DETAIL, orderBy: [{ scheduledDate: 'asc' }, { assignment: { sequence: 'asc' } }, { scheduledTime: 'asc' }], take: 100 }),
      this.db.pickupRequest.findMany({ where: { ...base, status: { in: ['SELESAI', 'GAGAL'] }, scheduledDate: dbDate(today) }, include: DETAIL, orderBy: { updatedAt: 'desc' }, take: 50 }),
      this.db.pickupRequest.findMany({ where: { ...base, status: 'DITUGASKAN', scheduledDate: { gt: dbDate(today) } }, include: DETAIL, orderBy: [{ scheduledDate: 'asc' }, { scheduledTime: 'asc' }], take: 50 }),
    ]);
    const v = (l: typeof open) => l.map((p) => this.svc.view(p, me));
    return { date: today, open: v(open), done: v(done), upcoming: v(upcoming) };
  }
  @Get(':id') async one(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    const p = await this.svc.get(me, id);
    await this.audit.access(me, p.userId, 'pickup', p.id);
    return this.svc.view(p, me);
  }

  // ---- Warga ----
  @Post(':id/cancel') @HttpCode(200) @Roles('CITIZEN') async cancel(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: NoteDto) {
    const p = await this.svc.get(me, id);
    if (!this.svc.view(p, me).can.cancel) throw new ConflictException('Permintaan sudah tidak bisa dibatalkan. Hubungi pengelola');
    return this.svc.view(await this.svc.move(me, p, { to: 'DIBATALKAN', note: d.note ?? 'Dibatalkan warga' }), me);
  }
  @Post(':id/reschedule') @HttpCode(200) async reschedule(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: SlotDto) {
    if (me.permissions.includes('pickup.manage')) {
      let p = await this.svc.managed(me, id);
      if (p.status === 'DISETUJUI' || p.status === 'DITUGASKAN') p = await this.svc.move(me, p, { to: 'JADWAL_ULANG', note: d.note ?? 'Jadwal diubah pengelola' });
      const n = await this.svc.approve(me, p, d);
      await this.svc.log(me, 'JADWAL_DIUBAH', n, { date: d.date, time: d.time });
      return this.svc.view(n, me);
    }
    const p = await this.svc.get(me, id), slot = { preferredDate: dbDate(d.date), preferredTime: d.time, scheduledDate: null, scheduledTime: null, scheduleId: null };
    if (p.userId !== me.id) throw new ForbiddenException('Hanya pemilik permintaan yang dapat mengajukan jadwal baru');
    this.svc.checkSlot(p.org, d.date, d.time);
    if (p.status === 'MENUNGGU') { await this.db.pickupRequest.update({ where: { id }, data: slot }); return this.svc.view(await this.svc.get(me, id), me); }
    return this.svc.view(await this.svc.move(me, p, { to: 'MENUNGGU', note: `Warga mengajukan jadwal ${d.date} ${d.time}` }, slot), me);
  }
  @Post(':id/rating') @Roles('CITIZEN') async rate(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: RateDto) {
    const p = await this.svc.get(me, id);
    if (!this.svc.view(p, me).can.rate || !p.assignment) throw new ConflictException('Penilaian hanya bisa diberikan sekali setelah selesai');
    await this.db.pickupRating.create({ data: { pickupId: id, employeeId: p.assignment.employeeId, stars: d.stars, comment: d.comment?.trim() || null } });
    return { ok: true };
  }

  // ---- Pengelola ----
  @Post(':id/approve') @HttpCode(200) @Perm('pickup.manage') async approve(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: ApproveDto) {
    const p = await this.svc.approve(me, await this.svc.managed(me, id), d);
    await this.svc.log(me, 'PERMINTAAN_DISETUJUI', p, d);
    return this.svc.view(p, me);
  }
  @Post(':id/reject') @HttpCode(200) @Perm('pickup.manage') async reject(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: ReasonDto) {
    const p = await this.svc.move(me, await this.svc.managed(me, id), { to: 'DITOLAK', note: d.note });
    await this.svc.log(me, 'PERMINTAAN_DITOLAK', p, d);
    return this.svc.view(p, me);
  }
  @Get(':id/recommendations') @Perm('pickup.manage') async recommend(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) { return this.svc.recommend(await this.svc.managed(me, id)); }
  @Post(':id/assign') @HttpCode(200) @Perm('pickup.manage') async assign(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: AssignDto) {
    const p = await this.svc.assign(me, await this.svc.managed(me, id), d);
    await this.svc.log(me, 'PETUGAS_DITUGASKAN', p, { employeeId: d.employeeId, forced: !!d.force });
    return this.svc.view(p, me);
  }

  // ---- Petugas ----
  @Patch(':id/status') @Perm('task.work') async status(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: StepDto) {
    return this.svc.view(await this.svc.workerStep(me, await this.task(me, id, d.eventKey), { to: d.status, note: d.note, eventKey: d.eventKey, at: d.at }, { before: d.beforeIds, after: d.afterIds }), me);
  }
  @Post(':id/complete') @HttpCode(200) @Perm('task.work') async complete(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: CompleteDto) {
    return this.svc.view(await this.svc.workerStep(me, await this.task(me, id, d.eventKey), { to: 'SELESAI', note: d.note, eventKey: d.eventKey, at: d.at, actualKg: d.actualKg, actualLiters: d.actualLiters }, { before: d.beforeIds, after: d.afterIds }), me);
  }
  @Post(':id/issues') @Perm('task.work') async issue(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: IssueDto) {
    const p = await this.svc.get(me, id);
    if (d.eventKey && (await this.db.employeeTaskLog.count({ where: { eventKey: d.eventKey } }))) return { ok: true };
    await this.db.employeeTaskLog.create({ data: { employeeId: me.employeeId!, pickupId: id, kind: d.kind, note: d.note, eventKey: d.eventKey } });
    if (d.imageIds?.length) await this.svc.attach(me, p, d.imageIds, 'KENDALA');
    await this.notes.send(await this.notes.staff(p.orgId, 'pickup.manage'), { title: 'Kendala di lapangan', body: `${me.name}, ${p.code}: ${d.note}`, kind: 'PICKUP', refId: p.id });
    return { ok: true };
  }
  /** Kiriman ulang untuk tugas yang sudah berpindah tetap harus bisa dijawab "sudah diterima". */
  private async task(me: AuthUser, id: string, key?: string) {
    if (key && (await this.db.pickupStatusLog.count({ where: { eventKey: key, pickupId: id, byUserId: me.id } }))) return this.db.pickupRequest.findUniqueOrThrow({ where: { id }, include: DETAIL });
    return this.svc.get(me, id);
  }
}
