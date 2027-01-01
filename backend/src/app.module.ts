import { Injectable, Module } from '@nestjs/common';
import { APP_GUARD } from '@nestjs/core';
import { JwtModule } from '@nestjs/jwt';
import { ScheduleModule } from '@nestjs/schedule';
import { ThrottlerGuard, ThrottlerModule } from '@nestjs/throttler';
import { AuthGuard, SessionReader } from './common/auth';
import { sha256 } from './common/crypto';
import { PrismaService } from './common/prisma.service';
import { JobQueue } from './common/queue';
import { AiController } from './modules/ai/ai';
import { AssistantService } from './modules/ai/assistant';
import { AiEngine } from './modules/ai/engine';
import { AnalyticsController } from './modules/analytics/analytics';
import { AnalyticsService } from './modules/analytics/analytics.service';
import { AuditController, AuditService } from './modules/audit/audit';
import { AuthController, AuthService } from './modules/auth/auth';
import { BanksController } from './modules/banks/banks';
import { EmployeesController } from './modules/employees/employees';
import { FileController, FileService } from './modules/files/files';
import { MapsController } from './modules/maps/maps';
import { RoutingService } from './modules/maps/routing';
import { Mailer } from './modules/notifications/mailer';
import { NotificationController, NotificationService } from './modules/notifications/notifications';
import { PushService } from './modules/notifications/push';
import { OrganizationsController } from './modules/organizations/organizations';
import { PickupsController } from './modules/pickups/pickups';
import { PickupService } from './modules/pickups/pickups.service';
import { ReportsController } from './modules/reports/reports';
import { MaintenanceJob, SettingsController, SettingsService } from './modules/settings/settings';
import { UsersController } from './modules/users/users';
import { WasteController, WasteService } from './modules/waste/waste';
import { RealtimeGateway } from './websocket/realtime.gateway';

/** Satu kantor sering berbagi satu IP, jadi batas dihitung per sesi. Jalur tanpa login tetap per IP. */
@Injectable()
class SessionThrottlerGuard extends ThrottlerGuard {
  protected async getTracker(req: { ip: string; path: string; headers: Record<string, string | undefined> }) {
    const a = req.headers.authorization;
    return a && !/\/auth\/(login|refresh|register|forgot|reset|invitation)/i.test(req.path) ? sha256(a) : req.ip;
  }
}

@Module({
  imports: [
    JwtModule.registerAsync({ useFactory: () => {
      const secret = process.env.JWT_SECRET;
      if (!secret || secret.length < 32) throw new Error('JWT_SECRET wajib diisi, minimal 32 karakter acak');
      return { secret };
    } }),
    ScheduleModule.forRoot(), ThrottlerModule.forRoot([{ ttl: 60_000, limit: 300 }]),
  ],
  controllers: [SettingsController, AuthController, UsersController, OrganizationsController, FileController, WasteController, PickupsController, ReportsController, EmployeesController, MapsController, BanksController, NotificationController, AnalyticsController, AiController, AuditController],
  providers: [
    PrismaService, SessionReader, JobQueue, AuditService, Mailer, PushService, RealtimeGateway, NotificationService, AuthService, FileService, AiEngine, WasteService, PickupService, RoutingService, AnalyticsService, AssistantService, SettingsService, MaintenanceJob,
    { provide: APP_GUARD, useClass: SessionThrottlerGuard }, { provide: APP_GUARD, useClass: AuthGuard },
  ],
})
export class AppModule {}
