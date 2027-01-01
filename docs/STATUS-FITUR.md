# Status fitur

## Selesai dan diuji

| Bagian | Isi |
|---|---|
| Akun | Daftar, masuk, keluar, ganti dan atur ulang kata sandi, daftar perangkat, undangan pengelola, hapus akun |
| Scan AI | Kamera atau galeri, 4 kategori dengan puluhan jenis, tingkat keyakinan, cara memilah, koreksi pengguna, peringatan B3, sampah campuran |
| Jemput sampah | Formulir dengan peta, foto, perkiraan volume, jadwal, pembatalan, jadwal ulang, penilaian petugas |
| Petugas | Jadwal, tugas, peta, navigasi Google Maps, foto sebelum dan sesudah, timbangan, lapor kendala, bekerja tanpa internet lalu sinkron |
| Pelacakan | Hanya selama tugas dan setelah petugas setuju; berhenti otomatis saat selesai |
| Pengelola | Dashboard, permintaan, peta pemantauan, laporan, petugas, kendaraan, wilayah, bank sampah, pengguna, kebijakan, audit |
| Super Admin | Semua milik pengelola, ditambah organisasi, hak akses, integrasi, dan pengaturan sistem |
| AI pengelola | Rekomendasi petugas, usulan jadwal dan rute, prediksi, pemeriksaan janggal, mutu model |
| Asisten | Menjawab dari panduan dan data sesuai hak pengguna |
| Bank sampah | Harga, jam buka, nasabah, setoran, saldo dari berat timbangan, penarikan, laporan |
| Laporan sampah liar | Foto dan titik lokasi, verifikasi, prioritas, penugasan, penutupan dengan bukti |
| Ekspor | PDF dan Excel |
| Notifikasi | Langsung lewat WebSocket selama aplikasi terbuka, dan kotak notifikasi |

## Sudah dibuat, tetapi belum aktif atau belum pernah diuji dengan layanan asli

Semuanya menunggu kunci dari pemilik layanan. Caranya ada di [INTEGRASI.md](INTEGRASI.md).

- Push notification saat aplikasi tertutup (Firebase)
- Email verifikasi dan lupa kata sandi
- Waktu tempuh dengan data kemacetan (Google Routes)
- Jawaban asisten dari Gemini
- Penyimpanan foto di S3 atau R2

## Belum dibuat atau berbeda dari rencana

| Hal | Keadaan sekarang |
|---|---|
| OTP lewat SMS atau WhatsApp | Belum ada. Verifikasi memakai email |
| Peta Google di dalam aplikasi | Memakai OpenStreetMap, tanpa kunci. Navigasi tetap membuka Google Maps |
| Rive dan Lottie | Animasi dibuat langsung dengan Flutter supaya aplikasi lebih ringan |
| Volume dari foto | Dihitung dari wadah yang dipilih pengguna; foto saja tidak cukup akurat |
| Timbangan digital | Berat diketik petugas, belum tersambung ke alat |
| Tabel `recycling_centers` | Digabung ke `waste_facilities` dengan jenis fasilitas |
| Pencadangan database otomatis | Belum; perintahnya ada di panduan server |
| Aplikasi iOS | Kodenya bisa dipakai, tetapi belum pernah dibangun atau diuji |
| Uji penetrasi pihak luar dan uji beban | Belum dilakukan |
| Uji di HP fisik | Belum; pengujian memakai emulator Android |

## Hasil uji terakhir

| Uji | Hasil |
|---|---|
| Backend, API, database, dan isolasi organisasi | 30 dari 30 lulus |
| AI Engine dengan model asli | lulus semua |
| Analisis kode dan uji tampilan Flutter | lulus |
| Emulator Android, alur penuh | lulus |
| Docker, AI Engine dalam batas memori 512 MB | lulus |
| Celah pustaka, rahasia di kode, pola berbahaya, isi APK | tidak ada temuan, dengan satu pengecualian yang dijelaskan di [KEAMANAN.md](KEAMANAN.md) |

Alur di emulator: daftar, scan lewat kamera, minta jemput lewat peta, kabar penugasan muncul, petugas masuk, navigasi Google Maps terbuka, posisi terkirim, internet diputus, tugas diselesaikan dengan dua foto dan berat, lalu semuanya tersinkron setelah internet kembali.

Hasil setiap perubahan bisa dilihat di tab [Actions](https://github.com/ikhsann2/waste-intelligence/actions).
