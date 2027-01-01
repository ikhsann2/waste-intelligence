import { Injectable, Logger } from '@nestjs/common';
import { createTransport, Transporter } from 'nodemailer';

/** Email lewat Resend atau Brevo (HTTP), atau SMTP. Tanpa konfigurasi, `enabled` bernilai false dan aplikasi memberi tahu pengguna apa adanya. */
@Injectable()
export class Mailer {
  private log = new Logger('Email');
  private smtp?: Transporter = process.env.SMTP_URL ? createTransport(process.env.SMTP_URL) : undefined;
  private from = process.env.MAIL_FROM ?? '';
  get enabled() { return !!this.from && !!(process.env.RESEND_API_KEY || process.env.BREVO_API_KEY || this.smtp); }
  async send(to: string, subject: string, text: string) {
    if (!this.enabled) return false;
    if (process.env.RESEND_API_KEY) return this.http('https://api.resend.com/emails', { authorization: `Bearer ${process.env.RESEND_API_KEY}` }, { from: this.from, to: [to], subject, text });
    if (process.env.BREVO_API_KEY) return this.http('https://api.brevo.com/v3/smtp/email', { 'api-key': process.env.BREVO_API_KEY }, { sender: { email: this.from.match(/<(.+)>/)?.[1] ?? this.from, name: 'Waste Intelligence' }, to: [{ email: to }], subject, textContent: text });
    await this.smtp!.sendMail({ from: this.from, to, subject, text });
    return true;
  }
  private async http(url: string, headers: Record<string, string>, body: object) {
    const r = await fetch(url, { method: 'POST', headers: { 'content-type': 'application/json', ...headers }, body: JSON.stringify(body), signal: AbortSignal.timeout(15_000) });
    if (!r.ok) { this.log.warn(`gagal ${r.status}`); throw new Error(`Email gagal (${r.status})`); }
    return true;
  }
}
