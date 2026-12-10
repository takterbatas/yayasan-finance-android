# Persiapan Supabase untuk YaFi (v1.3.0 — login per pengguna)

Aplikasi YaFi berjalan **offline-first** (data tersimpan di HP memakai
SQLite sebagai sumber kebenaran) dan **menyinkronkan ke Supabase** bila
ada internet — otomatis saat aplikasi dibuka, atau manual lewat tombol
di Pengaturan → Supabase (Sinkronisasi).

Sejak **v1.3.0**, sinkronisasi memakai **login per pengguna**: tiap
pengguna lokal dipetakan ke satu Supabase Auth user (email sintetis
`<username>@yafi.local`) dan sinkronisasi memakai JWT sesi Auth itu.
Hanya anggota yayasan yang login yang bisa membaca/menulis data —
orang luar yang memegang APK tidak bisa masuk sama sekali.

## Yang perlu dilakukan pengguna

### 1. Buat proyek baru di Supabase
1. Buka https://supabase.com lalu masuk (atau daftar bila belum punya akun).
2. Klik **New project**.
3. Isi nama proyek: **`yafi`**.
4. Pilih kata sandi database yang kuat, lalu catat (disimpan sendiri,
   jangan dikirim ke chat).
5. Pilih region terdekat (mis. Singapore), lalu klik **Create new project**.
6. Tunggu sampai proyek selesai dibuat (biasanya 1–2 menit).

### 2. Jalankan file migrasi (membuat 21 tabel + tabel app_info + updated_at + RLS anggota)
1. Di dashboard proyek "yafi", buka menu **SQL Editor** (ikon `</>` di
   menu kiri).
2. Klik **New query**.
3. Buka file **`supabase/migration.sql`** dari repo ini, salin seluruh
   isinya, lalu tempel ke editor SQL.
4. Klik **Run** (tombol di kanan bawah). Bila tidak ada error, 21 tabel
   sudah terbentuk (cek di menu **Table Editor**), RLS aktif di semua
   tabel dengan kebijakan `member_all` (hanya peran `authenticated`),
   dan kolom `updated_at` sudah ada di tabel-tabel yang disinkronkan.
   Sejak v1.3.6 ada tambahan tabel **`app_info`** (bagian 24) untuk
   info versi aplikasi (notifikasi update) — ikut terbentuk bila
   menjalankan seluruh file.
5. Jalankan cukup **sekali** — file ini aman dijalankan ulang, tapi tidak
   perlu.

> Bila file migrasi versi LAMA sudah pernah dijalankan (v1.2.5/v1.2.6,
> dengan kebijakan permisif `anon_all`), cukup jalankan **bagian 23**
> saja dari file ini (mulai dari komentar `23. RLS hanya untuk anggota
> yang login`) — bagian itu idempotent, mencabut `anon_all`, dan
> menggantinya dengan `member_all`. **PENTING:** setelah bagian 23
> dijalankan, aplikasi LAMA (v1.2.6 ke bawah) TIDAK BISA lagi sinkron —
> pastikan semua HP sudah memakai **v1.3.0+19** sebelum menjalankan
> bagian ini.

> Bila file migrasi versi LAMA (sampai v1.3.5) sudah pernah dijalankan
> dan hanya tabel **`app_info`** yang belum ada, cukup jalankan
> **bagian 24** saja dari file ini (mulai dari komentar `24. Info versi
> aplikasi`) — bagian itu idempotent. Aplikasi v1.3.6 yang terinstall
> SEBELUM bagian 24 dijalankan tetap berjalan normal (cek versi gagal
> lunak: tanpa spanduk, tanpa notifikasi, tanpa crash); setelah bagian
> 24 dijalankan, Super Admin bisa mengisi versi lewat aplikasi (lihat
> "Notifikasi update aplikasi" di bawah).

> File `migration.sql` akan dikirim juga langsung di chat oleh asisten,
> supaya bisa disalin dari sana bila tidak sempat membuka repo.

### 3. Matikan "Confirm email" (WAJIB untuk v1.3.0)
Email Auth pengguna adalah email sintetis `<username>@yafi.local`
(bukan email asli) — email itu tidak bisa menerima email konfirmasi.
Langkah ini WAJIB, bukan opsional, karena dua alasan:

1. Bila "Confirm email" masih aktif, sign-up tidak mengembalikan sesi
   dan sinkronisasi tidak bisa jalan.
2. Validator email Supabase (aktif di proyek hosted) **menolak domain
   `.local`** saat Auth hendak mengirim email konfirmasi
   (error `email_address_invalid`). Dengan "Confirm email" mati,
   sign-up tidak mengirim email sehingga validator tidak berjalan dan
   `@yafi.local` diterima.

1. Di dashboard proyek "yafi", buka **Authentication** (menu kiri) →
   **Providers** → **Email**.
2. Matikan **"Confirm email"** (Confirm email address before sign-in).
3. Simpan.

> Bila langkah ini dilewati, login pertama pengguna akan menampilkan
> pesan "matikan Confirm email" dan sinkronisasi ditolak — pencatatan
> offline tetap jalan seperti biasa.

### 4. Salin Project URL + anon key, lalu kirim ke chat
1. Di dashboard proyek "yafi", buka **Settings** (ikon gerigi) → **API**.
2. Salin dua nilai ini:
   - **Project URL** (mis. bentuknya `https://<ref>.supabase.co`)
   - **anon public** key (key panjang di bagian "Project API keys")
3. Kirim keduanya ke chat asisten.
4. **JANGAN kirim `service_role` key** — key itu hanya untuk server dan
   tidak boleh masuk ke aplikasi.

## Sinkronisasi (v1.3.0)

- **Offline-first, SQLite tetap sumber kebenaran.** Semua pencatatan,
  saldo, dan laporan berjalan seperti biasa tanpa Supabase. Sinkronisasi
  hanya menyalin data ke/dari Supabase sebagai cadangan + data bersama.
- **Otomatis saat aplikasi dibuka** bila ada internet (di layar splash,
  tanpa menunda masuk aplikasi). Bila tidak ada internet, aplikasi
  tetap berjalan offline seperti biasa dan sinkronisasi dicoba lagi di
  pembukaan berikutnya.
- **Tombol manual di Pengaturan → Supabase (Sinkronisasi)**:
  "Sinkronkan sekarang", lengkap dengan status (Terhubung / Belum
  masuk / Belum dikonfigurasi), waktu sinkron terakhir, dan jumlah
  terkirim/diterima.
- **Login per pengguna (baru di v1.3.0).** Login aplikasi TETAP pakai
  username (bukan email). Di bawahnya, tiap pengguna dipetakan ke satu
  Supabase Auth user (`<username>@yafi.local`). Satu username = satu
  akun Auth = satu peran — akun Bendahara tidak bisa login sebagai
  Ketua, dan sebaliknya. Hanya akun yang dibuat Admin yang bisa masuk.
- **Migrasi akun lama (demo + akun buatan Admin):** tidak perlu langkah
  khusus. Saat pengguna login online pertama kali setelah v1.3.0,
  aplikasi otomatis membuat akun Auth-nya dengan kata sandi yang
  dipakai saat itu. Bila Admin mengatur ulang kata sandi pengguna,
  pengguna menghubungkan ulang sekali di login berikutnya dengan kata
  sandi sinkronisasi lama (layar "Hubungkan ulang sinkronisasi" muncul
  otomatis; atau lewat Pengaturan → Supabase → Hubungkan ulang).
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
  HP-nya, Ketua bisa melihat data yang sama di HP-nya. Sejak v1.3.0,
  hanya anggota yang login (dengan JWT sesi Auth) yang bisa
  membaca/menulis — anon key TIDAK LAGI bisa membaca tabel.

## Notifikasi update aplikasi (v1.3.6)

Sejak v1.3.6, bila Super Admin menerbitkan versi baru, HP anggota lain
menampilkan spanduk di Beranda + lencana update + notifikasi sistem,
dan pengguna memperbarui dari dalam aplikasi (unduh APK → installer
sistem). Caranya:

1. **Jalankan bagian 24 migrasi** (tabel `app_info`) bila belum — lihat
   catatan di langkah 2 di atas. Nilai awal barisnya adalah versi
   1.3.5, jadi HP v1.3.6 tidak melihat spanduk sampai Super Admin
   mengisi versi yang lebih baru.
2. **Super Admin mengisi versi di aplikasi:** login sebagai Super
   Admin → Pengaturan → **Versi Aplikasi** → isi Versi terbaru
   (mis. `1.3.7`), Versi minimum (mis. `1.3.6` bila update tidak
   wajib, atau samakan dengan versi terbaru bila wajib), **Tautan
   unduh APK**, dan Pesan (opsional) → Simpan.
3. **Tautan unduh HARUS tautan unduh langsung**, bukan halaman web:
   - Google Drive: `https://drive.usercontent.google.com/download?id=<id_file>&export=download&confirm=t`
     (tautan berbagi bentuk `/file/d/<id>/view` diubah otomatis
     menjadi tautan unduh saat disimpan; bentuk lama
     `uc?export=download` JANGAN dipakai — Drive membalasnya dengan
     halaman peringatan virus-scan untuk APK, v1.3.7).
   - GitHub Release: tautan asset (mis.
     `https://github.com/<owner>/<repo>/releases/download/<tag>/<file>.apk`).
4. **Batasan jujur:** tanpa FCM, peringatan baru muncul setelah
   aplikasi dibuka (tidak bisa membangunkan HP yang aplikasinya
   tertutup). Instalasi dari luar Play Store tidak bisa sepenuhnya
   tanpa interaksi — Android selalu menampilkan layar installer dan
   pengguna mengetuk "Install" sekali; pertama kali, Android meminta
   izin "Install aplikasi tidak dikenal" (sekali saja). Sebelum
   installer dijalankan, aplikasi memeriksa sidik jari sertifikat APK
   unduhan — bila tidak cocok dengan aplikasi resmi, update dibatalkan.

## Cara menguji (setelah bagian 23 dijalankan)
1. Di aplikasi v1.3.0, login sebagai Bendahara (online), lalu tekan
   **Sinkronkan sekarang** — harus berhasil.
2. Buka `https://<ref>.supabase.co/rest/v1/master_units?select=id`
   di browser dengan header `apikey: <anon key>` — harus GAGAL / kosong
   (RLS menolak anon). Bila masih mengembalikan data, bagian 23 belum
   dijalankan.

## Catatan
- Selama langkah di atas belum selesai, aplikasi tetap berjalan offline
  seperti biasa — tidak ada data yang hilang dan tidak ada perilaku yang
  berubah.
- Model akses yang dipakai sejak v1.3.0: kebijakan `member_all` untuk
  peran `authenticated` di bagian 23 `migration.sql`. Kebijakan permisif
  `anon_all` (bagian 22, v1.2.5) sudah dicabut.
