import { BadRequestException, Body, ConflictException, Controller, Delete, Get, NotFoundException, Param, ParseUUIDPipe, Patch, Post, Query } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { CategoryCode, Prisma } from '@prisma/client';
import { Type } from 'class-transformer';
import { ArrayMaxSize, IsArray, IsBoolean, IsEmail, IsIn, IsInt, IsNumber, IsOptional, IsString, IsUUID, Matches, Max, MaxLength, Min, MinLength, ValidateNested } from 'class-validator';
import { AuthUser, Me, orgScope, Perm, targetOrg } from '../../common/auth';
import { readableCode } from '../../common/crypto';
import { HHMM, OrgQuery, PageQuery } from '../../common/dto';
import { PrismaService } from '../../common/prisma.service';
import { dbDate, localDate } from '../../common/time';
import { AuditService } from '../audit/audit';
import { AuthService, hashPassword, lower, phone } from '../auth/auth';
import { FileService } from '../files/files';
import { ON_DUTY } from '../pickups/rules';

class ShiftDto { @IsInt() @Min(1) @Max(7) weekday: number; @Matches(HHMM, { message: 'Jam tidak valid' }) start: string; @Matches(HHMM, { message: 'Jam tidak valid' }) end: string; }
class EmployeeFields {
  @IsOptional() @IsInt() @Min(1) @Max(200) dailyCapacity?: number;
  @IsOptional() @IsArray() @IsIn(Object.values(CategoryCode), { each: true }) categories?: CategoryCode[];
  @IsOptional() @IsArray() @ArrayMaxSize(200) @Matches(/^\d{2}\.\d{2}\.\d{2}$/, { each: true }) districts?: string[];
  @IsOptional() @IsArray() @ArrayMaxSize(7) @ValidateNested({ each: true }) @Type(() => ShiftDto) shifts?: ShiftDto[];
  /** null melepas kendaraan */
  @IsOptional() @IsUUID() vehicleId?: string | null;
}
class CreateEmployeeDto extends EmployeeFields {
  @IsString() @MinLength(3, { message: 'Nama minimal 3 huruf' }) @MaxLength(100) fullName: string;
  @IsOptional() @IsString() @MaxLength(30) employeeNo?: string;
  @phone() @Matches(/^62\d{8,13}$/, { message: 'Nomor telepon tidak valid' }) phone: string;
  @lower() @IsEmail({}, { message: 'Alamat email tidak valid' }) email: string;
  @IsString() @MinLength(2) @MaxLength(60) position: string;
  @IsOptional() @IsUUID() orgId?: string;
}
class UpdateEmployeeDto extends EmployeeFields {
  @IsOptional() @IsString() @MinLength(3) @MaxLength(100) fullName?: string;
  @IsOptional() @IsString() @MinLength(2) @MaxLength(60) position?: string;
  @IsOptional() @IsBoolean() active?: boolean;
}
class VehicleDto {
  @IsOptional() @IsUUID() orgId?: string;
  @IsString() @MinLength(2) @MaxLength(60) name: string;
  @IsString() @MinLength(3) @MaxLength(15) plate: string;
  @IsNumber() @Min(10) @Max(100_000) capacityLiters: number;
  @IsNumber() @Min(10) @Max(50_000) capacityKg: number;
}
class VehiclePatch { @IsOptional() @IsString() @MinLength(2) @MaxLength(60) name?: string; @IsOptional() @IsNumber() @Min(10) @Max(100_000) capacityLiters?: number; @IsOptional() @IsNumber() @Min(10) @Max(50_000) capacityKg?: number; @IsOptional() @IsBoolean() active?: boolean; }

const INCLUDE = { user: { include: { profile: true } }, org: { select: { id: true, name: true } }, shifts: { orderBy: { weekday: 'asc' } }, vehicle: { include: { vehicle: true } }, location: true } satisfies Prisma.EmployeeInclude;

@ApiTags('Petugas dan kendaraan') @Controller()
export class EmployeesController {
  constructor(private db: PrismaService, private audit: AuditService, private auth: AuthService, private files: FileService) {}
  private async views(where: Prisma.EmployeeWhereInput) {
    const today = dbDate(localDate()), rows = await this.db.employee.findMany({ where, include: INCLUDE, orderBy: { createdAt: 'asc' }, take: 500 }), ids = rows.map((r) => r.id);
    const [stars, tasks] = await Promise.all([
      this.db.pickupRating.groupBy({ by: ['employeeId'], where: { employeeId: { in: ids } }, _avg: { stars: true }, _count: true }),
      this.db.pickupAssignment.findMany({ where: { employeeId: { in: ids }, pickup: { scheduledDate: today } }, select: { employeeId: true, pickup: { select: { status: true } } } }),
    ]);
    return rows.map((e) => {
      const r = stars.find((s) => s.employeeId === e.id), t = tasks.filter((x) => x.employeeId === e.id).map((x) => x.pickup.status);
      return {
        id: e.id, userId: e.userId, employeeNo: e.employeeNo, fullName: e.user.profile?.fullName ?? '-', photoUrl: this.files.url(e.user.profile?.photoId), phone: e.user.phone, email: e.user.email, position: e.position, org: e.org, active: e.active, dailyCapacity: e.dailyCapacity, categories: e.categories, districts: e.districts,
        shifts: e.shifts.map(({ weekday, start, end }) => ({ weekday, start, end })), vehicle: e.vehicle && { id: e.vehicle.vehicle.id, name: e.vehicle.vehicle.name, plate: e.vehicle.vehicle.plate }, onDuty: t.some((s) => ON_DUTY.includes(s)), today: { total: t.length, done: t.filter((s) => s === 'SELESAI').length }, rating: r?._avg.stars ? Math.round(r._avg.stars * 10) / 10 : null, ratings: r?._count ?? 0,
      };
    });
  }
  private async apply(me: AuthUser, id: string, orgId: string, d: EmployeeFields) {
    if (d.vehicleId && !(await this.db.vehicle.count({ where: { id: d.vehicleId, orgId, deletedAt: null, active: true } }))) throw new BadRequestException('Kendaraan tidak ditemukan');
    if (d.shifts?.some((s) => s.end <= s.start)) throw new BadRequestException('Jam selesai harus setelah jam mulai');
    await this.db.$transaction(async (t) => {
      await t.employee.update({ where: { id }, data: { dailyCapacity: d.dailyCapacity, categories: d.categories, districts: d.districts } });
      if (d.shifts) { await t.employeeSchedule.deleteMany({ where: { employeeId: id } }); await t.employeeSchedule.createMany({ data: d.shifts.map((s) => ({ employeeId: id, weekday: s.weekday, start: s.start, end: s.end })), skipDuplicates: true }); }
      if (d.vehicleId !== undefined) { await t.vehicleAssignment.deleteMany({ where: { OR: [{ employeeId: id }, ...(d.vehicleId ? [{ vehicleId: d.vehicleId }] : [])] } }); if (d.vehicleId) await t.vehicleAssignment.create({ data: { vehicleId: d.vehicleId, employeeId: id } }); }
    });
  }
  @Get('employees') @Perm('pickup.view') async list(@Me() me: AuthUser, @Query() q: PageQuery) { return this.views({ orgId: orgScope(me, q.orgId), ...(q.q && { OR: [{ employeeNo: { contains: q.q, mode: 'insensitive' } }, { user: { profile: { fullName: { contains: q.q, mode: 'insensitive' } } } }] }) }); }
  @Post('employees') @Perm('employee.manage') async create(@Me() me: AuthUser, @Body() d: CreateEmployeeDto) {
    const orgId = targetOrg(me, d.orgId);
    if (await this.db.user.count({ where: { OR: [{ email: d.email }, { phone: d.phone }] } })) throw new ConflictException('Email atau nomor telepon sudah terdaftar');
    const employeeNo = d.employeeNo?.trim().toUpperCase() || `PTG-${readableCode(5)}`, password = readableCode(12);
    const u = await this.db.user.create({ data: { email: d.email, phone: d.phone, passwordHash: await hashPassword(password), mustChangePass: true, profile: { create: { fullName: d.fullName.trim() } }, role: { create: { roleCode: 'WORKER' } }, membership: { create: { orgId } }, employee: { create: { orgId, employeeNo, position: d.position.trim() } } }, include: { employee: true } });
    await this.apply(me, u.employee!.id, orgId, d);
    await this.audit.log(me, 'PETUGAS_DITAMBAH', 'employee', u.employee!.id, { employeeNo }, orgId);
    return { ...(await this.views({ id: u.employee!.id }))[0], temporaryPassword: password };
  }
  @Patch('employees/:id') @Perm('employee.manage') async update(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: UpdateEmployeeDto) {
    const e = await this.db.employee.findFirst({ where: { id, orgId: orgScope(me) } });
    if (!e) throw new NotFoundException('Petugas tidak ditemukan');
    if (d.active === false && (await this.db.pickupRequest.count({ where: { assignment: { employeeId: id }, status: { in: ['DITUGASKAN', ...ON_DUTY] } } }))) throw new ConflictException('Petugas masih memegang tugas. Pindahkan tugasnya dulu');
    await this.apply(me, id, e.orgId, d);
    await this.db.employee.update({ where: { id }, data: { position: d.position?.trim(), active: d.active, user: { update: { ...(d.active !== undefined && { active: d.active }), ...(d.fullName && { profile: { update: { fullName: d.fullName.trim() } } }) } } } });
    if (d.active === false) await this.auth.revoke(e.userId);
    await this.audit.log(me, 'PETUGAS_DIUBAH', 'employee', id, { fields: Object.keys(d) }, e.orgId);
    return (await this.views({ id }))[0];
  }
  /** Kendala lapangan terbaru dari petugas. */
  @Get('employees/issues') @Perm('pickup.view') async issues(@Me() me: AuthUser, @Query() q: OrgQuery) {
    return (await this.db.employeeTaskLog.findMany({ where: { employee: { orgId: orgScope(me, q.orgId) } }, include: { employee: { include: { user: { include: { profile: true } } } } }, orderBy: { createdAt: 'desc' }, take: 50 })).map((l) => ({ id: l.id, kind: l.kind, note: l.note, pickupId: l.pickupId, at: l.createdAt, worker: l.employee.user.profile?.fullName }));
  }
  @Get('employees/me/summary') @Perm('task.work') async summary(@Me() me: AuthUser) {
    const since = new Date(Date.now() - 30 * 86_400_000), employeeId = me.employeeId ?? '00000000-0000-0000-0000-000000000000';
    const [rows, shifts, rating] = await Promise.all([
      this.db.pickupRequest.findMany({ where: { assignment: { employeeId }, updatedAt: { gt: since } }, select: { status: true, actualKg: true, estimatedKg: true, volumeLiters: true, assignment: { select: { startedAt: true, finishedAt: true } } } }),
      this.db.employeeSchedule.findMany({ where: { employeeId }, orderBy: { weekday: 'asc' }, select: { weekday: true, start: true, end: true } }), this.db.pickupRating.aggregate({ where: { employeeId }, _avg: { stars: true }, _count: true }),
    ]);
    const done = rows.filter((r) => r.status === 'SELESAI'), took = done.map((r) => (r.assignment?.startedAt && r.assignment.finishedAt ? r.assignment.finishedAt.getTime() - r.assignment.startedAt.getTime() : 0)).filter((x) => x > 0);
    return { days: 30, done: done.length, failed: rows.filter((r) => r.status === 'GAGAL').length, weighedKg: done.reduce((a, r) => a + (r.actualKg ?? 0), 0), estimatedKg: Math.round(done.reduce((a, r) => a + (r.actualKg ?? r.estimatedKg), 0)), liters: Math.round(done.reduce((a, r) => a + r.volumeLiters, 0)), averageMinutes: took.length ? Math.round(took.reduce((a, b) => a + b, 0) / took.length / 60_000) : null, rating: rating._avg.stars, ratings: rating._count, shifts };
  }

  @Get('vehicles') @Perm('pickup.view') async vehicles(@Me() me: AuthUser, @Query() q: OrgQuery) {
    return (await this.db.vehicle.findMany({ where: { orgId: orgScope(me, q.orgId), deletedAt: null }, include: { org: { select: { id: true, name: true } }, holder: { include: { employee: { include: { user: { include: { profile: true } } } } } } }, orderBy: { name: 'asc' } })).map(({ holder, ...v }) => ({ ...v, holder: holder && { id: holder.employeeId, name: holder.employee.user.profile?.fullName } }));
  }
  @Post('vehicles') @Perm('vehicle.manage') async addVehicle(@Me() me: AuthUser, @Body() { orgId, plate, ...d }: VehicleDto) {
    const p = plate.toUpperCase().replace(/\s+/g, ' ').trim(), o = targetOrg(me, orgId), old = await this.db.vehicle.findUnique({ where: { plate: p } });
    if (old && (!old.deletedAt || old.orgId !== o)) throw new ConflictException('Nomor polisi sudah terdaftar');
    const v = old ? await this.db.vehicle.update({ where: { id: old.id }, data: { ...d, deletedAt: null, active: true } }) : await this.db.vehicle.create({ data: { ...d, plate: p, orgId: o } });
    await this.audit.log(me, 'KENDARAAN_DITAMBAH', 'vehicle', v.id, { plate: p }, o);
    return v;
  }
  @Patch('vehicles/:id') @Perm('vehicle.manage') async editVehicle(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: VehiclePatch) {
    if (!(await this.db.vehicle.updateMany({ where: { id, orgId: orgScope(me), deletedAt: null }, data: d })).count) throw new NotFoundException('Kendaraan tidak ditemukan');
    await this.audit.log(me, 'KENDARAAN_DIUBAH', 'vehicle', id, d);
    return this.db.vehicle.findUnique({ where: { id } });
  }
  @Delete('vehicles/:id') @Perm('vehicle.manage') async delVehicle(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    const scope = orgScope(me);
    if (await this.db.pickupRequest.count({ where: { orgId: scope, assignment: { vehicleId: id }, status: { in: ['DITUGASKAN', ...ON_DUTY] } } })) throw new ConflictException('Kendaraan masih dipakai tugas berjalan');
    if (!(await this.db.vehicle.updateMany({ where: { id, orgId: scope }, data: { deletedAt: new Date(), active: false } })).count) throw new NotFoundException('Kendaraan tidak ditemukan');
    await this.db.vehicleAssignment.deleteMany({ where: { vehicleId: id } });
    await this.audit.log(me, 'KENDARAAN_DIHAPUS', 'vehicle', id);
    return { ok: true };
  }
}
