import './config/secrets';
import 'reflect-metadata';
import { NestFactory } from '@nestjs/core';
import { NestExpressApplication } from '@nestjs/platform-express';
import { IoAdapter } from '@nestjs/platform-socket.io';
import { SwaggerModule } from '@nestjs/swagger';
import { createAdapter } from '@socket.io/redis-adapter';
import * as fs from 'fs';
import Redis from 'ioredis';
import * as path from 'path';
import { Server, ServerOptions } from 'socket.io';
import { AppModule } from './app.module';
import { openapi } from './config/swagger';
import { configure } from './setup';

/** Redis menyatukan siaran real-time bila server dijalankan lebih dari satu. */
class RedisIoAdapter extends IoAdapter {
  private pub = new Redis(process.env.REDIS_URL!);
  private sub = this.pub.duplicate();
  createIOServer(port: number, options?: ServerOptions): Server { const s = super.createIOServer(port, options) as Server; s.adapter(createAdapter(this.pub, this.sub)); return s; }
}

async function main() {
  const app = await NestFactory.create<NestExpressApplication>(AppModule);
  if (process.env.REDIS_URL) app.useWebSocketAdapter(new RedisIoAdapter(app));
  configure(app);
  if (process.env.OPENAPI_OUT) { fs.writeFileSync(process.env.OPENAPI_OUT, JSON.stringify(openapi(app), null, 1)); await app.close(); return; }
  // Halaman dokumentasi API. Di server umum dimatikan kecuali SWAGGER=on; salinannya ada di docs/openapi.json.
  if (process.env.SWAGGER === 'on' || (process.env.NODE_ENV !== 'production' && process.env.SWAGGER !== 'off')) SwaggerModule.setup('api/docs', app, openapi(app));
  const web = process.env.WEB_DIR ?? path.join(process.cwd(), 'public');
  if (fs.existsSync(path.join(web, 'index.html'))) app.useStaticAssets(web);
  await app.listen(process.env.PORT ?? 3000, '0.0.0.0');
}
void main();
