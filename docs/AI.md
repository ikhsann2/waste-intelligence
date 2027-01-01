# AI: cara kerja dan hasil uji

Semua angka di halaman ini berasal dari pengujian model `wi-1.72054449` pada foto yang tidak dipakai melatihnya. Laporan mentahnya ada di `ai-engine/classification/model/laporan.json`.

## Mengenali sampah

1. **YOLOX-tiny** mencari benda di foto.
2. **CLIP ViT-B/32** mengubah foto dan tiap benda menjadi vektor. Modelnya diperkecil ke 8 bit supaya jalan tanpa kartu grafis.
3. **Regresi logistik** yang dilatih untuk proyek ini menentukan jenis sampahnya.
4. Lampu, elektronik, dan bahan kimia dikenali dengan mencocokkan foto ke kalimat acuan, karena belum ada data latih yang cukup.
5. Bila keyakinan di bawah ambang, aplikasi berkata belum pasti dan meminta pengguna memilih sendiri. Ambang ditentukan dari data validasi, bukan data uji.

Koreksi dari pengguna tersimpan bersama fotonya untuk pelatihan berikutnya.

## Ringkasan (5.134 foto uji)

| Ukuran | Hasil |
|---|---|
| Kategori benar (4 kategori) | 95,4% |
| Jenis benda benar | 89,9% |
| Macro-F1 jenis benda | 87,1% |
| Benar saat AI berani menjawab | 91,5% |
| AI memilih "belum pasti" | 3,3% |
| Limbah B3 yang lolos sebagai sampah lain | 6,2% |
| Waktu per foto, 1 inti prosesor GitHub Actions | 54 ms (median) |

## Keterbatasan

- **Tempat baru lebih sulit.** Saat seluruh foto dari satu lokasi pembuangan disembunyikan dari pelatihan, jenis benda yang benar di lokasi itu hanya 58,6%. Di lapangan, hasilnya bisa lebih dekat ke angka ini daripada ke ringkasan di atas.
- **Elektronik dan lampu** dikenali 66,6% dan 76,3%.
- **Bukan sampah.** Foto ruangan ditolak 99,8% dan foto sehari-hari 99,5%, tetapi benda yang belum pernah dilihat masih salah dijawab dengan yakin pada 9,2% foto.
- **Sampah campuran.** Pada gabungan empat foto, 73,7% kategori ditemukan dan 60,4% ditandai campuran.

## Per kategori

| Kategori | Presisi | Recall | F1 | Foto |
|---|---|---|---|---|
| Organik | 95,3% | 93,2% | 94,3% | 591 |
| Anorganik | 97,2% | 97,0% | 97,1% | 3027 |
| Residu | 82,7% | 88,6% | 85,6% | 351 |
| B3 | 93,7% | 91,7% | 92,7% | 324 |

Confusion matrix (baris = sebenarnya, kolom = tebakan):

| | Organik | Anorganik | Residu | B3 |
|---|---|---|---|---|
| **Organik** | 551 | 30 | 9 | 1 |
| **Anorganik** | 18 | 2936 | 55 | 18 |
| **Residu** | 6 | 33 | 311 | 1 |
| **B3** | 3 | 23 | 1 | 297 |

## Pencahayaan

| Kondisi | Benar saat menjawab | Belum pasti |
|---|---|---|
| Normal | 91,5% | 3,3% |
| Redup | 88,7% | 4,5% |
| Sangat gelap | 84,1% | 7,8% |
| Silau | 82,7% | 7,8% |
| Kontras rendah | 89,0% | 4,5% |

## Per jenis benda

| Jenis | Presisi | Recall | F1 | Foto |
|---|---|---|---|---|
| Sisa makanan | 92,3% | 89,9% | 91,0% | 464 |
| Daun | 91,2% | 97,3% | 94,2% | 75 |
| Botol plastik | 84,3% | 85,7% | 85,0% | 175 |
| Kantong plastik | 88,5% | 87,1% | 87,8% | 124 |
| Kemasan plastik | 87,1% | 83,8% | 85,4% | 210 |
| Styrofoam | 64,8% | 81,4% | 72,2% | 86 |
| Kertas | 90,8% | 93,4% | 92,1% | 287 |
| Gelas kertas | 81,4% | 81,4% | 81,4% | 97 |
| Karton minuman | 94,4% | 83,6% | 88,7% | 61 |
| Kardus | 95,0% | 90,8% | 92,9% | 675 |
| Kaleng | 89,4% | 87,2% | 88,3% | 397 |
| Logam | 53,6% | 73,8% | 62,1% | 61 |
| Kaca | 94,5% | 91,7% | 93,0% | 708 |
| Tekstil | 99,1% | 97,0% | 98,0% | 329 |
| Tisu kotor | 64,4% | 88,4% | 74,5% | 43 |
| Popok | 95,9% | 100,0% | 97,9% | 47 |
| Keramik | 93,6% | 88,0% | 90,7% | 50 |
| Puing | 81,5% | 78,6% | 80,0% | 28 |
| Baterai | 98,2% | 94,1% | 96,1% | 118 |
| Obat | 98,2% | 88,5% | 93,1% | 61 |
| Limbah medis | 82,6% | 89,4% | 85,9% | 85 |
| Aerosol | 80,0% | 93,3% | 86,2% | 60 |

## Dataset

| Sumber | Lisensi | Dipakai untuk |
|---|---|---|
| TrashBusters/combined | MIT | latih dan uji |
| RealWaste (UCI 908) | CC BY 4.0 | latih, uji, dan uji lokasi baru |
| omasteam/waste-garbage-management-dataset | MIT | baterai, pakaian, sepatu |
| viola77data/recycling-dataset | Apache-2.0 | tisu |
| imagenette, flickr8k, MIT Indoor Scenes | lihat halaman datasetnya | contoh bukan sampah |
| 4w4kt/waste-dataset-image | tidak dinyatakan | hanya uji lampu dan elektronik |

Foto yang hampir kembar antara data latih dan uji dibuang lebih dulu. Untuk melatih ulang, jalankan alur **Latih model AI** di GitHub Actions.

## AI lainnya

| Fitur | Cara kerja | Batasan |
|---|---|---|
| Perkiraan volume | ukuran dan jumlah wadah yang dipilih pengguna, lalu massa jenis per kategori | selalu berupa rentang; foto saja tidak cukup untuk mengukur volume |
| Jadwal dan rute | OR-Tools dengan kapasitas, jam kerja, prioritas, dan waktu tempuh jalan dari OSRM | bila layanan rute mati, hasilnya ditandai memakai jarak garis lurus |
| Prediksi volume | regresi ridge dibandingkan dengan pola musiman sederhana; yang lebih tepat dipakai | menolak memprediksi bila riwayat belum cukup |
| Pemeriksaan janggal | aturan untuk tugas macet, selisih volume, dan permintaan ganda | hanya tanda untuk diperiksa, bukan tuduhan |
| Asisten | pengenal maksud yang memanggil API sesuai hak pengguna; Gemini opsional | hanya menjawab topik aplikasi |
