import { BadRequestException, Body, ConflictException, Controller, Delete, ForbiddenException, Get, HttpCode, Post, Query } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { Type } from 'class-transformer';
import { IsBoolean, IsNumber, IsOptional, IsUUID, Max, Min } from 'class-validator';
import { AuthUser, Me, orgScope, Perm } from '../../common/auth';
import { OrgQuery, PointDto } from '../../common/dto';
import { haversine } from '../../common/geo';
import { PrismaService } from '../../common/prisma.service';
import { dbDate, localDate, localTime, minutes, weekday } from '../../common/time';
import { RealtimeGateway } from '../../websocket/realtime.gateway';
import { AiEngine } from '../ai/engine';
import { policyOf } from '../organizations/organizations';
import { ON_DUTY, OPEN, STATUS_TEXT } from '../pickups/rules';
import { RoutingService, SOURCE_TEXT } from './routing';

class LocationDto extends PointDto { @IsUUID() pickupId: string; @IsOptional() @Type(() => Number) @IsNumber() @Min(0) @Max(10_000) accuracy?: number; }
class RouteDto extends PointDto { @IsOptional() @IsBoolean() toFacility?: boolean; }
class NearbyQuery extends PointDto { @IsOptional() @Type(() => Number) @IsNumber() @Min(0.1) @Max(50) km?: number; }
class DirectionsDto { @Type(() => Number) @IsNumber() @Min(-90) @Max(90) fromLat: number; @Type(() => Number) @IsNumber() @Min(-180) @Max(180) fromLng: number; @IsUUID() pickupId: string; }

@ApiTags('Peta dan rute') @Controller('maps')
export class MapsController {
  constructor(private db: PrismaService, private rt: RealtimeGateway, private routing: RoutingService, private ai: AiEngine) {}

  /** Tugas milik petugas di sekitar posisinya. */
  @Get('nearby-pickups') @Perm('task.work') async nearby(@Me() me: AuthUser, @Query() q: NearbyQuery) {
    const rows = await this.db.pickupRequest.findMany({ where: { assignment: { employeeId: me.employeeId ?? '00000000-0000-0000-0000-000000000000' }, status: { in: ['DITUGASKAN', ...ON_DUTY] } }, select: { id: true, code: true, lat: true, lng: true, address: true, status: true } });
    return rows.map((p) => ({ ...p, straightMeters: Math.round(haversine(q, p)) })).filter((p) => p.straightMeters <= (q.km ?? 10) * 1000).sort((a, b) => a.straightMeters - b.straightMeters);
  }
  /** Hanya petugas yang sedang menjalankan tugas dan posisinya masih baru. */
  @Get('active-workers') @Perm('pickup.view') async workers(@Me() me: AuthUser, @Query() q: OrgQuery) {
    return (await this.db.employeeLocation.findMany({ where: { employee: { orgId: orgScope(me, q.orgId) }, at: { gt: new Date(Date.now() - 2 * 3_600_000) } }, include: { employee: { include: { user: { include: { profile: true } }, vehicle: { include: { vehicle: true } } } } } }))
      .map((l) => ({ employeeId: l.employeeId, name: l.employee.user.profile?.fullName, vehicle: l.employee.vehicle?.vehicle.name ?? null, pickupId: l.pickupId, lat: l.lat, lng: l.lng, accuracy: l.accuracy, at: l.at }));
  }
  /** Semua titik untuk peta pemantauan. */
  @Get('overview') @Perm('pickup.view') async overview(@Me() me: AuthUser, @Query() q: OrgQuery) {
    const orgId = orgScope(me, q.orgId), since = new Date(Date.now() - 86_400_000);
    const [pickups, reports, banks, facilities, workers, dense] = await Promise.all([
      this.db.pickupRequest.findMany({ where: { orgId, OR: [{ status: { in: OPEN } }, { status: { in: ['SELESAI', 'GAGAL'] }, updatedAt: { gt: since } }] }, select: { id: true, code: true, lat: true, lng: true, status: true, categoryCode: true, village: { select: { name: true } } }, take: 2000 }),
      this.db.wasteReport.findMany({ where: { orgId, status: { in: ['BARU', 'TERVERIFIKASI', 'DITUGASKAN', 'DITANGANI'] } }, select: { id: true, code: true, lat: true, lng: true, status: true, kind: true }, take: 1000 }),
      this.db.wasteBank.findMany({ where: { orgId, active: true, deletedAt: null }, select: { id: true, name: true, lat: true, lng: true } }), this.db.wasteFacility.findMany({ where: { orgId, active: true, deletedAt: null }, select: { id: true, name: true, type: true, lat: true, lng: true } }), this.workers(me, q),
      this.db.pickupRequest.findMany({ where: { orgId, createdAt: { gt: new Date(Date.now() - 30 * 86_400_000) } }, select: { lat: true, lng: true, village: { select: { district: { select: { code: true, name: true } } } } }, take: 20_000 }),
    ]);
    const areas = new Map<string, { name: string; count: number; lat: number; lng: number }>();
    for (const p of dense) { const d = p.village.district, a = areas.get(d.code) ?? { name: d.name, count: 0, lat: 0, lng: 0 }; a.count++; a.lat += p.lat; a.lng += p.lng; areas.set(d.code, a); }
    return { pickups: pickups.map((p) => ({ ...p, statusText: STATUS_TEXT[p.status], village: p.village.name })), reports, banks, facilities, workers, demand: [...areas.entries()].map(([code, a]) => ({ code, name: a.name, count: a.count, lat: a.lat / a.count, lng: a.lng / a.count })).sort((a, b) => b.count - a.count) };
  }

  /** Posisi petugas: hanya untuk tugas miliknya yang sedang berjalan, dan hanya posisi terakhir yang disimpan. */
  @Post('location') @HttpCode(200) @Perm('task.work') @Throttle({ default: { limit: 60, ttl: 60_000 } }) async location(@Me() me: AuthUser, @Body() d: LocationDto) {
    const p = await this.db.pickupRequest.findFirst({ where: { id: d.pickupId, assignment: { employeeId: me.employeeId ?? '00000000-0000-0000-0000-000000000000' } }, include: { org: true } });
    if (!p || !ON_DUTY.includes(p.status)) { await this.stop(me); throw new ConflictException('Pelacakan berhenti karena tugas ini tidak sedang berjalan'); }
    const data = { pickupId: p.id, lat: d.lat, lng: d.lng, accuracy: d.accuracy, at: new Date() };
    await this.db.employeeLocation.upsert({ where: { employeeId: me.employeeId! }, create: { employeeId: me.employeeId!, ...data }, update: data });
    const e = { employeeId: me.employeeId, name: me.name, ...data };
    this.rt.toOrg(p.orgId, 'location', e);
    if (p.status === 'MENUJU_LOKASI' && policyOf(p.org).citizenSeesWorker && !p.reportId) this.rt.toUser(p.userId, 'location', { pickupId: p.id, lat: d.lat, lng: d.lng, at: data.at });
    return { tracking: true };
  }
  /** Petugas mencabut izin pelacakan. */
  @Delete('location') @Perm('task.work') async stop(@Me() me: AuthUser) { if (me.employeeId) await this.db.employeeLocation.deleteMany({ where: { employeeId: me.employeeId } }); return { tracking: false }; }

  /** Urutan kunjungan hari ini: OR-Tools di AI Engine, dengan jarak jalan, kapasitas, jam kerja, dan prioritas. */
  @Post('route') @HttpCode(200) @Perm('task.work') async route(@Me() me: AuthUser, @Body() d: RouteDto) {
    if (!me.employeeId) throw new ForbiddenException('Akun petugas tidak aktif');
    const today = localDate(), e = await this.db.employee.findUniqueOrThrow({ where: { id: me.employeeId }, include: { shifts: { where: { weekday: weekday(today) } }, vehicle: { include: { vehicle: true } } } });
    const tasks = await this.db.pickupRequest.findMany({ where: { assignment: { employeeId: me.employeeId }, status: { in: ['DITUGASKAN', ...ON_DUTY] }, scheduledDate: { lte: dbDate(today) } }, include: { assignment: true, village: true }, take: 60 });
    if (!tasks.length) throw new BadRequestException('Tidak ada tugas hari ini');
    const near = (await this.db.wasteFacility.findMany({ where: { orgId: e.orgId, active: true, deletedAt: null, type: { in: ['TPA', 'TPS', 'TPS3R'] } } })).sort((a, b) => haversine(a, d) - haversine(b, d))[0], end = d.toFacility !== false && near ? near : null;
    const points = [{ lat: d.lat, lng: d.lng }, ...tasks, ...(end ? [end] : [])], m = await this.routing.matrix(points), v = e.vehicle?.vehicle, now = minutes(localTime()), until = e.shifts[0] ? minutes(e.shifts[0].end) : null;
    let order: number[], solver: string, arrivals: number[] = [], dropped: number[] = [];
    try {
      const s = await this.ai.solve({ distance: m.distance, duration: m.duration, demands: tasks.map((t) => t.volumeLiters), priorities: tasks.map((t) => t.priority), serviceSeconds: 420, vehicles: [{ capacity: v ? Math.max(v.capacityLiters, 1) : 1e9, seconds: until && until > now ? (until - now) * 60 : 12 * 3600 }], endIndex: end ? points.length - 1 : null, timeLimit: 3 });
      order = s.routes[0]?.stops ?? []; arrivals = s.routes[0]?.arrivals ?? []; dropped = s.dropped; solver = s.solver;
    } catch {
      // AI Engine tidak tersedia: tetap dapat urutan yang masuk akal, dengan label metodenya.
      const left = tasks.map((_, i) => i + 1); order = []; let at = 0;
      while (left.length) { left.sort((a, b) => m.duration[at][a] - tasks[a - 1].priority * 600 - (m.duration[at][b] - tasks[b - 1].priority * 600)); at = left.shift()!; order.push(at); }
      solver = 'terdekat berikutnya (cadangan, AI Engine tidak tersedia)';
    }
    // Tugas yang sudah dimulai selalu didahulukan.
    order.sort((a, b) => Number(ON_DUTY.includes(tasks[b - 1].status)) - Number(ON_DUTY.includes(tasks[a - 1].status)));
    const all = [...order, ...dropped];
    await this.db.$transaction(all.map((i, n) => this.db.pickupAssignment.update({ where: { pickupId: tasks[i - 1].id }, data: { sequence: n + 1 } })));
    const path = await this.routing.path([points[0], ...order.map((i) => points[i]), ...(end ? [end] : [])]);
    return {
      stops: all.map((i, n) => { const t = tasks[i - 1]; return { pickupId: t.id, code: t.code, sequence: n + 1, lat: t.lat, lng: t.lng, address: t.address, village: t.village.name, etaMinutes: arrivals[n] !== undefined ? Math.round(arrivals[n] / 60) : null, overflow: dropped.includes(i) }; }),
      facility: end && { name: end.name, lat: end.lat, lng: end.lng }, geometry: path.geometry, distance: path.distance, duration: path.duration, solver, distanceSource: m.source,
      note: `Urutan dihitung dengan ${solver} memakai ${SOURCE_TEXT[m.source]}.${dropped.length ? ` ${dropped.length} lokasi melebihi kapasitas kendaraan atau jam kerja; tetap ditaruh di akhir.` : ''}`,
    };
  }
  @Post('directions') @HttpCode(200) @Perm('task.work') async directions(@Me() me: AuthUser, @Body() d: DirectionsDto) {
    const p = await this.db.pickupRequest.findFirst({ where: { id: d.pickupId, assignment: { employeeId: me.employeeId ?? '00000000-0000-0000-0000-000000000000' } } });
    if (!p) throw new ForbiddenException('Tugas ini bukan milik Anda');
    const r = await this.routing.path([{ lat: d.fromLat, lng: d.fromLng }, p]);
    return { ...r, note: `Perkiraan dari ${SOURCE_TEXT[r.source]}.` };
  }
}
