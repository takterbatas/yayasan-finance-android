-- ============================================================================
-- YaFi — Migrasi awal Supabase (PostgreSQL)
-- Proyek baru: "yafi" (dibuat di supabase.com)
-- Versi aplikasi: v1.3.0+19 — login per pengguna (Supabase Auth + RLS)
--
-- CARA PAKAI: salin seluruh isi file ini, tempel di SQL Editor Supabase
-- (Dashboard → SQL Editor → New query), lalu jalankan SEKALI.
-- Bila file versi lama SUDAH pernah dijalankan, cukup jalankan BAGIAN 23
-- saja (RLS hanya untuk anggota yang login) — seluruh file ini aman
-- dijalankan ulang.
--
-- Skema ini mencerminkan skema SQLite lokal aplikasi (lib/data/database.dart,
-- DB versi 7). SQLite TETAP sumber kebenaran di perangkat; tabel-tabel di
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
-- PENTING — MODEL AKSES (RLS & Auth, v1.3.0):
--   Sejak v1.3.0 aplikasi memakai login per pengguna: tiap pengguna lokal
--   dipetakan ke SATU Supabase Auth user (email sintetis
--   <username>@yafi.local) dan sinkronisasi memakai JWT sesi Auth itu
--   (bukan lagi anon key). Bagian 23 di akhir file ini MENCABUT kebijakan
--   permisif "anon_all" (FOR ALL TO anon, bagian 22) dan menggantinya
--   dengan kebijakan "member_all" (FOR ALL TO authenticated): hanya
--   anggota yayasan yang login yang bisa membaca/menulis data. Semua
--   anggota berbagi data yayasan yang sama — batasnya adalah "hanya
--   anggota yang login", bukan per-baris.
--   Konsekuensinya: siapa pun yang memegang APK TETAPI BUKAN anggota
--   tidak bisa masuk sama sekali (login aplikasi tetap username +
--   kata sandi lokal; akun hanya bisa dibuat Admin). Anon key TIDAK
--   LAGI bisa membaca tabel — bila GET master_units dengan anon key
--   masih mengembalikan data, bagian 23 BELUM dijalankan.
--   JANGAN PERNAH memasukkan service_role key ke aplikasi — key itu
--   hanya untuk server dan tidak boleh dibagikan.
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
-- 22. Kebijakan akses anon + kolom updated_at (v1.2.5)
--     Seluruh bagian ini IDEMPOTEN — aman dijalankan ulang, dan boleh
--     dijalankan SENDIRI bila file versi lama sudah pernah dijalankan.
--     Model akses yang disetujui SAAT ITU: aplikasi memakai login sendiri
--     (bukan Supabase Auth), jadi peran anon diberi kebijakan permisif
--     "anon_all" di semua tabel. Lihat catatan PENTING di header file ini.
--     CATATAN v1.3.0: model ini DIGANTI oleh BAGIAN 23 (kebijakan
--     "member_all" untuk peran authenticated; "anon_all" dicabut).
--     Jalankan SELURUH file (atau bagian 22 lalu bagian 23) supaya hasil
--     akhirnya adalah model v1.3.0.
-- ============================================================================

-- Hak akses peran anon (dipakai aplikasi lewat anon key).
GRANT USAGE ON SCHEMA public TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO anon;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO anon;

-- RLS aktif + kebijakan permisif "anon_all" di SEMUA tabel public.
DO $$
DECLARE
  t text;
BEGIN
  FOR t IN SELECT tablename FROM pg_tables WHERE schemaname = 'public' LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('DROP POLICY IF EXISTS "anon_all" ON public.%I', t);
    EXECUTE format(
      'CREATE POLICY "anon_all" ON public.%I FOR ALL TO anon USING (true) WITH CHECK (true)',
      t
    );
  END LOOP;
END $$;

-- Kolom updated_at untuk last-write-wins saat sinkronisasi.
-- transactions SUDAH punya updated_at; journal_lines tidak punya stempel
-- waktu (baris jurnal hanya mengikuti jurnal induknya) — keduanya dilewati.
ALTER TABLE public.master_categories ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE public.master_units ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE public.cash_bank_accounts ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE public.journal_entries ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE public.budgets ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE public.receivables ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE public.receivable_payments ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE public.payables ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE public.payable_payments ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE public.reconciliations ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();

-- Trigger: setiap UPDATE mengisi ulang updated_at dengan waktu saat ini.
CREATE OR REPLACE FUNCTION public.yafi_set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

DO $$
DECLARE
  t text;
BEGIN
  FOR t IN SELECT unnest(ARRAY[
    'master_categories',
    'master_units',
    'cash_bank_accounts',
    'journal_entries',
    'budgets',
    'receivables',
    'receivable_payments',
    'payables',
    'payable_payments',
    'reconciliations'
  ]) LOOP
    IF NOT EXISTS (
      SELECT 1 FROM pg_trigger
      WHERE tgname = 'yafi_set_updated_at_' || t
        AND tgrelid = ('public.' || t)::regclass
        AND NOT tgisinternal
    ) THEN
      EXECUTE format(
        'CREATE TRIGGER %I BEFORE UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.yafi_set_updated_at()',
        'yafi_set_updated_at_' || t,
        t
      );
    END IF;
  END LOOP;
END $$;

-- ============================================================================
-- 23. RLS hanya untuk anggota yang login (v1.3.0 — LOGIN PER PENGGUNA)
--     Seluruh bagian ini IDEMPOTEN — aman dijalankan ulang, dan boleh
--     dijalankan SENDIRI bila file versi lama sudah pernah dijalankan.
--     MENGGANTIKAN model akses bagian 22: kebijakan permisif "anon_all"
--     (FOR ALL TO anon) DICABUT dari semua tabel, dan diganti kebijakan
--     "member_all" (FOR ALL TO authenticated USING (true) WITH CHECK
--     (true)) — hanya pengguna Supabase Auth yang login (anggota yayasan)
--     yang bisa membaca/menulis data. Semua anggota berbagi data yayasan
--     yang sama, jadi batasnya adalah "hanya anggota yang login", bukan
--     per-baris.
--     EFEK: setelah bagian ini dijalankan, anon key TIDAK LAGI bisa
--     membaca tabel (GET master_units dengan anon key → 0 baris karena
--     RLS / 401). Aplikasi v1.3.0 memakai JWT sesi Auth untuk
--     sinkronisasi; aplikasi LAMA (v1.2.6 ke bawah) TIDAK BISA lagi
--     sinkron — pastikan semua HP sudah memakai v1.3.0+19 sebelum
--     menjalankan bagian ini.
--     PRASYARAT: di Dashboard Supabase → Authentication → Providers →
--     Email, MATIKAN "Confirm email" — WAJIB, bukan opsional:
--     (a) email sintetis @yafi.local tidak bisa menerima email
--         konfirmasi, jadi sign-up harus langsung mengembalikan sesi;
--     (b) validator email Supabase MENOLAK domain `.local` saat Auth
--         hendak mengirim email (error `email_address_invalid`).
--         Dengan "Confirm email" mati, sign-up tidak mengirim email
--         sehingga validator tidak berjalan dan @yafi.local diterima.
-- ============================================================================

-- Cabut hak akses peran anon di semua tabel (RLS tetap aktif dari
-- bagian 22; anon tetap punya USAGE pada schema supaya PostgREST
-- menjawab, tapi tanpa policy anon tidak melihat baris apa pun).
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM anon;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM anon;

-- Hak akses peran authenticated (dipakai aplikasi lewat JWT sesi Auth).
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO authenticated;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO authenticated;

-- Cabut "anon_all", buat "member_all" di SEMUA tabel public.
DO $$
DECLARE
  t text;
BEGIN
  FOR t IN SELECT tablename FROM pg_tables WHERE schemaname = 'public' LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('DROP POLICY IF EXISTS "anon_all" ON public.%I', t);
    EXECUTE format('DROP POLICY IF EXISTS "member_all" ON public.%I', t);
    EXECUTE format(
      'CREATE POLICY "member_all" ON public.%I FOR ALL TO authenticated USING (true) WITH CHECK (true)',
      t
    );
  END LOOP;
END $$;

-- ============================================================================
-- SELESAI (v1.3.0). Yang sudah termasuk di file ini:
--   - 21 tabel + index (bagian 1–21).
--   - RLS + kebijakan permisif "anon_all" untuk peran anon (bagian 22)
--     — DICABUT oleh bagian 23; jangan jalankan ulang bagian 22 saja
--     tanpa bagian 23, karena itu mengembalikan akses anon.
--   - Kolom updated_at + trigger pengisi otomatis (bagian 22).
--   - RLS hanya untuk anggota yang login, kebijakan "member_all" untuk
--     peran authenticated (bagian 23).
--   - Tabel app_info + RLS (bagian 24, v1.3.6) — info versi aplikasi
--     untuk notifikasi update; lihat bagian 24 di akhir file.
-- Langkah berikut (di aplikasi, bukan di SQL Editor):
--   - Sinkronisasi di lib/data/supabase_sync.dart (offline-first,
--     SQLite tetap sumber kebenaran; otomatis saat aplikasi dibuka,
--     tombol manual di Pengaturan → Supabase). Sejak v1.3.0 memakai
--     JWT sesi Supabase Auth pengguna yang login (lib/data/supabase_auth.dart).
--   - Migrasi akun: pengguna login online sekali setelah v1.3.0 —
--     akun Auth dibuat otomatis dengan kata sandi yang dipakai saat
--     itu. Bila Admin mengatur ulang kata sandi, pengguna menghubungkan
--     ulang sekali dengan kata sandi sinkronisasi lama (Pengaturan →
--     Supabase → Hubungkan ulang sinkronisasi).
-- ============================================================================

-- ============================================================================
-- 24. Info versi aplikasi (v1.3.6 — NOTIFIKASI UPDATE APLIKASI)
--     Seluruh bagian ini IDEMPOTEN — aman dijalankan ulang, dan boleh
--     dijalankan SENDIRI bila file versi lama sudah pernah dijalankan.
--     Tabel `app_info` berisi SATU baris (id='dafin'): versi terbaru,
--     versi minimum, tautan unduh APK, dan pesan dari Admin. Aplikasi
--     mengambil baris ini saat dibuka / setelah sinkron, lalu
--     menampilkan spanduk + lencana + notifikasi bila ada versi baru,
--     dan BLOKIR WAJIB bila versi terinstall di bawah min_version.
--     PENTING — aplikasi v1.3.6 akan terinstall SEBELUM bagian ini
--     dijalankan: cek versi di aplikasi GAGAL LUNAK (tabel belum ada →
--     dianggap tidak ada info update; tanpa spanduk, tanpa notifikasi,
--     tanpa crash). Jadi aman menjalankan bagian ini kapan pun setelah
--     v1.3.6 terinstall.
--     NILAI AWAL baris: latest_version = '1.3.5', min_version =
--     '1.3.5' (versi sebelum v1.3.6) — jadi HP v1.3.6 tidak melihat
--     spanduk sampai Super Admin mengisi versi yang lebih baru lewat
--     Pengaturan → Versi Aplikasi. INSERT ... ON CONFLICT DO NOTHING
--     supaya nilai yang sudah diisi Admin TIDAK tertimpa saat migrasi
--     dijalankan ulang.
--     RLS: kebijakan "member_all" (FOR ALL TO authenticated) seperti
--     tabel lain — semua anggota yang login bisa MEMBACA info versi.
--     BATASAN JUJUR (tulis): pembatasan TULIS hanya ditegakkan di
--     aplikasi (layar Versi Aplikasi hanya dibuka Super Admin) — RLS
--     tidak bisa membedakan peran, karena peran pengguna hanya ada di
--     SQLite lokal, bukan di JWT Supabase Auth (tidak ada custom
--     claim). Semua pengguna aplikasi adalah anggota yayasan yang
--     akunnya dibuat Admin, jadi risikonya rendah; bila suatu saat
--     perlu, batasi tulis lewat Edge Function / service_role (di luar
--     aplikasi).
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.app_info (
  id TEXT PRIMARY KEY,
  latest_version TEXT NOT NULL DEFAULT '1.3.5',
  min_version TEXT NOT NULL DEFAULT '1.3.5',
  apk_url TEXT NOT NULL DEFAULT '',
  message TEXT NOT NULL DEFAULT '',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO public.app_info (id, latest_version, min_version, apk_url, message)
VALUES ('dafin', '1.3.5', '1.3.5', '', '')
ON CONFLICT (id) DO NOTHING;

ALTER TABLE public.app_info ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "member_all" ON public.app_info;
CREATE POLICY "member_all" ON public.app_info
  FOR ALL TO authenticated USING (true) WITH CHECK (true);

GRANT SELECT, INSERT, UPDATE, DELETE ON public.app_info TO authenticated;

-- Fungsi trigger updated_at (sama seperti bagian 22 — ditulis ulang di
-- sini supaya bagian 24 bisa dijalankan SENDIRI tanpa bagian 22).
CREATE OR REPLACE FUNCTION public.yafi_set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS yafi_set_updated_at_app_info ON public.app_info;
CREATE TRIGGER yafi_set_updated_at_app_info
  BEFORE UPDATE ON public.app_info
  FOR EACH ROW EXECUTE FUNCTION public.yafi_set_updated_at();

-- ============================================================================
-- SELESAI (v1.3.6). Tambahan dibanding v1.3.0:
--   - Tabel app_info + RLS + trigger updated_at (bagian 24) — info
--     versi aplikasi untuk notifikasi update. Langkah berikut (di
--     aplikasi): Super Admin mengisi versi terbaru + tautan unduh APK
--     di Pengaturan → Versi Aplikasi. Tautan unduh HARUS tautan unduh
--     langsung (Google Drive drive.usercontent.google.com/download
--     ?id=<id>&export=download&confirm=t / asset GitHub Release),
--     bukan halaman web. Bentuk lama uc?export=download JANGAN dipakai:
--     Drive membalasnya dengan halaman peringatan virus-scan untuk APK
--     (v1.3.7).
-- ============================================================================
