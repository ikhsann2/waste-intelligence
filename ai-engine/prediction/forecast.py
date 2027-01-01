"""Prediksi harian dengan regresi ridge pada pola hari dalam minggu, tren, dan rata-rata terakhir.

Model hanya dipakai bila lebih akurat daripada tebakan sederhana (nilai hari yang sama minggu lalu, dirata-rata 4 minggu)
pada 14 hari terakhir yang disisihkan. Kalau tidak, tebakan sederhana itulah yang dipakai. Galat keduanya ikut dilaporkan.
"""
import datetime as dt

import numpy as np

MIN_DAYS = 21


def baseline(v: np.ndarray, i: int) -> float:
    same = [v[j] for j in range(i - 7, -1, -7)][:4]
    return float(np.mean(same)) if same else float(v[:i].mean())


def features(v: np.ndarray, i: int, wd: int, n: int) -> np.ndarray:
    x = np.zeros(10)
    x[wd] = 1
    x[7] = i / max(n, 1)
    x[8] = baseline(v, i)
    x[9] = v[max(0, i - 7):i].mean()
    return x


def fit(v: np.ndarray, wd: list[int], upto: int, lam=3.0):
    n = len(v)
    idx = range(7, upto)
    X, y = np.array([features(v, i, wd[i], n) for i in idx]), v[7:upto]
    s = np.maximum(np.abs(X).max(0), 1e-9)
    A = X / s
    return np.linalg.solve(A.T @ A + lam * np.eye(A.shape[1]), A.T @ y) / s


def forecast(start: str, values: list[float], horizon: int = 7) -> dict:
    v, d0 = np.array(values, float), dt.date.fromisoformat(start)
    base = {'historyDays': len(v), 'days': [], 'mae': None, 'baselineMae': None}
    if len(v) < MIN_DAYS or (v > 0).sum() < 7:
        return {**base, 'enough': False, 'method': 'belum ada', 'note': f'Riwayat baru {len(v)} hari. Prediksi muncul setelah ada minimal {MIN_DAYS} hari data dengan kegiatan di sedikitnya 7 hari.'}
    wd = [(d0 + dt.timedelta(i)).weekday() for i in range(len(v) + horizon)]
    hold = min(14, len(v) // 3)
    cut = len(v) - hold
    w = fit(v, wd, cut)
    ridge = np.array([max(0, features(v, i, wd[i], len(v)) @ w) for i in range(cut, len(v))])
    naive = np.array([baseline(v, i) for i in range(cut, len(v))])
    real = v[cut:]
    mr, mb = float(np.abs(ridge - real).mean()), float(np.abs(naive - real).mean())
    use = mr < mb
    err = (ridge if use else naive) - real
    lo, hi = np.quantile(-err, [0.1, 0.9])
    w = fit(v, wd, len(v))
    ext, out = v.copy(), []
    for k in range(horizon):
        i = len(v) + k
        p = max(0.0, float(features(ext, i, wd[i], len(v)) @ w)) if use else baseline(ext, i)
        ext = np.append(ext, p)
        out.append({'date': (d0 + dt.timedelta(i)).isoformat(), 'value': round(float(p), 1), 'low': round(float(max(0, p + min(lo, 0))), 1), 'high': round(float(p + max(hi, 0)), 1)})
    name = 'regresi ridge (hari, tren, rata-rata terakhir)' if use else 'rata-rata hari yang sama 4 minggu terakhir'
    return {**base, 'enough': True, 'days': out, 'method': name, 'mae': round(mr if use else mb, 2), 'baselineMae': round(mb, 2), 'note': f'Metode: {name}. Rata-rata meleset {str(round(mr if use else mb, 1)).replace('.', ',')} per hari pada {hold} hari uji terakhir.'}
