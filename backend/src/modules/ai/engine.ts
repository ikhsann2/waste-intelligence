import { Injectable, Logger, ServiceUnavailableException } from '@nestjs/common';

export interface Detected { item: string | null; category: 'ORGANIK' | 'ANORGANIK' | 'RESIDU' | 'B3' | null; confidence: number; status: 'DIKENALI' | 'RAGU' | 'BUKAN_SAMPAH'; alternatives: { item: string; category: string; confidence: number }[]; box?: number[] }
export interface Classified { result: Detected; objects: Detected[]; mixed: boolean; hazardous: boolean; modelVersion: string }
export interface VolumeEstimate { liters: number; min: number; max: number; kg: number; basis: string; note: string }
export interface Solved { routes: { vehicle: number; stops: number[]; distance: number; duration: number; load: number; arrivals: number[] }[]; dropped: number[]; solver: string }
export interface Forecasted { enough: boolean; days: { date: string; value: number; low: number; high: number }[]; method: string; mae: number | null; baselineMae: number | null; historyDays: number; note: string }

/** Klien AI Engine (Python). Layanan gratis bisa tertidur, jadi panggilan pertama menunggu lebih lama. */
@Injectable()
export class AiEngine {
  private log = new Logger('AI Engine');
  private url = (process.env.AI_ENGINE_URL ?? '').replace(/\/$/, '');
  private key = process.env.AI_ENGINE_KEY ?? '';
  get configured() { return !!this.url; }
  private async call<T>(path: string, init: RequestInit, timeout: number): Promise<T> {
    if (!this.url) throw new ServiceUnavailableException('AI Engine belum dipasang. Pilih kategori secara manual');
    let r: Response;
    const signal = AbortSignal.timeout(timeout), send = () => fetch(this.url + path, { ...init, headers: { ...init.headers, 'x-engine-key': this.key }, signal });
    try {
      // Layanan yang sedang bangun menolak sambungan atau menjawab 502/503 selama beberapa detik.
      for (let i = 0; ; i++) {
        const last = i >= 8 || signal.aborted;
        try { r = await send(); if (last || ![502, 503, 504].includes(r.status)) break; } catch (e) { if (last || signal.aborted) throw e; }
        await new Promise((ok) => setTimeout(ok, 3_000));
      }
    } catch (e) {
      this.log.warn(`${path}: ${(e as Error).message}`);
      throw new ServiceUnavailableException('AI sedang bersiap. Coba lagi sebentar, atau pilih kategori secara manual');
    }
    if (!r.ok) {
      const d = ((await r.json().catch(() => null)) as { detail?: string } | null)?.detail;
      this.log.warn(`${path}: ${r.status} ${typeof d === 'string' ? d : ''}`);
      throw new ServiceUnavailableException(r.status === 422 && typeof d === 'string' ? d : 'AI sedang tidak tersedia. Coba lagi, atau pilih kategori secara manual');
    }
    return (await r.json()) as T;
  }
  private post<T>(path: string, body: object, timeout = 70_000) { return this.call<T>(path, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) }, timeout); }
  classify(image: Buffer) { return this.call<Classified>('/classify', { method: 'POST', headers: { 'content-type': 'image/jpeg' }, body: new Uint8Array(image) }, 90_000); }
  volume(b: { category: string; container?: string; containerLiters?: number; count?: number; items?: (string | null)[] }) { return this.post<VolumeEstimate>('/volume', b, 8_000); }
  solve(b: object) { return this.post<Solved>('/routes/optimize', b); }
  forecast(b: object) { return this.post<Forecasted>('/forecast', b); }
  health() { return this.call<{ status: string; modelVersion: string | null; ready: boolean }>('/health', {}, 60_000); }
}
