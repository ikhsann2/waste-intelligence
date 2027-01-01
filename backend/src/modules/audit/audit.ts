import { Controller, Get, Injectable, Query } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { Prisma } from '@prisma/client';
import { AuthUser, Me, orgScope, Perm } from '../../common/auth';
import { PAGE, paged, PageQuery } from '../../common/dto';
import { PrismaService } from '../../common/prisma.service';

@Injectable()
export class AuditService {
  constructor(private db: PrismaService) {}
  log(me: { id: string; name?: string; email?: string; orgId?: string | null } | null, action: string, entity: string, entityId?: string | null, detail?: object, orgId?: string | null) {
    return this.db.auditLog.create({ data: { userId: me?.id, actor: me?.name ?? me?.email, orgId: orgId ?? me?.orgId, action, entity, entityId, detail: detail as Prisma.InputJsonValue } });
  }
  security(kind: string, userId?: string | null, detail?: string) { return this.db.securityEvent.create({ data: { kind, userId, detail: detail?.slice(0, 300) } }); }
  /** Dicatat bila seseorang membuka foto atau lokasi milik orang lain. */
  access(me: AuthUser, ownerId: string, resource: string, refId: string) { return me.id === ownerId ? null : this.db.accessLog.create({ data: { userId: me.id, resource, refId } }); }
}

@ApiTags('Audit') @Controller('audit')
export class AuditController {
  constructor(private db: PrismaService) {}
  @Get() @Perm('audit.view') list(@Me() me: AuthUser, @Query() q: PageQuery) {
    const where: Prisma.AuditLogWhereInput = { orgId: orgScope(me, q.orgId), ...(q.q && { OR: [{ action: { contains: q.q, mode: 'insensitive' } }, { actor: { contains: q.q, mode: 'insensitive' } }] }) };
    return paged(this.db.auditLog.findMany({ where, orderBy: { at: 'desc' }, take: PAGE, skip: (q.page - 1) * PAGE }), this.db.auditLog.count({ where }), q.page);
  }
  @Get('security') @Perm('settings.manage') security(@Query() q: PageQuery) {
    return paged(this.db.securityEvent.findMany({ orderBy: { at: 'desc' }, take: PAGE, skip: (q.page - 1) * PAGE }), this.db.securityEvent.count(), q.page);
  }
}
