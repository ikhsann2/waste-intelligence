import { Controller, Get, Query, Res } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { IsIn } from 'class-validator';
import type { Response } from 'express';
import { AuthUser, Me, orgScope, Perm } from '../../common/auth';
import { RangeQuery } from '../../common/dto';
import { PrismaService } from '../../common/prisma.service';
import { localDate, localTime } from '../../common/time';
import { AuditService } from '../audit/audit';
import { SERVICE_TEXT, STATUS_TEXT } from '../pickups/rules';
import { AnalyticsService } from './analytics.service';
import { Column, toExcel, toPdf } from './exports';

class SeriesQuery extends RangeQuery { @IsIn(['day', 'week', 'month']) unit: 'day' | 'week' | 'month' = 'day'; }
class ExportQuery extends RangeQuery { @IsIn(['pdf', 'xlsx']) format: 'pdf' | 'xlsx'; }
const REGION: Column[] = [{ key: 'name', title: 'Kecamatan', width: 24 }, { key: 'requests', title: 'Permintaan', width: 13, total: true }, { key: 'waiting', title: 'Menunggu', width: 13, total: true }, { key: 'done', title: 'Selesai', width: 13, total: true }, { key: 'kg', title: 'Berat (kg)', width: 13, total: true }, { key: 'reports', title: 'Laporan warga', width: 15, total: true }];
const WORKER: Column[] = [{ key: 'name', title: 'Petugas', width: 26 }, { key: 'employee_no', title: 'ID', width: 14 }, { key: 'done', title: 'Selesai', width: 11, total: true }, { key: 'failed', title: 'Gagal', width: 11, total: true }, { key: 'kg', title: 'Berat (kg)', width: 13, total: true }, { key: 'minutes', title: 'Rata-rata menit', width: 15 }, { key: 'stars', title: 'Nilai', width: 10 }];

@ApiTags('Statistik dan laporan') @Controller('analytics')
export class AnalyticsController {
  constructor(private svc: AnalyticsService, private db: PrismaService, private audit: AuditService) {}
  @Get('overview') @Perm('analytics.view') overview(@Me() me: AuthUser, @Query() q: RangeQuery) { return this.svc.overview(me, q); }
  @Get('waste-volume') @Perm('analytics.view') volume(@Me() me: AuthUser, @Query() q: RangeQuery) { return this.svc.categories(me, q); }
  @Get('pickups') @Perm('analytics.view') pickups(@Me() me: AuthUser, @Query() q: SeriesQuery) { return this.svc.series(me, q, q.unit); }
  @Get('regions') @Perm('analytics.view') regions(@Me() me: AuthUser, @Query() q: RangeQuery) { return this.svc.regions(me, q); }
  @Get('workers') @Perm('analytics.view') workers(@Me() me: AuthUser, @Query() q: RangeQuery) { return this.svc.workers(me, q); }

  @Get('export') @Perm('analytics.view') @Throttle({ default: { limit: 10, ttl: 60_000 } }) async export(@Me() me: AuthUser, @Query() q: ExportQuery, @Res() res: Response) {
    const r = this.svc.range(q), rq = { ...q, from: r.from, to: r.to }, [o, regions, workers, cats] = await Promise.all([this.svc.overview(me, rq), this.svc.regions(me, rq), this.svc.workers(me, rq), this.svc.categories(me, rq)]);
    const sub = `Periode ${r.from} sampai ${r.to}. Dibuat ${localDate()} ${localTime()} oleh ${me.name}.`, name = `laporan-sampah-${r.from}-${r.to}.${q.format}`;
    await this.audit.log(me, 'LAPORAN_DIUNDUH', 'export', null, { format: q.format, from: r.from, to: r.to }, q.orgId);
    if (q.format === 'pdf') {
      const b = await toPdf('Laporan pengelolaan sampah', sub, [['Permintaan pada periode', String(regions.reduce((a, x) => a + x.requests, 0))], ['Selesai', String(regions.reduce((a, x) => a + x.done, 0))], ['Berat terkumpul', `${o.collected.kg.toLocaleString('id-ID')} kg`], ['Ditimbang', `${Math.round(o.collected.weighedShare * 100)}%`], ['Laporan warga', String(regions.reduce((a, x) => a + x.reports, 0))]], [
        { name: 'Per kecamatan', columns: REGION, rows: regions }, { name: 'Kinerja petugas', columns: WORKER, rows: workers }, { name: 'Per kategori', columns: [{ key: 'name', title: 'Kategori', width: 30 }, { key: 'requests', title: 'Permintaan', width: 15 }, { key: 'kg', title: 'Berat (kg)', width: 15 }], rows: cats },
      ]);
      res.set({ 'Content-Type': 'application/pdf', 'Content-Disposition': `attachment; filename="${name}"` }).send(b); return;
    }
    const rows = await this.db.pickupRequest.findMany({ where: { orgId: orgScope(me, q.orgId), createdAt: { gte: r.start, lt: r.end } }, include: { category: true, village: { include: { district: true } }, assignment: { include: { employee: { include: { user: { include: { profile: true } } } } } } }, orderBy: { createdAt: 'asc' }, take: 50_000 });
    const b = await toExcel('Laporan pengelolaan sampah', sub, [
      { name: 'Permintaan', columns: [{ key: 'code', title: 'Kode', width: 14 }, { key: 'created', title: 'Dibuat', width: 13 }, { key: 'service', title: 'Layanan', width: 22 }, { key: 'category', title: 'Kategori', width: 20 }, { key: 'district', title: 'Kecamatan', width: 18 }, { key: 'village', title: 'Kelurahan', width: 18 }, { key: 'status', title: 'Status', width: 22 }, { key: 'scheduled', title: 'Jadwal', width: 13 }, { key: 'worker', title: 'Petugas', width: 22 }, { key: 'liters', title: 'Volume (L)', width: 12, total: true }, { key: 'estimated', title: 'Perkiraan (kg)', width: 14, total: true }, { key: 'weighed', title: 'Timbangan (kg)', width: 15, total: true }], rows: rows.map((p) => ({ code: p.code, created: localDate(p.createdAt), service: SERVICE_TEXT[p.serviceType], category: p.category.name, district: p.village.district.name, village: p.village.name, status: STATUS_TEXT[p.status], scheduled: p.scheduledDate?.toISOString().slice(0, 10), worker: p.assignment?.employee.user.profile?.fullName, liters: p.volumeLiters, estimated: p.estimatedKg, weighed: p.actualKg })) },
      { name: 'Per kecamatan', columns: REGION, rows: regions }, { name: 'Petugas', columns: WORKER, rows: workers },
    ]);
    res.set({ 'Content-Type': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', 'Content-Disposition': `attachment; filename="${name}"` }).send(b);
  }
}
