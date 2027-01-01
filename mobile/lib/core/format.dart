const bulan = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];
const hari = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
String two(int n) => n.toString().padLeft(2, '0');

String angka(num v, [int dec = 0]) {
  final s = v.abs().toStringAsFixed(dec).split('.'), out = StringBuffer();
  for (var i = 0; i < s[0].length; i++) {
    if (i > 0 && (s[0].length - i) % 3 == 0) out.write('.');
    out.write(s[0][i]);
  }
  final tail = s.length > 1 ? s[1].replaceAll(RegExp(r'0+$'), '') : '';
  return '${v < 0 ? '-' : ''}$out${tail.isEmpty ? '' : ',$tail'}';
}

String rupiah(num v) => '${v < 0 ? '-' : ''}Rp${angka(v.abs())}';
String berat(num? kg) => kg == null ? '-' : kg >= 1000 ? '${angka(kg / 1000, 2)} ton' : '${angka(kg, 1)} kg';
String jarak(num? m) => m == null ? '-' : m < 1000 ? '${m.round()} m' : '${angka(m / 1000, 1)} km';
String tanggal(DateTime d) => '${hari[d.weekday - 1]}, ${d.day} ${bulan[d.month - 1]} ${d.year}';
String tanggalPendek(String? iso) {
  final d = DateTime.tryParse(iso ?? '');
  return d == null ? '-' : '${d.day} ${bulan[d.month - 1].substring(0, 3)}';
}

String tanggalIso(String? iso) {
  final d = DateTime.tryParse(iso ?? '');
  return d == null ? '-' : tanggal(d.isUtc ? d.toLocal() : d);
}

String waktu(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  return d == null ? '-' : '${d.day} ${bulan[d.month - 1].substring(0, 3)}, ${two(d.hour)}.${two(d.minute)}';
}

String lalu(String? iso) {
  final d = DateTime.tryParse(iso ?? '');
  if (d == null) return '-';
  final m = DateTime.now().difference(d).inMinutes;
  return m < 1 ? 'baru saja' : m < 60 ? '$m menit lalu' : m < 1440 ? '${m ~/ 60} jam lalu' : m < 10080 ? '${m ~/ 1440} hari lalu' : waktu(iso);
}

String ymd(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
String inisial(String? nama) => (nama ?? '').trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
