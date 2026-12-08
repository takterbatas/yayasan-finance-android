# PROJECT_ANALYSIS — Yayasan Finance

## Ringkasan
Aplikasi Android manajemen keuangan yayasan (Yayasan Finance) — Flutter + SQLite
lokal (offline dulu), sesuai mockup 8 layar yang diberikan user (Splash, Login,
Dashboard, Transaksi, Tambah Transaksi, Laporan, Pengaturan, Drawer).

**Keputusan user (2026-12-08): OFFLINE DULU, Supabase menyusul.** SQLite lokal
adalah sumber data utama Phase 1. Supabase hanya disiapkan sebagai struktur
(interface repository + `.env.example` kosong). Tidak ada URL/key Supabase yang
di-hardcode karena memang belum ada yang diberikan.

## Masalah yang diselesaikan
- Yayasan mencatat pemasukan (donasi, SPP, infaq) dan pengeluaran (gaji, operasional,
  listrik) secara manual/tersebar — sulit dilacak dan dipertanggungjawabkan.
- Butuh persetujuan berjenjang: bendahara mencatat, ketua menyetujui, auditor
  memeriksa — tanpa itu, saldo tidak bisa dipercaya.
- Laporan (realisasi anggaran, arus kas) harus dihitung dari data nyata, bukan
  angka yang diketik manual.

## Pengguna & peran (Phase 1)
| Peran | Bisa | Tidak bisa |
|---|---|---|
| Bendahara | Input, ubah/hapus draft, ajukan | Menyetujui transaksi sendiri |
| Ketua Yayasan | Menyetujui/menolak pengajuan | Menyetujui transaksi yang ia buat sendiri |
| Auditor | Melihat semua data, laporan, audit log | Mengubah apa pun (read-only) |
| Admin Unit | (peran tersedia di kode) Input untuk unitnya | Melihat unit lain |
| Super Admin | (peran tersedia di kode) Semua akses | — |

Akun demo tercantum di halaman login dan README.

## Ruang lingkup Phase 1 (yang dibangun sekarang)
- Login lokal + 3 akun demo, splash, dashboard, transaksi + form + detail,
  approval workflow, kas & bank + transfer internal, anggaran + peringatan 90%,
  laporan + export CSV nyata, audit log, notifikasi, drawer + versi aplikasi.
- Double-entry sederhana: setiap persetujuan membuat jurnal seimbang
  (Debit = Kredit) dan menggerakkan saldo kas/bank secara atomik.

## Di luar lingkup Phase 1 (jujur dicatat)
- Integrasi Supabase (Auth, database cloud, Storage, RLS) — fase berikutnya
  setelah user menyediakan proyek Supabase.
- Login Google — tombol tampil sebagai opsi nonaktif yang jelas belum terhubung.
- Export PDF/Excel — baru CSV yang nyata.
- AI generator, multi-cabang, sinkronisasi antar-perangkat.

## Risiko & batasan
- Signing APK masih debug: update berikutnya dengan kunci tetap butuh uninstall
  satu kali (lihat README).
- Auth lokal Phase 1 memakai hash sederhana — BUKAN pengganti Supabase Auth.
- Data hanya ada di satu HP; belum ada backup cloud (backup manual lewat
  export CSV; backup/restore file menyusul).
- Belum diuji di HP fisik — build pertama diverifikasi lewat GitHub Actions.

## Lingkungan
- Flutter 3.35.7 (stable), Dart SDK ^3.5.0, minSdk 21, targetSdk 34.
- Tidak ada Flutter/Android SDK di lingkungan ini; build & test dijalankan
  lewat GitHub Actions (`.github/workflows/build-apk.yml`).
