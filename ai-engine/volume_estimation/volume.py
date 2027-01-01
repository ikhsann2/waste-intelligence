"""Perkiraan volume dari benda yang dikenali di foto. Selalu berupa rentang; foto tidak bisa mengukur ukuran sebenarnya."""

# Liter per benda, termasuk ruang kosong di sekitarnya.
TYPICAL = {
    'botol_plastik': 1.0, 'kantong_plastik': 1.0, 'kemasan_plastik': 0.7, 'styrofoam': 1.5, 'kertas': 0.5, 'gelas_kertas': 0.4, 'karton_minuman': 0.6, 'kardus': 30, 'kaleng': 0.5, 'logam': 3, 'kaca': 1.0,
    'tekstil': 3, 'tisu_kotor': 0.3, 'popok': 1.0, 'keramik': 1.5, 'puing': 20, 'campuran': 40, 'sisa_makanan': 2, 'sayuran': 2, 'buah': 1, 'daun': 30, 'ranting': 40, 'baterai': 0.1, 'obat': 0.2,
    'limbah_medis': 0.5, 'aerosol': 0.6, 'lampu': 0.5, 'elektronik': 5, 'kimia': 2,
}


def estimate(items: list[str | None]) -> dict:
    found = [TYPICAL.get(i or '', 2.0) for i in items] or [2.0]
    liters = round(sum(found), 1)
    return {
        'liters': liters, 'min': round(liters * 0.5, 1), 'max': round(liters * 2.0, 1), 'basis': f'{len(items)} benda terlihat di foto',
        'note': 'Perkiraan kasar dari benda yang terlihat. Benda yang tertutup atau di dalam kantong tidak terhitung, jadi lebih tepat memilih wadahnya.',
    }
