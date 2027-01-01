import type { RoleCode } from '@prisma/client';

export const PERMISSIONS = {
  'org.manage': 'Mengelola organisasi', 'region.manage': 'Mengelola data wilayah', 'area.manage': 'Mengatur wilayah layanan', 'facility.manage': 'Mengelola fasilitas pengolahan',
  'user.manage': 'Mengelola akun pengguna', 'role.manage': 'Mengatur hak akses', 'employee.manage': 'Mengelola petugas', 'vehicle.manage': 'Mengelola kendaraan',
  'pickup.view': 'Melihat permintaan dan pemantauan', 'pickup.manage': 'Menyetujui, menjadwalkan, dan menugaskan', 'report.view': 'Melihat laporan warga', 'report.manage': 'Memverifikasi laporan warga',
  'bank.manage': 'Mengelola data bank sampah', 'bank.operate': 'Mencatat setoran dan transaksi', 'category.manage': 'Mengatur kategori sampah', 'analytics.view': 'Melihat statistik',
  'ai.manage': 'Mengatur dan memakai rekomendasi AI', 'audit.view': 'Melihat catatan audit', 'settings.manage': 'Mengatur konfigurasi aplikasi', 'notify.send': 'Mengirim pengumuman', 'task.work': 'Mengerjakan tugas pengangkutan',
} as const;
export type Permission = keyof typeof PERMISSIONS;
export const ROLE_NAMES: Record<RoleCode, string> = {
  SUPER_ADMIN: 'Super Admin', ADMIN: 'Pengelola Sampah', GOVERNMENT: 'Pemerintah Daerah', BANK_OPERATOR: 'Pengelola Bank Sampah', WORKER: 'Petugas Pengangkut', CITIZEN: 'Masyarakat',
};
const all = Object.keys(PERMISSIONS) as Permission[];
export const DEFAULT_PERMISSIONS: Record<RoleCode, Permission[]> = {
  SUPER_ADMIN: all.filter((p) => p !== 'task.work'),
  ADMIN: ['area.manage', 'facility.manage', 'user.manage', 'employee.manage', 'vehicle.manage', 'pickup.view', 'pickup.manage', 'report.view', 'report.manage', 'bank.manage', 'bank.operate', 'analytics.view', 'ai.manage', 'audit.view', 'notify.send'],
  GOVERNMENT: ['pickup.view', 'report.view', 'analytics.view'],
  BANK_OPERATOR: ['bank.operate'],
  WORKER: ['task.work'],
  CITIZEN: [],
};
/** Peran di panel pengelola, bukan aplikasi warga atau petugas. */
export const STAFF: RoleCode[] = ['SUPER_ADMIN', 'ADMIN', 'GOVERNMENT', 'BANK_OPERATOR'];
