import { Body, Controller, Delete, Get, Injectable, Param, ParseUUIDPipe, Patch, Post, Query } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { IsBoolean, IsIn, IsOptional, IsString, IsUUID, MaxLength, MinLength } from 'class-validator';
import { AuthUser, Me, orgScope, Perm } from '../../common/auth';
import { PAGE, paged, PageQuery } from '../../common/dto';
import { Permission } from '../../common/permissions';
import { PrismaService } from '../../common/prisma.service';
import { JobQueue } from '../../common/queue';
import { RealtimeGateway } from '../../websocket/realtime.gateway';
import { AuditService } from '../audit/audit';
import { Mailer } from './mailer';
import { PushService } from './push';

export interface Note { title: string; body: string; kind: string; refId?: string; dedupe?: string }

@Injectable()
export class NotificationService {
  constructor(private db: PrismaService, private rt: RealtimeGateway, private jobs: JobQueue, private push: PushService, private mail: Mailer) {
    jobs.on('notify', async (j: { userId: string; n: Note }) => {
      const u = await db.user.findUnique({ where: { id: j.userId }, include: { preferences: true } });
      if (!u?.active) return;
      if (u.preferences?.push ?? true) await push.send(u.id, j.n.title, j.n.body, { kind: j.n.kind, refId: j.n.refId ?? '' });
      if (u.preferences?.email && u.emailVerifiedAt) await mail.send(u.email, j.n.title, j.n.body);
    });
  }
  async send(userIds: string[], n: Note) {
    for (const userId of new Set(userIds)) {
      const r = await this.db.notification.createMany({ data: [{ userId, title: n.title, body: n.body, kind: n.kind, refId: n.refId, dedupeKey: n.dedupe ? `${n.dedupe}:${userId}` : null }], skipDuplicates: true });
      if (!r.count) continue;
      this.rt.toUser(userId, 'notification', { title: n.title, body: n.body, kind: n.kind, refId: n.refId });
      if (this.push.enabled || this.mail.enabled) await this.jobs.add('notify', { userId, n });
    }
  }
  /** Pengelola organisasi ini yang memegang izin tertentu, termasuk organisasi induknya. */
  async staff(orgId: string, permission: Permission) {
    const org = await this.db.organization.findUnique({ where: { id: orgId } });
    return (await this.db.user.findMany({
      where: { active: true, deletedAt: null, membership: { orgId: { in: [orgId, ...(org?.parentId ? [org.parentId] : [])] } }, role: { role: { permissions: { some: { permissionCode: permission } } } } }, select: { id: true },
    })).map((u) => u.id);
  }
}

class DeviceDto { @IsString() @MaxLength(400) token: string; @IsIn(['android', 'ios', 'web']) platform: string; }
class PrefDto { @IsOptional() @IsBoolean() push?: boolean; @IsOptional() @IsBoolean() email?: boolean; }
class BroadcastDto {
  @IsString() @MinLength(3) @MaxLength(80) title: string;
  @IsString() @MinLength(3) @MaxLength(400) body: string;
  @IsIn(['CITIZEN', 'WORKER', 'ALL']) audience: 'CITIZEN' | 'WORKER' | 'ALL';
  @IsOptional() @IsUUID() orgId?: string;
}

@ApiTags('Notifikasi') @Controller('notifications')
export class NotificationController {
  constructor(private db: PrismaService, private svc: NotificationService, private audit: AuditService) {}
  @Get() async list(@Me() me: AuthUser, @Query() q: PageQuery) {
    const where = { userId: me.id };
    return { ...(await paged(this.db.notification.findMany({ where, orderBy: { createdAt: 'desc' }, take: PAGE, skip: (q.page - 1) * PAGE }), this.db.notification.count({ where }), q.page)), unread: await this.db.notification.count({ where: { ...where, readAt: null } }) };
  }
  @Patch('read-all') readAll(@Me() me: AuthUser) { return this.db.notification.updateMany({ where: { userId: me.id, readAt: null }, data: { readAt: new Date() } }); }
  @Patch(':id/read') read(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) { return this.db.notification.updateMany({ where: { id, userId: me.id }, data: { readAt: new Date() } }); }
  @Get('preferences') async prefs(@Me() me: AuthUser) { return (await this.db.notificationPreference.findUnique({ where: { userId: me.id } })) ?? { push: true, email: false }; }
  @Patch('preferences') setPrefs(@Me() me: AuthUser, @Body() d: PrefDto) { return this.db.notificationPreference.upsert({ where: { userId: me.id }, create: { userId: me.id, ...d }, update: d }); }
  @Post('devices') async device(@Me() me: AuthUser, @Body() d: DeviceDto) {
    const data = { userId: me.id, sessionId: me.sessionId, platform: d.platform };
    await this.db.deviceToken.upsert({ where: { token: d.token }, create: { token: d.token, ...data }, update: data });
    return { ok: true };
  }
  @Delete('devices/:token') async forget(@Me() me: AuthUser, @Param('token') token: string) { await this.db.deviceToken.deleteMany({ where: { token, userId: me.id } }); return { ok: true }; }
  @Post('broadcast') @Perm('notify.send') async broadcast(@Me() me: AuthUser, @Body() d: BroadcastDto) {
    const users = await this.db.user.findMany({ where: { active: true, deletedAt: null, role: { roleCode: d.audience === 'ALL' ? { in: ['CITIZEN', 'WORKER'] } : d.audience }, membership: { orgId: orgScope(me, d.orgId) } }, select: { id: true }, take: 20_000 });
    await this.svc.send(users.map((u) => u.id), { title: d.title, body: d.body, kind: 'PENGUMUMAN' });
    await this.audit.log(me, 'PENGUMUMAN_DIKIRIM', 'notification', null, { audience: d.audience, recipients: users.length }, d.orgId);
    return { recipients: users.length };
  }
}
