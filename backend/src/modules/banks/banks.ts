import { BadRequestException, Body, ConflictException, Controller, Delete, ForbiddenException, Get, HttpCode, NotFoundException, Param, ParseUUIDPipe, Patch, Post, Put, Query } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { CategoryCode, DepositStatus, Prisma } from '@prisma/client';
import { Type } from 'class-transformer';
import { ArrayMaxSize, IsArray, IsBoolean, IsIn, IsInt, IsLatitude, IsLongitude, IsNumber, IsOptional, IsString, IsUUID, Matches, Max, MaxLength, Min, MinLength, ValidateNested } from 'class-validator';
import { AuthUser, Me, orgScope, Perm, Roles, targetOrg } from '../../common/auth';
import { readableCode } from '../../common/crypto';
import { HHMM, NoteDto, PAGE, paged, PageQuery, PointDto, YMD } from '../../common/dto';
import { haversine } from '../../common/geo';
import { PrismaService } from '../../common/prisma.service';
import { addDays, dbDate, localDate, weekday } from '../../common/time';
import { AuditService } from '../audit/audit';
import { NotificationService } from '../notifications/notifications';

class HourDto { @IsInt() @Min(1) @Max(7) day: number; @Matches(HHMM, { message: 'Jam tidak valid' }) open: string; @Matches(HHMM, { message: 'Jam tidak valid' }) close: string; }
class BankDto extends PointDto {
  @IsOptional() @IsUUID() orgId?: string;
  @IsString() @MinLength(3) @MaxLength(120) name: string;
  @IsString() @MinLength(5) @MaxLength(250) address: string;
  @IsOptional() @IsString() @MaxLength(30) phone?: string;
  @IsOptional() @IsArray() @ArrayMaxSize(7) @ValidateNested({ each: true }) @Type(() => HourDto) hours?: HourDto[];
}
class BankPatch {
  @IsOptional() @IsString() @MinLength(3) @MaxLength(120) name?: string;
  @IsOptional() @IsString() @MinLength(5) @MaxLength(250) address?: string;
  @IsOptional() @IsString() @MaxLength(30) phone?: string;
  @IsOptional() @IsArray() @ArrayMaxSize(7) @ValidateNested({ each: true }) @Type(() => HourDto) hours?: HourDto[];
  @IsOptional() @IsBoolean() active?: boolean;
}
class NearQuery { @IsOptional() @Type(() => Number) @IsLatitude() lat?: number; @IsOptional() @Type(() => Number) @IsLongitude() lng?: number; }
class PriceDto { @IsString() @MaxLength(40) itemCode: string; @IsInt() @Min(0) @Max(1_000_000) pricePerKg: number; @IsOptional() @IsBoolean() active?: boolean; }
class DepositDto { @IsString() @MaxLength(40) itemCode: string; @Matches(YMD, { message: 'Tanggal tidak valid' }) date: string; @IsOptional() @IsNumber() @Min(0.1) @Max(5000) estimatedKg?: number; @IsOptional() @IsString() @MaxLength(300) note?: string; }
class WeighDto { @IsNumber() @Min(0.01, { message: 'Isi berat dari timbangan' }) @Max(10_000) actualKg: number; @IsOptional() @IsString() @MaxLength(300) note?: string; }
class WalkInDto extends WeighDto { @IsString() @MaxLength(30) customerNumber: string; @IsString() @MaxLength(40) itemCode: string; }
class WithdrawDto { @IsString() @MaxLength(30) customerNumber: string; @IsInt() @Min(1000, { message: 'Minimal Rp1.000' }) @Max(100_000_000) amount: number; @IsOptional() @IsString() @MaxLength(300) note?: string; }
class DepositQuery extends PageQuery { @IsOptional() @IsIn(Object.values(DepositStatus)) status?: DepositStatus; @IsOptional() @IsUUID() bankId?: string; }

const DEPOSIT = { item: true, bank: { select: { id: true, name: true } }, customer: { include: { user: { include: { profile: true } } } } } satisfies Prisma.WasteDepositInclude;
const deposit = (d: Prisma.WasteDepositGetPayload<{ include: typeof DEPOSIT }>) => ({ id: d.id, code: d.code, status: d.status, bank: d.bank, item: d.item.name, itemCode: d.itemCode, category: d.categoryCode, date: d.plannedDate.toISOString().slice(0, 10), estimatedKg: d.estimatedKg, actualKg: d.actualKg, pricePerKg: d.pricePerKg, amount: d.amount, note: d.note, customer: { number: d.customer.number, name: d.customer.user.profile?.fullName ?? '-' }, createdAt: d.createdAt, handledAt: d.handledAt });

@ApiTags('Bank sampah') @Controller('banks')
export class BanksController {
  constructor(private db: PrismaService, private audit: AuditService, private notes: NotificationService) {}
  /** Bank sampah yang boleh dikelola akun ini. */
  private async managed(me: AuthUser, id: string) {
    const b = await this.db.wasteBank.findFirst({ where: { id, deletedAt: null, ...(me.role !== 'BANK_OPERATOR' && { orgId: orgScope(me) }) } });
    if (!b || (me.role === 'BANK_OPERATOR' && b.id !== me.bankId)) throw new NotFoundException('Bank sampah tidak ditemukan');
    return b;
  }

  @Get() async list(@Me() me: AuthUser, @Query() q: NearQuery) {
    const rows = await this.db.wasteBank.findMany({ where: { active: me.permissions.includes('bank.manage') ? undefined : true, deletedAt: null, ...(me.permissions.includes('bank.manage') ? { orgId: orgScope(me) } : {}) }, include: { prices: { where: { active: true }, include: { item: true } }, org: { select: { id: true, name: true } } }, take: 500 });
    const mine = await this.db.wasteBankCustomer.findMany({ where: { userId: me.id } }), wd = weekday(localDate());
    return rows.map((b) => {
      const hours = b.hours as { day: number; open: string; close: string }[], today = hours.find((h) => h.day === wd), c = mine.find((m) => m.bankId === b.id);
      return { id: b.id, name: b.name, address: b.address, phone: b.phone, lat: b.lat, lng: b.lng, org: b.org, hours, today: today ? `${today.open} sampai ${today.close}` : hours.length ? 'Tutup hari ini' : 'Jadwal belum diisi', active: b.active, straightMeters: q.lat !== undefined && q.lng !== undefined ? Math.round(haversine({ lat: q.lat, lng: q.lng }, b)) : null, accepts: b.prices.map((p) => ({ itemCode: p.itemCode, name: p.item.name, category: p.categoryCode, pricePerKg: p.pricePerKg, updatedAt: p.updatedAt })), membership: c ? { number: c.number, balance: c.balance } : null };
    }).sort((a, b) => (a.straightMeters ?? 0) - (b.straightMeters ?? 0) || a.name.localeCompare(b.name));
  }
  @Post() @Perm('bank.manage') async create(@Me() me: AuthUser, @Body() { orgId, hours, ...d }: BankDto) {
    const b = await this.db.wasteBank.create({ data: { ...d, orgId: targetOrg(me, orgId), hours: (hours ?? []).map((h) => ({ ...h })) } });
    await this.audit.log(me, 'BANK_SAMPAH_DITAMBAH', 'waste_bank', b.id, { name: b.name }, b.orgId);
    return b;
  }
  @Patch(':id') @Perm('bank.operate') async update(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() { hours, ...d }: BankPatch) {
    const b = await this.managed(me, id);
    await this.audit.log(me, 'BANK_SAMPAH_DIUBAH', 'waste_bank', id, { fields: Object.keys(d) }, b.orgId);
    return this.db.wasteBank.update({ where: { id }, data: { ...d, ...(hours && { hours: hours.map((h) => ({ ...h })) }) } });
  }
  @Delete(':id') @Perm('bank.manage') async remove(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    const b = await this.managed(me, id);
    if (await this.db.wasteBankCustomer.count({ where: { bankId: id, balance: { gt: 0 } } })) throw new ConflictException('Masih ada saldo nasabah. Selesaikan dulu');
    await this.db.wasteBank.update({ where: { id }, data: { deletedAt: new Date(), active: false } });
    await this.audit.log(me, 'BANK_SAMPAH_DIHAPUS', 'waste_bank', id, { name: b.name }, b.orgId);
    return { ok: true };
  }
  @Put(':id/prices') @Perm('bank.operate') async price(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) bankId: string, @Body() d: PriceDto) {
    const b = await this.managed(me, bankId), item = await this.db.wasteItem.findUnique({ where: { code: d.itemCode } });
    if (!item || item.categoryCode === 'B3') throw new BadRequestException('Jenis sampah ini tidak bisa diterima bank sampah');
    const data = { pricePerKg: d.pricePerKg, active: d.active ?? true, categoryCode: item.categoryCode };
    const p = await this.db.wastePrice.upsert({ where: { bankId_itemCode: { bankId, itemCode: d.itemCode } }, create: { bankId, itemCode: d.itemCode, ...data }, update: data });
    await this.audit.log(me, 'HARGA_DIUBAH', 'waste_price', p.id, { item: d.itemCode, pricePerKg: d.pricePerKg }, b.orgId);
    return p;
  }

  // ---- Warga sebagai nasabah ----
  private async join(me: AuthUser, bankId: string) {
    return (await this.db.wasteBankCustomer.findUnique({ where: { bankId_userId: { bankId, userId: me.id } } })) ?? (await this.db.wasteBankCustomer.create({ data: { bankId, userId: me.id, number: `NSB-${readableCode(6)}` } }));
  }
  @Post(':id/join') @HttpCode(200) @Roles('CITIZEN') async member(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    if (!(await this.db.wasteBank.count({ where: { id, active: true, deletedAt: null } }))) throw new NotFoundException('Bank sampah tidak ditemukan');
    const c = await this.join(me, id);
    return { number: c.number, balance: c.balance };
  }
  @Post(':id/deposits') @Roles('CITIZEN') async propose(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) bankId: string, @Body() d: DepositDto) {
    const b = await this.db.wasteBank.findFirst({ where: { id: bankId, active: true, deletedAt: null }, include: { operators: true, prices: { where: { itemCode: d.itemCode, active: true } } } });
    if (!b) throw new NotFoundException('Bank sampah tidak ditemukan');
    if (!b.prices[0]) throw new BadRequestException('Bank sampah ini belum menerima jenis tersebut');
    if (d.date < localDate() || d.date > addDays(localDate(), 30)) throw new BadRequestException('Pilih tanggal dalam 30 hari ke depan');
    const hours = b.hours as { day: number }[];
    if (hours.length && !hours.some((h) => h.day === weekday(d.date))) throw new BadRequestException('Bank sampah tutup pada hari itu');
    const c = await this.join(me, bankId);
    const r = await this.db.wasteDeposit.create({ data: { code: `ST-${readableCode(7)}`, bankId, customerId: c.id, itemCode: d.itemCode, categoryCode: b.prices[0].categoryCode, plannedDate: dbDate(d.date), estimatedKg: d.estimatedKg, note: d.note }, include: DEPOSIT });
    await this.notes.send(b.operators.map((o) => o.userId), { title: 'Setoran baru', body: `${me.name} akan menyetor ${r.item.name} pada ${d.date}.`, kind: 'BANK', refId: r.id });
    return deposit(r);
  }
  @Get('me/summary') async mine(@Me() me: AuthUser) {
    const cs = await this.db.wasteBankCustomer.findMany({ where: { userId: me.id }, include: { bank: { select: { id: true, name: true } } } }), ids = cs.map((c) => c.id);
    const [deposits, tx, kg] = await Promise.all([this.db.wasteDeposit.findMany({ where: { customerId: { in: ids } }, include: DEPOSIT, orderBy: { createdAt: 'desc' }, take: 50 }), this.db.wasteTransaction.findMany({ where: { customerId: { in: ids } }, orderBy: { createdAt: 'desc' }, take: 50 }), this.db.wasteDeposit.aggregate({ where: { customerId: { in: ids }, status: 'DITERIMA' }, _sum: { actualKg: true } })]);
    return { accounts: cs.map((c) => ({ bank: c.bank, number: c.number, balance: c.balance })), balance: cs.reduce((a, c) => a + c.balance, 0), totalKg: kg._sum.actualKg ?? 0, deposits: deposits.map(deposit), transactions: tx.map((t) => ({ id: t.id, kind: t.kind, amount: t.amount, balance: t.balance, note: t.note, at: t.createdAt })) };
  }
  @Post('deposits/:id/cancel') @HttpCode(200) @Roles('CITIZEN') async cancel(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    if (!(await this.db.wasteDeposit.updateMany({ where: { id, status: 'DIAJUKAN', customer: { userId: me.id } }, data: { status: 'DIBATALKAN' } })).count) throw new ConflictException('Setoran tidak bisa dibatalkan');
    return { ok: true };
  }

  // ---- Pengelola bank sampah ----
  @Get('deposits') @Perm('bank.operate') deposits(@Me() me: AuthUser, @Query() q: DepositQuery) {
    const where: Prisma.WasteDepositWhereInput = { status: q.status, bank: me.role === 'BANK_OPERATOR' ? { id: me.bankId ?? '00000000-0000-0000-0000-000000000000' } : { orgId: orgScope(me, q.orgId), id: q.bankId }, ...(q.q && { OR: [{ code: { contains: q.q, mode: 'insensitive' } }, { customer: { number: { contains: q.q, mode: 'insensitive' } } }, { customer: { user: { profile: { fullName: { contains: q.q, mode: 'insensitive' } } } } }] }) };
    return paged(this.db.wasteDeposit.findMany({ where, include: DEPOSIT, orderBy: { createdAt: 'desc' }, take: PAGE, skip: (q.page - 1) * PAGE }).then((r) => r.map(deposit)), this.db.wasteDeposit.count({ where }), q.page);
  }
  @Get(':id/customers') @Perm('bank.operate') async customers(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Query() q: PageQuery) {
    await this.managed(me, id);
    return (await this.db.wasteBankCustomer.findMany({ where: { bankId: id, ...(q.q && { OR: [{ number: { contains: q.q, mode: 'insensitive' } }, { user: { profile: { fullName: { contains: q.q, mode: 'insensitive' } } } }] }) }, include: { user: { include: { profile: true } }, _count: { select: { deposits: true } } }, orderBy: { joinedAt: 'desc' }, take: 200 })).map((c) => ({ id: c.id, number: c.number, name: c.user.profile?.fullName ?? '-', phone: c.user.phone, balance: c.balance, deposits: c._count.deposits, joinedAt: c.joinedAt }));
  }
  @Get(':id/report') @Perm('bank.operate') async report(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    await this.managed(me, id);
    const [items, tx, balance] = await Promise.all([
      this.db.wasteDeposit.groupBy({ by: ['itemCode'], where: { bankId: id, status: 'DITERIMA' }, _sum: { actualKg: true, amount: true }, _count: true }), this.db.wasteTransaction.findMany({ where: { customer: { bankId: id } }, include: { customer: { include: { user: { include: { profile: true } } } } }, orderBy: { createdAt: 'desc' }, take: 100 }), this.db.wasteBankCustomer.aggregate({ where: { bankId: id }, _sum: { balance: true }, _count: true }),
    ]);
    const names = new Map((await this.db.wasteItem.findMany({ where: { code: { in: items.map((i) => i.itemCode) } } })).map((i) => [i.code, i.name]));
    return { customers: balance._count, balance: balance._sum.balance ?? 0, totalKg: items.reduce((a, i) => a + (i._sum.actualKg ?? 0), 0), totalAmount: items.reduce((a, i) => a + (i._sum.amount ?? 0), 0), items: items.map((i) => ({ item: names.get(i.itemCode), kg: i._sum.actualKg ?? 0, amount: i._sum.amount ?? 0, count: i._count })).sort((a, b) => b.kg - a.kg), transactions: tx.map((t) => ({ id: t.id, kind: t.kind, amount: t.amount, balance: t.balance, note: t.note, at: t.createdAt, customer: t.customer.user.profile?.fullName, number: t.customer.number })) };
  }
  /** Rupiah = berat timbangan x harga. Perkiraan warga maupun AI tidak pernah ikut dihitung. */
  private async settle(me: AuthUser, depositId: string, actualKg: number, note?: string) {
    const r = await this.db.$transaction(async (t) => {
      const d = await t.wasteDeposit.findUniqueOrThrow({ where: { id: depositId } }), price = await t.wastePrice.findUnique({ where: { bankId_itemCode: { bankId: d.bankId, itemCode: d.itemCode } } });
      if (!price?.active) throw new BadRequestException('Harga untuk jenis ini belum diatur');
      const amount = Math.round(actualKg * price.pricePerKg);
      if (!(await t.wasteDeposit.updateMany({ where: { id: d.id, status: 'DIAJUKAN' }, data: { status: 'DITERIMA', actualKg, pricePerKg: price.pricePerKg, amount, note: note ?? d.note, handledBy: me.id, handledAt: new Date() } })).count) throw new ConflictException('Setoran sudah diproses');
      const c = await t.wasteBankCustomer.update({ where: { id: d.customerId }, data: { balance: { increment: amount } } });
      await t.wasteTransaction.create({ data: { customerId: c.id, depositId: d.id, kind: 'SETORAN', amount, balance: c.balance, byUserId: me.id, note: `${actualKg.toLocaleString('id-ID')} kg x Rp${price.pricePerKg.toLocaleString('id-ID')}` } });
      return t.wasteDeposit.findUniqueOrThrow({ where: { id: d.id }, include: DEPOSIT });
    });
    await this.notes.send([r.customer.userId], { title: 'Setoran diterima', body: `${r.item.name} ${r.actualKg} kg, Rp${r.amount!.toLocaleString('id-ID')} masuk ke saldo Anda.`, kind: 'BANK', refId: r.id });
    await this.audit.log(me, 'SETORAN_DITERIMA', 'waste_deposit', r.id, { kg: r.actualKg, amount: r.amount });
    return deposit(r);
  }
  private async pending(me: AuthUser, id: string) { const d = await this.db.wasteDeposit.findUnique({ where: { id } }); if (!d) throw new NotFoundException('Setoran tidak ditemukan'); await this.managed(me, d.bankId); return d; }
  @Post('deposits/:id/accept') @HttpCode(200) @Perm('bank.operate') async accept(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: WeighDto) { await this.pending(me, id); return this.settle(me, id, d.actualKg, d.note); }
  @Post('deposits/:id/reject') @HttpCode(200) @Perm('bank.operate') async reject(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: NoteDto) {
    await this.pending(me, id);
    if (!(await this.db.wasteDeposit.updateMany({ where: { id, status: 'DIAJUKAN' }, data: { status: 'DITOLAK', note: d.note, handledBy: me.id, handledAt: new Date() } })).count) throw new ConflictException('Setoran sudah diproses');
    const r = await this.db.wasteDeposit.findUniqueOrThrow({ where: { id }, include: DEPOSIT });
    await this.notes.send([r.customer.userId], { title: 'Setoran ditolak', body: `${r.code}. ${d.note ?? ''}`.trim(), kind: 'BANK', refId: id });
    return deposit(r);
  }
  private async customer(bankId: string, number: string) { const c = await this.db.wasteBankCustomer.findFirst({ where: { bankId, number: number.trim().toUpperCase() } }); if (!c) throw new NotFoundException('Nomor nasabah tidak ditemukan di bank sampah ini'); return c; }
  /** Nasabah datang langsung tanpa mengajukan dulu. */
  @Post(':id/walk-in') @Perm('bank.operate') async walkIn(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) bankId: string, @Body() d: WalkInDto) {
    await this.managed(me, bankId);
    const c = await this.customer(bankId, d.customerNumber), item = await this.db.wasteItem.findUnique({ where: { code: d.itemCode } });
    if (!item) throw new BadRequestException('Jenis sampah tidak ditemukan');
    const r = await this.db.wasteDeposit.create({ data: { code: `ST-${readableCode(7)}`, bankId, customerId: c.id, itemCode: item.code, categoryCode: item.categoryCode as CategoryCode, plannedDate: dbDate(localDate()), note: d.note } });
    try { return await this.settle(me, r.id, d.actualKg, d.note); } catch (e) { await this.db.wasteDeposit.delete({ where: { id: r.id } }); throw e; }
  }
  @Post(':id/withdraw') @HttpCode(200) @Perm('bank.operate') async withdraw(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) bankId: string, @Body() d: WithdrawDto) {
    const b = await this.managed(me, bankId), c = await this.customer(bankId, d.customerNumber);
    if (c.userId === me.id) throw new ForbiddenException('Tidak dapat menarik saldo sendiri');
    const balance = await this.db.$transaction(async (t) => {
      if (!(await t.wasteBankCustomer.updateMany({ where: { id: c.id, balance: { gte: d.amount } }, data: { balance: { decrement: d.amount } } })).count) throw new BadRequestException('Saldo tidak cukup');
      const n = await t.wasteBankCustomer.findUniqueOrThrow({ where: { id: c.id } });
      await t.wasteTransaction.create({ data: { customerId: c.id, kind: 'PENARIKAN', amount: -d.amount, balance: n.balance, byUserId: me.id, note: d.note } });
      return n.balance;
    });
    await this.notes.send([c.userId], { title: 'Saldo ditarik', body: `Rp${d.amount.toLocaleString('id-ID')} dari ${b.name}. Sisa Rp${balance.toLocaleString('id-ID')}.`, kind: 'BANK' });
    await this.audit.log(me, 'SALDO_DITARIK', 'waste_bank_customer', c.id, { amount: d.amount }, b.orgId);
    return { balance };
  }
}
