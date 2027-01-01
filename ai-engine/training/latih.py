"""Melatih dan MENGUJI kepala klasifikasi sampah. Dijalankan oleh .github/workflows/model.yml.

Dataset (diunduh saat latihan, tidak disimpan di repo):
  TrashBusters/combined  MIT        label rinci, sudah terbagi latih/validasi/uji
  RealWaste (UCI 908)    CC BY 4.0  foto asli di tempat pembuangan akhir
  omasteam/waste-garbage-management-dataset  MIT  hanya baterai, pakaian, sepatu
  4w4kt/waste-dataset-image  lisensi tidak dinyatakan, HANYA untuk menguji lampu dan elektronik
  frgfm/imagenette (Apache-2.0) dan jxie/flickr8k  foto sehari-hari yang bukan sampah. Empat jenis benda imagenette
                         sengaja tidak ikut dilatih, supaya penolakannya diuji pada hal yang belum pernah dilihat
  keremberke/indoor-scene-classification (MIT Indoor Scenes, MIT)  foto ruangan tanpa sampah. Sepuluh jenis ruangan
                         tidak ikut dilatih dan dipakai untuk menguji
"""
import collections, hashlib, io, json, pathlib, random, sys, time, urllib.request, zipfile
from concurrent.futures import ThreadPoolExecutor

import numpy as np
import torch
from PIL import Image, ImageEnhance

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
from classification import model as M  # noqa: E402

OUT = pathlib.Path('hasil'); OUT.mkdir(exist_ok=True)
random.seed(7); np.random.seed(7); torch.manual_seed(7)
T = {c: i for i, c in enumerate(M.TRAINED)}
PLASTIC, METAL, PAPER = ['botol_plastik', 'kantong_plastik', 'kemasan_plastik', 'styrofoam'], ['kaleng', 'logam', 'aerosol'], ['kertas', 'gelas_kertas', 'karton_minuman', 'tisu_kotor']
# Label asal -> jenis di aplikasi. Lebih dari satu berarti labelnya hanya menyebut bahan, jadi model bebas memilih salah satunya.
MAP = {
    'biological': ['sisa_makanan', 'daun'], 'eggshells': ['sisa_makanan'], 'food_waste': ['sisa_makanan'], 'coffee_grounds': ['sisa_makanan'], 'tea_bags': ['sisa_makanan'], 'A_Foods': ['sisa_makanan'],
    'plastic': PLASTIC, 'plastic_soda_bottles': ['botol_plastik'], 'plastic_water_bottles': ['botol_plastik'], 'plastic_detergent_bottles': ['botol_plastik'], 'O_Plastic Bottle': ['botol_plastik'],
    'plastic_shopping_bags': ['kantong_plastik'], 'plastic_trash_bags': ['kantong_plastik'], 'N_Plastic Bag': ['kantong_plastik'],
    'disposable_plastic_cutlery': ['kemasan_plastik'], 'plastic_cup_lids': ['kemasan_plastik'], 'plastic_food_containers': ['kemasan_plastik'], 'plastic_straws': ['kemasan_plastik'], 'Q_Plastic Containers': ['kemasan_plastik'], 'R_Plastic Cups': ['kemasan_plastik'],
    'styrofoam_cups': ['styrofoam'], 'styrofoam_food_containers': ['styrofoam'],
    'paper': PAPER, 'magazines': ['kertas'], 'newspaper': ['kertas'], 'office_paper': ['kertas'], 'D_Newspaper': ['kertas'], 'F_Papers': ['kertas'], 'paper_cups': ['gelas_kertas'], 'E_Paper Cups': ['gelas_kertas'], 'S_Tetra Pak': ['karton_minuman'],
    'cardboard': ['kardus'], 'cardboard_boxes': ['kardus'], 'cardboard_packaging': ['kardus'], 'C_Cardboard': ['kardus'],
    'metal': METAL, 'aluminum_food_cans': ['kaleng'], 'aluminum_soda_cans': ['kaleng'], 'steel_food_cans': ['kaleng'], 'K_Beverage Cans': ['kaleng'], 'M_Metal Containers': ['logam'], 'aerosol_cans': ['aerosol'],
    'glass': ['kaca'], 'glass_beverage_bottles': ['kaca'], 'glass_cosmetic_containers': ['kaca'], 'glass_food_jars': ['kaca'], 'G_Brown Glass': ['kaca'], 'I_Green Glass': ['kaca'], 'J_White Glass': ['kaca'],
    'clothing': ['tekstil'], 'shoes': ['tekstil'], 'Y_Medicine and Medicine Strip': ['obat'], 'H_Porcelin': ['keramik'], 'L_Construction Scrap': ['puing'],
    'V_Gloves': ['limbah_medis'], 'W_Masks': ['limbah_medis'], 'X_Bandai': ['limbah_medis'], 'Z_A_Diaper': ['popok'],
    'trash': ['campuran', 'popok', 'tisu_kotor', 'styrofoam', 'kemasan_plastik', 'limbah_medis', 'keramik', 'gelas_kertas'],
}
REAL = {'Cardboard': ['kardus'], 'Food Organics': ['sisa_makanan'], 'Glass': ['kaca'], 'Metal': METAL, 'Miscellaneous Trash': ['campuran', 'popok', 'tisu_kotor', 'styrofoam', 'limbah_medis', 'keramik', 'puing'], 'Paper': PAPER, 'Plastic': PLASTIC, 'Textile Trash': ['tekstil'], 'Vegetation': ['daun']}


def fetch(url, to):
    if not pathlib.Path(to).exists():
        req = urllib.request.Request(url, headers={'User-Agent': 'waste-intelligence-training'})
        with urllib.request.urlopen(req, timeout=300) as r, open(to, 'wb') as f:
            while b := r.read(1 << 20):
                f.write(b)
    return to


def prepare_models():
    """int8 dengan reduce_range: hasilnya sama di prosesor lama maupun baru."""
    from onnxruntime.quantization import QuantType, quantize_dynamic
    from onnxruntime.quantization.shape_inference import quant_pre_process
    hf = 'https://huggingface.co/Xenova/clip-vit-base-patch32/resolve/main/'
    fetch(hf + 'onnx/vision_model.onnx', 'vision.onnx'); fetch(hf + 'onnx/text_model.onnx', 'text.onnx'); fetch(hf + 'tokenizer.json', 'tokenizer.json')
    to = OUT / 'clip-vit-b32-vision-int8.onnx'
    if not to.exists():
        quant_pre_process('vision.onnx', 'vision-p.onnx', skip_symbolic_shape=True)
        quantize_dynamic('vision-p.onnx', to, per_channel=True, reduce_range=True, weight_type=QuantType.QInt8, op_types_to_quantize=['MatMul'])
    fetch('https://github.com/Megvii-BaseDetection/YOLOX/releases/download/0.1.1rc0/yolox_tiny.onnx', OUT / 'yolox_tiny.onnx')


def text_embeddings():
    from tokenizers import Tokenizer
    import onnxruntime as ort
    tok, s = Tokenizer.from_file('tokenizer.json'), ort.InferenceSession('text.onnx')
    def enc(t):
        e = np.zeros(512, np.float32)
        for tpl in ('{}', 'a photo of {}', 'a close-up photo of {} thrown away as garbage'):
            s_ = tpl.format(t.removeprefix('a photo of ') if tpl != '{}' else t)
            names = {i.name for i in s.get_inputs()}
            ids = np.array([tok.encode(s_).ids], np.int64)
            feed = {'input_ids': ids, **({'attention_mask': np.ones_like(ids)} if 'attention_mask' in names else {})}
            v = s.run(['text_embeds'], feed)[0][0]
            e += v / np.linalg.norm(v)
            if t in M.SPEC['negatives']:
                break
        return e / np.linalg.norm(e)
    names, vec = [], []
    for k, v in M.ITEMS.items():
        for p in v['prompts']:
            names.append(k); vec.append(enc(p))
    for p in M.SPEC['negatives']:
        names.append('-'); vec.append(enc(p))
    return names, np.array(vec, np.float32)


enc = None
def embed(images):
    """images: iterator PIL. Mengembalikan matriks embedding."""
    global enc
    enc = enc or M.Encoder(OUT / 'clip-vit-b32-vision-int8.onnx', threads=4)
    out, buf = [], []
    def prep(im):
        im = im.convert('RGB'); im.thumbnail((1280, 1280)); return M.clip_input(im)
    with ThreadPoolExecutor(4) as ex:
        def flush():
            out.append(enc(np.stack(list(ex.map(prep, buf))))); buf.clear()
        for im in images:
            buf.append(im)
            if len(buf) == 64:
                flush()
        if buf:
            flush()
    return np.concatenate(out)


def cached(name, fn):
    p = pathlib.Path(f'cache-{name}.npz')
    if not p.exists():
        t = time.time(); e, lab = fn(); np.savez(p, e=e, lab=np.array(lab)); print(name, e.shape, f'{time.time() - t:.0f}s', flush=True)
    z = np.load(p); return z['e'], [str(x) for x in z['lab']]


def everyday(split, n):
    from datasets import load_dataset
    d = load_dataset('jxie/flickr8k', split=split, streaming=True)
    return embed(r['image'] for _, r in zip(range(n), d)), ['foto'] * n


def hf(name, split, label, keep=None, limit=None, revision=None, config=None):
    from datasets import load_dataset
    for n in range(4):
        try:
            d = load_dataset('parquet', data_files=f'hf://datasets/{name}@refs%2Fconvert%2Fparquet/{config}/{split}/*.parquet', split='train') if config else load_dataset(name, split=split, revision=revision); break
        except Exception as e:  # batas unduhan Hugging Face: tunggu lalu lanjutkan
            if n == 3: raise
            print('coba lagi', name, str(e)[:120], flush=True); time.sleep(90 * (n + 1))
    f = d.features[label]
    lab = [f.int2str(x) if hasattr(f, 'int2str') else str(x) for x in d[label]]
    idx = [i for i, x in enumerate(lab) if keep is None or x in keep]
    if limit:
        by = collections.defaultdict(list)
        for i in random.sample(idx, len(idx)): by[lab[i]].append(i)
        idx = sorted(i for v in by.values() for i in v[:limit])
    return embed(d[i]['image'] for i in idx), [lab[i] for i in idx]


def realwaste():
    z = zipfile.ZipFile(fetch('https://archive.ics.uci.edu/static/public/908/realwaste.zip', 'realwaste.zip'))
    n = [x for x in z.namelist() if x.lower().endswith('.jpg') and '__MACOSX' not in x]
    return embed(Image.open(io.BytesIO(z.read(x))) for x in n), [x.split('/')[-2] for x in n]


def mask(labels, mp):
    m = np.zeros((len(labels), len(T)), np.float32)
    for i, x in enumerate(labels):
        for c in mp.get(x, []): m[i, T[c]] = 1
    return m


prepare_models()
names, text = text_embeddings()
parts = {'train': [], 'val': [], 'test': []}   # (embedding, mask, sumber)
for split, key in (('train', 'train'), ('validation', 'val'), ('test', 'test')):
    e, lab = cached(f'tb-{key}', lambda: hf('TrashBusters/combined', split, 'original_label'))
    print('belum dipetakan:', {x for x in lab if x not in MAP})
    parts[key].append((e, mask(lab, MAP), 'TrashBusters'))
def split_add(e, m, src):
    r = np.random.permutation(len(e)); a, b = int(.7 * len(r)), int(.85 * len(r))
    for key, ix in (('train', r[:a]), ('val', r[a:b]), ('test', r[b:])): parts[key].append((e[ix], m[ix], src))
e, lab = cached('realwaste', realwaste); rw = (e, mask(lab, REAL)); split_add(*rw, 'RealWaste')
om = 'omasteam/waste-garbage-management-dataset'
# Salinan parquet resmi Hugging Face: beberapa berkas besar, bukan puluhan ribu foto lepas.
e, lab = cached('omasteam', lambda: hf(om, 'train', 'label', {'battery', 'Battery', 'clothes', 'Clothes', 'shoes', 'Shoes'}, 900, 'refs/convert/parquet')); keep = set(lab); print('omasteam', collections.Counter(lab))
split_add(e, mask(lab, {x: ['baterai' if x.lower() == 'battery' else 'tekstil'] for x in keep}), 'Garbage V2')
e, lab = cached('tisu', lambda: hf('viola77data/recycling-dataset', 'train', 'label', {'paper towel'}))
split_add(e, mask(lab, {'paper towel': ['tisu_kotor']}), 'recycling-dataset')

SEEN, UNSEEN = {'English springer', 'church', 'French horn', 'gas pump', 'golf ball'}, {'tench', 'garbage truck', 'parachute', 'chain saw'}
NONE = {**{x: ['bukan_sampah'] for x in SEEN | UNSEEN}, 'foto': ['bukan_sampah']}
# Ruangan: kesalahan yang paling sering terjadi saat orang mencoba kamera di dalam rumah.
ROOMS_TEST = {'livingroom', 'computerroom', 'classroom', 'corridor', 'bathroom', 'restaurant', 'library', 'hospitalroom', 'garage', 'lobby'}
def rooms(split, n): return hf('keremberke/indoor-scene-classification', split, 'labels', None, n, config='full')
def room_split():
    e, lab = cached('ruangan', lambda: rooms('train', 45)); base = lambda x: x.lower().replace('_', '').replace(' ', '')
    t = np.array([base(x) in ROOMS_TEST for x in lab]); print('ruangan latih/uji:', (~t).sum(), t.sum(), sorted({x for x, k in zip(lab, t) if k})); assert t.sum() > 200
    return e[~t], e[t]
room_train, room_test = room_split()
for fn, key in ((lambda: hf('frgfm/imagenette', 'train', 'label', SEEN, 160), 'bukan-a'), (lambda: everyday('train', 1100), 'bukan-b'), (None, 'ruangan-latih')):
    e, lab = cached(key, fn) if fn else (room_train, ['foto'] * len(room_train)); print(key, collections.Counter(lab)); cut = int(.85 * len(e)); r = np.random.permutation(len(e))
    parts['train'].append((e[r[:cut]], mask(lab, NONE)[r[:cut]], 'bukan sampah')); parts['val'].append((e[r[cut:]], mask(lab, NONE)[r[cut:]], 'bukan sampah'))
X = {k: np.concatenate([p[0] for p in v]) for k, v in parts.items()}
Y = {k: np.concatenate([p[1] for p in v]) for k, v in parts.items()}
S = {k: np.concatenate([[p[2]] * len(p[0]) for p in v]) for k, v in parts.items()}
for k in X:
    ok = Y[k].sum(1) > 0; X[k], Y[k], S[k] = X[k][ok], Y[k][ok], S[k][ok]
# Foto yang hampir kembar dengan data uji/validasi dibuang dari data latih supaya nilai uji jujur.
dup = np.zeros(len(X['train']), bool)
for k in ('val', 'test'):
    for i in range(0, len(dup), 2000): dup[i:i + 2000] |= (X['train'][i:i + 2000] @ X[k].T).max(1) > .97
print('kembar dibuang dari data latih:', dup.sum(), 'dari', len(dup))
X['train'], Y['train'] = X['train'][~dup], Y['train'][~dup]
dupt = np.zeros(len(X['test']), bool)
for i in range(0, len(dupt), 2000): dupt[i:i + 2000] = (X['test'][i:i + 2000] @ X['val'].T).max(1) > .97
X['test'], Y['test'], S['test'] = X['test'][~dupt], Y['test'][~dupt], S['test'][~dupt]


def fit(x, y, wd):
    x, y = torch.tensor(x), torch.tensor(y)
    lin = torch.nn.Linear(512, len(T)); torch.nn.init.zeros_(lin.weight)
    # Jenis yang fotonya sedikit diberi bobot lebih besar.
    n = (y / y.sum(1, keepdim=True)).sum(0); cw = (n.max() / n.clamp(min=1)).sqrt().clamp(max=6)
    w = (y * cw).sum(1) / y.sum(1)
    opt = torch.optim.LBFGS(lin.parameters(), lr=1, max_iter=400, history_size=20, line_search_fn='strong_wolfe')
    def step():
        opt.zero_grad(); lp = torch.log_softmax(lin(x) * 10, 1)
        loss = -(torch.logsumexp(lp.masked_fill(y == 0, -1e9), 1) * w).sum() / w.sum() + wd * (lin.weight ** 2).sum(); loss.backward(); return loss
    opt.step(step)
    return lin.weight.detach().numpy() * 10, lin.bias.detach().numpy() * 10
def nll(logit, y, t):
    p = M.softmax(logit / t); return -np.log((p * y).sum(1) + 1e-9).mean()
def item_ok(p, y): return y[np.arange(len(y)), p.argmax(1)] > 0

best = min(((nll(X['val'] @ w.T + b, Y['val'], 1), wd, w, b) for wd in (1e-5, 3e-5, 1e-4, 3e-4) for w, b in [fit(X['train'], Y['train'], wd)]), key=lambda r: r[0])
_, wd, w, b = best
temp = min(np.arange(.5, 3, .05), key=lambda t: nll(X['val'] @ w.T + b, Y['val'], t))
cat_of = np.array([M.CATEGORIES.index(M.ITEMS[c]['category']) if M.ITEMS[c]['category'] else -1 for c in M.TRAINED])
def cats(p): return np.stack([p[:, cat_of == i].sum(1) for i in range(4)], 1)
def cat_true(y):  # -1 bila label asal tidak memastikan kategorinya
    c = np.stack([y[:, cat_of == i].sum(1) > 0 for i in range(4)], 1); return np.where(c.sum(1) == 1, c.argmax(1), -1)
def threshold(conf, ok, want):
    o = conf.argsort()[::-1]; prec = ok[o].cumsum() / np.arange(1, len(o) + 1); good = np.where(prec >= want)[0]
    return float(conf[o][good[-1]]) if len(good) else 1.0
pv = M.softmax((X['val'] @ w.T + b) / temp); ct = cat_true(Y['val']); k = ct >= 0
th_item = max(.45, threshold(pv.max(1), item_ok(pv, Y['val']), .93)); th_cat = max(.6, threshold(cats(pv)[k].max(1), cats(pv)[k].argmax(1) == ct[k], .95))

zs = lambda e: M.softmax(100 * e @ text.T)
nm = np.array(names)
sp = lambda z: np.stack([z[:, nm == s].sum(1) for s in M.SPECIAL], 1)
# Ambang jenis khusus: paling banyak 1% foto sampah biasa (validasi) yang salah masuk.
zv = zs(X['val']); th_special = max(.5, float(np.quantile(sp(zv)[Y['val'][:, T['bukan_sampah']] == 0].max(1), .99)))
version = 'wi-1.' + hashlib.sha256(w.tobytes()).hexdigest()[:8]
np.savez_compressed(OUT / 'kepala.npz', w=w.astype(np.float32), b=b.astype(np.float32), temperature=temp, text=text, text_names=np.array(names), thresholds=np.array([th_item, th_cat, th_special]), classes=np.array(M.TRAINED), version=version)

# ---------- Pengujian pada data uji yang tidak pernah dilihat ----------
head = M.Head(OUT / 'kepala.npz')
rep = {'version': version, 'thresholds': {'item': th_item, 'category': th_cat, 'special': th_special}, 'temperature': float(temp), 'weightDecay': wd, 'counts': {k: int(len(v)) for k, v in X.items()}, 'duplicatesRemoved': int(dup.sum())}
pt = M.softmax((X['test'] @ w.T + b) / temp); ok = item_ok(pt, Y['test']); rep['itemAccuracy'] = float(ok.mean())
single = Y['test'].sum(1) == 1; yt, yp = Y['test'][single].argmax(1), pt[single].argmax(1)
def prf(t, p, n):
    cm = np.zeros((n, n), int); np.add.at(cm, (t, p), 1); tp = cm.diagonal()
    pr, rc = tp / np.maximum(cm.sum(0), 1), tp / np.maximum(cm.sum(1), 1); return cm, pr, rc, 2 * pr * rc / np.maximum(pr + rc, 1e-9)
cm, pr, rc, f1 = prf(yt, yp, len(T)); has = cm.sum(1) > 0
rep['items'] = {c: {'precision': round(float(pr[i]), 3), 'recall': round(float(rc[i]), 3), 'f1': round(float(f1[i]), 3), 'n': int(cm[i].sum())} for c, i in T.items()}
rep['fineAccuracy'] = float((yt == yp).mean()); rep['macroF1'] = float(f1[has].mean()); rep['confusionItems'] = cm.tolist()
ct = cat_true(Y['test']); k = ct >= 0; cm, pr, rc, f1 = prf(ct[k], cats(pt)[k].argmax(1), 4)
rep['categoryAccuracy'] = float(cm.trace() / cm.sum()); rep['categories'] = {c: {'precision': round(float(pr[i]), 3), 'recall': round(float(rc[i]), 3), 'f1': round(float(f1[i]), 3), 'n': int(cm[i].sum())} for i, c in enumerate(M.CATEGORIES)}; rep['confusionCategories'] = cm.tolist()
rep['perSource'] = {s: {'n': int((S['test'] == s).sum()), 'itemAccuracy': round(float(ok[S['test'] == s].mean()), 4)} for s in sorted(set(S['test']))}
def flow(e, y):
    d = head.decide(e); ct = cat_true(y); r = collections.Counter()
    for x, t, m in zip(d, ct, y):
        allowed = {c for c, i in T.items() if m[i]}; r[x['status']] += 1
        if x['status'] == 'DIKENALI':
            base = M.ITEMS[x['item']].get('of', x['item']) if x['item'] else None
            good = base in allowed if x['item'] else x['category'] in {M.ITEMS[a]['category'] for a in allowed}
            r['benar'] += good
            r['b3_lolos'] += t == 3 and x['category'] != 'B3'
        r['b3'] += t == 3
    n = len(d); return {'n': n, 'answered': round(r['DIKENALI'] / n, 4), 'precisionWhenAnswered': round(r['benar'] / max(r['DIKENALI'], 1), 4), 'unsure': round(r['RAGU'] / n, 4), 'rejectedAsNotWaste': round(r['BUKAN_SAMPAH'] / n, 4), 'hazardousMissed': round(r['b3_lolos'] / max(r['b3'], 1), 4)}
rep['asShown'] = flow(X['test'], Y['test'])
# Lokasi baru: dilatih tanpa RealWaste sama sekali, diuji pada seluruh RealWaste.
tr = np.concatenate([p[0] for p in parts['train'] if p[2] != 'RealWaste']), np.concatenate([p[1] for p in parts['train'] if p[2] != 'RealWaste']); u = tr[1].sum(1) > 0
w2, b2 = fit(tr[0][u], tr[1][u], wd); veg = rw[1][:, T['daun']] == 0
rep['unseenSite'] = {'itemAccuracy': round(float(item_ok(M.softmax(rw[0][veg] @ w2.T + b2), rw[1][veg]).mean()), 4), 'n': int(veg.sum())}
# Lampu dan elektronik tanpa data latih.
e, lab = cached('khusus', lambda: hf('4w4kt/waste-dataset-image', 'test', 'label', {'E-waste', 'light bulbs'}, 300)); d = head.decide(e); lab = np.array(lab)
rep['zeroShot'] = {n: {'n': int((lab == n).sum()), 'recognised': round(float(np.mean([x['item'] == it and x['status'] == 'DIKENALI' for x, l in zip(d, lab) if l == n])), 4), 'asHazardous': round(float(np.mean([x['category'] == 'B3' for x, l in zip(d, lab) if l == n])), 4)} for n, it in (('E-waste', 'elektronik'), ('light bulbs', 'lampu'))}
rep['notWaste'] = {}
for name, key, fn in (('foto sehari-hari', 'uji-b', lambda: everyday('test', 400)), ('benda yang belum pernah dilihat', 'uji-a', lambda: hf('frgfm/imagenette', 'validation', 'label', UNSEEN, 90))):
    e, lab = cached(key, fn); d = head.decide(e); rep['notWaste'][name] = {'n': len(d), 'rejected': round(float(np.mean([x['status'] == 'BUKAN_SAMPAH' for x in d])), 4), 'wronglyConfident': round(float(np.mean([x['status'] == 'DIKENALI' for x in d])), 4)}

d = head.decide(room_test); rep['notWaste']['jenis ruangan yang belum pernah dilihat'] = {'n': len(d), 'rejected': round(float(np.mean([x['status'] == 'BUKAN_SAMPAH' for x in d])), 4), 'wronglyConfident': round(float(np.mean([x['status'] == 'DIKENALI' for x in d])), 4)}

# Pencahayaan dan sampah campuran: foto asli diolah ulang.
from datasets import load_dataset  # noqa: E402
ds = load_dataset('TrashBusters/combined', split='test'); ids = random.sample(range(len(ds)), 600); ims = [ds[i]['image'].convert('RGB') for i in ids]; my = mask([ds[i]['original_label'] for i in ids], MAP); g = my.sum(1) > 0
ims, my = [x for x, k in zip(ims, g) if k], my[g]
dark = lambda f: [ImageEnhance.Brightness(x).enhance(f) for x in ims]
rep['lighting'] = {n: flow(embed(v), my) for n, v in (('normal', ims), ('redup 45%', dark(.45)), ('gelap 20%', dark(.2)), ('silau 180%', dark(1.8)), ('kontras rendah', [ImageEnhance.Contrast(x).enhance(.4) for x in ims]))}
import shutil  # noqa: E402
(ROOT / 'classification/model').mkdir(exist_ok=True)
shutil.copy(OUT / 'kepala.npz', ROOT / 'classification/model/kepala.npz')
clf = M.WasteClassifier(OUT); tcat = cat_true(my); hit = tot = flagged = n = 0; lat = []
for _ in range(150):
    q = random.sample([i for i in range(len(ims)) if tcat[i] >= 0], 4); cv = Image.new('RGB', (1000, 1000))
    for j, i in enumerate(q): cv.paste(ims[i].resize((500, 500)), (500 * (j % 2), 500 * (j // 2)))
    t = time.time(); r = clf(cv); lat.append(time.time() - t); want = {M.CATEGORIES[tcat[i]] for i in q}
    got = {o['category'] for o in r['objects'] if o['status'] == 'DIKENALI'} | {r['result']['category']}; hit += len(want & got); tot += len(want); n += len(want) > 1; flagged += len(want) > 1 and r['mixed']
rep['mixedWaste'] = {'images': 150, 'categoriesFound': round(hit / tot, 4), 'flaggedAsMixed': round(flagged / max(n, 1), 4), 'note': '4 foto digabung menjadi satu'}
one = []
for im in ims[:100]: t = time.time(); clf(im); one.append(time.time() - t)
rep['latencyMs'] = {'singlePhotoP50': round(1000 * float(np.median(one))), 'singlePhotoP95': round(1000 * float(np.quantile(one, .95))), 'mixedP50': round(1000 * float(np.median(lat))), 'cpuThreads': 1}
rep['sha256'] = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in OUT.glob('*.onnx')}
(OUT / 'laporan.json').write_text(json.dumps(rep, indent=1, ensure_ascii=False))
# Foto untuk tes otomatis perangkat lunak (bukan untuk menghitung akurasi). Hanya dari RealWaste, lisensi CC BY 4.0.
zf = zipfile.ZipFile(fetch('https://archive.ics.uci.edu/static/public/908/realwaste.zip', 'realwaste.zip'))
want = {'Plastic': ('botol', 'ANORGANIK'), 'Food Organics': ('makanan', 'ORGANIK'), 'Cardboard': ('kardus', 'ANORGANIK'), 'Metal': ('kaleng', 'ANORGANIK'), 'Miscellaneous Trash': ('residu', 'RESIDU')}
for x in sorted(zf.namelist()):
    k = x.split('/')[-2] if '/' in x else ''
    if k in want and x.lower().endswith('.jpg') and '__MACOSX' not in x:
        im = Image.open(io.BytesIO(zf.read(x))).convert('RGB'); d = clf(im)['result']
        if d['status'] == 'DIKENALI' and d['confidence'] > .9 and d['item'] and d['category'] == want[k][1]:
            im.thumbnail((640, 640)); im.save(OUT / f'contoh-{want.pop(k)[0]}.jpg', quality=85)
print(json.dumps({k: v for k, v in rep.items() if not k.startswith('confusion')}, indent=1, ensure_ascii=False))
