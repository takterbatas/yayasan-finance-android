# SYSTEM_ARCHITECTURE — Yayasan Finance

## Arsitektur
Clean Architecture sederhana berbasis fitur, dengan lapisan yang tegas:

```
lib/
  main.dart                  — entry point, Provider, routing
  core/
    theme.dart               — design token (navy #0B2E6B/#1E40AF, teal, netral)
    logo.dart                — logo buku + figur (CustomPainter, tanpa aset)
  models/models.dart         — model domain + aturan murni (transisi status,
                               jurnal double-entry, perhitungan anggaran)
  data/
    database.dart            — AppDb: SQLite (sqflite), semua query, seed
    repository.dart          — interface FinanceRepository + implementasi SQLite
  providers/app_state.dart   — state global (Provider) + sesi login
  screens/                   — Splash, Login, Home/Dashboard, Transaksi,
                               Form, Detail, Persetujuan, Laporan, Anggaran,
                               Kas & Bank, Pengaturan, Audit Log, Notifikasi
  widgets/common.dart        — komponen bersama (chip status, grafik garis,
                               donat anggaran, format rupiah, empty state)
test/accounting_test.dart    — test aturan akuntansi & workflow
```

## Aliran data
UI (screen) → AppState (Provider) → FinanceRepository (interface)
→ AppDb (sqflite) → SQLite lokal (`yayasan_finance.db`).

Semua angka di Dashboard/Laporan dihitung lewat query agregasi SQLite
(`SUM ... WHERE status='disetujui'`), bukan angka hardcode di UI.

## Keputusan teknis (dan alasannya)
- **Provider, bukan Riverpod (Phase 1):** dependensi minimal agar build pertama
  di GitHub Actions stabil. Migrasi ke Riverpod tetap dimungkinkan karena semua
  akses data lewat interface `FinanceRepository`.
- **Tanpa freezed / json_serializable / go_router (Phase 1):** terlalu berat
  untuk build pertama; routing memakai `MaterialApp.routes` + `onGenerateRoute`.
- **Uang = `int` (rupiah) di Dart, `INTEGER` di SQLite:** tidak memakai
  floating-point untuk uang. Saat pindah ke Supabase, kolom menjadi `NUMERIC`.
- **Grafik digambar sendiri (CustomPainter):** tanpa paket chart eksternal,
  mengurangi risiko konflik dependensi.
- **Jurnal dibuat di dalam transaksi DB yang sama dengan update saldo:**
  persetujuan bersifat atomik — gagal di satu langkah = batal semua.

## Keamanan (Phase 1)
- Role dicek di lapisan data (`changeStatus` menolak persetujuan oleh peran
  yang tidak berhak dan persetujuan atas transaksi sendiri).
- Transaksi yang sudah disetujui tidak bisa diedit/dihapus — hanya reversal
  yang tercatat di audit log.
- Audit log bersifat append-only dari aplikasi (tidak ada API hapus).
- Service-role key Supabase TIDAK PERNAH masuk aplikasi (lihat `.env.example`).

## Siap Supabase (fase berikutnya)
- `FinanceRepository` adalah kontraknya; `SupabaseFinanceRepository` tinggal
  mengimplementasikan method yang sama.
- Skema 27 tabel direncanakan di `DATABASE_SCHEMA.md`; 13 tabel sudah ada di
  SQLite Phase 1, sisanya menyusul di Supabase.
- `.env.example` berisi placeholder kosong — isi hanya setelah user
  menyediakan proyek Supabase.
