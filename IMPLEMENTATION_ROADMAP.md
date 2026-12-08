# IMPLEMENTATION_ROADMAP — Yayasan Finance (Phase 1–8 master prompt)

## Phase 1 — FOUNDATION ✅ (selesai di build ini)
- [x] Proyek Flutter, dependensi minimal & stabil, arsitektur, tema, routing
- [x] SQLite lokal + seed data contoh
- [x] Autentikasi lokal (3 akun demo) + sesi tersimpan

## Phase 2 — CORE UI ✅ (selesai di build ini)
- [x] Dashboard (angka dihitung dari DB), navigasi bawah, drawer + versi
- [x] Komponen reusable, profil pengguna, manajemen yayasan (baca; ubah menyusul)
- [x] Splash + Login sesuai mockup

## Phase 3 — FINANCIAL FOUNDATION ✅ (selesai di build ini)
- [x] Chart of Accounts default (14 akun)
- [x] Kas & bank (5 rekening) + transfer internal
- [x] Model transaksi + jurnal double-entry seimbang

## Phase 4 — TRANSACTIONS ✅ (selesai di build ini)
- [x] Pemasukan & pengeluaran (form, draft, ajukan, cari/filter)
- [x] Lampiran bukti (pilih file lokal, lihat via open_filex)
- [x] Approval workflow (draft → diajukan → disetujui/ditolak, reversal)

## Phase 5 — MANAGEMENT (selesai)
- [x] Anggaran tahunan + realisasi + peringatan 90%
- [x] Rekonsiliasi sederhana (saldo berjalan per rekening)
- [x] Piutang & utang + pembayaran sebagian + aging (v1.0.3)
- [x] Rekonsiliasi bank formal — cocokkan saldo aplikasi vs nyata per rekening (v1.0.3)

## Phase 6 — REPORTING (selesai, offline)
- [x] Laporan keuangan + grafik + donat realisasi anggaran
- [x] Export CSV nyata (file tersimpan/dibagikan)
- [x] Export PDF/Excel nyata (v1.0.3)
- [x] Laporan lanjutan: neraca, buku besar, trial balance (v1.0.3); arus kas formal (v1.0.6)
- [x] Laporan resmi: kop berlogo, grafik batang + donat kategori, kesimpulan per kategori + %, rincian debet/kredit/saldo berjalan, TTD Ketua + Bendahara; urutan Grafik → Kesimpulan → Rincian (v1.0.7)
- [x] Periode Semester (S1 Jan–Jun, S2 Jul–Des) + Tahunan dengan struktur laporan yang sama (v1.0.7)
- [x] Ukuran kertas PDF A4/F4 bisa dipilih di layar Laporan (v1.0.7)
- [x] Master Data (kategori, unit/lembaga, rekening) diatur admin + auto-suggest di form transaksi; Profil Yayasan (nama/alamat/telp) bisa diubah admin (v1.0.7)
- [x] Penyesuaian Yayasan Darul Fiqhi Abadi (nama, 10 lembaga, alamat resmi) + rename aplikasi menjadi YaFi, package tetap id.takterbatas.yayasanfinance (v1.0.7)
- [x] Redesign visual layar Laporan + Dashboard + Pengaturan mengikuti referensi aplikasi keuangan profesional: chip Wrap/segmen anti-luber, kartu Periode rapi, periode default bulan berjalan + saran bulan terakhir berdata, empty state dirancang, kartu KPI besar, grafik bersumbu Y, donat + progress bar per kategori, padding bawah anti-FAB (v1.0.8)
- [x] Form transaksi disederhanakan mengikuti alur user (Jenis → Tanggal → Unit → Kategori → Keterangan → Jumlah → Bukti → Simpan): pilihan Kas/Bank dihapus (rekening default 'Kas Tunai' di belakang layar), Pindah Saldo menjadi pindah antar Unit (2 transaksi berpasangan, atomik), saldo per Unit di Dashboard + Laporan Kesimpulan, validasi pengeluaran ≤ saldo unit untuk semua peran, dialog bayar Piutang/Utang tanpa pilihan rekening (v1.0.9)
- [ ] Logo aplikasi YaFi baru — MENUNGGU pilihan user atas 2 variasi v3 (v1/v2 ditolak)

## Phase 7 — SECURITY AND AUDIT (sebagian)
- [x] Audit log append-only, pemisahan tugas, role di lapisan data
- [x] Notifikasi in-app
- [ ] RLS Supabase + Supabase Auth — MENUNGGU proyek Supabase dari user
- [ ] Ganti password & manajemen pengguna penuh — BELUM

## Phase 8 — TESTING AND BUILD (berjalan)
- [x] Test aturan akuntansi & workflow (`test/accounting_test.dart`)
- [x] Workflow GitHub Actions build APK (artifact `yayasan-finance-apk`)
- [ ] `flutter analyze` + `flutter test` hijau — BELUM TERVERIFIKASI lokal
      (tidak ada Flutter SDK di lingkungan ini; verifikasi lewat Actions)
- [ ] Uji instal & uji live di HP user — MENUNGGU APK pertama
