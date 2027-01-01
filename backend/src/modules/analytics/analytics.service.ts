import { BadRequestException, Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser, orgScope } from '../../common/auth';
import { RangeQuery } from '../../common/dto';
import { PrismaService } from '../../common/prisma.service';
import { addDays, DAY, dbDate, localDate, startOfDay, TZ } from '../../common/time';
import { ON_DUTY } from '../pickups/rules';

@Injectable()
export class AnalyticsService {
  constructor(private db: PrismaService) {}
  range(q: RangeQuery, days = 30) {
    const to = q.to ?? localDate(), from = q.from ?? addDays(to, -(days - 1));
    if (from > to || (dbDate(to).getTime() - dbDate(from).getTime()) / DAY > 731) throw new BadRequestException('Rentang tanggal tidak valid (maksimal 2 tahun)');
    return { from, to, start: startOfDay(from), end: startOfDay(addDays(to, 1)) };
  }
  private orgSql(me: AuthUser, orgId?: string) {
    const s = orgScope(me, orgId);
    return s === undefined ? Prisma.sql`TRUE` : typeof s === 'string' ? Prisma.sql`p.org_id = ${s}::uuid` : Prisma.sql`p.org_id = ANY(${s.in}::uuid[])`;
  }
  async overview(me: AuthUser, q: RangeQuery) {
    const orgId = orgScope(me, q.orgId), today = startOfDay(localDate()), { start, end } = this.range(q, 30), w = { orgId };
    const [all, todays, by, workers, onDuty, vehicles, kg, cat, reports, openReports, users] = await Promise.all([
      this.db.pickupRequest.count({ where: w }), this.db.pickupRequest.count({ where: { ...w, createdAt: { gte: today } } }), this.db.pickupRequest.groupBy({ by: ['status'], where: w, _count: true }),
      this.db.employee.count({ where: { ...w, active: true } }), this.db.pickupAssignment.findMany({ where: { pickup: { ...w, status: { in: ON_DUTY } } }, distinct: ['employeeId'], select: { employeeId: true } }), this.db.vehicle.count({ where: { ...w, active: true, deletedAt: null } }),
      this.db.pickupRequest.findMany({ where: { ...w, status: 'SELESAI', completedAt: { gte: start, lt: end } }, select: { actualKg: true, estimatedKg: true, actualLiters: true, volumeLiters: true, categoryCode: true }, take: 200_000 }),
      this.db.wasteCategory.findMany(), this.db.wasteReport.count({ where: w }), this.db.wasteReport.count({ where: { ...w, status: { in: ['BARU', 'TERVERIFIKASI', 'DITUGASKAN', 'DITANGANI'] } } }), this.db.user.count({ where: { deletedAt: null, role: { roleCode: 'CITIZEN' }, ...(orgId && { membership: { orgId } }) } }),
    ]);
    const n = (...s: string[]) => by.filter((b) => s.includes(b.status)).reduce((a, b) => a + b._count, 0), sum = (c?: string) => Math.round(kg.filter((k) => !c || k.categoryCode === c).reduce((a, k) => a + (k.actualKg ?? k.estimatedKg), 0) * 10) / 10;
    return {
      requests: { total: all, today: todays, waiting: n('MENUNGGU'), approved: n('DISETUJUI'), assigned: n('DITUGASKAN'), running: n(...ON_DUTY), done: n('SELESAI'), failed: n('GAGAL'), reschedule: n('JADWAL_ULANG'), cancelled: n('DIBATALKAN', 'DITOLAK') },
      workers: { active: workers, onDuty: onDuty.length }, vehicles, citizens: users, reports: { total: reports, open: openReports },
      collected: { kg: sum(), weighedKg: Math.round(kg.reduce((a, k) => a + (k.actualKg ?? 0), 0) * 10) / 10, weighedShare: kg.length ? kg.filter((k) => k.actualKg !== null).length / kg.length : 0, liters: Math.round(kg.reduce((a, k) => a + (k.actualLiters ?? k.volumeLiters), 0)), byCategory: cat.map((c) => ({ code: c.code, name: c.name, color: c.color, kg: sum(c.code) })), note: 'Berat timbangan dipakai bila ada; sisanya perkiraan dari volume.' },
      completionRate: n('SELESAI', 'GAGAL') ? n('SELESAI') / n('SELESAI', 'GAGAL') : null,
    };
  }
  /** Deret waktu harian, mingguan, atau bulanan. Hari tanpa kejadian tetap muncul sebagai nol. */
  async series(me: AuthUser, q: RangeQuery, unit: 'day' | 'week' | 'month') {
    const { from, to, start, end } = this.range(q, { day: 30, week: 84, month: 365 }[unit]), org = this.orgSql(me, q.orgId), u = Prisma.raw(`'${unit}'`), tz = Prisma.raw(`'${TZ.replace(/[^A-Za-z/_]/g, '')}'`);
    return this.db.$queryRaw<{ at: string; requests: number; done: number; failed: number; kg: number; liters: number }[]>`
      WITH d AS (SELECT generate_series(date_trunc(${u}, ${from}::date::timestamp), ${to}::date::timestamp, ('1 ' || ${u})::interval)::date AS at),
      r AS (SELECT date_trunc(${u}, p.created_at AT TIME ZONE ${tz})::date AS at, count(*) AS n FROM pickup_requests p WHERE ${org} AND p.created_at >= ${start} AND p.created_at < ${end} GROUP BY 1),
      c AS (SELECT date_trunc(${u}, l.at AT TIME ZONE ${tz})::date AS at, count(*) FILTER (WHERE l.to = 'SELESAI') AS done, count(*) FILTER (WHERE l.to = 'GAGAL') AS failed,
              coalesce(sum(coalesce(p.actual_kg, p.estimated_kg)) FILTER (WHERE l.to = 'SELESAI'), 0) AS kg, coalesce(sum(coalesce(p.actual_liters, p.volume_liters)) FILTER (WHERE l.to = 'SELESAI'), 0) AS liters
            FROM pickup_status_logs l JOIN pickup_requests p ON p.id = l.pickup_id WHERE ${org} AND l.to IN ('SELESAI', 'GAGAL') AND l.at >= ${start} AND l.at < ${end} GROUP BY 1)
      SELECT to_char(d.at, 'YYYY-MM-DD') AS at, coalesce(r.n, 0)::int AS requests, coalesce(c.done, 0)::int AS done, coalesce(c.failed, 0)::int AS failed, round(coalesce(c.kg, 0)::numeric, 1)::float8 AS kg, round(coalesce(c.liters, 0)::numeric)::float8 AS liters
      FROM d LEFT JOIN r USING (at) LEFT JOIN c USING (at) ORDER BY d.at`;
  }
  categories(me: AuthUser, q: RangeQuery) {
    const { start, end } = this.range(q);
    return this.db.$queryRaw<{ code: string; name: string; color: string; requests: number; kg: number }[]>`
      SELECT c.code::text, c.name, c.color, count(p.id)::int AS requests, round(coalesce(sum(coalesce(p.actual_kg, p.estimated_kg)) FILTER (WHERE p.status = 'SELESAI'), 0)::numeric, 1)::float8 AS kg
      FROM waste_categories c LEFT JOIN pickup_requests p ON p.category_code = c.code AND ${this.orgSql(me, q.orgId)} AND p.created_at >= ${start} AND p.created_at < ${end} GROUP BY c.code, c.name, c.color ORDER BY c.code`;
  }
  regions(me: AuthUser, q: RangeQuery) {
    const { start, end } = this.range(q);
    return this.db.$queryRaw<{ code: string; name: string; requests: number; waiting: number; done: number; kg: number; reports: number }[]>`
      WITH x AS (SELECT v.district_code AS code, count(*)::int AS requests, count(*) FILTER (WHERE p.status IN ('MENUNGGU','DISETUJUI','JADWAL_ULANG'))::int AS waiting, count(*) FILTER (WHERE p.status = 'SELESAI')::int AS done, round(coalesce(sum(coalesce(p.actual_kg, p.estimated_kg)) FILTER (WHERE p.status = 'SELESAI'), 0)::numeric, 1)::float8 AS kg, 0 AS reports
                   FROM pickup_requests p JOIN villages v ON v.code = p.village_id WHERE ${this.orgSql(me, q.orgId)} AND p.report_id IS NULL AND p.created_at >= ${start} AND p.created_at < ${end} GROUP BY 1
                 UNION ALL SELECT v.district_code, 0, 0, 0, 0, count(*)::int FROM waste_reports p JOIN villages v ON v.code = p.village_id WHERE ${this.orgSql(me, q.orgId)} AND p.created_at >= ${start} AND p.created_at < ${end} GROUP BY 1)
      SELECT d.code, d.name, sum(x.requests)::int AS requests, sum(x.waiting)::int AS waiting, sum(x.done)::int AS done, sum(x.kg)::float8 AS kg, sum(x.reports)::int AS reports FROM x JOIN districts d ON d.code = x.code GROUP BY d.code, d.name ORDER BY requests DESC, d.name`;
  }
  workers(me: AuthUser, q: RangeQuery) {
    const { start, end } = this.range(q);
    return this.db.$queryRaw<{ id: string; name: string; employee_no: string; done: number; failed: number; kg: number; minutes: number | null; stars: number | null; ratings: number }[]>`
      SELECT e.id::text, up.full_name AS name, e.employee_no, count(*) FILTER (WHERE p.status = 'SELESAI')::int AS done, count(*) FILTER (WHERE p.status = 'GAGAL')::int AS failed, round(coalesce(sum(coalesce(p.actual_kg, p.estimated_kg)) FILTER (WHERE p.status = 'SELESAI'), 0)::numeric, 1)::float8 AS kg,
        round((avg(extract(epoch FROM a.finished_at - a.started_at) / 60) FILTER (WHERE p.status = 'SELESAI'))::numeric)::float8 AS minutes, round(avg(r.stars), 1)::float8 AS stars, count(r.stars)::int AS ratings
      FROM employees e JOIN user_profiles up ON up.user_id = e.user_id LEFT JOIN pickup_assignments a ON a.employee_id = e.id LEFT JOIN pickup_requests p ON p.id = a.pickup_id AND p.updated_at >= ${start} AND p.updated_at < ${end} LEFT JOIN pickup_ratings r ON r.pickup_id = p.id
      WHERE ${Prisma.sql`e.org_id IN (SELECT p.org_id FROM (SELECT id AS org_id FROM organizations) p WHERE ${this.orgSql(me, q.orgId)})`} GROUP BY e.id, up.full_name, e.employee_no ORDER BY done DESC, name`;
  }
}
