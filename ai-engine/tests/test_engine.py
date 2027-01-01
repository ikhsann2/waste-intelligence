"""Uji AI Engine dengan model asli. Foto contoh dari TrashBusters/combined (MIT), bagian data uji."""
import io, os, pathlib, sys

os.environ['AI_ENGINE_KEY'] = 'k' * 32
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
import pytest
from fastapi.testclient import TestClient
from PIL import Image

from main import app
from prediction.forecast import forecast
from route_optimization.solver import solve

FOTO = pathlib.Path(__file__).parent / 'foto'
H = {'x-engine-key': 'k' * 32}


@pytest.fixture(scope='module')
def api():
    with TestClient(app) as c:
        yield c


@pytest.mark.parametrize('name,category', [('botol', 'ANORGANIK'), ('kaleng', 'ANORGANIK'), ('kardus', 'ANORGANIK'), ('makanan', 'ORGANIK'), ('obat', 'B3'), ('popok', 'RESIDU')])
def test_foto_asli(api, name, category):
    r = api.post('/classify', content=(FOTO / f'contoh-{name}.jpg').read_bytes(), headers=H)
    assert r.status_code == 200
    d = r.json()
    assert d['result']['category'] == category and d['result']['status'] == 'DIKENALI' and 0 < d['result']['confidence'] <= 1
    assert d['hazardous'] == (category == 'B3')


def test_gambar_kosong_tidak_ditebak(api):
    b = io.BytesIO(); Image.new('RGB', (400, 400), (0, 0, 0)).save(b, 'JPEG')
    assert api.post('/classify', content=b.getvalue(), headers=H).json()['result']['status'] != 'DIKENALI'


def test_keamanan(api):
    assert api.post('/classify', content=b'x').status_code == 401
    assert api.post('/classify', content=b'x', headers={'x-engine-key': 'salah'}).status_code == 401
    assert api.post('/classify', content=b'bukan gambar', headers=H).status_code == 422
    assert api.post('/classify', content=b'0' * (9 * 1024 * 1024), headers=H).status_code == 413
    assert api.get('/docs').status_code == 404 and api.get('/openapi.json').status_code == 404


def test_volume(api):
    d = api.post('/volume', json={'category': 'ANORGANIK', 'items': ['botol_plastik', 'kardus']}, headers=H).json()
    assert d['min'] < d['liters'] == 31 < d['max'] and 'Perkiraan' in d['note']


LINE = [[abs(a - b) * 1000 for b in range(6)] for a in range(6)]


def test_rute_urut_dan_kapasitas():
    s = solve(LINE, LINE, [10] * 5, [0] * 5, [{'capacity': 100, 'seconds': 36000}])
    assert s['routes'][0]['stops'] == [1, 2, 3, 4, 5] and not s['dropped'] and s['routes'][0]['distance'] == 5000
    s = solve(LINE, LINE, [10] * 5, [0, 0, 0, 0, 3], [{'capacity': 20, 'seconds': 36000}])
    assert len(s['dropped']) == 3 and 5 not in s['dropped'] and s['routes'][0]['load'] <= 20


def test_rute_jam_kerja_dan_jenis():
    assert len(solve(LINE, LINE, [1] * 5, [0] * 5, [{'capacity': 100, 'seconds': 2500}])['dropped']) >= 3
    s = solve(LINE, LINE, [1] * 5, [0] * 5, [{'capacity': 9, 'seconds': 36000}, {'capacity': 9, 'seconds': 36000}], allowed=[[1]] * 5)
    assert s['routes'][0]['stops'] == [] and sorted(s['routes'][1]['stops']) == [1, 2, 3, 4, 5]


def test_rute_menolak_matriks_rusak(api):
    assert api.post('/routes/optimize', json={'distance': [[0, 1]], 'duration': [[0]], 'demands': [], 'priorities': [], 'vehicles': [{'capacity': 1, 'seconds': 1}]}, headers=H).status_code == 422


def test_prediksi_jujur_saat_data_kurang():
    assert forecast('2027-01-01', [5] * 10)['enough'] is False
    f = forecast('2026-10-05', [30 if i % 7 == 5 else 10 for i in range(70)])
    assert f['enough'] and len(f['days']) == 7 and f['mae'] <= f['baselineMae'] and max(f['days'], key=lambda d: d['value'])['date'] == '2026-12-19'
