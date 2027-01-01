import type { PickupStatus, ServiceType } from '@prisma/client';

/** Perubahan status yang sah. Semua jalur (pengelola, petugas, warga) melewati tabel ini. */
export const NEXT: Record<PickupStatus, PickupStatus[]> = {
  MENUNGGU: ['DISETUJUI', 'DITOLAK', 'DIBATALKAN'],
  DISETUJUI: ['DITUGASKAN', 'JADWAL_ULANG', 'DIBATALKAN', 'MENUNGGU'],
  DITUGASKAN: ['MENUJU_LOKASI', 'DISETUJUI', 'JADWAL_ULANG', 'DIBATALKAN', 'GAGAL'],
  MENUJU_LOKASI: ['TIBA', 'GAGAL', 'JADWAL_ULANG'],
  TIBA: ['PROSES', 'GAGAL', 'JADWAL_ULANG'],
  PROSES: ['SELESAI', 'GAGAL'],
  GAGAL: ['DISETUJUI', 'JADWAL_ULANG', 'DIBATALKAN'],
  JADWAL_ULANG: ['DISETUJUI', 'MENUNGGU', 'DIBATALKAN'],
  SELESAI: [], DIBATALKAN: [], DITOLAK: [],
};
export const OPEN: PickupStatus[] = ['MENUNGGU', 'DISETUJUI', 'DITUGASKAN', 'MENUJU_LOKASI', 'TIBA', 'PROSES', 'JADWAL_ULANG'];
/** Hanya pada status ini lokasi petugas boleh dikirim. */
export const ON_DUTY: PickupStatus[] = ['MENUJU_LOKASI', 'TIBA', 'PROSES'];
export const WORKER_STEPS: PickupStatus[] = ['MENUJU_LOKASI', 'TIBA', 'PROSES', 'SELESAI', 'GAGAL', 'JADWAL_ULANG'];
export const STATUS_TEXT: Record<PickupStatus, string> = {
  MENUNGGU: 'Menunggu persetujuan', DISETUJUI: 'Disetujui', DITUGASKAN: 'Petugas ditugaskan', MENUJU_LOKASI: 'Petugas menuju lokasi', TIBA: 'Petugas tiba', PROSES: 'Sedang diangkut',
  SELESAI: 'Selesai', GAGAL: 'Gagal', JADWAL_ULANG: 'Perlu dijadwalkan ulang', DIBATALKAN: 'Dibatalkan', DITOLAK: 'Ditolak',
};
export const SERVICE_TEXT: Record<ServiceType, string> = {
  RUMAH_TANGGA: 'Sampah rumah tangga', ORGANIK: 'Sampah organik', ANORGANIK: 'Sampah anorganik', DAUR_ULANG: 'Sampah daur ulang', JUMLAH_BESAR: 'Jumlah besar', SAMPAH_LIAR: 'Sampah liar', KHUSUS: 'Layanan khusus (B3)',
};
