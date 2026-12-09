# Spesifikasi Kebutuhan — YaFi (Aplikasi Keuangan Yayasan)

Sumber: catatan kebutuhan fitur dari user, 2026-12-09 (ditranskrip dari 3 foto catatan).
Dokumen ini adalah acuan pembuatan/pengembangan aplikasi. Bila bertentangan dengan
keputusan lama, dokumen ini yang berlaku — kecuali ada koreksi eksplisit dari user.

## 1. Halaman Login
- Username, BUKAN alamat email. Username dibuat/diatur oleh admin.
- Password dengan standar keamanan tinggi.
- Feedback: pemberitahuan saat login berhasil maupun gagal.
- Loading: indikator proses saat sistem memeriksa kredensial.
- Desain UI: bagus, profesional, mudah digunakan.

## 2. Dashboard
Halaman utama, ringkasan kondisi keuangan yayasan.

### A. Informasi saldo
- Saldo total / saldo keseluruhan.
- Total pemasukan.
- Total pengeluaran.
- Pemasukan dan pengeluaran dapat dilihat berdasarkan bulan atau rentang waktu.

### B. Detail pemasukan dan pengeluaran
- Ketuk kartu pemasukan/pengeluaran → halaman rincian transaksi.
- Filter tanggal: satu tanggal (kalender), rentang tanggal (mis. 01–07),
  bulan tertentu, rentang bulan, tahun tertentu.
- Filter unit/lembaga: pondok, sekolah, unit lain.
- Filter kategori: biaya (pengeluaran), syahriyah (pemasukan), lainnya.
- Kombinasi filter: semua filter + pencarian bisa digabungkan.
  Contoh: transaksi 1–7 Desember 2026, Unit Pondok, Kategori Biaya Operasional
  → tampilkan transaksi yang memenuhi seluruh kriteria beserta total nominalnya.

### C. Export data
- Data hasil pencarian/filter dapat diekspor ke PDF dan Excel.
- Hasil ekspor HARUS mengikuti filter yang sedang digunakan, bukan seluruh data.

## 3. Grafik Keuangan

### A. Grafik pemasukan dan pengeluaran
- Perbandingan pemasukan dan pengeluaran.
- Jenis grafik: Bar Chart dan Line Chart — pengguna bisa memilih.
- Filter grafik: Harian, Mingguan, Bulanan, Tahunan, rentang tanggal/periode tertentu.

### B. Grafik berdasarkan kategori
- Halaman khusus grafik pemasukan dan pengeluaran per kategori
  (Syahriyah, Biaya Operasional, Pembangunan, Kesehatan, Pendidikan, dst.).
- Menampilkan: nama kategori, total nominal, persentase terhadap keseluruhan
  pemasukan/pengeluaran.
- Pengguna dapat memilih tampilan grafik batang atau grafik lainnya.
- Filter lengkap seperti halaman rincian transaksi.
- Ada fitur ekspor PDF.

### C. Mengurutkan kategori
- Urutkan kategori dari nominal paling besar ke paling kecil, atau sebaliknya.
- Klik kategori → halaman rincian transaksi dalam kategori tersebut.
- Klik transaksi → detail transaksi.
- Edit/hapus transaksi: pengguna harus mengajukan permintaan kepada admin.

## 4. Halaman Input Transaksi
Alur pengisian:
1. Pilih jenis transaksi (Pemasukan / Pengeluaran).
2. Pilih tanggal.
3. Pilih unit/lembaga.
4. Pilih kategori.
5. Isi keterangan.
6. Isi nominal.
7. Lampirkan bukti (opsional) — foto/dokumen.
8. Simpan — sistem menyimpan dan menampilkan feedback berhasil/gagal.

## 5. Pengaturan dan Profil
- Melihat dan mengatur profil pengguna.
- Mengubah password.
- Mengatur keamanan akun.

## 6. Loading dan Feedback
- Data sedang dimuat → loading skeleton.
- Transaksi berhasil disimpan → notifikasi berhasil.
- Transaksi gagal disimpan → pesan kesalahan.
- Proses ekspor berlangsung → indikator proses.

## 7. Notifikasi
- Fitur notifikasi untuk aktivitas/kejadian penting dalam sistem.

## 8. Keamanan Login
- Selain username dan password, aplikasi mendukung PIN dan Fingerprint
  (sidik jari, jika perangkat mendukung autentikasi biometrik).

## Modul utama
1. Authentication — Login, username, password, PIN, fingerprint.
2. Dashboard — Saldo, total pemasukan, total pengeluaran, ringkasan keuangan.
3. Transaksi — Input pemasukan, input pengeluaran, daftar transaksi, detail transaksi.
4. Pencarian dan Filter — Tanggal, periode, unit, kategori, kombinasi filter.
5. Analisis Keuangan — Grafik pemasukan, pengeluaran, perbandingan, analisis kategori.
6. Laporan — Ekspor PDF dan Excel berdasarkan filter.
7. Pengaturan — Profil, password, notifikasi, keamanan.
8. Manajemen Hak Akses — Permintaan edit dan hapus transaksi melalui admin.

## Catatan penting dari sisi pengembangan
- Hak akses: edit/hapus transaksi harus melalui admin (mekanisme otorisasi dan
  persetujuan perubahan transaksi). Ini BUKAN alur persetujuan pencatatan —
  pencatatan baru tetap langsung Tercatat tanpa persetujuan (keputusan user
  2026-12-09). Yang butuh persetujuan admin hanyalah PERUBAHAN/PENGHAPUSAN
  transaksi yang sudah tercatat.
- Filter terpusat: filter transaksi, grafik, dan laporan memakai parameter yang
  konsisten agar hasil perhitungan tidak berbeda.
- Saldo: saldo = saldo awal + pemasukan − pengeluaran, bukan sekadar
  menjumlahkan transaksi pada periode yang sedang ditampilkan.
- Audit trail: perubahan transaksi dicatat — siapa yang mengajukan, siapa yang
  menyetujui, dan kapan.
- Keamanan: PIN dan fingerprint adalah autentikasi tambahan yang aman, bukan
  pengganti pengelolaan sesi dan otorisasi.
