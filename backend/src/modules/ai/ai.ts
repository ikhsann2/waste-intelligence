import { BadRequestException, Body, ConflictException, Controller, Get, HttpCode, NotFoundException, Param, ParseUUIDPipe, Post, Query } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { Prisma } from '@prisma/client';
import { Type } from 'class-transformer';
import { ArrayMaxSize, IsArray, IsIn, IsLatitude, IsLongitude, IsOptional, IsString, IsUUID, Matches, MaxLength, MinLength } from 'class-validator';
import { AuthUser, Me, orgScope, Perm, targetOrg } from '../../common/auth';
import { OrgQuery, YMD } from '../../common/dto';
import { haversine } from '../../common/geo';
import { PrismaService } from '../../common/prisma.service';
import { addDays, DAY, dbDate, localDate, minutes, startOfDay, weekday } from '../../common/time';
import { AuditService } from '../audit/audit';
import { RoutingService, SOURCE_TEXT } from '../maps/routing';
import { PickupService } from '../pickups/pickups.service';
import { ON_DUTY, OPEN } from '../pickups/rules';
import { AssistantService } from './assistant';
import { AiEngine } from './engine';

class AskDto { @IsString() @MinLength(2) @MaxLength(500) message: string; @IsOptional() @Type(() => Number) @IsLatitude() lat?: number; @IsOptional() @Type(() => Number) @IsLongitude() lng?: number; }
class ScheduleDto { @Matches(YMD, { message: 'Tanggal tidak valid' }) date: string; @IsOptional() @IsUUID() orgId?: string; }
class DecideDto { @IsIn(['DITERIMA', 'DITOLAK']) decision: 'DITERIMA' | 'DITOLAK'; @IsOptional() @IsArray() @ArrayMaxSize(200) @IsUUID(undefined, { each: true }) skip?: string[]; }
interface Plan { date: string; source: string; solver: string; routes: { employeeId: string; worker: string; vehicleId: string | null; vehicle: string | null; capacityLiters: number | null; liters: number; distance: number; duration: number; stops: { pickupId: string; code: string; address: string; village: string; liters: number; time: string; priority: number }[] }[]; dropped: { pickupId: string; code: string; reason: string }[]; note: string }

@ApiTags('AI') @Controller('ai')
export class AiController {
  constructor(private db: PrismaService, private engine: AiEngine, private assistant: AssistantService, private routing: RoutingService, private pickups: PickupService, private audit: AuditService) {}

  @Get('assistant') info(@Me() me: AuthUser) { return { engine: this.assistant.engine, suggestions: this.assistant.suggestions(me) }; }
  @Post('assistant') @HttpCode(200) @Throttle({ default: { limit: 15, ttl: 60_000 } }) ask(@Me() me: AuthUser, @Body() d: AskDto) { return this.assistant.ask({ me, lat: d.lat, lng: d.lng }, d.message); }

  /** Usulan jadwal satu hari untuk semua petugas. Tidak ada yang berubah sebelum pengelola menyetujuinya. */
  @Post('scheduling') @HttpCode(200) @Perm('ai.manage') async schedule(@Me() me: AuthUser, @Body() d: ScheduleDto) {
    const orgId = targetOrg(me, d.orgId), wd = weekday(d.date);
    if (d.date < localDate()) throw new BadRequestException('Tanggal sudah lewat');
    const [requests, staff] = await Promise.all([
      this.db.pickupRequest.findMany({ where: { orgId, OR: [{ status: 'MENUNGGU', preferredDate: { lte: dbDate(d.date) } }, { status: 'DISETUJUI', scheduledDate: { lte: dbDate(d.date) } }] }, include: { village: true, category: true }, orderBy: [{ priority: 'desc' }, { createdAt: 'asc' }], take: 80 }),
      this.db.employee.findMany({ where: { orgId, active: true, user: { active: true } }, include: { shifts: true, vehicle: { include: { vehicle: true } }, user: { include: { profile: true } } } }),
    ]);
    if (!requests.length) throw new BadRequestException('Tidak ada permintaan yang perlu dijadwalkan sampai tanggal itu');
    const team = (await Promise.all(staff.filter((e) => !e.shifts.length || e.shifts.some((s) => s.weekday === wd)).map(async (e) => ({ e, v: e.vehicle?.vehicle?.active ? e.vehicle.vehicle : null, shift: e.shifts.find((s) => s.weekday === wd) ?? { start: '08:00', end: '16:00' }, load: await this.pickups.load(e.id, d.date) })))).filter((t) => t.load.count < t.e.dailyCapacity).slice(0, 15);
    if (!team.length) throw new BadRequestException('Tidak ada petugas yang bertugas dan masih punya kapasitas pada hari itu');
    const base = await this.db.wasteFacility.findFirst({ where: { orgId, active: true, deletedAt: null, type: { in: ['TPS', 'TPS3R', 'TPA'] } }, orderBy: { createdAt: 'asc' } });
    const center = base ?? { lat: requests.reduce((a, r) => a + r.lat, 0) / requests.length, lng: requests.reduce((a, r) => a + r.lng, 0) / requests.length };
    const m = await this.routing.matrix([center, ...requests]);
    const s = await this.engine.solve({
      distance: m.distance, duration: m.duration, demands: requests.map((r) => r.volumeLiters), priorities: requests.map((r) => r.priority + (r.preferredDate < dbDate(localDate()) ? 1 : 0)), serviceSeconds: 420, endIndex: null, timeLimit: 6,
      vehicles: team.map((t) => ({ capacity: Math.max(1, (t.v?.capacityLiters ?? 200) - t.load.liters), seconds: (minutes(t.shift.end) - minutes(t.shift.start)) * 60, maxStops: t.e.dailyCapacity - t.load.count })),
      allowed: requests.map((r) => team.flatMap((t, i) => (!t.e.categories.length || t.e.categories.includes(r.categoryCode) ? [i] : []))),
    });
    const hhmm = (x: number) => `${String(Math.floor(x / 60)).padStart(2, '0')}:${String(x % 60).padStart(2, '0')}`;
    const plan: Plan = {
      date: d.date, source: m.source, solver: s.solver,
      routes: s.routes.filter((r) => r.stops.length).map((r) => { const t = team[r.vehicle]; return { employeeId: t.e.id, worker: t.e.user.profile?.fullName ?? t.e.employeeNo, vehicleId: t.v?.id ?? null, vehicle: t.v ? `${t.v.name} (${t.v.plate})` : null, capacityLiters: t.v?.capacityLiters ?? null, liters: Math.round(r.load), distance: r.distance, duration: r.duration, stops: r.stops.map((i, n) => { const q = requests[i - 1]; return { pickupId: q.id, code: q.code, address: q.address, village: q.village.name, liters: q.volumeLiters, priority: q.priority, time: hhmm(Math.floor((minutes(t.shift.start) + (r.arrivals[n] ?? 0) / 60) / 15) * 15) }; }) }; }),
      dropped: s.dropped.map((i) => ({ pickupId: requests[i - 1].id, code: requests[i - 1].code, reason: 'melebihi kapasitas atau jam kerja hari itu' })),
      note: `Dihitung dengan ${s.solver} memakai ${SOURCE_TEXT[m.source]}. ${base ? `Berangkat dari ${base.name}.` : 'Titik berangkat memakai tengah wilayah permintaan karena fasilitas belum didaftarkan.'} Petugas tanpa kendaraan dihitung 200 liter.`,
    };
    const r = await this.db.aiRecommendation.create({ data: { orgId, kind: 'JADWAL', payload: plan as unknown as Prisma.InputJsonValue } });
    return { id: r.id, status: r.status, ...plan };
  }
  @Get('recommendations') @Perm('ai.manage') recommendations(@Me() me: AuthUser, @Query() q: OrgQuery) { return this.db.aiRecommendation.findMany({ where: { orgId: orgScope(me, q.orgId) }, orderBy: { createdAt: 'desc' }, take: 20 }); }
  @Post('recommendations/:id/decide') @HttpCode(200) @Perm('ai.manage', 'pickup.manage') async decide(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: DecideDto) {
    const r = await this.db.aiRecommendation.findFirst({ where: { id, orgId: orgScope(me) } });
    if (!r) throw new NotFoundException('Usulan tidak ditemukan');
    if (!(await this.db.aiRecommendation.updateMany({ where: { id, status: 'DIUSULKAN' }, data: { status: d.decision, decidedBy: me.id, decidedAt: new Date() } })).count) throw new ConflictException('Usulan sudah diputuskan');
    const plan = r.payload as unknown as Plan, failed: { code: string; reason: string }[] = [];
    let assigned = 0;
    if (d.decision === 'DITERIMA') for (const route of plan.routes) for (const [n, s] of route.stops.entries()) {
      if (d.skip?.includes(s.pickupId)) continue;
      try { await this.pickups.assign(me, await this.pickups.managed(me, s.pickupId), { employeeId: route.employeeId, vehicleId: route.vehicleId ?? undefined, date: plan.date, time: s.time, sequence: n + 1 }); assigned++; } catch (e) { failed.push({ code: s.code, reason: (e as Error).message }); }
    }
    await this.audit.log(me, `USULAN_AI_${d.decision}`, 'ai_recommendation', id, { assigned, failed: failed.length }, r.orgId);
    return { assigned, failed };
  }

  /** Prediksi 7 hari per wilayah. Bila riwayat belum cukup, hasilnya mengatakan demikian. */
  @Get('predictions') @Perm('ai.manage') async predict(@Me() me: AuthUser, @Query() q: OrgQuery) {
    const scope = orgScope(me, q.orgId), today = localDate(), from = addDays(today, -180);
    const rows = await this.db.pickupRequest.findMany({ where: { orgId: scope, reportId: null, createdAt: { gte: startOfDay(from) } }, select: { createdAt: true, volumeLiters: true, village: { select: { district: { select: { code: true, name: true } } } } }, take: 200_000 });
    const first = rows.length ? localDate(new Date(Math.min(...rows.map((r) => r.createdAt.getTime())))) : today, days = Math.round((dbDate(today).getTime() - dbDate(first).getTime()) / DAY);
    // Hari ini belum lengkap, jadi tidak dihitung.
    const dates = Array.from({ length: days }, (_, i) => addDays(first, i)), fill = (m: Map<string, number>) => dates.map((x) => m.get(x) ?? 0), group = new Map<string, { name: string; count: Map<string, number>; liters: Map<string, number> }>();
    for (const r of rows) for (const [k, name] of [['*', 'Semua wilayah'], [r.village.district.code, r.village.district.name]]) {
      const g = group.get(k) ?? { name, count: new Map(), liters: new Map() }, x = localDate(r.createdAt); g.count.set(x, (g.count.get(x) ?? 0) + 1); g.liters.set(x, (g.liters.get(x) ?? 0) + r.volumeLiters); group.set(k, g);
    }
    const all = group.get('*'), top = [...group.entries()].filter(([k]) => k !== '*').sort((a, b) => [...b[1].count.values()].reduce((x, y) => x + y, 0) - [...a[1].count.values()].reduce((x, y) => x + y, 0)).slice(0, 8);
    const run = (v: Map<string, number> | undefined) => this.engine.forecast({ start: first, values: v ? fill(v) : [], horizon: 7 });
    const [count, liters, ...areas] = await Promise.all([run(all?.count), run(all?.liters), ...top.map(([, g]) => run(g.liters))]);
    const [vehicles, workers, backlog] = await Promise.all([this.db.vehicle.findMany({ where: { orgId: scope, active: true, deletedAt: null } }), this.db.employee.findMany({ where: { orgId: scope, active: true }, include: { shifts: true } }), this.db.pickupRequest.aggregate({ where: { orgId: scope, status: { in: OPEN } }, _sum: { volumeLiters: true }, _count: true })]);
    const cap = vehicles.reduce((a, v) => a + v.capacityLiters, 0), avgV = vehicles.length ? cap / vehicles.length : 0, avgW = workers.length ? workers.reduce((a, w) => a + w.dailyCapacity, 0) / workers.length : 20;
    let carry = backlog._sum.volumeLiters ?? 0;
    const needs = liters.enough ? liters.days.map((x, i) => {
      const on = workers.filter((w) => !w.shifts.length || w.shifts.some((s) => s.weekday === weekday(x.date))).length, tasks = count.days[i]?.value ?? 0, can = Math.min(cap, on * avgW * (tasks ? x.value / tasks : 100));
      const start = carry; carry = Math.max(0, carry + x.value - can);
      return { date: x.date, liters: x.value, requests: Math.round(tasks), vehiclesNeeded: avgV ? Math.ceil(x.value / avgV) : null, workersNeeded: Math.ceil(tasks / avgW), workersAvailable: on, backlogLiters: Math.round(carry), risk: carry > start && carry > cap ? 'TINGGI' : carry > start ? 'SEDANG' : 'RENDAH' };
    }) : [];
    const out = { requests: count, liters, areas: top.map(([code, g], i) => ({ code, name: g.name, forecast: areas[i] })), needs, backlog: { requests: backlog._count, liters: backlog._sum.volumeLiters ?? 0 }, note: liters.note };
    await this.db.aiPredictionLog.create({ data: { orgId: typeof scope === 'string' ? scope : me.orgId, kind: 'PERMINTAAN', method: liters.method, input: { from: first, days }, output: { enough: liters.enough, mae: liters.mae, baselineMae: liters.baselineMae } } });
    return out;
  }

  /** Indikator untuk diperiksa manusia. Bukan tuduhan dan tidak memicu tindakan apa pun. */
  @Get('anomalies') @Perm('ai.manage') async anomalies(@Me() me: AuthUser, @Query() q: OrgQuery) {
    const orgId = orgScope(me, q.orgId), now = Date.now(), since = new Date(now - 30 * DAY), today = dbDate(localDate());
    const [late, running, done, recent] = await Promise.all([
      this.db.pickupRequest.findMany({ where: { orgId, status: { in: ['DISETUJUI', 'DITUGASKAN', ...ON_DUTY] }, scheduledDate: { lt: today } }, select: { id: true, code: true, scheduledDate: true, address: true }, take: 50 }),
      this.db.pickupRequest.findMany({ where: { orgId, status: { in: ON_DUTY }, assignment: { startedAt: { not: null } } }, include: { assignment: { include: { employee: { include: { user: { include: { profile: true } } } } } } }, take: 200 }),
      this.db.pickupRequest.findMany({ where: { orgId, status: 'SELESAI', completedAt: { gt: since } }, include: { assignment: true }, take: 5000 }),
      this.db.pickupRequest.findMany({ where: { orgId, createdAt: { gt: new Date(now - 3 * DAY) }, status: { in: OPEN }, reportId: null }, select: { id: true, code: true, userId: true, lat: true, lng: true, categoryCode: true, createdAt: true }, take: 2000 }),
    ]);
    const out: { kind: string; level: 'PERIKSA' | 'PENTING'; title: string; detail: string; pickupId: string }[] = [];
    for (const p of late) out.push({ kind: 'BELUM_SELESAI', level: 'PENTING', title: `${p.code} melewati jadwal`, detail: `Jadwal ${p.scheduledDate!.toISOString().slice(0, 10)}, ${p.address}`, pickupId: p.id });
    // Ambang durasi dari data sendiri: median + 3 kali simpangan absolut median.
    const took = done.map((p) => (p.assignment?.startedAt && p.assignment.finishedAt ? (p.assignment.finishedAt.getTime() - p.assignment.startedAt.getTime()) / 60_000 : 0)).filter((x) => x > 0).sort((a, b) => a - b), med = (a: number[]) => (a.length ? a[Math.floor(a.length / 2)] : 0), m = med(took), limit = took.length >= 20 ? Math.max(45, m + 3 * 1.4826 * med(took.map((x) => Math.abs(x - m)).sort((a, b) => a - b))) : 120;
    for (const p of running) { const min = (now - p.assignment!.startedAt!.getTime()) / 60_000; if (min > limit) out.push({ kind: 'TERLALU_LAMA', level: 'PERIKSA', title: `${p.code} berjalan ${Math.round(min)} menit`, detail: `${p.assignment!.employee.user.profile?.fullName}. Biasanya di bawah ${Math.round(limit)} menit. Mungkin ada kendala atau status lupa diperbarui.`, pickupId: p.id }); }
    for (const p of done) { const real = p.actualKg, r = real ? Math.max(real, p.estimatedKg) / Math.max(0.1, Math.min(real, p.estimatedKg)) : p.actualLiters ? Math.max(p.actualLiters, p.volumeLiters) / Math.max(0.1, Math.min(p.actualLiters, p.volumeLiters)) : 1; if (r > 3) out.push({ kind: 'BEDA_VOLUME', level: 'PERIKSA', title: `${p.code}: perkiraan dan kenyataan jauh berbeda`, detail: real ? `Perkiraan ${p.estimatedKg.toLocaleString('id-ID')} kg, ditimbang ${real.toLocaleString('id-ID')} kg` : `Perkiraan ${p.volumeLiters} L, petugas mencatat ${p.actualLiters} L`, pickupId: p.id }); }
    for (let i = 0; i < recent.length; i++) { const a = recent[i], b = recent.slice(0, i).find((x) => x.categoryCode === a.categoryCode && Math.abs(x.createdAt.getTime() - a.createdAt.getTime()) < DAY && haversine(x, a) < (x.userId === a.userId ? 50 : 10)); if (b) out.push({ kind: 'MUNGKIN_GANDA', level: 'PERIKSA', title: `${a.code} mirip dengan ${b.code}`, detail: 'Lokasi dan kategori sama dalam 24 jam', pickupId: a.id }); }
    const busy = new Map<string, number>(); for (const p of done) if (p.assignment && p.completedAt && now - p.completedAt.getTime() < DAY) { const quick = p.assignment.startedAt && p.assignment.finishedAt && p.assignment.finishedAt.getTime() - p.assignment.startedAt.getTime() < 90_000; if (quick) busy.set(p.assignment.employeeId, (busy.get(p.assignment.employeeId) ?? 0) + 1); }
    for (const [e, n] of busy) if (n >= 3) { const p = done.find((x) => x.assignment?.employeeId === e)!; out.push({ kind: 'TIDAK_BIASA', level: 'PERIKSA', title: `${n} tugas selesai kurang dari 90 detik`, detail: 'Bisa jadi status baru diperbarui sekaligus setelah bekerja. Tanyakan kepada petugasnya.', pickupId: p.id }); }
    return { items: out.slice(0, 100), limitMinutes: Math.round(limit), note: 'Ini petunjuk untuk diperiksa, bukan kesimpulan tentang warga atau petugas.' };
  }

  @Get('models') @Perm('ai.manage') async models() {
    const [versions, latency, health] = await Promise.all([this.db.aiModelVersion.findMany({ orderBy: { createdAt: 'desc' } }), this.db.aiClassificationLog.aggregate({ where: { createdAt: { gt: new Date(Date.now() - 7 * DAY) }, status: { not: 'GAGAL' } }, _avg: { latencyMs: true }, _count: true }), this.engine.configured ? this.engine.health().catch(() => null) : null]);
    return { versions, engine: { configured: this.engine.configured, ready: !!health?.ready, modelVersion: health?.modelVersion ?? null }, last7Days: { scans: latency._count, averageMs: Math.round(latency._avg.latencyMs ?? 0) }, assistant: this.assistant.engine };
  }
}
