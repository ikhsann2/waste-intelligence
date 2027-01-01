// Uji asap: memindai foto asli lewat backend dan AI Engine yang sedang berjalan. Pemakaian: SERVER=https://... node uji/asap.mjs
import fs from 'fs';
const B = process.env.SERVER ?? 'http://localhost:3000', n = Date.now().toString().slice(-8), J = { 'content-type': 'application/json' };
const json = async (r) => { const j = await r.json(); if (!r.ok) throw new Error(`${r.status} ${JSON.stringify(j)}`); return j; };
const t = (await json(await fetch(`${B}/api/auth/register`, { method: 'POST', headers: J, body: JSON.stringify({ fullName: 'Uji Asap', phone: `0813${n}`, email: `asap${n}@uji.id`, password: `uji-asap-${n}`, address: 'Jalan Uji Asap', villageId: '73.71.01.1001', acceptPrivacy: true }) }))).accessToken, auth = { authorization: `Bearer ${t}` };
for (const [f, want] of [['botol', 'ANORGANIK'], ['makanan', 'ORGANIK'], ['residu', 'RESIDU'], ['kardus', 'ANORGANIK']]) {
  const b = new FormData(); b.append('file', new Blob([fs.readFileSync(new URL(`../ai-engine/tests/foto/contoh-${f}.jpg`, import.meta.url))], { type: 'image/jpeg' }), 'a.jpg');
  const s = Date.now(), r = await json(await fetch(`${B}/api/waste/classify`, { method: 'POST', headers: auth, body: b })); console.log(f, '->', r.item?.name, r.category?.code, Math.round(r.confidence * 100) + '%', Date.now() - s, 'ms');
  if (r.category?.code !== want) throw new Error(`${f}: seharusnya ${want}`);
  if (!(await fetch(B + r.imageUrl)).ok) throw new Error('foto tidak bisa dibuka');
}
await json(await fetch(`${B}/api/users/me/delete`, { method: 'POST', headers: { ...J, ...auth }, body: JSON.stringify({ password: `uji-asap-${n}` }) })); console.log('OK, akun uji dihapus');
