# DATABASE_SCHEMA — Yayasan Finance

## Phase 1: SQLite lokal (SUDAH DIBUAT — v1.0.3: DB versi 2)
Database `yayasan_finance.db`, dibuat otomatis saat aplikasi pertama dibuka
(`AppDb._open`, `onCreate`). Uang memakai `INTEGER` (rupiah).

**Migrasi v1 → v2 (aman untuk upgrade dari v1.0.2):** `onUpgrade` menjalankan
`CREATE TABLE IF NOT EXISTS` untuk 5 tabel baru + seed piutang/utang contoh
hanya bila tabel kosong. Data lama (transaksi, saldo, jurnal) tidak disentuh.
DB versi 1 dibuat lewat `_createV1Tables`, versi 2 lewat `_createV2Tables`.

| Tabel (Phase 1) | Keterangan |
|---|---|
| organizations | Profil yayasan (nama, alamat, telepon, email, NPWP, tahun periode) |
| organizational_units | Unit: Pendidikan, Pesantren, Madrasah, Sosial, Operasional |
| users | Akun lokal: id, nama, email unik, password_hash+salt, role, unit |
| cash_bank_accounts | Kas Tunai, BRI, BNI, BSI, Mandiri + saldo awal & berjalan |
| chart_of_accounts | COA default 14 akun (Aset, Kewajiban, Aset Neto, Pendapatan, Beban) |
| transactions | Transaksi + status + lampiran (path/nama) + penanda `is_seed` |
| journal_entries | Jurnal per transaksi yang disetujui |
| journal_lines | Baris jurnal (debit/kredit) — total debit HARUS = total kredit |
| budgets | Anggaran tahunan per unit/kategori |
| approvals | Riwayat keputusan persetujuan (penyetuju, waktu, catatan, status lama/baru) |
| attachments | Metadata bukti/lampiran per transaksi |
| notifications | Notifikasi in-app (pengajuan, disetujui, ditolak) |
| audit_logs | Jejak audit (append-only, tidak bisa dihapus dari aplikasi) |
| receivables | Piutang (pihak, kategori SPP/Donasi dijanjikan/Infaq/Lainnya, unit, total, sudah dibayar, jatuh tempo, keterangan, penanda `is_seed`) |
| receivable_payments | Pembayaran piutang sebagian (jumlah, tanggal, metode, rekening tujuan, `tx_id` transaksi pemasukan terkait, status diajukan/disetujui/ditolak) |
| payables | Utang (vendor, kategori Listrik & Air/Pengadaan/Operasional/Gaji/Lainnya, unit, total, sudah dibayar, jatuh tempo, keterangan, `is_seed`) |
| payable_payments | Pembayaran utang sebagian (jumlah, tanggal, metode, rekening sumber, `tx_id` transaksi pengeluaran terkait, status) |
| reconciliations | Hasil rekonsiliasi kas/bank (rekening, tanggal, saldo aplikasi, saldo nyata, selisih, catatan, oleh siapa) — selisih HANYA dicatat, saldo tidak diubah |

Indeks: `transactions(status)`, `transactions(date)`, `transactions(type)`,
`audit_logs(created_at)`, `receivable_payments(receivable_id)`,
`payable_payments(payable_id)`, `reconciliations(account_id)`.

Seed piutang/utang (v1.0.3, konsisten — tidak mengubah total Dashboard karena
piutang/utang bukan kas): SPP Santri Kelas 7A Rp 2.000.000 (dibayar 500.000,
jatuh tempo 2026-12-12); Donasi dijanjikan H. Budi Santoso Rp 5.000.000
(jatuh tempo 2026-12-20); Infaq Jamaah Rp 1.000.000 (lunas); Utang PLN
Rp 1.200.000 (jatuh tempo 2026-12-12); Utang Toko ATK Rp 750.000 (dibayar
250.000, jatuh tempo 2026-12-20).

## Rencana Supabase / PostgreSQL (BELUM DIBUAT — 14 tabel tambahan)
Sesuai master prompt, total 27 tabel direncanakan. Yang belum ada di Phase 1:

| Tabel (rencana) | Keterangan |
|---|---|
| roles, permissions, role_permissions | RBAC formal (saat ini role berupa string di `users`) |
| financial_periods | Periode keuangan/tahun ajaran (saat ini tahun di `organizations`) |
| transaction_details | Rincian multi-baris per transaksi |
| budget_details | Alokasi anggaran bulanan per akun |
| (users → profiles) | Profil dipisah dari auth saat memakai Supabase Auth |

> Catatan: `receivables`, `receivable_payments`, `payables`,
> `payable_payments` sudah DIBUAT di SQLite v1.0.3 (lihat tabel Phase 1 di
> atas) — tinggal dipetakan ke PostgreSQL saat Phase 7 Supabase.

Catatan migrasi:
- `INTEGER` rupiah di SQLite → `NUMERIC(19,2)` di PostgreSQL.
- `TEXT` id (string) → `UUID` dengan `gen_random_uuid()`.
- RLS: setiap tabel sensitif mendapat policy per peran (bukan hanya
  sembunyikan menu di UI).
- Fungsi posting jurnal dipindah ke database function / Edge Function agar
  tetap atomik saat multi-pengguna.
