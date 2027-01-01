export const TZ = process.env.APP_TIMEZONE ?? 'Asia/Makassar';
export const DAY = 86_400_000, MINUTE = 60_000;
/** Tanggal lokal wilayah layanan, format YYYY-MM-DD. */
export const localDate = (d = new Date()) => new Intl.DateTimeFormat('en-CA', { timeZone: TZ, year: 'numeric', month: '2-digit', day: '2-digit' }).format(d);
export const localTime = (d = new Date()) => new Intl.DateTimeFormat('en-GB', { timeZone: TZ, hour: '2-digit', minute: '2-digit', hourCycle: 'h23' }).format(d);
/** Kolom DATE disimpan sebagai tengah malam UTC. */
export const dbDate = (ymd: string) => new Date(`${ymd}T00:00:00.000Z`);
export const addDays = (ymd: string, n: number) => new Date(dbDate(ymd).getTime() + n * DAY).toISOString().slice(0, 10);
/** 1 = Senin ... 7 = Minggu */
export const weekday = (ymd: string) => dbDate(ymd).getUTCDay() || 7;
/** Awal hari lokal sebagai waktu mutlak. */
export function startOfDay(ymd: string): Date {
  const guess = dbDate(ymd).getTime();
  const p = Object.fromEntries(new Intl.DateTimeFormat('en-US', { timeZone: TZ, hourCycle: 'h23', year: 'numeric', month: 'numeric', day: 'numeric', hour: 'numeric', minute: 'numeric' }).formatToParts(guess).map((x) => [x.type, Number(x.value)]));
  return new Date(guess - (Date.UTC(p.year, p.month - 1, p.day, p.hour, p.minute) - guess));
}
export const minutes = (hhmm: string) => Number(hhmm.slice(0, 2)) * 60 + Number(hhmm.slice(3, 5));
