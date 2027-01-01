# Integrasi yang butuh kunci

Aplikasi berjalan tanpa semua ini. Kunci hanya diisi di pengaturan hosting, tidak pernah di repo. Menu **Integrasi** milik Super Admin menampilkan mana yang aktif.

| Integrasi | Variabel | Tanpa kunci |
|---|---|---|
| Push notification (Firebase) | `FCM_SERVICE_ACCOUNT` di server dan empat variabel repo `FIREBASE_*` | Kabar muncul selama aplikasi terbuka dan tersimpan di kotak notifikasi |
| Email verifikasi dan lupa kata sandi | `MAIL_FROM` dan salah satu dari `RESEND_API_KEY`, `BREVO_API_KEY`, `SMTP_URL` | Kata sandi disetel ulang oleh pengelola |
| Google Routes | `GOOGLE_MAPS_API_KEY` | Rute jalan dari OSRM tanpa data kemacetan |
| Asisten Gemini | `GEMINI_API_KEY` | Asisten bawaan menjawab dari data dan panduan |
| Penyimpanan objek (S3, R2, MinIO) | `S3_*` | Foto tersimpan terenkripsi di database |
| Redis | `REDIS_URL` | Antrean di dalam proses, cukup untuk satu server |

## Google Maps

Peta di aplikasi memakai OpenStreetMap karena tidak butuh kunci maupun kartu kredit. Tombol **Navigasi** membuka Google Maps dengan tujuan yang sudah terisi.

Untuk waktu tempuh dengan data kemacetan: buat proyek di Google Cloud, aktifkan **Routes API**, buat kunci yang dibatasi ke Routes API, lalu isi `GOOGLE_MAPS_API_KEY` di server.

Untuk pemakaian besar, ganti `TILE_URL` ke penyedia ubin berbayar atau server sendiri, karena server ubin OpenStreetMap ditujukan untuk pemakaian ringan. `OSRM_URL` juga sebaiknya diganti ke server sendiri.

## Push notification

1. Buat proyek di Firebase dan tambahkan aplikasi Android `id.wasteintelligence.waste_intelligence`.
2. Di GitHub, buka Settings > Secrets and variables > Actions > Variables. Isi `FIREBASE_APP_ID`, `FIREBASE_API_KEY`, `FIREBASE_SENDER_ID`, dan `FIREBASE_PROJECT_ID`.
3. Di Firebase, buka Service accounts dan buat private key. Isi JSON-nya dalam satu baris ke `FCM_SERVICE_ACCOUNT` di server.
4. Jalankan ulang alur **Build APK**.

Push belum pernah diuji dengan proyek Firebase sungguhan.

## Kunci tanda tangan APK

Android hanya menerima pembaruan bila kuncinya sama. Kunci dibuat otomatis dan disimpan di cache GitHub Actions, yang bisa terhapus bila lama tidak dipakai. Sebelum dipakai banyak orang, isi secret repo `SIGNING_PASSWORD` dengan minimal 20 karakter acak. Setelah itu kuncinya disimpan terenkripsi di halaman rilis dan tidak bisa hilang bersama cache.
