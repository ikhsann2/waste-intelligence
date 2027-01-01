import { Type } from 'class-transformer';
import { IsInt, IsLatitude, IsLongitude, IsOptional, IsString, IsUUID, Matches, Max, MaxLength, Min } from 'class-validator';

export const HHMM = /^([01]\d|2[0-3]):[0-5]\d$/;
export const YMD = /^\d{4}-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$/;
export class OrgQuery { @IsOptional() @IsUUID() orgId?: string; }
export class PageQuery extends OrgQuery {
  @Type(() => Number) @IsInt() @Min(1) @Max(10_000) page = 1;
  @IsOptional() @IsString() @MaxLength(80) q?: string;
}
export class RangeQuery extends OrgQuery {
  @IsOptional() @Matches(YMD, { message: 'Tanggal tidak valid' }) from?: string;
  @IsOptional() @Matches(YMD, { message: 'Tanggal tidak valid' }) to?: string;
}
export class PointDto {
  @Type(() => Number) @IsLatitude({ message: 'Titik lokasi tidak valid' }) lat: number;
  @Type(() => Number) @IsLongitude({ message: 'Titik lokasi tidak valid' }) lng: number;
}
export class NoteDto { @IsOptional() @IsString() @MaxLength(500) note?: string; }
export const PAGE = 30;
export const paged = async <T>(rows: Promise<T[]>, count: Promise<number>, page: number) => { const [items, total] = await Promise.all([rows, count]); return { items, total, page, pages: Math.max(1, Math.ceil(total / PAGE)) }; };
