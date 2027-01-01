import { ArgumentsHost, BadRequestException, Catch, HttpException, ValidationPipe } from '@nestjs/common';
import { BaseExceptionFilter, HttpAdapterHost } from '@nestjs/core';
import { NestExpressApplication } from '@nestjs/platform-express';
import type { NextFunction, Request, Response } from 'express';
import helmet from 'helmet';
import { activity } from './common/activity';

/** Kesalahan database yang wajar diterjemahkan menjadi jawaban HTTP yang jelas; sisanya tidak membocorkan rincian. */
@Catch()
class DbErrorFilter extends BaseExceptionFilter {
  catch(e: unknown, host: ArgumentsHost) {
    const code = (e as { code?: string })?.code, map: Record<string, [string, number]> = { P2025: ['Data tidak ditemukan', 404], P2002: ['Data sudah ada', 409], P2003: ['Data terkait tidak valid', 400], LIMIT_FILE_SIZE: ['Ukuran foto maksimal 8 MB', 413] };
    super.catch(!(e instanceof HttpException) && code && map[code] ? new HttpException(...map[code]) : e, host);
  }
}

export function configure(app: NestExpressApplication) {
  app.set('trust proxy', 1);
  const tile = new URL((process.env.TILE_URL ?? 'https://tile.openstreetmap.org/').replace(/\{.*$/, '')).origin;
  app.use(helmet({
    crossOriginEmbedderPolicy: false, referrerPolicy: { policy: 'strict-origin-when-cross-origin' },
    contentSecurityPolicy: { directives: {
      defaultSrc: ["'self'"], scriptSrc: ["'self'", "'wasm-unsafe-eval'", 'blob:'], workerSrc: ["'self'", 'blob:'], styleSrc: ["'self'", "'unsafe-inline'"], imgSrc: ["'self'", 'data:', 'blob:', tile], mediaSrc: ["'self'", 'blob:'],
      fontSrc: ["'self'", 'data:', 'https://fonts.gstatic.com'], connectSrc: ["'self'", 'https://fonts.gstatic.com', 'blob:', 'data:', tile], objectSrc: ["'none'"], frameAncestors: ["'none'"], baseUri: ["'self'"], formAction: ["'self'"],
    } },
  }));
  app.use('/api', (_q: Request, r: Response, next: NextFunction) => { activity.touch(); r.setHeader('Cache-Control', 'no-store'); next(); });
  app.setGlobalPrefix('api');
  if (process.env.CORS_ORIGIN) app.enableCors({ origin: process.env.CORS_ORIGIN.split(',') });
  app.useGlobalPipes(new ValidationPipe({
    whitelist: true, forbidNonWhitelisted: true, transform: true,
    exceptionFactory: (errs) => { const first = (x: typeof errs): string => (x[0]?.constraints ? Object.values(x[0].constraints)[0] : x[0]?.children?.length ? first(x[0].children) : 'Data tidak valid'); return new BadRequestException(first(errs)); },
  }));
  app.useGlobalFilters(new DbErrorFilter(app.get(HttpAdapterHost).httpAdapter));
  app.enableShutdownHooks();
}
