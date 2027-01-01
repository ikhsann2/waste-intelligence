import './config/secrets';
import { PrismaPg } from '@prisma/adapter-pg';
import { PrismaClient, RoleCode } from '@prisma/client';
import * as fs from 'fs';
import * as path from 'path';
import { readableCode } from './common/crypto';
import { DEFAULT_PERMISSIONS, PERMISSIONS, ROLE_NAMES } from './common/permissions';
import { hashPassword } from './modules/auth/auth';
import { importRegion } from './modules/organizations/organizations';
import { CATEGORIES, ITEMS } from './modules/waste/waste-data';

/** Data awal. Aman dijalankan berulang: tidak menimpa yang sudah diubah pengelola. */
export async function seed(db: PrismaClient) {
  for (const [code, name] of Object.entries(PERMISSIONS)) await db.permission.upsert({ where: { code }, create: { code, name }, update: { name } });
  for (const [code, name] of Object.entries(ROLE_NAMES) as [RoleCode, string][]) {
    if (!(await db.role.findUnique({ where: { code } }))) await db.role.create({ data: { code, name, permissions: { create: DEFAULT_PERMISSIONS[code].map((permissionCode) => ({ permissionCode })) } } });
  }
  // Super Admin selalu memegang seluruh hak, termasuk hak yang baru ditambahkan.
  await db.rolePermission.createMany({ data: DEFAULT_PERMISSIONS.SUPER_ADMIN.map((permissionCode) => ({ roleCode: 'SUPER_ADMIN' as const, permissionCode })), skipDuplicates: true });
  await db.wasteCategory.createMany({ data: CATEGORIES, skipDuplicates: true });
  await db.wasteItem.createMany({ data: ITEMS.map(([code, name, categoryCode, recyclable, sorting, handling, education]) => ({ code, name, categoryCode, recyclable, sorting, handling, education })), skipDuplicates: true });

  if (!(await db.region.count())) {
    const region = process.env.SEED_REGION ?? '73.71';
    await importRegion(db, region);
    const org = await db.organization.create({ data: { name: process.env.SEED_ORG ?? 'Pengelola Sampah Kota', type: 'PENGELOLA' } });
    await db.serviceArea.createMany({ data: (await db.district.findMany({ where: { regionCode: region } })).map((d) => ({ districtCode: d.code, orgId: org.id })) });
  }
  const report = path.join(process.cwd(), 'prisma/data/laporan-model.json');
  if (fs.existsSync(report)) { const r = JSON.parse(fs.readFileSync(report, 'utf8')); await db.aiModelVersion.updateMany({ where: { version: { not: r.version } }, data: { active: false } }); await db.aiModelVersion.upsert({ where: { version: r.version }, create: { version: r.version, purpose: 'Klasifikasi sampah dari foto', metrics: r }, update: { metrics: r, active: true } }); }

  if (!(await db.user.count({ where: { role: { roleCode: 'SUPER_ADMIN' } } }))) {
    const email = (process.env.SEED_ADMIN_EMAIL ?? 'superadmin@wasteintelligence.id').toLowerCase(), password = process.env.SEED_ADMIN_PASSWORD || readableCode(14), org = await db.organization.findFirst({ orderBy: { createdAt: 'asc' } });
    await db.user.create({ data: { email, passwordHash: await hashPassword(password), mustChangePass: !process.env.SEED_ADMIN_PASSWORD, profile: { create: { fullName: 'Super Admin' } }, role: { create: { roleCode: 'SUPER_ADMIN' } }, ...(org && { membership: { create: { orgId: org.id } } }) } });
    console.log(`Super Admin dibuat: ${email}${process.env.SEED_ADMIN_PASSWORD ? ' (kata sandi dari SEED_ADMIN_PASSWORD)' : `, kata sandi sementara: ${password}`}`);
  }
}
if (require.main === module) {
  const db = new PrismaClient({ adapter: new PrismaPg({ connectionString: process.env.DATABASE_URL }) });
  seed(db).then(() => db.$disconnect()).catch((e) => { console.error(e); process.exit(1); });
}
