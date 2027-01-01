# Memasang di server

Aplikasi terdiri dari tiga layanan: backend (sekaligus dashboard web), AI Engine, dan PostgreSQL. Semuanya jalan di hosting yang menerima Dockerfile. AI Engine diuji dalam batas memori 512 MB.

## Railway

Tidak butuh kartu kredit di masa percobaan.

1. Buat proyek baru dan tambahkan **PostgreSQL**.
2. Tambahkan layanan `waste-intelligence-ai` dari repo ini dengan *Root Directory* `ai-engine`. Isi `AI_ENGINE_KEY` dengan nilai acak minimal 24 karakter dan `PORT=8000`.
3. Tambahkan layanan `waste-intelligence` dari repo yang sama dengan folder akar. Isi:

   | Variabel | Nilai |
   |---|---|
   | `DATABASE_URL` | `${{Postgres.DATABASE_URL}}` |
   | `AI_ENGINE_URL` | `http://${{waste-intelligence-ai.RAILWAY_PRIVATE_DOMAIN}}:8000` |
   | `AI_ENGINE_KEY` | `${{waste-intelligence-ai.AI_ENGINE_KEY}}` |
   | `JWT_SECRET`, `DATA_KEY` | nilai acak, misalnya `${{secret(64, "abcdef0123456789")}}` |
   | `APP_TIMEZONE` | `Asia/Makassar` |
   | `SERVERLESS` | `on` bila fitur *Serverless* dinyalakan |

4. Buat domain publik untuk `waste-intelligence`. AI Engine tidak perlu domain publik.
5. Periksa: `SERVER=https://alamat node uji/asap.mjs`.

## Render

File `render.yaml` sudah siap dipakai lewat **New > Blueprint**. Render meminta kartu kredit untuk layanan Docker, termasuk paket gratis. Databasenya bisa memakai PostgreSQL gratis dari Neon.

## VPS

Jalankan `docker compose up -d --build`, lalu pasang Caddy atau Nginx di depannya supaya memakai HTTPS. Android menolak alamat tanpa HTTPS.

## Setelah server hidup

1. Masuk sebagai Super Admin dan ganti kata sandinya.
2. Isi variabel repo GitHub `API_URL` dengan alamat server, lalu jalankan **Build APK**.
3. Tambahkan kendaraan, petugas, bank sampah, dan fasilitas pengolahan (TPS/TPA).

## Cadangan database

```bash
pg_dump "$DATABASE_URL" -Fc -f cadangan.dump
pg_restore -d "$DATABASE_URL_BARU" cadangan.dump
```

Simpan `DATA_KEY` terpisah dari cadangannya. Tanpa kunci itu foto tidak bisa dibuka. Pencadangan belum berjalan otomatis; aktifkan dari hosting atau jadwalkan perintah di atas.
