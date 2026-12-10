-- ============================================================================
-- YaFi — Migrasi awal Supabase (PostgreSQL)
-- Proyek baru: "yafi" (dibuat di supabase.com)
-- Versi aplikasi: v1.2.4+16 — PERSIAPAN sinkronisasi (offline-first)
--
-- CARA PAKAI: salin seluruh isi file ini, tempel di SQL Editor Supabase
-- (Dashboard → SQL Editor → New query), lalu jalankan SEKALI.
--
-- Skema ini mencerminkan skema SQLite lokal aplikasi (lib/data/database.dart,
-- DB versi 6). SQLite TETAP sumber kebenaran di perangkat; tabel-tabel di
-- sini disiapkan untuk sinkronisasi di fase berikutnya.
--
-- Pemetaan tipe SQLite → PostgreSQL:
--   TEXT            → TEXT (id tetap TEXT supaya cocok dengan id SQLite
--                      seperti 'seed-tx-1', 'u-bendahara', 'cat-in-1')
--   INTEGER (uang)  → BIGINT (rupiah, tanpa desimal)
--   INTEGER 0/1     → BOOLEAN
--   TEXT tanggal    → DATE untuk tanggal transaksi/jatuh tempo,
--                      TIMESTAMPTZ untuk stempel waktu (created_at, dsb.)
--
-- PENTING — KEAMANAN (RLS & Auth):
--   File ini HANYA membuat tabel, foreign key, dan index. TIDAK ada
--   kebijakan Row Level Security (RLS) di sini — dan memang sengaja tidak
--   ditulis kebijakan RLS palsu/placeholder yang seolah-olah aman.
--   RLS + Supabase Auth adalah langkah BERIKUTNYA, SETELAH user mengirim
--   Project URL + anon key lewat chat. Sampai saat itu, jangan isi tabel
--   ini dengan data nyata dan jangan membagikan URL/key proyek ke siapa pun.
-- ============================================================================

-- --------------------------------------------------------------------------
-- 1. organizations — profil yayasan
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS organizations (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  address TEXT,
  phone TEXT,
  email TEXT,
  npwp TEXT,
  period_year INTEGER NOT NULL DEFAULT 2025,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------
-- 2. organizational_units — unit/lembaga di bawah yayasan (tabel legacy,
--    dipakai bersama master_units; transaksi menyimpan unit sebagai teks)
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS organizational_units (
  id TEXT PRIMARY KEY,
  org_id TEXT NOT NULL REFERENCES organizations (id),
  name TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------
-- 3. users — akun lokal (login username + kata sandi, offline).
--    Saat pindah ke Supabase Auth, autentikasi diganti penuh; tabel ini
--    tetap dipakai sebagai profil/pengguna aplikasi.
--    password_hash/salt di sini HANYA untuk login offline; jangan pernah
--    mengirim hash ini ke klien lain selain lewat jalur aman.
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  email TEXT NOT NULL UNIQUE,
  username TEXT NOT NULL DEFAULT '' UNIQUE,
  password_hash TEXT NOT NULL,
  salt TEXT NOT NULL,
  role TEXT NOT NULL,
  unit TEXT,
  active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------
-- 4. cash_bank_accounts — rekening kas/bank + saldo awal & berjalan
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS cash_bank_accounts (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  type TEXT NOT NULL,
  account_number TEXT,
  opening_balance BIGINT NOT NULL DEFAULT 0,
  current_balance BIGINT NOT NULL DEFAULT 0,
  active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------
-- 5. chart_of_accounts — bagan akun (COA)
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS chart_of_accounts (
  id TEXT PRIMARY KEY,
  code TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  category TEXT NOT NULL,
  parent_id TEXT REFERENCES chart_of_accounts (id),
  normal_balance TEXT NOT NULL,
  active BOOLEAN NOT NULL DEFAULT TRUE
);

-- --------------------------------------------------------------------------
-- 6. transactions — transaksi pemasukan/pengeluaran/pindah saldo.
--    status: 'tercatat' untuk semua pencatatan baru (alur persetujuan
--    dihapus sejak v1.1.0; 'ditolak'/'dibatalkan' hanya data historis).
--    is_seed: TRUE = data contoh (bisa dihapus dari Pengaturan).
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS transactions (
  id TEXT PRIMARY KEY,
  number TEXT NOT NULL UNIQUE,
  type TEXT NOT NULL,
  category TEXT NOT NULL,
  party TEXT,
  unit TEXT NOT NULL,
  amount BIGINT NOT NULL,
  payment_method TEXT NOT NULL,
  account_id TEXT NOT NULL,
  account_name TEXT NOT NULL,
  date DATE NOT NULL,
  description TEXT,
  attachment_path TEXT,
  attachment_name TEXT,
  status TEXT NOT NULL DEFAULT 'tercatat',
  created_by TEXT NOT NULL,
  created_by_name TEXT NOT NULL,
  is_seed BOOLEAN NOT NULL DEFAULT FALSE,
  reversed_by TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------
-- 7. journal_entries — jurnal double-entry per transaksi tercatat
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS journal_entries (
  id TEXT PRIMARY KEY,
  tx_id TEXT NOT NULL REFERENCES transactions (id),
  number TEXT NOT NULL,
  date DATE NOT NULL,
  description TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------
-- 8. journal_lines — baris jurnal (debit/kredit); total debit HARUS
--    sama dengan total kredit untuk setiap jurnal.
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS journal_lines (
  id TEXT PRIMARY KEY,
  journal_id TEXT NOT NULL REFERENCES journal_entries (id),
  account TEXT NOT NULL,
  debit BIGINT NOT NULL DEFAULT 0,
  credit BIGINT NOT NULL DEFAULT 0
);

-- --------------------------------------------------------------------------
-- 9. budgets — anggaran tahunan per unit/kategori
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS budgets (
  id TEXT PRIMARY KEY,
  unit TEXT NOT NULL,
  category TEXT NOT NULL,
  year INTEGER NOT NULL,
  amount BIGINT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------
-- 10. approvals — riwayat keputusan persetujuan (data historis; alur
--     persetujuan dihapus sejak v1.1.0, tabel dipertahankan untuk arsip)
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS approvals (
  id TEXT PRIMARY KEY,
  tx_id TEXT NOT NULL REFERENCES transactions (id),
  tx_number TEXT NOT NULL,
  approver_id TEXT NOT NULL,
  approver_name TEXT NOT NULL,
  decision TEXT NOT NULL,
  note TEXT,
  prev_status TEXT NOT NULL,
  new_status TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------
-- 11. attachments — metadata bukti/lampiran per transaksi
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS attachments (
  id TEXT PRIMARY KEY,
  tx_id TEXT NOT NULL REFERENCES transactions (id),
  file_name TEXT NOT NULL,
  file_path TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------
-- 12. notifications — notifikasi in-app
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS notifications (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL DEFAULT '',
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  tx_id TEXT REFERENCES transactions (id),
  is_read BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------
-- 13. audit_logs — jejak audit (append-only)
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS audit_logs (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  user_name TEXT NOT NULL,
  action TEXT NOT NULL,
  module TEXT NOT NULL,
  record_id TEXT,
  detail TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------
-- 14. receivables — piutang (BUKAN kas; tidak mengubah total Dashboard)
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS receivables (
  id TEXT PRIMARY KEY,
  party TEXT NOT NULL,
  category TEXT NOT NULL,
  unit TEXT NOT NULL,
  total_amount BIGINT NOT NULL,
  paid_amount BIGINT NOT NULL DEFAULT 0,
  due_date DATE NOT NULL,
  date DATE NOT NULL,
  description TEXT,
  is_seed BOOLEAN NOT NULL DEFAULT FALSE,
  created_by TEXT NOT NULL,
  created_by_name TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------
-- 15. receivable_payments — pembayaran piutang (sebagian/lunas);
--     tx_id menunjuk transaksi pemasukan terkait bila ada.
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS receivable_payments (
  id TEXT PRIMARY KEY,
  receivable_id TEXT NOT NULL REFERENCES receivables (id),
  amount BIGINT NOT NULL,
  date DATE NOT NULL,
  payment_method TEXT NOT NULL,
  account_id TEXT NOT NULL,
  account_name TEXT NOT NULL,
  tx_id TEXT REFERENCES transactions (id),
  status TEXT NOT NULL DEFAULT 'tercatat',
  created_by TEXT NOT NULL,
  created_by_name TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------
-- 16. payables — utang
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS payables (
  id TEXT PRIMARY KEY,
  party TEXT NOT NULL,
  category TEXT NOT NULL,
  unit TEXT NOT NULL,
  total_amount BIGINT NOT NULL,
  paid_amount BIGINT NOT NULL DEFAULT 0,
  due_date DATE NOT NULL,
  date DATE NOT NULL,
  description TEXT,
  is_seed BOOLEAN NOT NULL DEFAULT FALSE,
  created_by TEXT NOT NULL,
  created_by_name TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------
-- 17. payable_payments — pembayaran utang (sebagian/lunas);
--     tx_id menunjuk transaksi pengeluaran terkait bila ada.
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS payable_payments (
  id TEXT PRIMARY KEY,
  payable_id TEXT NOT NULL REFERENCES payables (id),
  amount BIGINT NOT NULL,
  date DATE NOT NULL,
  payment_method TEXT NOT NULL,
  account_id TEXT NOT NULL,
  account_name TEXT NOT NULL,
  tx_id TEXT REFERENCES transactions (id),
  status TEXT NOT NULL DEFAULT 'tercatat',
  created_by TEXT NOT NULL,
  created_by_name TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------
-- 18. reconciliations — hasil rekonsiliasi kas/bank (selisih HANYA
--     dicatat, saldo tidak diubah)
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS reconciliations (
  id TEXT PRIMARY KEY,
  account_id TEXT NOT NULL REFERENCES cash_bank_accounts (id),
  account_name TEXT NOT NULL,
  app_balance BIGINT NOT NULL,
  actual_balance BIGINT NOT NULL,
  difference BIGINT NOT NULL,
  date DATE NOT NULL,
  note TEXT,
  created_by TEXT NOT NULL,
  created_by_name TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------
-- 19. master_categories — Master Data kategori (diatur admin)
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS master_categories (
  id TEXT PRIMARY KEY,
  type TEXT NOT NULL,
  name TEXT NOT NULL,
  active BOOLEAN NOT NULL DEFAULT TRUE,
  sort_order INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (type, name)
);

-- --------------------------------------------------------------------------
-- 20. master_units — Master Data unit/lembaga (diatur admin)
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS master_units (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL UNIQUE,
  active BOOLEAN NOT NULL DEFAULT TRUE,
  sort_order INTEGER NOT NULL DEFAULT 0,
  opening_balance BIGINT NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------
-- 21. change_requests — permintaan perubahan transaksi (v1.2.0).
--     Bendahara tidak bisa langsung edit/hapus transaksi tercatat — ia
--     mengajukan permintaan; Admin menyetujui/menolak. Pencatatan BARU
--     tetap langsung Tercatat tanpa persetujuan.
--     new_values_json: nilai baru untuk aksi 'edit'; null untuk 'hapus'.
-- --------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS change_requests (
  id TEXT PRIMARY KEY,
  tx_id TEXT NOT NULL REFERENCES transactions (id),
  tx_number TEXT NOT NULL,
  action TEXT NOT NULL,
  requested_by TEXT NOT NULL,
  requested_by_name TEXT NOT NULL,
  reason TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'menunggu',
  decided_by TEXT,
  decided_by_name TEXT,
  decided_at TIMESTAMPTZ,
  new_values_json TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================================
-- INDEX — kolom yang sering difilter/diurutkan di aplikasi
-- (mencerminkan index SQLite + kolom filter di listTransactionsFiltered)
-- ============================================================================
CREATE INDEX IF NOT EXISTS idx_tx_date ON transactions (date);
CREATE INDEX IF NOT EXISTS idx_tx_unit ON transactions (unit);
CREATE INDEX IF NOT EXISTS idx_tx_category ON transactions (category);
CREATE INDEX IF NOT EXISTS idx_tx_status ON transactions (status);
CREATE INDEX IF NOT EXISTS idx_tx_type ON transactions (type);
CREATE INDEX IF NOT EXISTS idx_journal_entries_tx_id ON journal_entries (tx_id);
CREATE INDEX IF NOT EXISTS idx_audit_created ON audit_logs (created_at);
CREATE INDEX IF NOT EXISTS idx_rcv_due ON receivables (due_date);
CREATE INDEX IF NOT EXISTS idx_pay_due ON payables (due_date);
CREATE INDEX IF NOT EXISTS idx_receivable_payments_receivable_id ON receivable_payments (receivable_id);
CREATE INDEX IF NOT EXISTS idx_payable_payments_payable_id ON payable_payments (payable_id);
CREATE INDEX IF NOT EXISTS idx_rec_acc ON reconciliations (account_id);
CREATE INDEX IF NOT EXISTS idx_cr_status ON change_requests (status);
CREATE INDEX IF NOT EXISTS idx_cr_tx ON change_requests (tx_id);

-- ============================================================================
-- SELESAI. Langkah berikutnya (SETELAH user mengirim Project URL + anon key):
--   1. Aktifkan RLS + tulis kebijakan akses per peran (Bendahara/Ketua/
--      Auditor/Admin) — JANGAN pakai kebijakan terbuka/palsu.
--   2. Siapkan Supabase Auth (pengganti login username + kata sandi lokal).
--   3. Implementasikan pengiriman data di lib/data/supabase_sync.dart
--      (saat ini syncNow() sengaja belum menyentuh jaringan).
-- ============================================================================
