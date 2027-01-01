import { Injectable, Logger, OnModuleDestroy } from '@nestjs/common';
import { Queue, Worker } from 'bullmq';
import Redis from 'ioredis';

type Handler = (data: any) => Promise<void>;
/** Pekerjaan latar: BullMQ bila REDIS_URL diisi (tahan restart, percobaan ulang), atau antrean dalam proses untuk server kecil tanpa Redis. */
@Injectable()
export class JobQueue implements OnModuleDestroy {
  private log = new Logger('Antrean');
  private handlers = new Map<string, Handler>();
  private conn?: Redis;
  private queue?: Queue;
  private worker?: Worker;
  private running = 0;
  private waiting: (() => void)[] = [];
  constructor() {
    if (!process.env.REDIS_URL) return;
    this.conn = new Redis(process.env.REDIS_URL, { maxRetriesPerRequest: null });
    this.queue = new Queue('wi', { connection: this.conn });
    this.worker = new Worker('wi', async (job) => { const h = this.handlers.get(job.name); if (h) await h(job.data); }, { connection: this.conn.duplicate(), concurrency: 4 });
    this.worker.on('failed', (job, e) => this.log.warn(`${job?.name}: ${e.message}`));
  }
  get engine() { return this.queue ? 'bullmq' : 'in-process'; }
  on(name: string, h: Handler) { this.handlers.set(name, h); }
  async add(name: string, data: object) {
    if (this.queue) { await this.queue.add(name, data, { attempts: 3, backoff: { type: 'exponential', delay: 2000 }, removeOnComplete: 500, removeOnFail: 500 }); return; }
    void this.local(name, data);
  }
  private async local(name: string, data: object) {
    if (this.running >= 4) await new Promise<void>((r) => this.waiting.push(r));
    this.running++;
    try {
      for (let i = 0; ; i++) {
        try { await this.handlers.get(name)?.(data); break; } catch (e) {
          if (i >= 2) { this.log.warn(`${name}: ${(e as Error).message}`); break; }
          await new Promise((r) => setTimeout(r, 2000 * 2 ** i).unref());
        }
      }
    } finally { this.running--; this.waiting.shift()?.(); }
  }
  async onModuleDestroy() { await this.worker?.close(); await this.queue?.close(); this.conn?.disconnect(); }
}
