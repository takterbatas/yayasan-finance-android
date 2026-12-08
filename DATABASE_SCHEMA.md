# DATABASE_SCHEMA — Yayasan Finance

## Phase 1: SQLite lokal (SUDAH DIBUAT)
Database `yayasan_finance.db`, dibuat otomatis saat aplikasi pertama dibuka
(`AppDb._open`, `onCreate`). Uang memakai `INTEGER` (rupiah).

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

Indeks: `transactions(status)`, `transactions(date)`, `transactions(type)`,
`audit_logs(created_at)`.

## Rencana Supabase / PostgreSQL (BELUM DIBUAT — 14 tabel tambahan)
Sesuai master prompt, total 27 tabel direncanakan. Yang belum ada di Phase 1:

| Tabel (rencana) | Keterangan |
|---|---|
| roles, permissions, role_permissions | RBAC formal (saat ini role berupa string di `users`) |
| financial_periods | Periode keuangan/tahun ajaran (saat ini tahun di `organizations`) |
| transaction_details | Rincian multi-baris per transaksi |
| budget_details | Alokasi anggaran bulanan per akun |
| receivables, receivable_payments | Piutang + pembayaran sebagian + aging |
| payables, payable_payments | Utang + pembayaran sebagian + jatuh tempo |
| (users → profiles) | Profil dipisah dari auth saat memakai Supabase Auth |

Catatan migrasi:
- `INTEGER` rupiah di SQLite → `NUMERIC(19,2)` di PostgreSQL.
- `TEXT` id (string) → `UUID` dengan `gen_random_uuid()`.
- RLS: setiap tabel sensitif mendapat policy per peran (bukan hanya
  sembunyikan menu di UI).
- Fungsi posting jurnal dipindah ke database function / Edge Function agar
  tetap atomik saat multi-pengguna.
