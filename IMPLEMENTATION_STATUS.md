# IMPLEMENTATION_STATUS — Yayasan Finance v1.0.0+1

Status per 2026-12-08. **Keputusan user: OFFLINE DULU, Supabase menyusul.**
SQLite lokal adalah sumber data utama Phase 1.

## ✅ SELESAI (di kode, di workspace)
- Splash, Login (akun demo tampil di layar), Dashboard, Transaksi,
  Tambah Transaksi, Laporan, Pengaturan, Drawer + versi v1.0.0 — sesuai mockup.
- SQLite: 13 tabel (users, transactions, journal_entries, journal_lines,
  cash_bank_accounts, chart_of_accounts, budgets, approvals, attachments,
  notifications, audit_logs, organizations, organizational_units).
- Saldo/total/grafik/laporan dihitung dari data transaksi nyata (query SQLite).
- Approval workflow: Draft → Diajukan → Disetujui/Ditolak + pemisahan tugas
  + reversal untuk transaksi yang sudah disetujui.
- Double-entry seimbang + test otomatis (`test/accounting_test.dart`:
  jurnal seimbang, transisi status, anggaran, format rupiah).
- Kas & Bank (5 rekening) + transfer internal (bukan pemasukan/pengeluaran).
- Anggaran + realisasi + peringatan ≥ 90%.
- Audit log append-only + notifikasi in-app.
- Export CSV nyata (disimpan/dibagikan sebagai file).
- Lampiran bukti (pilih file lokal + tombol Lihat).
- Workflow GitHub Actions: `flutter create --platforms=android .`, tanpa
  `flutter analyze`, actions v5/v4 terbaru, artifact `yayasan-finance-apk`,
  cache Gradle + retry build 3x.
- Dokumen: PROJECT_ANALYSIS, SYSTEM_ARCHITECTURE, DATABASE_SCHEMA,
  BUSINESS_RULES, IMPLEMENTATION_ROADMAP, README, IMPLEMENTATION_STATUS.
- Struktur siap Supabase: interface `FinanceRepository` + `.env.example`
  kosong (tanpa hardcode key apa pun).

## ❌ BELUM / TIDAK ADA
- **Donat anggaran menampilkan 63% (dihitung: realisasi Rp 189.420.000 /
  anggaran Rp 300.000.000), bukan 72% seperti mockup** — karena semua angka
  dihitung dari data contoh yang sama dengan dashboard. Ini disengaja:
  angka laporan tidak di-hardcode agar cocok dengan gambar.
- **APK belum jadi.** Belum ada build yang hijau — verifikasi lewat GitHub
  Actions setelah push ke repo. Jangan klaim APK sudah jadi sebelum itu.
- **Supabase belum terintegrasi** — menunggu proyek Supabase dari user.
  (Bukan karena lupa: ini keputusan "offline dulu".)
- **Login Google belum berfungsi** — tombol tampil dengan label jelas
  "(belum terhubung)" dan menampilkan penjelasan saat diketuk.
- **Export PDF/Excel belum ada** — baru CSV. Tombol "Export PDF" di mockup
  diganti "Export CSV" yang nyata; PDF menyusul Phase 6.
- **AI generator tidak ada** — tidak diminta di Phase 1 ini.
- Piutang & utang, pembayaran sebagian, aging — belum.
- Laporan lanjutan (neraca, buku besar, trial balance, arus kas formal) — belum.
- Ganti password, tambah pengguna baru, ubah profil yayasan — belum
  (pengguna hanya bisa dilihat di Kelola Pengguna).
- **Signing masih debug** — update dengan kunci tetap butuh satu kali
  uninstall (lihat README "Signing & update"). Jangan uninstall versi
  terpasang sebelum build baru hijau + artifact terverifikasi.
- **Belum diuji live di HP** — belum ada `flutter analyze`/`flutter test`
  yang berjalan di lingkungan ini. Flutter SDK 3.35.7 (Dart 3.9.2) berhasil
  diunduh dan diekstrak ke `~/flutter-dl` dan `flutter --version` terkonfirmasi,
  tetapi `flutter pub get` / `analyze` / `test` lokal TIDAK dijalankan:
  arsip SDK yang diunduh gagal melewati pemeriksaan risiko eksekusi
  (execution-risk check) di lingkungan ini, sehingga verifikasi lokal
  ditahan dan menunggu konfirmasi user. Verifikasi pertama tetap build
  GitHub Actions (memakai `subosito/flutter-action` resmi di runner GitHub,
  bukan SDK lokal ini) + instal di HP user.
- Pemeriksaan yang SUDAH dilakukan tanpa SDK: keseimbangan kurung semua file
  Dart, semua import merujuk file yang ada, semua paket ada di `pubspec.yaml`,
  dan matematika seed diverifikasi dengan Python (pemasukan 245.750.000,
  pengeluaran 189.420.000, saldo 56.330.000, tanpa saldo rekening negatif).

## Yang dibutuhkan dari user
1. **Nama repo GitHub** — yang diusulkan `takterbatas/yayasan-finance-android`
   sudah dibuat user (publik, `main`) pada 2026-12-08. Konfirmasi apakah
   repo itu yang dipakai, dan apakah asisten boleh push langsung ke repo
   tersebut (aplikasi GitHub Muse perlu akses ke repo baru itu; bila push
   gagal 403, user perlu memberi akses atau upload zip manual).
2. **Offline dulu atau langsung Supabase?** — SUDAH DIJAWAB: offline dulu.
   Supabase menyusul setelah user menyediakan proyek Supabase
   (URL + anon key, dikirim sebagai blok yang bisa dicopy).
3. Setelah APK pertama terinstal: uji login dengan akun demo, tambah satu
   transaksi, ajukan, setujui sebagai Ketua, dan laporkan bila ada yang
   tidak sesuai mockup/aturan.
