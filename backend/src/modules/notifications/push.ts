import { Injectable, Logger } from '@nestjs/common';
import { createSign } from 'crypto';
import { PrismaService } from '../../common/prisma.service';

/** Firebase Cloud Messaging HTTP v1. Aktif bila FCM_SERVICE_ACCOUNT (isi JSON akun layanan) diisi. */
@Injectable()
export class PushService {
  private log = new Logger('Push');
  private account?: { client_email: string; private_key: string; project_id: string };
  private token?: { value: string; until: number };
  constructor(private db: PrismaService) {
    try { if (process.env.FCM_SERVICE_ACCOUNT) this.account = JSON.parse(process.env.FCM_SERVICE_ACCOUNT); } catch { this.log.error('FCM_SERVICE_ACCOUNT bukan JSON yang benar'); }
  }
  get enabled() { return !!this.account; }
  private async access() {
    if (this.token && this.token.until > Date.now()) return this.token.value;
    const a = this.account!, now = Math.floor(Date.now() / 1000), b64 = (o: object) => Buffer.from(JSON.stringify(o)).toString('base64url');
    const head = `${b64({ alg: 'RS256', typ: 'JWT' })}.${b64({ iss: a.client_email, scope: 'https://www.googleapis.com/auth/firebase.messaging', aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600 })}`;
    const assertion = `${head}.${createSign('RSA-SHA256').update(head).sign(a.private_key, 'base64url')}`;
    const r = await fetch('https://oauth2.googleapis.com/token', { method: 'POST', body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion }), signal: AbortSignal.timeout(15_000) });
    if (!r.ok) throw new Error(`Token FCM gagal (${r.status})`);
    const j = (await r.json()) as { access_token: string; expires_in: number };
    this.token = { value: j.access_token, until: Date.now() + (j.expires_in - 120) * 1000 };
    return this.token.value;
  }
  async send(userId: string, title: string, body: string, data: Record<string, string>) {
    if (!this.account) return;
    const devices = await this.db.deviceToken.findMany({ where: { userId } });
    if (!devices.length) return;
    const auth = await this.access();
    for (const d of devices) {
      const r = await fetch(`https://fcm.googleapis.com/v1/projects/${this.account.project_id}/messages:send`, {
        method: 'POST', headers: { authorization: `Bearer ${auth}`, 'content-type': 'application/json' }, signal: AbortSignal.timeout(15_000),
        body: JSON.stringify({ message: { token: d.token, notification: { title, body }, data, android: { priority: 'high', notification: { channel_id: 'tugas' } } } }),
      });
      if (r.status === 404 || r.status === 400) await this.db.deviceToken.deleteMany({ where: { token: d.token } });
      else if (!r.ok) throw new Error(`FCM ${r.status}`);
    }
  }
}
