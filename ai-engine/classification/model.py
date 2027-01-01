"""Mengenali jenis sampah dari foto.

Alurnya: CLIP ViT-B/32 (int8, ONNX) mengubah foto menjadi 512 angka, lalu
  1. kepala klasifikasi yang dilatih (`training/latih.py`) menebak jenis sampah yang punya data latih;
  2. teks acuan (zero-shot) mengenali jenis tanpa data latih (lampu, elektronik, bahan kimia) dan foto yang bukan sampah;
  3. YOLOX mencari benda satu per satu supaya foto berisi beberapa benda bisa dipilah per benda.
Berkas ini dipakai saat latihan maupun di server, supaya pengolahan fotonya persis sama.
"""
from __future__ import annotations

import io
import json
import os
import pathlib

import numpy as np
import onnxruntime as ort
from PIL import Image, ImageOps

HERE = pathlib.Path(__file__).parent
SPEC = json.loads((HERE / 'kelas.json').read_text(encoding='utf8'))
ITEMS: dict = SPEC['items']
TRAINED = [k for k, v in ITEMS.items() if not v.get('zero_shot') and not v.get('of')]
SPECIAL = [k for k, v in ITEMS.items() if v.get('zero_shot')]
CATEGORIES = ['ORGANIK', 'ANORGANIK', 'RESIDU', 'B3']
MEAN = np.array([0.48145466, 0.4578275, 0.40821073], np.float32)
STD = np.array([0.26862954, 0.26130258, 0.27577711], np.float32)
Image.MAX_IMAGE_PIXELS = 50_000_000

# Benda COCO yang mungkin menjadi sampah. Sisanya (orang, kendaraan, hewan) diabaikan.
COCO_WASTE = {24, 26, 39, 40, 41, 42, 43, 44, 45, 46, 47, 49, 50, 51, 54, 55, 58, 62, 63, 64, 65, 66, 67, 68, 69, 70, 73, 75, 77, 78, 79}


def session(path: str | os.PathLike, threads: int | None = None) -> ort.InferenceSession:
    o = ort.SessionOptions()
    o.intra_op_num_threads = threads or int(os.getenv('AI_THREADS', '1'))
    o.inter_op_num_threads = 1
    # Hemat memori: tidak menahan memori puncak setelah selesai.
    o.enable_cpu_mem_arena = False
    o.enable_mem_pattern = False
    return ort.InferenceSession(str(path), o, providers=['CPUExecutionProvider'])


def open_image(data: bytes) -> Image.Image:
    im = Image.open(io.BytesIO(data), formats=('JPEG', 'PNG', 'WEBP'))
    if im.format not in ('JPEG', 'PNG', 'WEBP'):
        raise ValueError('Format foto harus JPG, PNG, atau WEBP')
    im.draft('RGB', (1280, 1280))
    im = ImageOps.exif_transpose(im).convert('RGB')
    if min(im.size) < 64:
        raise ValueError('Foto terlalu kecil')
    im.thumbnail((1280, 1280))
    return im


def clip_input(im: Image.Image) -> np.ndarray:
    a = np.asarray(im.resize((224, 224), Image.BICUBIC), np.float32) / 255
    return ((a - MEAN) / STD).transpose(2, 0, 1)


def softmax(x: np.ndarray) -> np.ndarray:
    e = np.exp(x - x.max(-1, keepdims=True))
    return e / e.sum(-1, keepdims=True)


class Encoder:
    def __init__(self, path, threads=None):
        self.s = session(path, threads)
        self.name = self.s.get_inputs()[0].name
        self.out = [o.name for o in self.s.get_outputs()].index('image_embeds')

    def __call__(self, batch: np.ndarray) -> np.ndarray:
        e = self.s.run(None, {self.name: batch})[self.out]
        return e / np.linalg.norm(e, axis=1, keepdims=True)


class Detector:
    """YOLOX-tiny (Apache-2.0), dilatih pada COCO."""
    SIZE = 416

    def __init__(self, path, threads=None):
        self.s = session(path, threads)
        grids, strides = [], []
        for st in (8, 16, 32):
            n = self.SIZE // st
            y, x = np.mgrid[:n, :n]
            grids.append(np.stack([x, y], 2).reshape(-1, 2))
            strides.append(np.full((n * n, 1), st))
        self.grid, self.stride = np.concatenate(grids), np.concatenate(strides)

    def __call__(self, im: Image.Image, limit=6) -> list[tuple[float, tuple[int, int, int, int]]]:
        r = self.SIZE / max(im.size)
        small = im.resize((max(1, round(im.width * r)), max(1, round(im.height * r))), Image.BILINEAR)
        pad = np.full((self.SIZE, self.SIZE, 3), 114, np.float32)
        pad[:small.height, :small.width] = np.asarray(small)[:, :, ::-1]
        o = self.s.run(None, {self.s.get_inputs()[0].name: pad.transpose(2, 0, 1)[None]})[0][0]
        xy, wh = (o[:, :2] + self.grid) * self.stride, np.exp(o[:, 2:4]) * self.stride
        cls = o[:, 5:].argmax(1)
        score = o[:, 4] * o[:, 5:].max(1)
        keep = (score > 0.35) & np.isin(cls, list(COCO_WASTE))
        box = np.concatenate([xy - wh / 2, xy + wh / 2], 1)[keep] / r
        score = score[keep]
        out = []
        for i in score.argsort()[::-1]:
            b = box[i]
            if all(iou(b, k) < 0.5 for _, k in out):
                x0, y0, x1, y1 = np.clip(b, 0, [im.width, im.height] * 2).round().astype(int).tolist()
                if min(x1 - x0, y1 - y0) >= 24:
                    out.append((float(score[i]), (x0, y0, x1, y1)))
            if len(out) == limit:
                break
        return out


def iou(a, b) -> float:
    w, h = min(a[2], b[2]) - max(a[0], b[0]), min(a[3], b[3]) - max(a[1], b[1])
    if w <= 0 or h <= 0:
        return 0.0
    i = w * h
    return i / ((a[2] - a[0]) * (a[3] - a[1]) + (b[2] - b[0]) * (b[3] - b[1]) - i)


class Head:
    """Bobot hasil latihan + teks acuan. Semua ambang ditentukan dari data validasi, bukan dari data uji."""

    def __init__(self, path=HERE / 'model/kepala.npz'):
        z = np.load(path, allow_pickle=False)
        self.w, self.b, self.t = z['w'], z['b'], float(z['temperature'])
        self.text, self.text_names = z['text'], [str(x) for x in z['text_names']]
        self.th_item, self.th_cat, self.th_special = (float(x) for x in z['thresholds'])
        self.version = str(z['version'])
        self.trained = [str(x) for x in z['classes']]
        self.cat_of = np.array([CATEGORIES.index(ITEMS[c]['category']) if ITEMS[c]['category'] else -1 for c in self.trained])
        self.none = self.trained.index('bukan_sampah')

    def probs(self, e: np.ndarray):
        p = softmax((e @ self.w.T + self.b) / self.t)
        z = softmax(100 * e @ self.text.T)
        cat = np.stack([p[:, self.cat_of == i].sum(1) for i in range(4)], 1)
        sp = np.stack([z[:, [n == s for n in self.text_names]].sum(1) for s in SPECIAL], 1)
        return p, cat, sp, z

    def decide(self, e: np.ndarray) -> list[dict]:
        p, cat, sp, z = self.probs(e)
        out = []
        for i in range(len(e)):
            k = int(p[i].argmax())
            item, conf, level = self.trained[k], float(p[i, k]), 'item'
            special = sp[i].max() >= self.th_special and p[i, self.none] < 0.9
            if not special and (k == self.none or p[i, self.none] >= 0.4):
                out.append({'item': None, 'category': None, 'confidence': float(p[i, self.none]), 'status': 'BUKAN_SAMPAH', 'alternatives': []})
                continue
            if special:
                item, conf = SPECIAL[int(sp[i].argmax())], float(sp[i].max())
                category = ITEMS[item]['category']
            else:
                category = ITEMS[item]['category']
                c = int(cat[i].argmax())
                if conf < self.th_item and cat[i, c] >= self.th_cat:
                    item, category, conf, level = None, CATEGORIES[c], float(cat[i, c]), 'category'
                elif item:
                    # Rincian tanpa data latih sendiri (sayur, buah, ranting) dipilih lewat teks acuan.
                    kids = [item] + [n for n, v in ITEMS.items() if v.get('of') == item]
                    if len(kids) > 1:
                        item = max(kids, key=lambda n: z[i, [t == n for t in self.text_names]].max())
            sure = conf >= (self.th_special if item in SPECIAL else self.th_item if level == 'item' else self.th_cat)
            alt = [{'item': self.trained[j], 'category': ITEMS[self.trained[j]]['category'], 'confidence': round(float(p[i, j]), 4)} for j in p[i].argsort()[::-1][:4] if j != self.none and self.trained[j] != item and p[i, j] >= 0.03]
            out.append({'item': item, 'category': category, 'confidence': conf, 'status': 'DIKENALI' if sure else 'RAGU', 'alternatives': alt[:3]})
        return out


class WasteClassifier:
    def __init__(self, folder=None):
        folder = pathlib.Path(folder or os.getenv('MODEL_DIR', HERE / 'model'))
        self.encoder, self.detector, self.head = Encoder(folder / 'clip-vit-b32-vision-int8.onnx'), Detector(folder / 'yolox_tiny.onnx'), Head()

    def __call__(self, im: Image.Image) -> dict:
        boxes = self.detector(im)
        crops = [im]
        for _, (x0, y0, x1, y1) in boxes:
            mx, my = int((x1 - x0) * .08), int((y1 - y0) * .08)
            crops.append(im.crop((max(0, x0 - mx), max(0, y0 - my), min(im.width, x1 + mx), min(im.height, y1 + my))))
        # Satu per satu, supaya memori tetap kecil di server kecil.
        emb = np.concatenate([self.encoder(clip_input(c)[None]) for c in crops])
        main, *parts = self.head.decide(emb)
        objects = []
        for (score, box), d in zip(boxes, parts):
            if d['status'] == 'BUKAN_SAMPAH':
                continue
            objects.append({**d, 'box': [round(box[0] / im.width, 4), round(box[1] / im.height, 4), round(box[2] / im.width, 4), round(box[3] / im.height, 4)], 'detectionScore': round(score, 4)})
        # Satu foto penuh bisa meragukan padahal bendanya jelas.
        if main['status'] != 'DIKENALI':
            best = max((o for o in objects if o['status'] == 'DIKENALI'), key=lambda o: o['confidence'], default=None)
            if best:
                main = {k: best[k] for k in ('item', 'category', 'confidence', 'status', 'alternatives')}
        cats = {o['category'] for o in objects if o['status'] == 'DIKENALI'} | ({main['category']} if main['status'] == 'DIKENALI' else set())
        main['confidence'] = round(main['confidence'], 4)
        for o in objects:
            o['confidence'] = round(o['confidence'], 4)
        return {'result': main, 'objects': objects, 'mixed': len(cats) > 1, 'hazardous': 'B3' in cats or main['category'] == 'B3', 'modelVersion': self.head.version}
