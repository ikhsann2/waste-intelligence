export interface Point { lat: number; lng: number }
/** Jarak garis lurus dalam meter. Bukan jarak tempuh. */
export function haversine(a: Point, b: Point): number {
  const r = Math.PI / 180, x = Math.sin(((b.lat - a.lat) * r) / 2) ** 2 + Math.cos(a.lat * r) * Math.cos(b.lat * r) * Math.sin(((b.lng - a.lng) * r) / 2) ** 2;
  return 2 * 6_371_000 * Math.asin(Math.sqrt(x));
}
