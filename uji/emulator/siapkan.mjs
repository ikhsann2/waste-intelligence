// Menyiapkan data lewat API sungguhan, seperti yang dilakukan pengelola. Pemakaian: node siapkan.mjs awal|tugaskan|laporan
const B = process.env.SERVER ?? 'http://localhost:3000', P = 'kata-sandi-uji-1';
const call = async (m, p, t, b) => { const r = await fetch(`${B}/api${p}`, { method: m, headers: { 'content-type': 'application/json', ...(t && { authorization: `Bearer ${t}` }) }, body: b && JSON.stringify(b) }); const j = await r.json().catch(() => null); if (!r.ok) throw new Error(`${m} ${p}: ${r.status} ${JSON.stringify(j)}`); return j; };
const login = async (email, password = P) => (await call('POST', '/auth/login', null, { email, password })).accessToken;
const day = (n = 0) => new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Makassar' }).format(new Date(Date.now() + n * 864e5));
const mode = process.argv[2];
if (mode === 'awal') {
  const root = await login('superadmin@wasteintelligence.id', process.env.SEED_ADMIN_PASSWORD), org = (await call('GET', '/organizations', root))[0].id;
  const i = await call('POST', '/invitations', root, { email: 'admin@uji.id', role: 'ADMIN', orgId: org }); await call('POST', '/auth/invitation/accept', null, { email: 'admin@uji.id', code: i.code, fullName: 'Admin Uji', password: P });
  const a = await login('admin@uji.id'), v = await call('POST', '/vehicles', a, { name: 'Gerobak Motor 1', plate: 'DD 1234 WI', capacityLiters: 1000, capacityKg: 400 });
  const e = await call('POST', '/employees', a, { fullName: 'Petugas Uji', phone: '082100000001', email: 'petugas@uji.id', position: 'Petugas pengangkut', vehicleId: v.id, shifts: [1, 2, 3, 4, 5, 6, 7].map((weekday) => ({ weekday, start: '00:00', end: '23:59' })) });
  await call('POST', '/auth/password', await login('petugas@uji.id', e.temporaryPassword), { currentPassword: e.temporaryPassword, newPassword: P });
  const b = await call('POST', '/banks', a, { name: 'Bank Sampah Uji', address: 'Jalan Bank Sampah 1', lat: -5.1502, lng: 119.4121, hours: [1, 2, 3, 4, 5, 6, 7].map((d) => ({ day: d, open: '08:00', close: '16:00' })) }); await call('PUT', `/banks/${b.id}/prices`, a, { itemCode: 'botol_plastik', pricePerKg: 3000 });
  console.log('siap');
}
if (mode === 'tugaskan') {
  const a = await login('admin@uji.id'), p = (await call('GET', '/pickups?status=MENUNGGU&page=1', a)).items[0], r = (await call('GET', `/pickups/${p.id}/recommendations`, a))[0];
  await call('POST', `/pickups/${p.id}/assign`, a, { employeeId: r.employeeId, date: day(), time: '23:30' }); console.log(p.code);
}
if (mode === 'periksa') {
  const a = await login('admin@uji.id'), p = (await call('GET', '/pickups?status=SELESAI&page=1', a)).items[0]; if (!p) throw new Error('Tugas belum selesai di server');
  const d = await call('GET', `/pickups/${p.id}`, a), k = d.images.map((i) => i.kind).sort().join(); if (k !== 'SEBELUM,SESUDAH' && !k.includes('SEBELUM,SESUDAH')) throw new Error(`Foto bukti kurang: ${k}`); if (d.actualKg !== 7.5) throw new Error(`Berat salah: ${d.actualKg}`); if ((await call('GET', '/maps/active-workers', a)).length) throw new Error('Pelacakan tidak berhenti');
  console.log('OK di server:', d.code, d.timeline.map((t) => t.status).join(' > '));
}
if (mode === 'posisi') { const a = await login('admin@uji.id'); for (let i = 0; i < 20; i++) { const w = await call('GET', '/maps/active-workers', a); if (w.length) { console.log('OK posisi petugas diterima:', w[0].lat.toFixed(3), w[0].lng.toFixed(3)); process.exit(0); } await new Promise((r) => setTimeout(r, 3000)); } throw new Error('Posisi petugas tidak sampai'); }
