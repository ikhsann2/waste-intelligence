import { MINUTE } from './time';

/** Hosting yang menidurkan server saat sepi (SERVERLESS=on) hanya bisa tidur bila tidak ada kueri berkala. Pekerjaan berkala dilewati selama tidak ada pemakai, lalu dijalankan begitu server bangun. */
export const activity = {
  serverless: process.env.SERVERLESS === 'on',
  last: Date.now(),
  touch() { this.last = Date.now(); },
  quiet() { return this.serverless && Date.now() - this.last > 8 * MINUTE; },
};
