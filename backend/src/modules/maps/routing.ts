import { Injectable, Logger } from '@nestjs/common';
import { haversine, Point } from '../../common/geo';

export type MatrixSource = 'google' | 'osrm' | 'garis-lurus';
export interface Matrix { distance: number[][]; duration: number[][]; source: MatrixSource }
export interface Leg { geometry: [number, number][]; distance: number; duration: number; source: MatrixSource }
export const SOURCE_TEXT: Record<MatrixSource, string> = { google: 'Google Routes, memperhitungkan lalu lintas', osrm: 'jalan OpenStreetMap, tanpa data kemacetan', 'garis-lurus': 'jarak garis lurus, BUKAN jarak jalan' };

/** Jarak tempuh lewat jalan. Urutannya: Google Routes (bila ada kunci), OSRM, lalu garis lurus yang selalu diberi label apa adanya. */
@Injectable()
export class RoutingService {
  private log = new Logger('Rute');
  private google = process.env.GOOGLE_MAPS_API_KEY;
  private osrm = (process.env.OSRM_URL ?? 'https://router.project-osrm.org').replace(/\/$/, '');
  private async json<T>(url: string, init: RequestInit = {}): Promise<T> {
    const r = await fetch(url, { ...init, headers: { 'user-agent': 'WasteIntelligence/1.0 (+https://github.com/ikhsann2/waste-intelligence)', ...init.headers }, signal: AbortSignal.timeout(12_000) });
    if (!r.ok) throw new Error(`HTTP ${r.status}`);
    return (await r.json()) as T;
  }
  straight(p: Point[]): Matrix {
    const distance = p.map((a) => p.map((b) => Math.round(haversine(a, b))));
    return { distance, duration: distance.map((r) => r.map((d) => Math.round(d / 5.5))), source: 'garis-lurus' };
  }
  async matrix(p: Point[]): Promise<Matrix> {
    if (this.google && p.length <= 25) try {
      const w = p.map((x) => ({ waypoint: { location: { latLng: { latitude: x.lat, longitude: x.lng } } } })), m = this.straight(p);
      const r = await this.json<{ originIndex: number; destinationIndex: number; distanceMeters?: number; duration?: string }[]>('https://routes.googleapis.com/distanceMatrix/v2:computeRouteMatrix', { method: 'POST', headers: { 'content-type': 'application/json', 'x-goog-api-key': this.google, 'x-goog-fieldmask': 'originIndex,destinationIndex,distanceMeters,duration' }, body: JSON.stringify({ origins: w, destinations: w, travelMode: 'DRIVE', routingPreference: 'TRAFFIC_AWARE' }) });
      for (const e of r) { m.distance[e.originIndex][e.destinationIndex] = e.distanceMeters ?? 0; m.duration[e.originIndex][e.destinationIndex] = parseInt(e.duration ?? '0', 10); }
      return { ...m, source: 'google' };
    } catch (e) { this.log.warn(`Google: ${(e as Error).message}`); }
    if (this.osrm && p.length <= 100) try {
      const r = await this.json<{ code: string; distances: (number | null)[][]; durations: (number | null)[][] }>(`${this.osrm}/table/v1/driving/${p.map((x) => `${x.lng},${x.lat}`).join(';')}?annotations=duration,distance`);
      if (r.code !== 'Ok' || r.durations.flat().some((x) => x === null)) throw new Error('rute tidak lengkap');
      return { distance: (r.distances as number[][]).map((x) => x.map(Math.round)), duration: (r.durations as number[][]).map((x) => x.map(Math.round)), source: 'osrm' };
    } catch (e) { this.log.warn(`OSRM: ${(e as Error).message}`); }
    return this.straight(p);
  }
  async path(p: Point[]): Promise<Leg> {
    if (this.osrm && p.length >= 2 && p.length <= 80) try {
      const r = await this.json<{ code: string; routes: { geometry: { coordinates: [number, number][] }; distance: number; duration: number }[] }>(`${this.osrm}/route/v1/driving/${p.map((x) => `${x.lng},${x.lat}`).join(';')}?overview=simplified&geometries=geojson`);
      if (r.code === 'Ok' && r.routes[0]) return { geometry: r.routes[0].geometry.coordinates.map(([lng, lat]) => [lat, lng]), distance: Math.round(r.routes[0].distance), duration: Math.round(r.routes[0].duration), source: 'osrm' };
    } catch (e) { this.log.warn(`OSRM: ${(e as Error).message}`); }
    const distance = p.slice(1).reduce((a, b, i) => a + haversine(p[i], b), 0);
    return { geometry: p.map((x) => [x.lat, x.lng]), distance: Math.round(distance), duration: Math.round(distance / 5.5), source: 'garis-lurus' };
  }
}
