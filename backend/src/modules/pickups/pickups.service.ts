import { BadRequestException, ConflictException, ForbiddenException, Injectable, NotFoundException } from '@nestjs/common';
import { CategoryCode, ImageKind, PickupStatus, Prisma, ServiceType } from '@prisma/client';
import { AuthUser, orgScope } from '../../common/auth';
import { readableCode } from '../../common/crypto';
import { haversine } from '../../common/geo';
import { PrismaService } from '../../common/prisma.service';
import { addDays, dbDate, localDate, localTime, minutes, weekday } from '../../common/time';
import { RealtimeGateway } from '../../websocket/realtime.gateway';
import { AuditService } from '../audit/audit';
import { FileService } from '../files/files';
import { NotificationService } from '../notifications/notifications';
import { policyOf } from '../organizations/organizations';
import { NEXT, ON_DUTY, OPEN, SERVICE_TEXT, STATUS_TEXT } from './rules';

export const DETAIL = {
  user: { include: { profile: true } }, category: true, village: { include: { district: true } }, org: { select: { id: true, name: true, phone: true, policy: true } }, images: true, rating: true, report: { select: { id: true, code: true, kind: true } },
  assignment: { include: { employee: { include: { user: { include: { profile: true } }, location: true } }, vehicle: true } }, logs: { orderBy: [{ at: 'asc' }, { createdAt: 'asc' }] }, classification: { select: { id: true, itemCode: true, correctedItem: true, confidence: true, status: true, correctedCategory: true } },
} satisfies Prisma.PickupRequestInclude;
export type Detail = Prisma.PickupRequestGetPayload<{ include: typeof DETAIL }>;
const longDate = (d: Date) => new Intl.DateTimeFormat('id-ID', { timeZone: 'UTC', weekday: 'long', day: 'numeric', month: 'long' }).format(d);
const day = (d: Date | null) => d?.toISOString().slice(0, 10) ?? null;

export interface NewPickup {
  serviceType: ServiceType; category: CategoryCode; classificationId?: string; imageIds: string[]; volumeLiters: number; lat: number; lng: number; address: string; villageId: string; note?: string; date: string; time: string; clientKey?: string;
}
export interface StatusChange { to: PickupStatus; note?: string; eventKey?: string; at?: Date; actualKg?: number; actualLiters?: number }

@Injectable()
export class PickupService {
  constructor(private db: PrismaService, private files: FileService, private notes: NotificationService, private rt: RealtimeGateway, private audit: AuditService) {}

  view(p: Detail, me: AuthUser) {
    const a = p.assignment, loc = a?.employee.location, mine = p.userId === me.id, staff = me.permissions.includes('pickup.view');
    // Warga hanya melihat posisi petugas yang sedang menuju ke tempatnya.
    const showLoc = loc && loc.pickupId === p.id && ON_DUTY.includes(p.status) && (staff || (mine && p.status === 'MENUJU_LOKASI' && policyOf(p.org).citizenSeesWorker));
    return {
      id: p.id, code: p.code, status: p.status, statusText: STATUS_TEXT[p.status], statusNote: p.statusNote, serviceType: p.serviceType, serviceText: SERVICE_TEXT[p.serviceType], priority: p.priority,
      category: { code: p.category.code, name: p.category.name, color: p.category.color }, volumeLiters: p.volumeLiters, estimatedKg: p.estimatedKg, actualKg: p.actualKg, actualLiters: p.actualLiters,
      lat: p.lat, lng: p.lng, address: p.address, village: p.village.name, district: p.village.district.name, note: p.note,
      preferredDate: day(p.preferredDate), preferredTime: p.preferredTime, scheduledDate: day(p.scheduledDate), scheduledTime: p.scheduledTime, createdAt: p.createdAt, completedAt: p.completedAt,
      org: { id: p.org.id, name: p.org.name, phone: p.org.phone }, report: p.report,
      requester: { name: p.user.profile?.fullName ?? '-', phone: mine || staff || (me.employeeId && a?.employeeId === me.employeeId) ? p.user.phone : null },
      worker: a && { employeeId: a.employeeId, name: a.employee.user.profile?.fullName ?? '-', employeeNo: a.employee.employeeNo, phone: staff || (mine && ON_DUTY.includes(p.status)) ? a.employee.user.phone : null, photoUrl: this.files.url(a.employee.user.profile?.photoId), vehicle: a.vehicle && `${a.vehicle.name} (${a.vehicle.plate})`, sequence: a.sequence, location: showLoc ? { lat: loc.lat, lng: loc.lng, at: loc.at } : null },
      images: p.images.map((i) => ({ id: i.id, kind: i.kind, url: this.files.url(i.fileId) })),
      timeline: p.logs.map((l) => ({ status: l.to, text: STATUS_TEXT[l.to], note: l.note, at: l.at })),
      ai: p.classification && { item: p.classification.correctedItem ?? p.classification.itemCode, confidence: p.classification.confidence, status: p.classification.status, corrected: !!p.classification.correctedCategory },
      rating: p.rating && { stars: p.rating.stars, comment: p.rating.comment },
      can: { cancel: mine && this.cancellable(p), reschedule: mine && ['MENUNGGU', 'DISETUJUI', 'JADWAL_ULANG'].includes(p.status), rate: mine && p.status === 'SELESAI' && !p.rating && !p.report },
    };
  }
  private cancellable(p: Pick<Detail, 'status' | 'org'>) {
    return ['MENUNGGU', 'DISETUJUI', 'JADWAL_ULANG', ...(policyOf(p.org).cancelUntil === 'DITUGASKAN' ? ['DITUGASKAN'] : [])].includes(p.status);
  }

  /** Membaca satu permintaan sesuai hak: pemilik, petugas yang ditugaskan, atau pengelola organisasinya. */
  async get(me: AuthUser, id: string): Promise<Detail> {
    const or: Prisma.PickupRequestWhereInput[] = [{ userId: me.id }];
    if (me.employeeId) or.push({ assignment: { employeeId: me.employeeId } });
    if (me.permissions.includes('pickup.view')) or.push({ orgId: orgScope(me) });
    const p = await this.db.pickupRequest.findFirst({ where: { id, OR: or }, include: DETAIL });
    if (!p) throw new NotFoundException('Permintaan tidak ditemukan');
    return p;
  }
  async managed(me: AuthUser, id: string): Promise<Detail> {
    const p = await this.db.pickupRequest.findFirst({ where: { id, orgId: orgScope(me) }, include: DETAIL });
    if (!p) throw new NotFoundException('Permintaan tidak ditemukan');
    return p;
  }

  /** Organisasi yang melayani suatu kelurahan. */
  async serving(villageId: string) {
    const v = await this.db.village.findUnique({ where: { code: villageId }, include: { district: { include: { areas: { include: { org: true } } } } } });
    if (!v) throw new BadRequestException('Kelurahan tidak ditemukan');
    const org = v.district.areas.find((a) => a.org.active && !a.org.deletedAt)?.org;
    if (!org) throw new BadRequestException(`Kecamatan ${v.district.name} belum dilayani. Hubungi pemerintah setempat`);
    return org;
  }
  checkSlot(org: { policy: Prisma.JsonValue }, date: string, time: string) {
    const p = policyOf(org), today = localDate();
    if (date < addDays(today, p.minDaysAhead)) throw new BadRequestException(p.minDaysAhead ? `Pengambilan paling cepat ${p.minDaysAhead} hari lagi` : 'Tanggal pengambilan sudah lewat');
    if (date > addDays(today, p.maxDaysAhead)) throw new BadRequestException(`Pengambilan paling lambat ${p.maxDaysAhead} hari lagi`);
    if (time < p.serviceStart || time > p.serviceEnd) throw new BadRequestException(`Jam layanan ${p.serviceStart} sampai ${p.serviceEnd}`);
    if (date === today && time < localTime()) throw new BadRequestException('Jam pengambilan sudah lewat. Pilih jam lain');
  }

  async create(me: AuthUser, d: NewPickup): Promise<Detail> {
    if (d.clientKey) {
      const same = await this.db.pickupRequest.findUnique({ where: { userId_clientKey: { userId: me.id, clientKey: d.clientKey } }, include: DETAIL });
      if (same) return same;
    }
    const org = await this.serving(d.villageId), policy = policyOf(org);
    this.checkSlot(org, d.date, d.time);
    if (d.serviceType === 'SAMPAH_LIAR') throw new BadRequestException('Sampah liar dilaporkan lewat menu Lapor');
    if (d.category === 'B3' && d.serviceType !== 'KHUSUS') throw new BadRequestException('Limbah B3 harus lewat layanan khusus. Jangan dicampur dengan sampah biasa');
    if (d.classificationId) {
      const c = await this.db.wasteClassification.findFirst({ where: { id: d.classificationId, userId: me.id } });
      if (!c) throw new BadRequestException('Hasil pindai tidak ditemukan');
      if (c.hazardous && !c.correctedCategory && d.category !== 'B3') throw new BadRequestException('Foto ini terbaca mengandung limbah B3. Pilih layanan khusus, atau koreksi hasil pindai dulu');
    }
    await this.files.owned(me, d.imageIds, ['permintaan', 'pindai']);
    if ((await this.db.pickupRequest.count({ where: { userId: me.id, status: { in: OPEN } } })) >= policy.maxActivePerUser) throw new ConflictException(`Maksimal ${policy.maxActivePerUser} permintaan berjalan. Tunggu yang lama selesai`);
    const cat = await this.db.wasteCategory.findUniqueOrThrow({ where: { code: d.category } });
    const p = await this.db.pickupRequest.create({
      data: {
        code: `WI-${readableCode(7)}`, orgId: org.id, userId: me.id, serviceType: d.serviceType, categoryCode: d.category, classificationId: d.classificationId, volumeLiters: d.volumeLiters, estimatedKg: Math.round(d.volumeLiters * cat.density * 100) / 100,
        lat: d.lat, lng: d.lng, address: d.address.trim(), villageId: d.villageId, note: d.note?.trim() || null, preferredDate: dbDate(d.date), preferredTime: d.time, clientKey: d.clientKey, priority: d.category === 'B3' ? 1 : 0,
        images: { create: d.imageIds.map((fileId) => ({ fileId, kind: 'PERMINTAAN' as const })) }, logs: { create: { to: 'MENUNGGU', byUserId: me.id } },
      }, include: DETAIL,
    });
    await this.notes.send([me.id], { title: 'Permintaan diterima', body: `${p.code} menunggu persetujuan pengelola.`, kind: 'PICKUP', refId: p.id });
    await this.notes.send(await this.notes.staff(org.id, 'pickup.manage'), { title: 'Permintaan baru', body: `${SERVICE_TEXT[p.serviceType]} di ${p.village.name}, ${p.village.district.name}.`, kind: 'PICKUP', refId: p.id });
    this.emit(p);
    return p;
  }

  emit(p: { id: string; orgId: string; userId: string; status: PickupStatus; assignment?: { employee: { userId: string } } | null }) {
    const e = { id: p.id, status: p.status };
    this.rt.toOrg(p.orgId, 'pickup', e); this.rt.toUser(p.userId, 'pickup', e);
    if (p.assignment) this.rt.toUser(p.assignment.employee.userId, 'pickup', e);
  }

  /** Satu-satunya pintu perubahan status. `updateMany` dengan status lama mencegah dua orang mengubah bersamaan. */
  async move(by: AuthUser, p: Detail, c: StatusChange, extra: Prisma.PickupRequestUncheckedUpdateManyInput = {}, tx?: (t: Prisma.TransactionClient) => Promise<void>): Promise<Detail> {
    if (!NEXT[p.status].includes(c.to)) throw new ConflictException(`Status "${STATUS_TEXT[p.status]}" tidak bisa diubah menjadi "${STATUS_TEXT[c.to]}"`);
    const last = p.logs.at(-1)?.at ?? p.createdAt, now = new Date();
    // Jam ponsel dipakai hanya bila masuk akal.
    const at = c.at && c.at <= now && c.at >= last ? c.at : now;
    await this.db.$transaction(async (t) => {
      const r = await t.pickupRequest.updateMany({ where: { id: p.id, status: p.status }, data: { status: c.to, statusNote: c.note?.trim() || null, ...(c.to === 'SELESAI' && { completedAt: at, actualKg: c.actualKg, actualLiters: c.actualLiters }), ...extra } });
      if (!r.count) throw new ConflictException('Permintaan baru saja diubah orang lain. Muat ulang');
      await t.pickupStatusLog.create({ data: { pickupId: p.id, from: p.status, to: c.to, note: c.note?.trim() || null, byUserId: by.id, eventKey: c.eventKey, at } });
      const time = { MENUJU_LOKASI: 'startedAt', TIBA: 'arrivedAt', SELESAI: 'finishedAt', GAGAL: 'finishedAt' }[c.to as string];
      if (time && p.assignment) await t.pickupAssignment.update({ where: { pickupId: p.id }, data: { [time]: at } });
      // Pelacakan berhenti begitu tugas tidak lagi berjalan.
      if (p.assignment && !ON_DUTY.includes(c.to)) await t.employeeLocation.deleteMany({ where: { employeeId: p.assignment.employeeId, pickupId: p.id } });
      if (['DISETUJUI', 'JADWAL_ULANG', 'MENUNGGU', 'DIBATALKAN'].includes(c.to)) await t.pickupAssignment.deleteMany({ where: { pickupId: p.id } });
      await tx?.(t);
      if (p.reportId) {
        const s = { DITUGASKAN: 'DITUGASKAN', MENUJU_LOKASI: 'DITANGANI', TIBA: 'DITANGANI', PROSES: 'DITANGANI', GAGAL: 'TERVERIFIKASI', JADWAL_ULANG: 'TERVERIFIKASI', DISETUJUI: 'TERVERIFIKASI', DIBATALKAN: 'TERVERIFIKASI' } as const;
        const to = s[c.to as keyof typeof s];
        if (to) await t.wasteReport.update({ where: { id: p.reportId }, data: { status: to } });
      }
    });
    const n = await this.db.pickupRequest.findUniqueOrThrow({ where: { id: p.id }, include: DETAIL });
    await this.tell(by, n, p);
    this.emit(n);
    if (p.assignment && !n.assignment) this.rt.toUser(p.assignment.employee.userId, 'pickup', { id: n.id, status: n.status });
    return n;
  }

  private async tell(by: AuthUser, p: Detail, old: Detail) {
    const when = p.scheduledDate ? `${longDate(p.scheduledDate)} pukul ${p.scheduledTime}` : '', why = p.statusNote ? ` ${p.statusNote}` : '';
    const citizen: Partial<Record<PickupStatus, [string, string]>> = {
      DISETUJUI: ['Permintaan disetujui', `${p.code} dijadwalkan ${when}.`], DITUGASKAN: ['Petugas ditugaskan', `${p.assignment?.employee.user.profile?.fullName ?? 'Petugas'} akan mengambil sampah Anda ${when}.`],
      MENUJU_LOKASI: ['Petugas menuju lokasi', `Siapkan sampah untuk ${p.code}.`], TIBA: ['Petugas sudah tiba', `Petugas ada di lokasi ${p.code}.`], SELESAI: ['Pengangkutan selesai', `${p.code} sudah diangkut. Beri nilai untuk petugas.`],
      GAGAL: ['Pengangkutan gagal', `${p.code} belum bisa diangkut.${why}`], JADWAL_ULANG: ['Perlu dijadwalkan ulang', `${p.code} perlu jadwal baru.${why}`], DITOLAK: ['Permintaan ditolak', `${p.code} ditolak.${why}`], DIBATALKAN: ['Permintaan dibatalkan', `${p.code} dibatalkan.${why}`],
    };
    const c = citizen[p.status];
    if (c && by.id !== p.userId && !p.report) await this.notes.send([p.userId], { title: c[0], body: c[1], kind: 'PICKUP', refId: p.id });
    const worker = old.assignment?.employee.userId;
    if (p.status === 'DITUGASKAN' && p.assignment) await this.notes.send([p.assignment.employee.userId], { title: 'Tugas baru', body: `${SERVICE_TEXT[p.serviceType]} di ${p.village.name}, ${when}.`, kind: 'TUGAS', refId: p.id });
    if (worker && by.id !== worker && ['DIBATALKAN', 'JADWAL_ULANG', 'DISETUJUI'].includes(p.status)) await this.notes.send([worker], { title: p.status === 'DIBATALKAN' ? 'Tugas dibatalkan' : 'Tugas ditarik', body: `${p.code} tidak perlu dikerjakan.${why}`, kind: 'TUGAS', refId: p.id });
    if (['GAGAL', 'JADWAL_ULANG'].includes(p.status) || (p.status === 'DIBATALKAN' && by.id === p.userId)) await this.notes.send(await this.notes.staff(p.orgId, 'pickup.manage'), { title: { GAGAL: 'Tugas gagal', JADWAL_ULANG: 'Perlu jadwal ulang', DIBATALKAN: 'Warga membatalkan' }[p.status as string]!, body: `${p.code} di ${p.village.name}.${why}`, kind: 'PICKUP', refId: p.id });
  }

  async approve(me: AuthUser, p: Detail, d: { date: string; time: string; priority?: number }) {
    if (d.date < localDate()) throw new BadRequestException('Tanggal jadwal sudah lewat');
    const sch = await this.schedule(p.orgId, d.date, d.time);
    return this.move(me, p, { to: 'DISETUJUI' }, { scheduledDate: dbDate(d.date), scheduledTime: d.time, scheduleId: sch, ...(d.priority !== undefined && { priority: d.priority }) });
  }
  /** Jadwal gabungan per hari, jam, dan petugas. */
  private async schedule(orgId: string, date: string, time: string, employeeId: string | null = null, vehicleId: string | null = null, db: Prisma.TransactionClient = this.db) {
    const w = { orgId, date: dbDate(date), time, employeeId };
    return ((await db.pickupSchedule.findFirst({ where: w })) ?? (await db.pickupSchedule.create({ data: { ...w, vehicleId } }))).id;
  }

  async assign(me: AuthUser, p: Detail, d: { employeeId: string; vehicleId?: string; force?: boolean; sequence?: number; date?: string; time?: string }): Promise<Detail> {
    const e = await this.db.employee.findFirst({ where: { id: d.employeeId, orgId: p.orgId, active: true, user: { active: true } }, include: { vehicle: true, user: { include: { profile: true } } } });
    if (!e) throw new BadRequestException('Petugas tidak ditemukan atau tidak aktif');
    if (e.categories.length && !e.categories.includes(p.categoryCode)) throw new BadRequestException(`${e.user.profile?.fullName} tidak ditugaskan untuk ${p.category.name}`);
    const vehicleId = d.vehicleId ?? e.vehicle?.vehicleId ?? null, v = vehicleId ? await this.db.vehicle.findFirst({ where: { id: vehicleId, orgId: p.orgId, active: true, deletedAt: null } }) : null;
    if (vehicleId && !v) throw new BadRequestException('Kendaraan tidak ditemukan atau tidak aktif');
    const date = d.date ?? day(p.scheduledDate) ?? day(p.preferredDate)!, time = d.time ?? p.scheduledTime ?? p.preferredTime;
    if (date < localDate()) throw new BadRequestException('Jadwal sudah lewat. Tentukan jadwal baru dulu');
    if (!d.force) {
      const load = await this.load(e.id, date);
      if (load.count >= e.dailyCapacity) throw new ConflictException(`Petugas sudah memegang ${load.count} tugas pada hari itu (batas ${e.dailyCapacity})`);
      if (v && (load.liters + p.volumeLiters > v.capacityLiters || load.kg + p.estimatedKg > v.capacityKg)) throw new ConflictException(`Muatan hari itu melebihi kapasitas ${v.name}`);
    }
    if (p.status === 'DITUGASKAN') p = await this.move(me, p, { to: 'DISETUJUI', note: 'Petugas diganti' });
    if (p.status === 'MENUNGGU' || p.status === 'JADWAL_ULANG' || p.status === 'GAGAL') p = await this.approve(me, p, { date, time });
    const count = await this.db.pickupAssignment.count({ where: { employeeId: e.id, pickup: { scheduledDate: dbDate(date) } } });
    return this.move(me, p, { to: 'DITUGASKAN' }, { scheduledDate: dbDate(date), scheduledTime: time }, async (t) => {
      await t.pickupAssignment.create({ data: { pickupId: p.id, employeeId: e.id, vehicleId: v?.id, sequence: d.sequence ?? count + 1, assignedBy: me.id } });
      await t.pickupRequest.update({ where: { id: p.id }, data: { scheduleId: await this.schedule(p.orgId, date, time, e.id, v?.id ?? null, t) } });
    });
  }
  async load(employeeId: string, date: string) {
    const r = await this.db.pickupRequest.aggregate({ where: { assignment: { employeeId }, scheduledDate: dbDate(date), status: { in: ['DITUGASKAN', ...ON_DUTY, 'SELESAI'] } }, _count: true, _sum: { volumeLiters: true, estimatedKg: true } });
    return { count: r._count, liters: r._sum.volumeLiters ?? 0, kg: r._sum.estimatedKg ?? 0 };
  }

  /** Usulan petugas: jarak, jadwal kerja, wilayah, kapasitas, dan jumlah tugas. Alasannya ikut ditampilkan; pengelola yang memutuskan. */
  async recommend(p: Detail) {
    const date = day(p.scheduledDate) ?? day(p.preferredDate)!, time = p.scheduledTime ?? p.preferredTime, wd = weekday(date);
    const list = await this.db.employee.findMany({ where: { orgId: p.orgId, active: true, user: { active: true } }, include: { user: { include: { profile: true } }, shifts: true, location: true, vehicle: { include: { vehicle: true } }, assignments: { where: { pickup: { scheduledDate: dbDate(date), status: { in: ['DITUGASKAN', ...ON_DUTY] } } }, include: { pickup: { select: { lat: true, lng: true } } } } } });
    const out = await Promise.all(list.map(async (e) => {
      const load = await this.load(e.id, date), shift = e.shifts.find((s) => s.weekday === wd), v = e.vehicle?.vehicle, why: string[] = [];
      const working = !e.shifts.length ? null : !!shift && minutes(time) >= minutes(shift.start) && minutes(time) <= minutes(shift.end);
      const near = [e.location, ...e.assignments.map((a) => a.pickup)].filter((x) => x !== null).map((x) => haversine(x, p)), km = near.length ? Math.min(...near) / 1000 : null;
      const area = e.districts.includes(p.village.districtCode), fits = !v || (load.liters + p.volumeLiters <= v.capacityLiters && load.kg + p.estimatedKg <= v.capacityKg), cat = !e.categories.length || e.categories.includes(p.categoryCode);
      let score = 50;
      if (!cat) { score -= 100; why.push(`tidak menangani ${p.category.name}`); }
      if (working === false) { score -= 40; why.push('di luar jam kerja'); } else if (working) { score += 15; why.push('sedang bertugas pada jam itu'); }
      if (area) { score += 20; why.push(`wilayah ${p.village.district.name}`); }
      if (!fits) { score -= 40; why.push('muatan kendaraan penuh'); } else if (v) why.push(`${v.name} masih muat`); else { score -= 10; why.push('belum memegang kendaraan'); }
      score -= Math.min(30, (load.count / Math.max(1, e.dailyCapacity)) * 30); why.push(`${load.count} tugas hari itu`);
      if (km !== null) { score += Math.max(-15, 15 - km * 3); why.push(`sekitar ${km.toFixed(1)} km (garis lurus)`); }
      return { employeeId: e.id, name: e.user.profile?.fullName ?? e.employeeNo, employeeNo: e.employeeNo, vehicle: v ? { id: v.id, name: v.name, plate: v.plate } : null, score: Math.max(0, Math.round(score)), eligible: cat && fits && load.count < e.dailyCapacity, tasks: load.count, reasons: why };
    }));
    return out.sort((a, b) => Number(b.eligible) - Number(a.eligible) || b.score - a.score).slice(0, 10);
  }

  async attach(me: AuthUser, p: Detail, ids: string[], kind: ImageKind) {
    await this.files.owned(me, ids, ['bukti']);
    const have = await this.db.pickupImage.findMany({ where: { pickupId: p.id, fileId: { in: ids } } });
    await this.db.pickupImage.createMany({ data: ids.filter((i) => !have.some((h) => h.fileId === i)).map((fileId) => ({ pickupId: p.id, fileId, kind })) });
  }
  /** Langkah kerja petugas. Aman dikirim ulang: kiriman dengan eventKey yang sama tidak diproses dua kali. */
  async workerStep(me: AuthUser, p: Detail, c: StatusChange, photos: { before?: string[]; after?: string[] } = {}): Promise<Detail> {
    if (!me.employeeId || p.assignment?.employeeId !== me.employeeId) {
      if (c.eventKey && (await this.db.pickupStatusLog.count({ where: { eventKey: c.eventKey, byUserId: me.id } }))) return p;
      throw new ForbiddenException('Tugas ini tidak lagi ditugaskan kepada Anda');
    }
    if (c.eventKey && p.logs.some((l) => l.eventKey === c.eventKey)) return p;
    if (['GAGAL', 'JADWAL_ULANG'].includes(c.to) && !c.note?.trim()) throw new BadRequestException('Tulis alasannya');
    if (photos.before?.length) await this.attach(me, p, photos.before, 'SEBELUM');
    if (photos.after?.length) await this.attach(me, p, photos.after, 'SESUDAH');
    if (c.to === 'SELESAI') {
      const kinds = new Set((await this.db.pickupImage.findMany({ where: { pickupId: p.id }, select: { kind: true } })).map((i) => i.kind));
      if (!kinds.has('SEBELUM') || !kinds.has('SESUDAH')) throw new BadRequestException('Foto sebelum dan sesudah pengangkutan wajib dilampirkan');
    }
    const n = await this.move(me, p, c);
    if (c.to === 'SELESAI' && n.reportId) {
      const r = await this.db.wasteReport.findUniqueOrThrow({ where: { id: n.reportId } });
      await this.notes.send(await this.notes.staff(n.orgId, 'report.manage'), { title: 'Laporan siap ditutup', body: `${r.code} sudah dibersihkan petugas. Periksa bukti fotonya.`, kind: 'LAPORAN', refId: r.id });
    }
    return n;
  }
  log(me: AuthUser, action: string, p: { id: string; orgId: string; code: string }, detail?: object) { return this.audit.log(me, action, 'pickup', p.id, { code: p.code, ...detail }, p.orgId); }
}
