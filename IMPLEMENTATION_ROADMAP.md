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
