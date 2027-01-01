<p align="center"><img src="brand/logo-mendatar.svg" alt="Waste Intelligence" width="420"></p>

<h3 align="center">Foto sampahnya, AI mengenali jenisnya, petugas menjemputnya.</h3>

<p align="center">
  <a href="https://github.com/ikhsann2/waste-intelligence/releases/latest"><img alt="Unduh APK" src="https://img.shields.io/badge/Unduh-APK%20Android-2E9D63?style=for-the-badge&logo=android&logoColor=white"></a>
  <a href="https://github.com/ikhsann2/waste-intelligence/actions/workflows/build.yml"><img alt="Build" src="https://img.shields.io/github/actions/workflow/status/ikhsann2/waste-intelligence/build.yml?style=for-the-badge&label=Uji%20otomatis"></a>
</p>

Waste Intelligence menghubungkan warga, petugas angkut, dan pengelola sampah dalam satu aplikasi. Warga tahu sampahnya harus dipilah ke mana dan kapan dijemput. Petugas tahu rute dan isi muatannya. Pengelola melihat semuanya di peta dan grafik.

<p align="center"><img src="docs/gambar/aplikasi.png" alt="Layar beranda, hasil scan, peta penjemputan, dan tugas petugas"></p>

## Apa yang bisa dilakukan

**Warga**
- Memotret sampah dan langsung tahu jenis, cara memilah, dan potensi daur ulangnya
- Meminta penjemputan dengan titik di peta, lalu mengikuti petugas sampai selesai
- Melaporkan sampah liar dan menabung di bank sampah

**Petugas**
- Melihat tugas hari ini, urutan lokasi, dan membuka navigasi Google Maps
- Tetap bekerja saat sinyal hilang; data terkirim sendiri setelah tersambung
- Membagikan lokasi hanya selama tugas berjalan

**Pengelola**
- Memantau permintaan, petugas, dan laporan di satu peta
- Meminta AI menyusun jadwal dan rute, lalu menyetujuinya sendiri
- Melihat prediksi volume dan mengunduh laporan PDF atau Excel

<p align="center"><img src="docs/gambar/dashboard.png" alt="Dashboard pengelola"></p>

## Teknologi

| Bagian | Dipakai |
|---|---|
| Aplikasi Android dan web | Flutter, Material 3, Riverpod, GoRouter, OpenStreetMap |
| Backend | Node.js, TypeScript, NestJS, Prisma, PostgreSQL, Socket.IO |
| AI Engine | Python, FastAPI, ONNX Runtime, OR-Tools |
| Operasional | Docker, GitHub Actions, emulator Android otomatis |

## Algoritma

| Tugas | Algoritma |
|---|---|
| Menemukan benda di foto | YOLOX-tiny |
| Mengenali jenis sampah | CLIP ViT-B/32 dengan regresi logistik yang dilatih sendiri |
| Mengenali jenis tanpa data latih | Pencocokan gambar dan teks (zero-shot) |
| Membagi tugas dan rute | Vehicle Routing Problem dengan kapasitas dan jam kerja (OR-Tools) |
| Prediksi volume | Regresi ridge, dibandingkan dengan pola musiman |
| Keamanan | Argon2id, AES-256-GCM, HMAC, rotasi token |

## Seberapa tepat AI-nya?

Pada 5.134 foto yang tidak pernah dilihat model, kategori sampahnya benar **95,4%** dan jenis bendanya **89,9%**. Di tempat yang benar-benar baru, jenis bendanya turun ke **58,6%**. Karena itu aplikasi menampilkan tingkat keyakinan, mengaku bila ragu, dan membolehkan pengguna mengoreksi.

Rincian per jenis, pencahayaan, dan keterbatasannya ada di [docs/AI.md](docs/AI.md).

## Mulai

```bash
git clone https://github.com/ikhsann2/waste-intelligence.git
cd waste-intelligence && cp .env.example .env   # isi empat nilai rahasia
docker compose up -d --build                    # buka http://localhost:3000
```

| Dokumen | Isi |
|---|---|
| [Instalasi](docs/INSTALASI.md) | Menjalankan di komputer dan membuat APK |
| [Pemasangan server](docs/PEMASANGAN-SERVER.md) | Railway, Render, VPS, dan cadangan data |
| [Integrasi](docs/INTEGRASI.md) | Google Maps, push notification, email, Gemini |
| [Keamanan](docs/KEAMANAN.md) | Perlindungan akun, foto, lokasi, dan UU PDP |
| [Status fitur](docs/STATUS-FITUR.md) | Yang selesai, yang belum, dan hasil uji |
| [API](docs/openapi.json) | 131 operasi dalam format OpenAPI |

```text
mobile/      aplikasi Flutter untuk Android dan web
backend/     API, database, dan WebSocket
ai-engine/   pengenalan gambar, rute, prediksi, volume
brand/       logo dan ikon
uji/         uji langsung ke server dan emulator
```

Data wilayah dari [cahyadsn/wilayah](https://github.com/cahyadsn/wilayah) (MIT). Peta © kontributor OpenStreetMap. Foto contoh dari RealWaste (CC BY 4.0).
