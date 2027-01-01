# Keamanan dan data pribadi

## Akun

- Kata sandi disimpan dengan Argon2id. Akun terkunci sementara setelah lima kali salah.
- Token akses berlaku 15 menit. Token penyegar diganti setiap dipakai; bila token lama dipakai lagi, sesinya dicabut.
- Pengguna bisa melihat dan mengeluarkan perangkat yang masuk.
- Admin dan Super Admin hanya lewat undangan. Petugas dibuat pengelola dan wajib mengganti kata sandi awalnya.

## Hak akses

Setiap permintaan diperiksa dua kali: izin peran, lalu organisasi pemilik data. Pengelola tidak bisa membaca atau mengubah data organisasi lain. Asisten AI memakai pemeriksaan yang sama dan tidak pernah menyentuh database langsung.

## Foto

- Dibuka dan disusun ulang di server, jadi berkas palsu ditolak dan data GPS di dalam foto terhapus.
- Dienkripsi dengan AES-256-GCM sebelum disimpan.
- Hanya terbuka lewat tautan bertanda tangan yang cepat kedaluwarsa.

## Lokasi

- Lokasi warga diambil hanya saat ia menekan tombol lokasi.
- Lokasi petugas diterima hanya saat tugas berjalan dan setelah ia setuju. Server menyimpan posisi terakhir saja, bukan jejak perjalanan, lalu menghapusnya setelah tugas selesai.

## Masa simpan

| Data | Disimpan |
|---|---|
| Foto pindai yang tidak dipakai di permintaan | 30 hari, bisa diubah Super Admin |
| Catatan akses | 180 hari, bisa diubah Super Admin |
| Posisi petugas | selama tugas, paling lama 2 jam tanpa kabar |
| Log klasifikasi AI | 365 hari |

Warga bisa menghapus akunnya dari menu Profil.

## Pihak luar yang menerima data

| Pihak | Yang dikirim |
|---|---|
| OpenStreetMap | area peta yang sedang dilihat |
| OSRM, atau Google Routes bila diaktifkan | titik koordinat rute, tanpa nama dan alamat |
| Google Maps | tujuan navigasi, hanya saat petugas menekan Navigasi |
| Gemini, Firebase, email | hanya bila pemilik server mengaktifkannya |

## UU Pelindungan Data Pribadi

Yang tersedia: persetujuan saat mendaftar yang tercatat, tujuan pemakaian yang dijelaskan, koreksi dan penghapusan data, pembatasan akses, serta catatan audit. Sebelum dipakai resmi, pengelola masih perlu menetapkan penanggung jawab data, menyesuaikan kebijakan privasi, dan menyiapkan prosedur pemberitahuan bila data bocor.

## Diperiksa otomatis di setiap perubahan

`npm audit`, `pip-audit`, gitleaks (rahasia di kode dan riwayat), semgrep, serta pemeriksaan isi APK. Pemeriksaan ini tidak menggantikan uji penetrasi oleh pihak luar.

CVE-2026-137940 pada Pillow dikecualikan karena hanya mengenai modul ImageMath yang tidak dipakai di sini, dan perbaikannya belum terbit di PyPI. Pipeline gagal bila modul itu suatu saat dipakai.
