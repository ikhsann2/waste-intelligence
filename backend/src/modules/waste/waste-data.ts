import type { CategoryCode } from '@prisma/client';

/** Massa jenis curah (kg per liter) untuk PERKIRAAN berat. Angka kasar; berat sebenarnya selalu dari timbangan. */
export const CATEGORIES: { code: CategoryCode; name: string; color: string; separate: boolean; density: number; guidance: string }[] = [
  { code: 'ORGANIK', name: 'Organik', color: '#2E9D63', separate: false, density: 0.35, guidance: 'Pisahkan dari plastik. Bisa dijadikan kompos atau pakan maggot. Tiriskan airnya supaya tidak bau.' },
  { code: 'ANORGANIK', name: 'Anorganik', color: '#2B7FD1', separate: false, density: 0.06, guidance: 'Kosongkan, bilas, lalu keringkan. Sampah bersih lebih mudah didaur ulang dan diterima bank sampah.' },
  { code: 'RESIDU', name: 'Residu', color: '#6B7280', separate: false, density: 0.12, guidance: 'Belum bisa didaur ulang di kebanyakan tempat. Bungkus rapat dan serahkan ke petugas pengangkut.' },
  { code: 'B3', name: 'B3 dan limbah khusus', color: '#D1453B', separate: true, density: 0.2, guidance: 'Jangan dicampur dengan sampah lain. Simpan terpisah dan serahkan lewat layanan khusus atau tempat penerima B3.' },
];

type Item = [code: string, name: string, category: CategoryCode, recyclable: string, sorting: string, handling: string, education: string];
const H = 'Serahkan lewat layanan khusus atau tempat penerima B3. Jangan dibakar, dikubur, atau dibuang ke saluran air.';
export const ITEMS: Item[] = [
  ['sisa_makanan', 'Sisa makanan', 'ORGANIK', 'Bisa dikompos', 'Masukkan ke wadah organik. Lepas plastik dan karet pembungkusnya.', 'Tiriskan, tutup rapat, dan angkut paling lambat dua hari.', 'Sisa makanan yang tertimbun tanpa udara menghasilkan gas metana. Mengomposnya mengurangi gas itu.'],
  ['sayuran', 'Sayuran', 'ORGANIK', 'Bisa dikompos', 'Masukkan ke wadah organik.', 'Potong kecil supaya lebih cepat terurai.', 'Potongan sayur adalah bahan hijau yang kaya nitrogen untuk kompos.'],
  ['buah', 'Buah dan kulit buah', 'ORGANIK', 'Bisa dikompos', 'Masukkan ke wadah organik. Lepas stiker buahnya.', 'Kulit buah bisa dijadikan kompos atau eco-enzyme.', 'Eco-enzyme dibuat dari gula, kulit buah, dan air dengan perbandingan 1:3:10, difermentasi sekitar tiga bulan.'],
  ['daun', 'Daun', 'ORGANIK', 'Bisa dikompos', 'Kumpulkan terpisah dari plastik.', 'Jangan dibakar. Jadikan kompos atau mulsa tanaman.', 'Daun kering adalah bahan cokelat yang kaya karbon, pasangan sisa sayur di komposter.'],
  ['ranting', 'Ranting', 'ORGANIK', 'Bisa dicacah menjadi kompos', 'Ikat dan pisahkan dari sampah lain.', 'Potong pendek supaya mudah diangkut.', 'Ranting lama terurai. Mencacahnya mempercepat proses kompos.'],
  ['botol_plastik', 'Botol plastik', 'ANORGANIK', 'Tinggi', 'Kosongkan, bilas, lepas labelnya, lalu remas.', 'Kumpulkan dan setor ke bank sampah.', 'Botol PET bening umumnya paling mudah dijual karena bisa dijadikan serat kain atau botol baru.'],
  ['kantong_plastik', 'Kantong plastik', 'ANORGANIK', 'Terbatas', 'Bersihkan dan keringkan. Lipat supaya ringkas.', 'Pakai ulang selama masih kuat. Tanyakan apakah bank sampah Anda menerimanya.', 'Plastik tipis mudah terbawa angin ke selokan dan laut. Tas belanja pakai ulang mengurangi jumlahnya.'],
  ['kemasan_plastik', 'Kemasan plastik', 'ANORGANIK', 'Sedang', 'Bilas sisa makanan, lalu keringkan.', 'Pisahkan gelas dan wadah kaku dari kemasan berlapis seperti saset.', 'Kemasan saset berlapis-lapis bahan sehingga sulit didaur ulang. Kemasan besar menghasilkan sampah lebih sedikit.'],
  ['styrofoam', 'Styrofoam', 'RESIDU', 'Rendah', 'Bersihkan dari sisa makanan dan pisahkan.', 'Jangan dibakar karena asapnya beracun. Serahkan ke petugas.', 'Styrofoam ringan tetapi memakan banyak tempat dan sangat lama terurai. Bawa wadah sendiri saat membeli makanan.'],
  ['kertas', 'Kertas', 'ANORGANIK', 'Tinggi', 'Jaga tetap kering dan tidak berminyak.', 'Ikat atau tumpuk rapi, lalu setor ke bank sampah.', 'Kertas basah atau berminyak merusak proses daur ulang. Pisahkan sejak awal.'],
  ['gelas_kertas', 'Gelas kertas', 'RESIDU', 'Rendah', 'Kosongkan dan tumpuk.', 'Serahkan sebagai residu kecuali ada penerima khusus.', 'Gelas kertas dilapisi plastik tipis supaya tidak bocor, sehingga tidak bisa didaur ulang bersama kertas biasa.'],
  ['karton_minuman', 'Karton minuman', 'ANORGANIK', 'Sedang', 'Kosongkan, bilas, lalu pipihkan.', 'Tanyakan ke bank sampah apakah menerima karton berlapis.', 'Karton minuman tersusun dari kertas, plastik, dan aluminium yang harus dipisahkan di pabrik khusus.'],
  ['kardus', 'Kardus', 'ANORGANIK', 'Tinggi', 'Lepas lakban, lalu lipat pipih.', 'Simpan di tempat kering dan setor ke bank sampah.', 'Kardus yang dilipat menghemat banyak ruang di kendaraan pengangkut.'],
  ['kaleng', 'Kaleng', 'ANORGANIK', 'Tinggi', 'Kosongkan dan bilas. Hati-hati tepi yang tajam.', 'Remas kaleng aluminium lalu setor ke bank sampah.', 'Aluminium bisa didaur ulang berulang kali dan jauh lebih hemat energi dibanding membuatnya dari bijih.'],
  ['logam', 'Logam', 'ANORGANIK', 'Tinggi', 'Pisahkan besi dan aluminium bila bisa.', 'Bungkus bagian tajam, lalu setor ke bank sampah atau pengepul.', 'Logam tidak kehilangan mutunya saat dilebur ulang.'],
  ['kaca', 'Kaca', 'ANORGANIK', 'Tinggi', 'Pisahkan botol utuh dari pecahan.', 'Bungkus pecahan dengan kertas tebal dan beri tulisan "KACA" supaya petugas tidak terluka.', 'Botol kaca utuh bisa dipakai ulang. Kaca juga bisa dilebur terus-menerus.'],
  ['tekstil', 'Pakaian dan kain', 'ANORGANIK', 'Sedang', 'Pisahkan yang masih layak pakai.', 'Sumbangkan yang layak, jadikan lap yang rusak.', 'Memakai pakaian lebih lama adalah cara paling mudah mengurangi sampah tekstil.'],
  ['tisu_kotor', 'Tisu kotor', 'RESIDU', 'Tidak bisa', 'Masukkan ke wadah residu.', 'Bungkus rapat. Jangan dibuang ke toilet.', 'Serat tisu terlalu pendek untuk didaur ulang. Sapu tangan kain bisa menggantikannya.'],
  ['popok', 'Popok', 'RESIDU', 'Tidak bisa', 'Buang isinya ke toilet, lalu lipat dan bungkus rapat.', 'Masukkan ke wadah residu. Jangan dibuang ke sungai.', 'Popok sekali pakai mengandung plastik dan gel penyerap yang sangat lama terurai.'],
  ['keramik', 'Keramik dan porselen', 'RESIDU', 'Rendah', 'Pisahkan dari kaca.', 'Bungkus pecahan dengan kertas tebal dan beri tanda.', 'Keramik meleleh pada suhu berbeda dari kaca sehingga merusak daur ulang kaca.'],
  ['puing', 'Puing bangunan', 'RESIDU', 'Terbatas', 'Jangan dicampur sampah rumah tangga.', 'Ajukan layanan jumlah besar.', 'Puing yang bersih bisa dipakai ulang sebagai bahan urukan.'],
  ['campuran', 'Sampah campuran', 'RESIDU', 'Rendah selama masih tercampur', 'Pilah dulu: organik, anorganik, residu, dan B3.', 'Bila tidak bisa dipilah, bungkus rapat dan serahkan ke petugas.', 'Memilah dari rumah adalah langkah yang paling menentukan. Sampah yang sudah tercampur sulit diselamatkan.'],
  ['baterai', 'Baterai', 'B3', 'Lewat fasilitas khusus', 'Pisahkan. Tutup kutub baterai litium dengan selotip.', H, 'Baterai mengandung logam berat dan bisa memicu kebakaran bila tertekan di truk sampah.'],
  ['obat', 'Obat-obatan', 'B3', 'Tidak bisa', 'Pisahkan dari sampah lain. Jangan berikan obat kedaluwarsa kepada orang lain.', 'Tanyakan ke apotek atau puskesmas apakah menerima obat kedaluwarsa. Jangan dibuang ke toilet atau selokan.', 'Obat yang terbuang sembarangan bisa mencemari air dan disalahgunakan.'],
  ['limbah_medis', 'Limbah medis rumah tangga', 'B3', 'Tidak bisa', 'Masukkan ke kantong tertutup dan beri tanda. Taruh jarum di wadah keras yang tertutup.', 'Serahkan lewat layanan khusus atau fasilitas kesehatan.', 'Masker, perban, dan jarum bekas bisa menularkan penyakit kepada petugas.'],
  ['aerosol', 'Kaleng aerosol', 'B3', 'Lewat fasilitas khusus', 'Pisahkan dan jauhkan dari panas.', H, 'Kaleng aerosol bisa meledak bila dilubangi atau dibakar, walaupun terasa kosong.'],
  ['lampu', 'Lampu', 'B3', 'Lewat fasilitas khusus', 'Simpan utuh di kotaknya supaya tidak pecah.', H, 'Lampu neon dan lampu hemat energi mengandung sedikit merkuri. Bila pecah, buka jendela dan jangan disapu dengan tangan kosong.'],
  ['elektronik', 'Limbah elektronik', 'B3', 'Tinggi di fasilitas khusus', 'Hapus data pribadi, lalu pisahkan baterainya bila bisa dilepas.', H, 'Perangkat elektronik berisi logam berharga sekaligus bahan berbahaya, jadi perlu dibongkar oleh ahlinya.'],
  ['kimia', 'Bahan kimia rumah tangga', 'B3', 'Tidak bisa', 'Biarkan di wadah aslinya dengan label. Jangan dicampur satu sama lain.', H, 'Mencampur pemutih dengan pembersih toilet atau amonia menghasilkan gas beracun.'],
];
/** Wadah umum supaya warga mudah memperkirakan volume. */
export const CONTAINERS = [
  { code: 'kresek_kecil', name: 'Kantong kresek kecil', liters: 5 }, { code: 'kresek_besar', name: 'Kantong kresek besar', liters: 20 }, { code: 'trash_bag', name: 'Kantong sampah hitam', liters: 50 },
  { code: 'karung', name: 'Karung', liters: 80 }, { code: 'tong', name: 'Tong sampah', liters: 120 }, { code: 'gerobak', name: 'Gerobak motor', liters: 1000 },
];
