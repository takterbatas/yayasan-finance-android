# Yayasan Finance — Sistem Keuangan Yayasan

Aplikasi Android manajemen keuangan yayasan (Flutter, offline dulu).
**Transparan • Akuntabel • Profesional.**

> **Keputusan user (2026-12-08): OFFLINE DULU, Supabase menyusul.**
> Aplikasi ini memakai **SQLite lokal** sebagai sumber data utama. Supabase
> hanya disiapkan sebagai struktur (interface repository + `.env.example`
> kosong) — tidak ada URL/key Supabase yang di-hardcode karena belum ada
> yang diberikan user.

## Yang bisa dilakukan aplikasi ini (nyata, bukan prototipe)
- Login lokal + sesi tersimpan (3 akun demo di bawah).
- Dashboard: total pemasukan, total pengeluaran, saldo, grafik Jan–Jun,
  transaksi terbaru — **semuanya dihitung dari database**, bukan angka hardcode.
- Transaksi pemasukan/pengeluaran: tambah, ubah/hapus draft, ajukan, cari/filter.
- Persetujuan: Bendahara mengajukan → Ketua menyetujui/menolak (tidak boleh
  menyetujui transaksi sendiri). Hanya transaksi **Disetujui** yang mengubah
  saldo dan masuk laporan.
- Jurnal double-entry seimbang otomatis saat persetujuan (Debit = Kredit).
- Koreksi transaksi yang sudah disetujui hanya lewat **reversal** (tercatat
  di audit log, transaksi asal tidak dihapus diam-diam).
- Kas & Bank: Kas Tunai, BRI, BNI, BSI, Mandiri + transfer internal
  (bukan pemasukan/pengeluaran).
- Anggaran tahunan + realisasi + peringatan bila ≥ 90%.
- Laporan keuangan + **Export CSV nyata** (file tersimpan/dibagikan dari HP).
- Audit log (tidak bisa dihapus dari aplikasi) + notifikasi in-app.
- Lampiran bukti transaksi (pilih file lokal, bisa dibuka dari detail).

## Akun demo (ditampilkan juga di halaman login)
| Peran | Email | Password |
|---|---|---|
| Bendahara | bendahara@yayasan.or.id | bendahara123 |
| Ketua Yayasan | ketua@yayasan.or.id | ketua123 |
| Auditor (read-only) | auditor@yayasan.or.id | auditor123 |

> Password di atas adalah password demo. Ganti setelah login pertama saat
> pindah ke Supabase Auth.

## Data contoh
Aplikasi dimuat dengan data contoh (ditandai, bisa dihapus dari
Pengaturan → "Hapus Data Contoh"): 40 transaksi disetujui + 2 pengajuan.
Angkanya sama dengan mockup: pemasukan Rp 245.750.000, pengeluaran
Rp 189.420.000, saldo Rp 56.330.000. Setelah pengujian, hapus data contoh
untuk mulai dari nol — data asli Anda tidak ikut terhapus.

## Cara build APK (GitHub Actions)
1. Buat repo GitHub (yang diusulkan: `takterbatas/yayasan-finance-android`,
   sudah dibuat user 2026-12-08, publik, branch `main`).
2. Upload **isi folder ini** ke root repo (`pubspec.yaml` dan `lib/main.dart`
   harus di root — jangan upload foldernya sebagai subfolder).
3. Push ke `main` → workflow `Build APK` jalan otomatis → unduh artifact
   **`yayasan-finance-apk`** dari halaman Actions.
4. Install APK di HP Android (minSdk 21).

> Jika workflow gagal dengan `429 Too Many Requests` dari Maven Central,
> itu gangguan sementara — jalankan ulang (Re-run) tanpa mengubah kode.
> Workflow sudah memakai cache Gradle + retry build 3x.

## Cara build lokal (bila ada Flutter SDK)
```bash
flutter pub get
flutter test
flutter build apk --release
```

## Signing & update — BACA DULU
- APK pertama memakai **signing debug** (seperti build hijau Berkas Siswa).
- Pelajaran dari Berkas Siswa: APK debug dari build yang berbeda **tidak
  selalu bisa menimpa** APK debug sebelumnya ("App not installed") dan
  perbaikan signing yang gagal justru membuat tidak ada APK sama sekali.
- Karena itu: **jangan hapus/uninstall versi terpasang sebelum ada build
  baru yang hijau dan artifact-nya terverifikasi ada.** Urutan yang benar:
  build hijau → artifact terverifikasi → baru install.
- Untuk update yang bisa menimpa tanpa uninstall, diperlukan satu kunci
  release tetap (keystore) yang dipakai di semua build berikutnya. Itu
  disiapkan di fase berikutnya, sebelum aplikasi disebar luas.

## Supabase (fase berikutnya)
- Isi `.env.example` → salin menjadi `.env` dan isi `SUPABASE_URL` +
  `SUPABASE_ANON_KEY` setelah user menyediakan proyek Supabase.
- Jangan pernah memasukkan service-role key ke aplikasi.
- Lihat `DATABASE_SCHEMA.md` (27 tabel direncanakan; 13 sudah di SQLite)
  dan `IMPLEMENTATION_ROADMAP.md`.

## Dokumen
- `PROJECT_ANALYSIS.md` — analisis masalah & ruang lingkup
- `SYSTEM_ARCHITECTURE.md` — arsitektur & keputusan teknis
- `DATABASE_SCHEMA.md` — skema SQLite Phase 1 + rencana 27 tabel Supabase
- `BUSINESS_RULES.md` — aturan bisnis yang ditegakkan di kode
- `IMPLEMENTATION_ROADMAP.md` — Phase 1–8
- `IMPLEMENTATION_STATUS.md` — yang selesai vs yang belum (jujur)

## Versi
**v1.0.0 (build 1)** — `id.takterbatas.yayasanfinance`, minSdk 21, targetSdk 34,
Flutter 3.35.7.
