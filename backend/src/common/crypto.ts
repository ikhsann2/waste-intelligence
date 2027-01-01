import { createCipheriv, createDecipheriv, createHash, createHmac, hkdfSync, randomBytes, randomInt, timingSafeEqual } from 'crypto';

function secret(name: string): string {
  const v = process.env[name];
  if (!v || v.length < 32) throw new Error(`${name} wajib diisi, minimal 32 karakter acak`);
  return v;
}
const derive = (name: string, purpose: string) => Buffer.from(hkdfSync('sha256', secret(name), 'waste-intelligence', purpose, 32));

/** AES-256-GCM: [iv 12][tag 16][isi] */
export function encrypt(data: Buffer): Buffer {
  const iv = randomBytes(12), c = createCipheriv('aes-256-gcm', derive('DATA_KEY', 'data'), iv, { authTagLength: 16 });
  const body = Buffer.concat([c.update(data), c.final()]);
  return Buffer.concat([iv, c.getAuthTag(), body]);
}
export function decrypt(blob: Uint8Array): Buffer {
  const b = Buffer.from(blob), d = createDecipheriv('aes-256-gcm', derive('DATA_KEY', 'data'), b.subarray(0, 12), { authTagLength: 16 });
  d.setAuthTag(b.subarray(12, 28));
  return Buffer.concat([d.update(b.subarray(28)), d.final()]);
}
export const sha256 = (s: string | Buffer) => createHash('sha256').update(s).digest('hex');
export const mac = (purpose: string, s: string) => createHmac('sha256', derive('JWT_SECRET', purpose)).update(s).digest('base64url');
export const randomToken = (n = 32) => randomBytes(n).toString('base64url');
export const safeEqual = (a: string, b: string) => {
  const x = Buffer.from(a), y = Buffer.from(b);
  return x.length === y.length && timingSafeEqual(x, y);
};
/** Tanpa huruf dan angka yang mirip (0/O, 1/I/L), agar mudah dibacakan. */
const ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
export const readableCode = (n = 8) => Array.from({ length: n }, () => ALPHABET[randomInt(ALPHABET.length)]).join('');
export const otp = () => String(randomInt(1_000_000)).padStart(6, '0');
