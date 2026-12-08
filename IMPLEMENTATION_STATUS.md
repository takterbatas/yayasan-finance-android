# IMPLEMENTATION_STATUS — Yayasan Finance v1.0.1+2

Status per 2026-12-08. **Keputusan user: OFFLINE DULU, Supabase menyusul.**
SQLite lokal adalah sumber data utama Phase 1.

## ✅ BARU di v1.0.1+2 (perbaikan dari screenshot HP user v1.0.0)
- **Filter Transaksi tidak lagi overflow** — baris 3 ChoiceChip + dropdown
  unit dibungkus `SingleChildScrollView` horizontal; semua chip dan dropdown
  terlihat penuh di layar sempit.
- **FAB tidak lagi menutupi item terakhir** — `ListView` daftar transaksi
  punya padding bawah 96px.
- **FAB pindah ke TENGAH bawah** — `FloatingActionButtonLocation.centerDocked`
  + `BottomAppBar` ber-notch (`CircularNotchedRectangle`, notchMargin 6),
  FAB lingkaran navy dengan ikon + putih, menonjol ke atas. Navigasi tetap
  4 item (Beranda, Transaksi di kiri; Laporan, Pengaturan di kanan FAB).
  Ketuk + membuka Tambah Transaksi dari semua tab; Auditor (read-only)
  tidak melihat FAB dan tidak ada notch. Halaman Transaksi standalone
  (dari Dashboard "Lihat Semua") memakai FAB lingkaran tengah bawah juga.
- **Laporan periode sudah nyambung** — donat Realisasi Anggaran + Anggaran /
  Realisasi / Sisa mengikuti periode yang dipilih: Bulanan = anggaran
  tahunan/12 vs pengeluaran disetujui bulan itu; Tahunan = anggaran penuh
  vs pengeluaran disetujui tahun itu. Ada label jelas
  ("Realisasi Anggaran — Januari 2025" / "— Tahun 2025"). Export CSV juga
  mengikuti periode yang dipilih. Tidak ada angka hardcode.
  - Catatan jujur: donat Januari 2025 menampilkan **~150%** + peringatan
    ≥ 90% karena pengeluaran bulanan data contoh (Rp 37.494.000) lebih
    besar dari 1/12 anggaran tahunan (Rp 25.000.000). Juni menampilkan
    7,8%, Tahunan 63%. Itu hasil hitung yang benar, bukan bug rumus.
- **Lampiran di Detail Transaksi** — hanya nama file, 1 baris, ellipsis,
  tanpa path mentah `/data/user/0/...`. Tombol Lihat tetap berfungsi.
- **Backup & Pulihkan Data (BARU)** — Pengaturan → Backup Data mengekspor
  semua data (transaksi, jurnal, kas/bank, anggaran, persetujuan, audit
  log, notifikasi) ke satu file JSON lewat pemilih file sistem (fallback:
  share sheet); Pulihkan Data memilih file JSON itu, memvalidasi
  (`app == 'yayasan-finance'`), MENGGANTI semua data saat ini (dengan
  konfirmasi), lalu menghitung ulang saldo dari transaksi. Akun pengguna
  tidak ikut dibackup (berisi hash password; akun demo sudah ada di
  instalasi baru). Cara pakai ada di README ("Backup dulu").
- **Versi naik ke 1.0.1+2** — tampil di Drawer, Beranda, Login, Pengaturan,
  dan dialog Tentang Aplikasi (v1.0.1, build 2) agar bisa dibedakan dari
  v1.0.0.

## ✅ SELESAI (di kode, di workspace)
- Splash, Login (akun demo tampil di layar), Dashboard, Transaksi,
  Tambah Transaksi, Laporan, Pengaturan, Drawer + versi v1.0.1 — sesuai mockup.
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
- **Donat anggaran Tahunan menampilkan 63% (dihitung: realisasi
  Rp 189.420.000 / anggaran Rp 300.000.000), bukan 72% seperti mockup** —
  karena semua angka dihitung dari data contoh yang sama dengan dashboard.
  Ini disengaja: angka laporan tidak di-hardcode agar cocok dengan gambar.
  Donat Bulanan mengikuti bulan yang dipilih (lihat catatan Januari 150%
  di atas).
- **APK v1.0.0 SUDAH jadi dan teruji live** — build #2 HIJAU 6m 19s,
  artifact 22,4 MB, terinstal dan diuji user di HP (Dashboard cocok mockup,
  login Ketua/Bendahara berfungsi, Gaji Guru TRX-2026-0001 Diajukan).
  **APK v1.0.1 belum jadi** — verifikasi lewat GitHub Actions setelah push.
  Jangan klaim APK v1.0.1 sudah jadi sebelum build hijau + artifact ada.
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
  uninstall (lihat README "Signing & update"). **v1.0.1 sudah punya
  Backup/Pulihkan untuk itu**: backup dulu sebelum uninstall, pulihkan
  setelah install v1.0.1. Jangan uninstall versi terpasang sebelum build
  baru hijau + artifact terverifikasi.
- **v1.0.1 belum diuji live di HP** — perbaikan di atas diverifikasi di
  kode (keseimbangan kurung, import, matematika periode diverifikasi
  dengan Python: Jan 150,0%, Jun 7,8%, Tahunan 63,14%) dan lewat build
  GitHub Actions + instal di HP user, sama seperti v1.0.0.
- Pemeriksaan yang SUDAH dilakukan tanpa SDK: keseimbangan kurung semua file
  Dart, semua import merujuk file yang ada, semua paket ada di `pubspec.yaml`,
  dan matematika seed diverifikasi dengan Python (pemasukan 245.750.000,
  pengeluaran 189.420.000, saldo 56.330.000, tanpa saldo rekening negatif).

## Yang dibutuhkan dari user
1. **Repo GitHub** — `takterbatas/yayasan-finance-android` (publik, `main`)
   sudah dipakai; push v1.0.0 berhasil via `create_or_update_file` setelah
   user setting All repositories. File `.github/workflows/build-apk.yml`
   tetap tidak bisa ditulis konektor (izin Workflow) — sudah ada di repo
   dari user, jangan disentuh.
2. **Supabase menyusul** — offline dulu (keputusan user). Supabase mulai
   setelah user menyediakan proyek Supabase (URL + anon key, dikirim
   sebagai blok yang bisa dicopy).
3. Setelah APK v1.0.1 terinstal: **backup dulu di v1.0.0 sebelum uninstall**,
   lalu pulihkan di v1.0.1, dan laporkan bila ada yang tidak sesuai
   (filter, FAB tengah, donat periode, lampiran, backup).
