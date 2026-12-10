# Persiapan Supabase untuk YaFi (v1.2.4)

Aplikasi YaFi saat ini berjalan **offline penuh** (data tersimpan di HP
memakai SQLite). Supabase disiapkan supaya di fase berikutnya data bisa
dicadangkan/disinkronkan — tapi sinkronisasi **belum aktif** di versi ini.
Langkah di bawah ini hanya menyiapkan proyek + tabelnya.

## Yang perlu dilakukan pengguna

### 1. Buat proyek baru di Supabase
1. Buka https://supabase.com lalu masuk (atau daftar bila belum punya akun).
2. Klik **New project**.
3. Isi nama proyek: **`yafi`**.
4. Pilih kata sandi database yang kuat, lalu catat (disimpan sendiri,
   jangan dikirim ke chat).
5. Pilih region terdekat (mis. Singapore), lalu klik **Create new project**.
6. Tunggu sampai proyek selesai dibuat (biasanya 1–2 menit).

### 2. Jalankan file migrasi (membuat 21 tabel)
1. Di dashboard proyek "yafi", buka menu **SQL Editor** (ikon `</>` di
   menu kiri).
2. Klik **New query**.
3. Buka file **`supabase/migration.sql`** dari repo ini, salin seluruh
   isinya, lalu tempel ke editor SQL.
4. Klik **Run** (tombol di kanan bawah). Bila tidak ada error, 21 tabel
   sudah terbentuk (cek di menu **Table Editor**).
5. Jalankan cukup **sekali** — file ini aman dijalankan ulang, tapi tidak
   perlu.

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

## Setelah kredensial dikirim (dilakukan asisten, bukan pengguna)
- Mengaktifkan RLS (Row Level Security) + kebijakan akses per peran
  (Bendahara/Ketua/Auditor/Admin) — file migrasi sengaja **tidak**
  berisi kebijakan RLS palsu/placeholder.
- Menyiapkan Supabase Auth (pengganti login username + kata sandi lokal).
- Mengimplementasikan pengiriman data di `lib/data/supabase_sync.dart`
  (saat ini lapisan itu baru persiapan dan belum menyentuh jaringan).

## Catatan
- Selama langkah di atas belum selesai, aplikasi tetap berjalan offline
  seperti biasa — tidak ada data yang hilang dan tidak ada perilaku yang
  berubah.
- Jangan isi tabel Supabase dengan data nyata sebelum RLS aktif.
