"""Menampilkan isi dataset (label asal dan jumlahnya) sebelum pemetaan kelas dibuat."""
import collections, sys
from datasets import load_dataset

for name in sys.argv[1:]:
    ds = load_dataset(name)
    for split, d in ds.items():
        print(name, split, len(d), d.features)
        cols = [c for c in d.column_names if c != 'image']
        for key, n in sorted(collections.Counter(tuple(str(r[c]) for c in cols) for r in d.select_columns(cols)).items()):
            print(f'  {n:6d}', dict(zip(cols, key)))
