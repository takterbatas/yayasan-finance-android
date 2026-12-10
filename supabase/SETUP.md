# Persiapan Supabase untuk YaFi (v1.2.5)

Aplikasi YaFi berjalan **offline-first** (data tersimpan di HP memakai
SQLite sebagai sumber kebenaran) dan **menyinkronkan ke Supabase** bila
ada internet — otomatis saat aplikasi dibuka, atau manual lewat tombol
di Pengaturan → Supabase (Sinkronisasi).

## Yang perlu dilakukan pengguna

### 1. Buat proyek baru di Supabase
1. Buka https://supabase.com lalu masuk (atau daftar bila belum punya akun).
2. Klik **New project**.
3. Isi nama proyek: **`yafi`**.
4. Pilih kata sandi database yang kuat, lalu catat (disimpan sendiri,
   jangan dikirim ke chat).
5. Pilih region terdekat (mis. Singapore), lalu klik **Create new project**.
6. Tunggu sampai proyek selesai dibuat (biasanya 1–2 menit).

### 2. Jalankan file migrasi (membuat 21 tabel + kebijakan anon + updated_at)
1. Di dashboard proyek "yafi", buka menu **SQL Editor** (ikon `</>` di
   menu kiri).
2. Klik **New query**.
3. Buka file **`supabase/migration.sql`** dari repo ini, salin seluruh
   isinya, lalu tempel ke editor SQL.
4. Klik **Run** (tombol di kanan bawah). Bila tidak ada error, 21 tabel
   sudah terbentuk (cek di menu **Table Editor**), RLS aktif di semua
   tabel dengan kebijakan permisif `anon_all`, dan kolom `updated_at`
   sudah ada di tabel-tabel yang disinkronkan.
5. Jalankan cukup **sekali** — file ini aman dijalankan ulang, tapi tidak
   perlu.

> Bila file migrasi versi LAMA sudah pernah dijalankan (hanya 21 tabel,
> tanpa kebijakan anon), cukup jalankan **bagian 22** saja dari file ini
> (mulai dari komentar `22. Kebijakan akses anon + kolom updated_at`) —
> bagian itu idempotent dan melengkapi tabel yang sudah ada.

> File `migration.sql` akan dikirim juga langsung di chat oleh asisten,
> supaya bisa disalin dari sana bila tidak sempat membuka repo.

### 3. Salin Project URL + anon key, lalu kirim ke chat
1. Di dashboard proyek "yafi", buka **Settings** (ikon gerigi) → **API**.
2. Salin dua nilai ini:
   - **Project URL** (mis. bentuknya `https://<ref>.supabase.co`)
   - **anon public** key (key panjang di bagian "Project API keys")
3. Kirim keduanya ke chat asisten.
4. **JANGAN kirim `service_role` key** — key itu hanya untuk server dan
   tidak boleh masuk ke aplikasi.

## Sinkronisasi (v1.2.5)

- **Offline-first, SQLite tetap sumber kebenaran.** Semua pencatatan,
  saldo, dan laporan berjalan seperti biasa tanpa Supabase. Sinkronisasi
  hanya menyalin data ke/dari Supabase sebagai cadangan + data bersama.
- **Otomatis saat aplikasi dibuka** bila ada internet (di layar splash,
  tanpa menunda masuk aplikasi). Bila tidak ada internet, aplikasi
  tetap berjalan offline seperti biasa dan sinkronisasi dicoba lagi di
  pembukaan berikutnya.
- **Tombol manual di Pengaturan → Supabase (Sinkronisasi)**:
  "Sinkronkan sekarang", lengkap dengan status (Terhubung / Belum
  dikonfigurasi), waktu sinkron terakhir, dan jumlah terkirim/diterima.
- **Yang disinkronkan:** unit, kategori, rekening kas/bank, transaksi +
  jurnal, anggaran, piutang/utang + pembayarannya, dan rekonsiliasi.
- **Yang TIDAK disinkronkan:** pengguna, hash kata sandi, dan PIN —
  akun dan kunci masuk tetap lokal di HP masing-masing.
- **Penghapusan belum tersinkron.** Data yang dihapus di HP belum
  terhapus di Supabase (akan ditangani di versi berikut).
- **Konflik:** transaksi memakai last-write-wins berdasarkan
  `updated_at` (yang terbaru menang); master data (unit, kategori,
  rekening) dimenangkan data lokal.
- **Semua HP memakai database Supabase yang sama.** Bendahara input di
  HP-nya, Ketua bisa melihat data yang sama di HP-nya. Karena login
  aplikasi masih lokal (tidak terikat ke Supabase) dan kebijakan anon
  bersifat permisif, siapa pun yang memegang APK bisa melihat/mengubah
  semua data — bagikan APK hanya ke orang yayasan yang berhak.
  Pemisahan per pengguna (Supabase Auth + RLS per pengguna) adalah opsi
  berikutnya yang belum disetujui.

## Catatan
- Selama langkah di atas belum selesai, aplikasi tetap berjalan offline
  seperti biasa — tidak ada data yang hilang dan tidak ada perilaku yang
  berubah.
- Model akses yang dipakai: aplikasi memakai login sendiri (bukan
  Supabase Auth); kebijakan permisif `anon_all` untuk peran anon di
  bagian 22 `migration.sql` adalah model yang disetujui untuk v1.2.5.
  Rencana v1.3.0 (disetujui user, setelah v1.2.5 selesai dan
  terverifikasi): login per pengguna terikat Supabase Auth dan kebijakan
  RLS berubah menjadi hanya untuk pengguna terautentikasi.
