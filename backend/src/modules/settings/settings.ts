import { Body, Controller, Get, Injectable, Logger, NotFoundException, OnApplicationBootstrap, Param, Put } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { Cron } from '@nestjs/schedule';
import { RoleCode } from '@prisma/client';
import { ArrayUnique, IsArray, IsBoolean, IsIn, IsInt, IsOptional, IsString, Max, MaxLength, Min } from 'class-validator';
import { AuthUser, Me, Perm, Public } from '../../common/auth';
import { PERMISSIONS, ROLE_NAMES } from '../../common/permissions';
import { PrismaService } from '../../common/prisma.service';
import { JobQueue } from '../../common/queue';
import { DAY, dbDate, localDate, MINUTE } from '../../common/time';
import { activity } from '../../common/activity';
import { AiEngine } from '../ai/engine';
import { AssistantService } from '../ai/assistant';
import { AuditService } from '../audit/audit';
import { FileService } from '../files/files';
import { Mailer } from '../notifications/mailer';
import { NotificationService } from '../notifications/notifications';
import { PushService } from '../notifications/push';
import { ON_DUTY } from '../pickups/rules';

const DEFAULTS = { announcement: '', scanPhotoDays: 30, accessLogDays: 180, registrationOpen: true };
type AppSettings = typeof DEFAULTS;
class SettingsDto { @IsOptional() @IsString() @MaxLength(300) announcement?: string; @IsOptional() @IsInt() @Min(1) @Max(365) scanPhotoDays?: number; @IsOptional() @IsInt() @Min(30) @Max(1095) accessLogDays?: number; @IsOptional() @IsBoolean() registrationOpen?: boolean; }
class RoleDto { @IsArray() @ArrayUnique() @IsIn(Object.keys(PERMISSIONS), { each: true }) permissions: string[]; }

@Injectable()
export class SettingsService {
  constructor(private db: PrismaService) {}
  async all(): Promise<AppSettings> { return { ...DEFAULTS, ...((await this.db.appSetting.findUnique({ where: { key: 'app' } }))?.value as object) }; }
  async save(d: SettingsDto) { const value = { ...(await this.all()), ...d }; await this.db.appSetting.upsert({ where: { key: 'app' }, create: { key: 'app', value }, update: { value } }); return value; }
}

/** Pekerjaan berkala: pengingat keterlambatan dan penghapusan data yang sudah lewat masa simpannya. */
@Injectable()
export class MaintenanceJob implements OnApplicationBootstrap {
  private log = new Logger('Berkala');
  constructor(private db: PrismaService, private notes: NotificationService, private files: FileService, private settings: SettingsService) {}
  /** Server yang baru bangun langsung mengejar pemeriksaan yang terlewat. */
  onApplicationBootstrap() { if (activity.serverless) setTimeout(() => void this.watch(), 5_000).unref(); }
  @Cron('*/10 * * * *') async watch() {
    if (activity.quiet()) return;
    try {
      const today = localDate(), idle = new Date(Date.now() - 45 * MINUTE);
      for (const p of await this.db.pickupRequest.findMany({ where: { status: { in: ['DITUGASKAN', ...ON_DUTY] }, scheduledDate: { lt: dbDate(today) } }, select: { id: true, code: true, orgId: true }, take: 200 })) await this.notes.send(await this.notes.staff(p.orgId, 'pickup.manage'), { title: 'Tugas terlambat', body: `${p.code} melewati tanggal jadwalnya.`, kind: 'PICKUP', refId: p.id, dedupe: `telat:${p.id}:${today}` });
      for (const a of await this.db.pickupAssignment.findMany({ where: { pickup: { status: { in: ON_DUTY } }, startedAt: { lt: idle }, OR: [{ employee: { location: null } }, { employee: { location: { at: { lt: idle } } } }] }, include: { pickup: true, employee: { include: { user: { include: { profile: true } } } } }, take: 100 })) await this.notes.send(await this.notes.staff(a.pickup.orgId, 'pickup.manage'), { title: 'Petugas tidak aktif', body: `${a.employee.user.profile?.fullName} belum mengirim kabar 45 menit pada ${a.pickup.code}. Coba hubungi.`, kind: 'PICKUP', refId: a.pickupId, dedupe: `diam:${a.pickupId}` });
      await this.db.employeeLocation.deleteMany({ where: { at: { lt: new Date(Date.now() - 2 * 3_600_000) } } });
    } catch (e) { this.log.warn((e as Error).message); }
  }
  @Cron('15 3 * * *') async clean() {
    try {
      const s = await this.settings.all(), old = new Date(Date.now() - s.scanPhotoDays * DAY);
      // Foto pindai yang tidak dipakai di permintaan dihapus; hasil teksnya tetap ada untuk pemiliknya.
      const photos = await this.db.wasteClassification.findMany({ where: { createdAt: { lt: old }, imageId: { not: null }, pickups: { none: {} } }, select: { id: true, imageId: true }, take: 2000 }), used = new Set((await this.db.pickupImage.findMany({ where: { fileId: { in: photos.map((p) => p.imageId!) } }, select: { fileId: true } })).map((i) => i.fileId)), drop = photos.filter((p) => !used.has(p.imageId!));
      await this.db.wasteClassification.updateMany({ where: { id: { in: drop.map((p) => p.id) } }, data: { imageId: null } });
      await this.files.remove(drop.map((p) => p.imageId!));
      await Promise.all([this.db.accessLog.deleteMany({ where: { at: { lt: new Date(Date.now() - s.accessLogDays * DAY) } } }), this.db.verificationCode.deleteMany({ where: { expiresAt: { lt: new Date() } } }), this.db.userSession.deleteMany({ where: { OR: [{ expiresAt: { lt: new Date(Date.now() - 30 * DAY) } }, { revokedAt: { lt: new Date(Date.now() - 30 * DAY) } }] } }), this.db.notification.deleteMany({ where: { createdAt: { lt: new Date(Date.now() - 180 * DAY) } } }), this.db.aiClassificationLog.deleteMany({ where: { createdAt: { lt: new Date(Date.now() - 365 * DAY) } } })]);
    } catch (e) { this.log.warn((e as Error).message); }
  }
}

@ApiTags('Pengaturan') @Controller()
export class SettingsController {
  constructor(private db: PrismaService, private settings: SettingsService, private audit: AuditService, private mail: Mailer, private push: PushService, private ai: AiEngine, private files: FileService, private jobs: JobQueue, private assistant: AssistantService) {}
  @Public() @Get('health') async health() { await this.db.$queryRaw`SELECT 1`; return { status: 'ok', app: 'waste-intelligence', version: '1.0.0' }; }
  /** Konfigurasi publik untuk aplikasi. Tidak berisi rahasia. */
  @Public() @Get('config') async config() {
    const s = await this.settings.all();
    return { announcement: s.announcement, registrationOpen: s.registrationOpen, emailEnabled: this.mail.enabled, pushEnabled: this.push.enabled, aiEnabled: this.ai.configured, tileUrl: process.env.TILE_URL ?? 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', tileCredit: process.env.TILE_CREDIT ?? 'OpenStreetMap contributors' };
  }
  @Get('settings') @Perm('settings.manage') async get() {
    return { settings: await this.settings.all(), integrations: [
      { name: 'AI Engine', active: this.ai.configured, detail: this.ai.configured ? 'Terhubung lewat AI_ENGINE_URL' : 'Isi AI_ENGINE_URL dan AI_ENGINE_KEY' },
      { name: 'Asisten bahasa (Gemini)', active: this.assistant.engine === 'gemini', detail: this.assistant.engine === 'gemini' ? 'Memakai GEMINI_API_KEY' : 'Memakai pengenal maksud dan panduan bawaan. Isi GEMINI_API_KEY untuk jawaban lebih luwes' },
      { name: 'Push notification (Firebase)', active: this.push.enabled, detail: this.push.enabled ? 'Aktif' : 'Isi FCM_SERVICE_ACCOUNT. Saat ini notifikasi tampil selama aplikasi terbuka' },
      { name: 'Email', active: this.mail.enabled, detail: this.mail.enabled ? 'Aktif' : 'Isi MAIL_FROM dan RESEND_API_KEY, BREVO_API_KEY, atau SMTP_URL' },
      { name: 'Google Routes', active: !!process.env.GOOGLE_MAPS_API_KEY, detail: process.env.GOOGLE_MAPS_API_KEY ? 'Aktif, memakai data lalu lintas' : 'Memakai OSRM (OpenStreetMap) tanpa data kemacetan' },
      { name: 'Object storage (S3)', active: this.files.engine === 's3', detail: this.files.engine === 's3' ? 'Aktif' : 'Foto tersimpan terenkripsi di database. Isi S3_BUCKET untuk memindahkannya' },
      { name: 'Redis', active: this.jobs.engine === 'bullmq', detail: this.jobs.engine === 'bullmq' ? 'BullMQ aktif' : 'Antrean di dalam proses. Isi REDIS_URL bila server lebih dari satu' },
    ] };
  }
  @Put('settings') @Perm('settings.manage') async set(@Me() me: AuthUser, @Body() d: SettingsDto) { const r = await this.settings.save(d); await this.audit.log(me, 'PENGATURAN_DIUBAH', 'settings', null, d); return r; }
  @Get('roles') @Perm('role.manage') async roles() { return { roles: (await this.db.role.findMany({ include: { permissions: true, _count: { select: { users: true } } } })).map((r) => ({ code: r.code, name: r.name, users: r._count.users, permissions: r.permissions.map((p) => p.permissionCode) })), permissions: PERMISSIONS }; }
  @Put('roles/:code') @Perm('role.manage') async setRole(@Me() me: AuthUser, @Param('code') code: string, @Body() d: RoleDto) {
    if (!(code in ROLE_NAMES) || code === 'SUPER_ADMIN') throw new NotFoundException('Hak akses Super Admin tidak dapat diubah');
    // Hak untuk mengatur hak akses dan organisasi tidak bisa dipindahkan ke peran lain.
    const allowed = d.permissions.filter((p) => !['role.manage', 'org.manage', 'settings.manage', 'region.manage', 'category.manage'].includes(p)), roleCode = code as RoleCode;
    await this.db.$transaction([this.db.rolePermission.deleteMany({ where: { roleCode } }), this.db.rolePermission.createMany({ data: allowed.map((permissionCode) => ({ roleCode, permissionCode })) })]);
    await this.audit.log(me, 'HAK_AKSES_DIUBAH', 'role', code, { permissions: allowed });
    return { code, permissions: allowed };
  }
}
