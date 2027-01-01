import { CATEGORIES, ITEMS } from '../waste/waste-data';

export interface Article { id: string; title: string; text: string }
const catName = Object.fromEntries(CATEGORIES.map((c) => [c.code, c.name]));
export const ARTICLES: Article[] = [
  { id: 'pilah', title: 'Cara memilah sampah dari rumah', text: 'Siapkan empat wadah: organik (sisa makanan, daun), anorganik (plastik, kertas, logam, kaca), residu (tisu, popok), dan B3 (baterai, lampu, elektronik, obat). Kosongkan dan keringkan sampah anorganik sebelum disimpan. B3 selalu dipisah.' },
  { id: 'plastik', title: 'Memilah sampah plastik', text: 'Pisahkan botol dan gelas plastik dari kantong dan saset. Kosongkan isinya, bilas, lepas label dan tutup, keringkan, lalu remas supaya ringkas. Botol PET bening paling mudah diterima bank sampah. Plastik yang kotor berminyak masuk residu.' },
  { id: 'kompos', title: 'Membuat kompos di rumah', text: 'Campur satu bagian sampah hijau (sisa sayur, buah) dengan dua sampai tiga bagian bahan cokelat (daun kering, kardus sobek). Jaga lembap seperti spons yang diperas, aduk seminggu sekali. Kompos jadi dalam sekitar satu sampai tiga bulan. Hindari daging dan minyak karena mengundang hama.' },
  { id: 'b3', title: 'Membuang limbah B3', text: 'Baterai, lampu, elektronik, obat, cat, dan pestisida tidak boleh dibuang bersama sampah biasa. Simpan terpisah di wadah kering dan tertutup, lalu ajukan jemput sampah dengan layanan khusus atau bawa ke tempat penerima B3.' },
  { id: 'bakar', title: 'Membakar sampah', text: 'Jangan membakar sampah. Asap plastik mengandung zat beracun seperti dioksin yang berbahaya untuk paru-paru. Undang-Undang Nomor 18 Tahun 2008 juga melarang membakar sampah yang tidak sesuai persyaratan teknis.' },
  { id: 'jemput', title: 'Cara meminta jemput sampah', text: 'Buka menu Jemput, pilih jenis layanan, lampirkan foto bila ada, pilih wadah untuk memperkirakan volume, tentukan titik di peta, lalu pilih tanggal dan jam. Pengelola akan menyetujui dan menugaskan petugas. Anda mendapat notifikasi di setiap tahap.' },
  { id: 'lapor', title: 'Melaporkan sampah liar', text: 'Buka menu Lapor di beranda, ambil foto, tandai lokasinya di peta, pilih jenis masalah, lalu kirim. Pengelola memverifikasi laporan, menugaskan petugas, dan menutupnya dengan foto bukti.' },
  { id: 'bank', title: 'Menabung di bank sampah', text: 'Buka Bank Sampah, pilih yang terdekat, lihat jenis yang diterima dan harganya, lalu ajukan setoran. Nilai rupiah dihitung dari berat timbangan di tempat, bukan dari perkiraan. Saldo bisa ditarik di bank sampah tersebut.' },
  { id: 'ecoenzyme', title: 'Membuat eco-enzyme', text: 'Campur gula merah, kulit buah, dan air dengan perbandingan 1:3:10 dalam wadah plastik. Buka tutupnya sebentar setiap hari pada bulan pertama untuk membuang gas. Saring setelah tiga bulan. Bisa dipakai sebagai cairan pembersih.' },
  ...ITEMS.map(([code, name, cat, recyclable, sorting, handling, education]) => ({ id: code, title: name, text: `${name} termasuk ${cat === 'B3' ? catName[cat] : `sampah ${catName[cat].toLowerCase()}`}. ${sorting} ${handling} Potensi daur ulang: ${recyclable.toLowerCase()}. ${education}` })),
];

const STOP = new Set('yang di ke dari dan atau apakah apa bagaimana cara gimana boleh bisa saya aku kami kita untuk dengan pada itu ini adalah ada tidak bersama kah ya dong mau ingin harus sampah dibuang buang membuang biasa tolong'.split(' '));
/** Pemotong imbuhan sederhana: cukup untuk menyamakan "memilah", "dipilah", dan "pilah". */
const stem = (w: string) => w.replace(/(nya|kan|an|lah|kah)$/, '').replace(/^(meng|meny|mem|men|me|ber|ter|di|pe|pem|pen)(?=\w{3})/, '');
const words = (s: string) => s.toLowerCase().replace(/[^a-z0-9\s-]/g, ' ').split(/\s+/).filter((w) => w.length > 2 && !STOP.has(w)).map(stem);
const docs = ARTICLES.map((a) => ({ a, t: [...words(a.title), ...words(a.title), ...words(a.title), ...words(a.text)] })), avg = docs.reduce((x, d) => x + d.t.length, 0) / docs.length, df = new Map<string, number>();
for (const d of docs) for (const w of new Set(d.t)) df.set(w, (df.get(w) ?? 0) + 1);
/** Pencarian BM25 di panduan. */
export function searchKnowledge(q: string, k = 3): (Article & { score: number })[] {
  const qs = [...new Set(words(q))];
  return docs.map(({ a, t }) => ({ ...a, score: qs.reduce((s, w) => { const f = t.filter((x) => x === w).length; return f ? s + Math.log(1 + (docs.length - df.get(w)! + 0.5) / (df.get(w)! + 0.5)) * ((f * 2.2) / (f + 1.2 * (0.25 + (0.75 * t.length) / avg))) : s; }, 0) })).filter((x) => x.score > 1.2).sort((a, b) => b.score - a.score).slice(0, k);
}
