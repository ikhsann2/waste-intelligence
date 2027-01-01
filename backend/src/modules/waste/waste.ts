import { BadRequestException, Body, Controller, Get, HttpCode, Injectable, NotFoundException, Param, ParseUUIDPipe, Patch, Post, Query, ServiceUnavailableException, UploadedFile, UseInterceptors } from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiBody, ApiConsumes, ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { CategoryCode, Prisma, WasteClassification } from '@prisma/client';
import { IsBoolean, IsIn, IsInt, IsNumber, IsOptional, IsString, Max, MaxLength, Min } from 'class-validator';
import { AuthUser, Me, orgScope, Perm, Public } from '../../common/auth';
import { PAGE, paged, PageQuery } from '../../common/dto';
import { PrismaService } from '../../common/prisma.service';
import { AiEngine, Detected, VolumeEstimate } from '../ai/engine';
import { AuditService } from '../audit/audit';
import { FileService, IMAGE } from '../files/files';
import { CATEGORIES, CONTAINERS } from './waste-data';

export const UNSURE = 'Jenis sampah belum dapat dipastikan. Silakan periksa atau pilih kategori secara manual.';
const CODES = CATEGORIES.map((c) => c.code);
class CorrectDto { @IsIn(CODES, { message: 'Pilih kategori' }) category: CategoryCode; @IsOptional() @IsString() @MaxLength(40) item?: string; }
class VolumeDto {
  @IsIn(CODES, { message: 'Pilih kategori' }) category: CategoryCode;
  @IsOptional() @IsIn(CONTAINERS.map((c) => c.code)) container?: string;
  @IsOptional() @IsInt() @Min(1) @Max(200) count?: number;
  @IsOptional() @IsNumber() @Min(0.1) @Max(50_000) liters?: number;
  @IsOptional() @IsString() @MaxLength(40) classificationId?: string;
}
class CategoryDto { @IsOptional() @IsString() @MaxLength(500) guidance?: string; @IsOptional() @IsNumber() @Min(0.01) @Max(3) density?: number; }
class ItemDto { @IsOptional() @IsString() @MaxLength(80) name?: string; @IsOptional() @IsString() @MaxLength(500) sorting?: string; @IsOptional() @IsString() @MaxLength(500) handling?: string; @IsOptional() @IsString() @MaxLength(500) education?: string; @IsOptional() @IsString() @MaxLength(80) recyclable?: string; @IsOptional() @IsBoolean() active?: boolean; }

@Injectable()
export class WasteService {
  constructor(private db: PrismaService, private ai: AiEngine, private files: FileService) {}
  async view(c: WasteClassification) {
    const item = c.correctedCategory ? c.correctedItem : c.itemCode, category = c.correctedCategory ?? c.categoryCode, objects = c.objects as unknown as Detected[];
    const items = new Map((await this.db.wasteItem.findMany({ where: { code: { in: [item, ...objects.map((o) => o.item)].filter((x): x is string => !!x) } } })).map((i) => [i.code, i]));
    const cats = new Map((await this.db.wasteCategory.findMany()).map((x) => [x.code as string, x])), i = item ? items.get(item) : undefined, k = category ? cats.get(category) : undefined;
    const sure = c.status === 'DIKENALI' || !!c.correctedCategory;
    return {
      id: c.id, imageUrl: this.files.url(c.imageId), imageId: c.imageId, status: c.correctedCategory ? 'DIKOREKSI' : c.status, confidence: c.confidence, modelVersion: c.modelVersion, mixed: c.mixed, hazardous: c.correctedCategory ? c.correctedCategory === 'B3' : c.hazardous, createdAt: c.createdAt,
      item: i ? { code: i.code, name: i.name } : null, category: k ? { code: k.code, name: k.name, color: k.color } : null,
      message: c.status === 'BUKAN_SAMPAH' && !c.correctedCategory ? 'Tidak terlihat sampah di foto ini. Foto lebih dekat, atau pilih kategori secara manual.' : sure ? null : UNSURE,
      sorting: i?.sorting ?? k?.guidance ?? null, handling: i?.handling ?? null, recyclable: i?.recyclable ?? null, education: i?.education ?? null,
      warning: (c.correctedCategory ? c.correctedCategory === 'B3' : c.hazardous) ? 'Ada limbah berbahaya (B3). Jangan dicampur dengan sampah biasa. Serahkan lewat layanan khusus.' : null,
      objects: objects.map((o) => ({ name: (o.item && items.get(o.item)?.name) ?? (o.category && cats.get(o.category)?.name) ?? null, category: o.category, color: o.category ? cats.get(o.category)?.color : null, confidence: o.confidence, sure: o.status === 'DIKENALI', box: o.box })),
      disclaimer: 'Hasil AI bisa keliru. Periksa kembali sebelum mengirim permintaan.',
    };
  }
  async classify(me: AuthUser, raw: Buffer) {
    const { id: imageId, image } = await this.files.save(me, raw, 'pindai'), t = Date.now();
    try {
      const r = await this.ai.classify(image), m = r.result;
      const c = await this.db.wasteClassification.create({ data: { userId: me.id, imageId, itemCode: m.item, categoryCode: m.category, confidence: m.confidence, status: m.status, objects: r.objects as unknown as Prisma.InputJsonValue, mixed: r.mixed, hazardous: r.hazardous, modelVersion: r.modelVersion } });
      await this.db.aiClassificationLog.create({ data: { userId: me.id, modelVersion: r.modelVersion, latencyMs: Date.now() - t, status: m.status } });
      return this.view(c);
    } catch (e) {
      await this.db.aiClassificationLog.create({ data: { userId: me.id, latencyMs: Date.now() - t, status: 'GAGAL' } });
      await this.files.remove([imageId]);
      throw e;
    }
  }
  async mine(me: AuthUser, id: string) {
    const c = await this.db.wasteClassification.findFirst({ where: { id, userId: me.id } });
    if (!c) throw new NotFoundException('Hasil pindai tidak ditemukan');
    return c;
  }
  /** Perkiraan dari wadah, atau dari benda yang terlihat di foto. Selalu berupa rentang. */
  async volume(me: AuthUser, d: VolumeDto): Promise<VolumeEstimate> {
    const c = CONTAINERS.find((x) => x.code === d.container), objects = d.classificationId ? ((await this.mine(me, d.classificationId)).objects as unknown as Detected[]) : [];
    const cat = await this.db.wasteCategory.findUniqueOrThrow({ where: { code: d.category } });
    const local = (liters: number, basis: string): VolumeEstimate => ({ liters, min: Math.round(liters * 7) / 10, max: Math.round(liters * 13) / 10, kg: Math.round(liters * cat.density * 10) / 10, basis, note: 'Perkiraan, bukan hasil pengukuran. Berat sebenarnya ditimbang petugas atau bank sampah.' });
    if (d.liters) return local(d.liters, 'angka dari Anda');
    if (c) return local(c.liters * (d.count ?? 1), `${d.count ?? 1} x ${c.name}`);
    if (!objects.length) throw new BadRequestException('Pilih wadah dan jumlahnya untuk memperkirakan volume');
    try { const v = await this.ai.volume({ category: d.category, items: objects.map((o) => o.item) }); return { ...v, kg: Math.round(v.liters * cat.density * 10) / 10 }; } catch (e) {
      if (e instanceof ServiceUnavailableException) throw new BadRequestException('Pilih wadah dan jumlahnya untuk memperkirakan volume');
      throw e;
    }
  }
}

@ApiTags('Sampah') @Controller('waste')
export class WasteController {
  constructor(private db: PrismaService, private svc: WasteService, private ai: AiEngine, private audit: AuditService) {}
  @Public() @Get('categories') async categories() {
    return { categories: await this.db.wasteCategory.findMany({ include: { items: { where: { active: true }, orderBy: { name: 'asc' } } } }), containers: CONTAINERS };
  }
  /** Membangunkan AI Engine lebih awal saat warga membuka pemindai. */
  @Get('ai-status') async status() {
    if (!this.ai.configured) return { ready: false, configured: false };
    try { const h = await this.ai.health(); return { ready: h.ready, configured: true, modelVersion: h.modelVersion }; } catch { return { ready: false, configured: true }; }
  }
  @Post('classify') @HttpCode(200) @Throttle({ default: { limit: 12, ttl: 60_000 } }) @ApiConsumes('multipart/form-data') @ApiBody({ schema: { type: 'object', properties: { file: { type: 'string', format: 'binary' } } } })
  @UseInterceptors(FileInterceptor('file', IMAGE)) classify(@Me() me: AuthUser, @UploadedFile() f?: Express.Multer.File) {
    if (!f) throw new BadRequestException('Foto belum dipilih');
    return this.svc.classify(me, f.buffer);
  }
  @Get('classifications') async history(@Me() me: AuthUser, @Query() q: PageQuery) {
    const where = { userId: me.id };
    return paged(this.db.wasteClassification.findMany({ where, orderBy: { createdAt: 'desc' }, take: PAGE, skip: (q.page - 1) * PAGE }).then((r) => Promise.all(r.map((c) => this.svc.view(c)))), this.db.wasteClassification.count({ where }), q.page);
  }
  @Get('classification/:id') async one(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) { return this.svc.view(await this.svc.mine(me, id)); }
  @Patch('classification/:id') async correct(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: CorrectDto) {
    await this.svc.mine(me, id);
    if (d.item && !(await this.db.wasteItem.count({ where: { code: d.item, categoryCode: d.category } }))) throw new BadRequestException('Jenis sampah tidak sesuai kategorinya');
    return this.svc.view(await this.db.wasteClassification.update({ where: { id }, data: { correctedCategory: d.category, correctedItem: d.item ?? null, correctedAt: new Date() } }));
  }
  @Post('volume') @HttpCode(200) volume(@Me() me: AuthUser, @Body() d: VolumeDto) { return this.svc.volume(me, d); }

  /** Seberapa sering warga mengoreksi AI: ukuran mutu di lapangan, bukan di laboratorium. */
  @Get('ai-quality') @Perm('ai.manage') async quality(@Me() me: AuthUser, @Query() q: PageQuery) {
    const scope = orgScope(me, q.orgId), where: Prisma.WasteClassificationWhereInput = scope ? { user: { membership: { orgId: scope } } } : {};
    const [total, byStatus, corrected, changed, recent] = await Promise.all([
      this.db.wasteClassification.count({ where }), this.db.wasteClassification.groupBy({ by: ['status'], where, _count: true }), this.db.wasteClassification.count({ where: { ...where, correctedAt: { not: null } } }),
      this.db.wasteClassification.findMany({ where: { ...where, correctedAt: { not: null }, status: 'DIKENALI' }, select: { categoryCode: true, correctedCategory: true }, take: 5000 }),
      this.db.wasteClassification.findMany({ where, orderBy: { createdAt: 'desc' }, take: 20, select: { id: true, itemCode: true, categoryCode: true, confidence: true, status: true, correctedCategory: true, correctedItem: true, createdAt: true, modelVersion: true } }),
    ]);
    return { total, byStatus: Object.fromEntries(byStatus.map((s) => [s.status, s._count])), corrected, wrongCategory: changed.filter((c) => c.categoryCode !== c.correctedCategory).length, recent };
  }
  @Patch('categories/:code') @Perm('category.manage') async setCategory(@Me() me: AuthUser, @Param('code') code: string, @Body() d: CategoryDto) {
    if (!CODES.includes(code as CategoryCode)) throw new NotFoundException('Kategori tidak ditemukan');
    const r = await this.db.wasteCategory.update({ where: { code: code as CategoryCode }, data: d });
    await this.audit.log(me, 'KATEGORI_DIUBAH', 'waste_category', code, d);
    return r;
  }
  @Patch('items/:code') @Perm('category.manage') async setItem(@Me() me: AuthUser, @Param('code') code: string, @Body() d: ItemDto) {
    const r = await this.db.wasteItem.update({ where: { code }, data: d });
    await this.audit.log(me, 'JENIS_SAMPAH_DIUBAH', 'waste_item', code, d);
    return r;
  }
}
