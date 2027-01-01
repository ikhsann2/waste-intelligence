import { BadRequestException, Controller, Get, HttpCode, Injectable, Logger, NotFoundException, Param, ParseUUIDPipe, Post, Query, Res, UploadedFile, UseInterceptors } from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiBody, ApiConsumes, ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { DeleteObjectCommand, GetObjectCommand, PutObjectCommand, S3Client } from '@aws-sdk/client-s3';
import { IsIn } from 'class-validator';
import type { Response } from 'express';
import sharp from 'sharp';
import { AuthUser, Me, Public } from '../../common/auth';
import { decrypt, encrypt, mac, randomToken, safeEqual, sha256 } from '../../common/crypto';
import { PrismaService } from '../../common/prisma.service';

const PURPOSES = ['permintaan', 'laporan', 'bukti', 'profil', 'pindai'] as const;
export type Purpose = (typeof PURPOSES)[number];
class PurposeQuery { @IsIn(PURPOSES) purpose: Purpose; }
export const IMAGE = { storage: undefined, limits: { fileSize: 8 * 1024 * 1024, files: 1 } };
sharp.cache(false); sharp.concurrency(1);

/**
 * Foto disimpan terenkripsi (AES-256-GCM) di object storage yang cocok dengan S3, atau di database bila object storage belum disiapkan.
 * Setiap foto dibaca dan digambar ulang: berkas yang bukan gambar ditolak, dan data tersembunyi seperti titik GPS di foto ikut hilang.
 */
@Injectable()
export class FileService {
  private log = new Logger('Berkas');
  private bucket = process.env.S3_BUCKET;
  private s3 = this.bucket ? new S3Client({
    region: process.env.S3_REGION ?? 'auto', endpoint: process.env.S3_ENDPOINT, forcePathStyle: !!process.env.S3_ENDPOINT,
    credentials: { accessKeyId: process.env.S3_ACCESS_KEY_ID ?? '', secretAccessKey: process.env.S3_SECRET_ACCESS_KEY ?? '' },
  }) : null;
  constructor(private db: PrismaService) {}
  get engine() { return this.s3 ? 's3' : 'database'; }

  async clean(raw: Buffer, max = 1600): Promise<Buffer> {
    try {
      const im = sharp(raw, { limitInputPixels: 50_000_000, failOn: 'error' }), m = await im.metadata();
      if (!['jpeg', 'png', 'webp', 'heif'].includes(m.format ?? '') || (m.width ?? 0) < 64 || (m.height ?? 0) < 64) throw new Error();
      return await im.rotate().resize(max, max, { fit: 'inside', withoutEnlargement: true }).flatten({ background: '#fff' }).jpeg({ quality: 80, mozjpeg: true }).toBuffer();
    } catch { throw new BadRequestException('Berkas bukan foto yang dapat dibaca. Gunakan JPG, PNG, atau WEBP'); }
  }
  async save(me: AuthUser, raw: Buffer, purpose: Purpose) {
    const image = await this.clean(raw, purpose === 'profil' ? 512 : 1600), body = encrypt(image), key = `${purpose}/${randomToken(24)}`;
    if (this.s3) await this.s3.send(new PutObjectCommand({ Bucket: this.bucket, Key: key, Body: body, ContentType: 'application/octet-stream' }));
    const f = await this.db.storedFile.create({ data: { ownerId: me.id, orgId: me.orgId, purpose, mime: 'image/jpeg', size: image.length, sha256: sha256(image), ...(this.s3 ? { objectKey: key } : { data: new Uint8Array(body) }) } });
    return { id: f.id, url: this.url(f.id), image };
  }
  async read(id: string): Promise<Buffer> {
    const f = await this.db.storedFile.findUnique({ where: { id } });
    if (!f) throw new NotFoundException('Foto tidak ditemukan');
    const blob = f.data ?? (await (await this.s3!.send(new GetObjectCommand({ Bucket: this.bucket, Key: f.objectKey! }))).Body!.transformToByteArray());
    return decrypt(blob);
  }
  async remove(ids: string[]) {
    for (const f of await this.db.storedFile.findMany({ where: { id: { in: ids } }, select: { id: true, objectKey: true } })) {
      if (f.objectKey && this.s3) await this.s3.send(new DeleteObjectCommand({ Bucket: this.bucket, Key: f.objectKey })).catch((e) => this.log.warn(e.message));
      await this.db.storedFile.delete({ where: { id: f.id } });
    }
  }
  /** Tautan bertanda tangan, berlaku 15-30 menit. Dibulatkan supaya ponsel bisa memakai cache. */
  url(id: string | null | undefined): string | null {
    if (!id) return null;
    const exp = (Math.floor(Date.now() / 900_000) + 2) * 900;
    return `/api/files/${id}?e=${exp}&s=${mac('file', `${id}.${exp}`)}`;
  }
  check(id: string, e: string, s: string) { return /^\d{10}$/.test(e ?? '') && Number(e) * 1000 > Date.now() && typeof s === 'string' && safeEqual(s, mac('file', `${id}.${e}`)); }
  /** Foto yang dilampirkan harus milik pengirimnya dan belum dipakai untuk keperluan lain. */
  async owned(me: AuthUser, ids: string[], purpose: Purpose[]) {
    if (!ids.length) return;
    const n = await this.db.storedFile.count({ where: { id: { in: ids }, ownerId: me.id, purpose: { in: purpose } } });
    if (n !== new Set(ids).size) throw new BadRequestException('Foto tidak ditemukan. Unggah ulang foto');
  }
}

@ApiTags('Berkas') @Controller('files')
export class FileController {
  constructor(private files: FileService) {}
  @Post() @HttpCode(201) @Throttle({ default: { limit: 40, ttl: 60_000 } }) @ApiConsumes('multipart/form-data') @ApiBody({ schema: { type: 'object', properties: { file: { type: 'string', format: 'binary' } } } })
  @UseInterceptors(FileInterceptor('file', IMAGE)) async upload(@Me() me: AuthUser, @Query() q: PurposeQuery, @UploadedFile() f?: Express.Multer.File) {
    if (!f) throw new BadRequestException('Foto belum dipilih');
    const { id, url } = await this.files.save(me, f.buffer, q.purpose);
    return { id, url };
  }
  @Public() @Get(':id') async get(@Param('id', ParseUUIDPipe) id: string, @Query('e') e: string, @Query('s') s: string, @Res() res: Response) {
    if (!this.files.check(id, e, s)) throw new NotFoundException('Tautan foto sudah kedaluwarsa');
    const b = await this.files.read(id);
    res.set({ 'Content-Type': 'image/jpeg', 'Cache-Control': 'private, max-age=900', 'Content-Security-Policy': "default-src 'none'", 'Cross-Origin-Resource-Policy': 'same-origin' }).send(b);
  }
}
