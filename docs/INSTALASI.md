# Menjalankan di komputer sendiri

## Cara tercepat: Docker

Butuh Docker dengan Docker Compose.

```bash
git clone https://github.com/ikhsann2/waste-intelligence.git
cd waste-intelligence
cp .env.example .env      # isi POSTGRES_PASSWORD, JWT_SECRET, DATA_KEY, AI_ENGINE_KEY
docker compose up -d --build
```

Buat tiap nilai rahasia dengan `openssl rand -hex 32`. Buka http://localhost:3000, lalu masuk dengan `superadmin@wasteintelligence.id`. Bila `SEED_ADMIN_PASSWORD` kosong, kata sandi sementaranya tercetak sekali di `docker compose logs backend`.

## Tanpa Docker

Butuh Node.js 22, Python 3.12, PostgreSQL 16, dan Flutter 3.41.9.

1. **Database.** Buat database kosong, lalu isi `DATABASE_URL`.
2. **Backend**

   ```bash
   cd backend
   npm ci && npm run build
   npx prisma migrate deploy
   node dist/seed.js
   node dist/main.js
   ```

3. **AI Engine.** Unduh dua berkas `.onnx` dari [rilis model-ai](https://github.com/ikhsann2/waste-intelligence/releases/tag/model-ai) ke `ai-engine/classification/model/`.

   ```bash
   cd ai-engine
   pip install -r requirements.txt
   AI_ENGINE_KEY=isi-sama-dengan-backend uvicorn main:app --port 8000
   ```

4. **Aplikasi Flutter**

   ```bash
   cd mobile
   python3 tool/prepare_platforms.py
   flutter pub get
   flutter run --dart-define=API_URL=http://10.0.2.2:3000   # emulator Android
   ```

## Membuat APK

```bash
cd mobile
flutter build apk --release --dart-define=API_URL=https://alamat-server-anda
```

GitHub Actions melakukannya otomatis di setiap push, lengkap dengan pengujian. Alamat server dibaca dari variabel repo `API_URL`.

## Menjalankan pengujian

| Bagian | Perintah |
|---|---|
| Backend | `cd backend && npm test` (memakai `DATABASE_URL` uji, isinya dihapus) |
| AI Engine | `cd ai-engine && pytest` |
| Aplikasi | `cd mobile && flutter analyze && flutter test` |
| Server yang sedang hidup | `SERVER=https://alamat node uji/asap.mjs` |
| Emulator Android | `uji/emulator/jalankan.sh`, dijalankan oleh GitHub Actions |
