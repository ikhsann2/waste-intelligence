import { OnGatewayConnection, WebSocketGateway, WebSocketServer } from '@nestjs/websockets';
import { Server, Socket } from 'socket.io';
import { SessionReader } from '../common/auth';

@WebSocketGateway({ cors: { origin: process.env.CORS_ORIGIN?.split(',') ?? false } })
export class RealtimeGateway implements OnGatewayConnection {
  @WebSocketServer() server: Server;
  constructor(private sessions: SessionReader) {}
  async handleConnection(socket: Socket) {
    try {
      const u = await this.sessions.read(String(socket.handshake.auth?.token ?? ''));
      await socket.join([`user:${u.id}`, `session:${u.sessionId}`]);
      if (u.permissions.includes('pickup.view')) await socket.join(u.role === 'SUPER_ADMIN' ? 'all' : u.orgIds.map((o) => `org:${o}`));
      socket.emit('ready');
      // Token akses berumur 15 menit; klien menyambung ulang dengan token baru.
      setTimeout(() => socket.disconnect(true), 15 * 60_000).unref();
    } catch { socket.disconnect(true); }
  }
  toOrg(orgId: string, event: string, data: unknown) { this.server?.to([`org:${orgId}`, 'all']).emit(event, data); }
  toUser(userId: string, event: string, data: unknown) { this.server?.to(`user:${userId}`).emit(event, data); }
  dropUser(userId: string) { this.server?.in(`user:${userId}`).disconnectSockets(true); }
}
