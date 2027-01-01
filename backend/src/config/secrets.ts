import { randomBytes } from 'crypto';
import * as fs from 'fs';
import * as path from 'path';

/** Bila kunci tidak diisi lewat environment dan ada penyimpanan tetap, kunci dibuat sekali lalu disimpan di sana, di luar database. */
const dir = process.env.SECRETS_DIR ?? process.env.RAILWAY_VOLUME_MOUNT_PATH;
const names = ['JWT_SECRET', 'DATA_KEY'];
if (dir && names.some((n) => !process.env[n])) {
  const file = path.join(dir, 'waste-intelligence-secrets.json');
  if (!fs.existsSync(file)) fs.writeFileSync(file, JSON.stringify(Object.fromEntries(names.map((n) => [n, randomBytes(48).toString('base64url')]))), { mode: 0o600, flag: 'wx' });
  const saved = JSON.parse(fs.readFileSync(file, 'utf8')) as Record<string, string>;
  for (const n of names) process.env[n] ||= saved[n];
}
