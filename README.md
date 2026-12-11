# DaFin — Sistem Informasi Manajemen Keuangan Yayasan Darul Fiqhi Abadi

Aplikasi Android manajemen keuangan yayasan (Flutter, offline dulu).
**Transparan • Akuntabel • Profesional.**

> **Nama aplikasi: DaFin** (D besar, F besar) — singkatan dari
> "Darul Fiqhi Financial Management" (dulu: YaFi). Package Android tetap
> `id.takterbatas.yayasanfinance` supaya update bisa menimpa versi lama.
> Yayasan: **Yayasan Darul Fiqhi Abadi** (Dusun Ngepung, Desa Rejosari,
> Kecamatan Deket, Kabupaten Lamongan 62991, Telp (0322) 317328).

> **Keputusan user (2026-12-08): OFFLINE DULU, Supabase menyusul — kini
> AKTIF sejak v1.2.5 (2026-12-10), dan sejak v1.3.0 (2026-12-10) memakai
> login per pengguna.** Aplikasi ini memakai **SQLite lokal** sebagai
> sumber data utama (offline-first). Supabase proyek "yafi"
> (`https://sqdrswfteyxdzawylpxm.supabase.co`) dipakai untuk sinkronisasi:
> data bisnis disinkronkan otomatis saat aplikasi dibuka (bila ada
> internet) dan manual lewat Pengaturan → Sinkronkan sekarang. Login
> aplikasi TETAP pakai **USERNAME**; di bawahnya tiap pengguna dipetakan
> ke satu Supabase Auth user (`<username>@yafi.local`) dan sinkronisasi
> memakai JWT sesi Auth itu — hanya anggota yang login yang bisa
> membaca/menulis data (RLS `member_all`). Tabel pengguna (hash kata
> sandi + PIN) TIDAK disinkronkan — tetap lokal saja. **Langkah
> dashboard yang harus dilakukan user:** jalankan BAGIAN 23
> `supabase/migration.sql` di SQL Editor + matikan "Confirm email"
> (Authentication → Providers → Email) — lihat `supabase/SETUP.md`.

## Yang bisa dilakukan aplikasi ini (nyata, bukan prototipe)
- Login lokal + sesi tersimpan (4 akun demo di bawah: Super Admin, Bendahara, Ketua, Auditor) — login memakai **USERNAME** (bukan email), diatur admin. Sejak v1.3.0, tiap pengguna terikat ke satu Supabase Auth user (`<username>@yafi.local`) untuk sinkronisasi — akun Auth dibuat otomatis saat login online pertama kali; bila Admin mengatur ulang kata sandi, pengguna menghubungkan ulang sekali dengan kata sandi sinkronisasi lama. Login offline tetap jalan (kata sandi/PIN lokal).
- **Layar kunci (v1.2.0, DIPERBAIKI v1.2.1, v1.2.2, v1.2.3):** bila PIN/sidik jari sudah diatur, setiap buka aplikasi hanya tampil layar kunci (avatar + nama, titik PIN, keypad, sidik jari) — termasuk setelah Keluar/tutup aplikasi. Login username + kata sandi hanya saat login pertama kali atau lewat tautan "Masuk dengan kata sandi". PIN salah 5x → kunci 5 menit + wajib kata sandi. v1.2.2: PIN 4–6 digit konsisten (verifikasi hanya saat digit == panjang PIN), layar kunci diperbesar, sidik jari dicoba mode ketat lalu longgar (biometrik lemah + kunci perangkat) dengan pesan penyebab persis + kartu diagnostik di Keamanan. v1.2.3: akar sidik jari ketemu — MainActivity dulu FlutterActivity (bukan FlutterFragmentActivity) sehingga BiometricPrompt tidak pernah bisa tampil (kode no_fragment_activity); kini MainActivity : FlutterFragmentActivity.
- **Foto profil (v1.3.3):** tiap pengguna bisa pasang foto dari galeri (Profil Saya → Ganti Foto Profil) — tampil di layar kunci, drawer, dan kartu profil; foto hanya tersimpan di HP (tidak disinkronkan ke Supabase), bisa diganti/dihapus kembali ke inisial nama. Tanpa foto, avatar tetap inisial nama.
- **Beranda ringkas (v1.3.5):** section "Saldo per Unit" dihapus dari Beranda — Beranda jadi lebih ringkas dan efektif. Pintu masuknya adalah kartu biru "Saldo Saat Ini" (Saldo Global) yang bisa diketuk → halaman "Unit / Lembaga" (daftar semua unit dengan saldo + bar horizontal + % pangsa terhadap Saldo Global, urut terbesar → terkecil); ketuk unit → Analisis Kategori unit itu, lalu ketuk kategori → Rincian Transaksi unit + kategori itu.
- **Unduhan update bisa dilanjutkan (v1.4.1):** pengunduh di aplikasi kini menyimpan file parsial dan melanjutkan dengan HTTP Range bila koneksi putus di tengah jalan — tombol "Coba lagi" melanjutkan dari byte yang sudah ada, bukan dari 0% (sebelumnya tiap gagal mengulang dari awal sehingga update 62 MB tidak pernah selesai di koneksi putus-putus). Asset Release kini bernama `DaFin-v<versi>.apk` — tombol isi-otomatis di Versi Aplikasi sudah cocok dengan workflow baru.
- **Bump versi uji (v1.4.0):** naik versi murni tanpa perubahan fungsional — dibuat supaya alur update di aplikasi (spanduk → unduh dari GitHub Release → install) bisa dites ke versi yang benar-benar ada (user sudah mengisi Versi terbaru 1.4.0 di `app_info`, tapi Release v1.4.0 belum ada sehingga update gagal 404). Asset Release tetap `app-release.apk` (nama baru `DaFin-v<versi>.apk` ditunda ke versi berikutnya, supaya tautan isi-otomatis di HP v1.3.9 tetap cocok).
- **Unduhan update dari GitHub Release (v1.3.9):** workflow Build APK menerbitkan setiap build hijau ke GitHub Release (tag `v<versi>`, asset `DaFin-v<versi>.apk`) — di layar Versi Aplikasi, Super Admin tinggal ketik Versi terbaru lalu ketuk "Pakai tautan GitHub Release", tautan terisi otomatis, tanpa upload manual ke Drive lagi. Google Drive tetap didukung (tautan berbagi diubah otomatis ke bentuk usercontent).
- **Kartu Beranda ke Analisis Kategori dulu (v1.3.8):** ketuk kartu Total Pemasukan/Pengeluaran di Beranda kini membuka Analisis Kategori jenis itu dulu (semua unit, bulan berjalan) — bukan langsung ke Rincian Transaksi — supaya alur konsisten Global → Kesimpulan → Rincian → Detail, sama seperti alur ketuk unit. Kartu menampilkan total **bulan berjalan** (dari data `monthly()` yang sama dengan grafik) sehingga angkanya sama dengan total di Analisis Kategori; pemilih jenis di halaman kategori tetap ada. Teks petunjuk kartu menjadi "Ketuk untuk rincian per kategori".
- **Perbaiki tautan unduh Drive (v1.3.7):** bentuk lama `uc?export=download` ternyata dibalas Google Drive dengan halaman peringatan virus-scan untuk file APK, sehingga update gagal — normalisasi sekarang mengubah semua tautan Drive (berbagi `/file/d/.../view`, `open?id=`, maupun `uc` lama) menjadi `drive.usercontent.google.com/download?id=...&export=download&confirm=t` yang terbukti mengembalikan biner APK. Tempel tautan berbagi Drive biasa di Versi Aplikasi, aplikasi mengubahnya otomatis saat disimpan.
- **Notifikasi update aplikasi (v1.3.6):** bila Super Admin menerbitkan versi baru (Pengaturan → Versi Aplikasi: versi terbaru + versi minimum + tautan unduh APK + pesan, tersimpan di tabel Supabase `app_info`), HP anggota lain menampilkan spanduk di Beranda + lencana "Update" di drawer/Pengaturan + notifikasi sistem sekali per versi. Ketuk "Update" → aplikasi mengunduh APK di dalam aplikasi (progress %) → memeriksa sidik jari sertifikat APK (harus sama dengan keystore tetap; bila tidak cocok update dibatalkan) → menjalankan installer sistem; pengguna mengetuk "Install" sekali di layar sistem. Bila versi terinstall di bawah versi minimum → halaman penuh "Wajib Update" sampai diperbarui. Cek versi gagal lunak (tabel belum ada / offline / tanpa sesi → aplikasi jalan normal). Tanpa FCM, peringatan baru muncul setelah aplikasi dibuka.
- **Notifikasi lokal (v1.3.4):** notifikasi sistem yang muncul di bilah status HP walau aplikasi tertutup — hasil sinkronisasi (berhasil/gagal), permintaan ubah/hapus transaksi masuk (ke Admin) + hasilnya (ke Bendahara), pengingat laporan bulanan (minggu pertama bulan, saat aplikasi dibuka), dan **pengingat harian Bendahara** (setiap hari 08:00 WIB, hanya untuk peran Bendahara, jam bisa diubah + dimatikan di Notifikasi) dengan bahasa ramah yang bergantian. Ketuk notifikasi membuka layar terkait. Izin tetap hanya diminta saat mengetuk "Aktifkan notifikasi" — tidak pernah otomatis. Semua peristiwa tetap tercatat di layar Notifikasi dalam aplikasi.
- Dashboard: total pemasukan, total pengeluaran, saldo, grafik Jan–Jun,
  transaksi terbaru — **semuanya dihitung dari database**, bukan angka hardcode. Kartu Pemasukan/Pengeluaran bisa diketuk → Analisis Kategori jenis itu (bulan berjalan), lalu ketuk kategori → rincian transaksi.
- Transaksi pemasukan/pengeluaran: tambah, cari/filter — langsung Tercatat saat disimpan, tanpa draft/pengajuan. Filter lengkap (tanggal/rentang/bulan/rentang bulan/tahun, unit, kategori, jenis, pencarian) tersembunyi di panel Filter; urutkan lewat satu tombol ⇅ + menu dropdown. Pencarian langsung menampilkan hasil + riwayat "Pencarian terakhir" + jumlah hasil.
- Pencatatan langsung (v1.1.0): transaksi yang disimpan Bendahara langsung
  **Tercatat** — jurnal + saldo langsung bergerak, tanpa persetujuan. Ketua
  Yayasan hanya **Mengetahui** lewat tanda tangan di laporan.
- Jurnal double-entry seimbang otomatis saat transaksi tercatat (Debit = Kredit).
- Koreksi transaksi yang sudah tercatat hanya lewat **reversal oleh Admin** atau **permintaan perubahan/penghapusan ke Admin** (v1.2.0, dengan alasan + audit log) — transaksi asal tidak dihapus diam-diam.
- Kas & Bank: Kas Tunai, BRI, BNI, BSI, Mandiri + transfer internal
  (bukan pemasukan/pengeluaran).
- Anggaran tahunan + realisasi + peringatan bila ≥ 90%.
- Laporan keuangan (v1.2.0: hub Laporan → **Grafik** (batang/garis + filter harian/mingguan/bulanan/tahunan/rentang), **Analisis Kategori** (total + %, urutkan, klik → rincian), **Rincian Transaksi** (filter lengkap), **Cetak Laporan** (pratinjau PDF) — tanpa Neraca/Trial Balance/Arus Kas, TIDAK ADA laporan 3 halaman) + **Export CSV/PDF/Excel nyata** (file tersimpan/dibagikan dari HP) yang **mengikuti filter aktif**. Semua export PDF memakai kertas **A4** saja. Sejak v1.3.1: **laporan per Unit** — Beranda → Saldo per Unit → ketuk unit → Analisis Kategori unit itu (chip "Unit: …" + pemilih unit di Filter) → ketuk kategori → Rincian Transaksi unit + kategori itu.
- **Piutang, Utang, Rekonsiliasi Kas & Bank** (Phase 5) + **Export PDF &
  Excel nyata** (Phase 6) — lihat IMPLEMENTATION_STATUS.md untuk detail
  v1.0.3 dan v1.1.0.
- Audit log (tidak bisa dihapus dari aplikasi) + notifikasi in-app.
- Lampiran bukti transaksi (pilih file lokal, bisa dibuka dari detail).
- **Backup & Pulihkan Data** (Pengaturan): export semua data ke satu file
  JSON, pulihkan kembali setelah install ulang. Baca "Backup dulu" di bawah.
- Tombol **+ di tengah bawah** (lingkaran navy, menonjol dari bar navigasi)
  untuk Tambah Transaksi, dari semua tab.

## Akun demo (ditampilkan juga di halaman login)
| Peran | Username | Password |
|---|---|---|
| Super Admin | admin | admin123 |
| Bendahara | bendahara | bendahara123 |
| Ketua Yayasan | ketua | ketua123 |
| Auditor (read-only) | auditor | auditor123 |

> Password di atas adalah password demo. Ganti setelah login pertama.
> Sejak v1.3.0, kata sandi yang dipakai saat login online pertama kali
> menjadi kata sandi sinkronisasi (Supabase Auth) pengguna itu — bila
> diubah Admin, pengguna menghubungkan ulang sekali dengan kata sandi
> sinkronisasi lama.

## Data contoh
Aplikasi dimuat dengan data contoh (ditandai, bisa dihapus dari
Pengaturan → "Hapus Data Contoh"): 42 transaksi tercatat.
Pemasukan Rp 247.250.000, pengeluaran Rp 191.720.000, saldo
Rp 55.530.000. Setelah pengujian, hapus data contoh untuk mulai dari
nol — data asli Anda tidak ikut terhapus.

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

## Backup dulu — sebelum update / uninstall
APK memakai **signing debug**. Cara lama (decode keystore ke
`~/.android/debug.keystore` lalu berharap AGP memakainya) TERBUKTI gagal di
log run #52: sidik jari APK `60aaede2...` ≠ kunci tetap `42:D9:F0:55:...:E7`.
Mulai v1.0.5 Gradle memakai signing config EKSPLISIT dari `android/key.properties`
yang dibuat workflow — sidik jari APK HARUS sama dengan `42:D9...`, dan itu
dibuktikan lewat step fingerprint di log build. **TAPI v1.0.5 TETAP tidak bisa
menimpa v1.0.3 yang terpasang**, karena v1.0.3 ditandatangani kunci acak yang
sudah hilang — butuh satu kali uninstall terakhir, install v1.0.5, dan BARU
setelah itu update bisa menimpa. Update ke v1.0.2 dari v1.0.0/v1.0.1 **masih
butuh satu kali uninstall**, karena kunci debug lama (dibuat baru tiap
runner GitHub) sudah hilang selamanya — tidak ada cara membuat v1.0.2
menimpa v1.0.0/v1.0.1. Data di HP hilang kalau Anda uninstall tanpa backup.
**Urutan aman sebelum update:**
1. Di aplikasi lama: Pengaturan → **Backup Data** → simpan file
   `yayasan-finance-backup-YYYYMMDD-HHMM.json` (ke Download / bagikan ke
   diri sendiri). File ini berisi semua transaksi, jurnal, kas/bank,
   anggaran, dan audit log (akun pengguna tidak ikut —
   akun demo sudah ada di instalasi baru).
2. Baru uninstall (bila install baru menolak menimpa) → install APK baru.
3. Di aplikasi baru: Pengaturan → **Pulihkan Data** → pilih file backup
   tadi. Semua data kembali; saldo dihitung ulang dari transaksi.
4. Cek Dashboard: total harus sama seperti sebelum backup.

## Signing & update — BACA DULU
- APK memakai **signing debug** dengan kunci TETAP mulai v1.0.2:
  file `android/debug.keystore.b64` (base64 dari keystore debug standar
  Android, alias `androiddebugkey`, berlaku sampai 2054) di-decode oleh
  workflow ke `~/.android/debug.keystore` SEBELUM build, jadi semua build
  memakai tanda tangan yang sama. Gradle TIDAK diubah sama sekali
  (`signingConfig = signingConfigs.getByName("debug")`) — pelajaran dari
  Berkas Siswa: logika keystore di `build.gradle.kts` membuat build gagal
  4 kali; di sini yang berubah hanya keystore-nya, bukan logika Gradle.
- Kunci v1.0.0/v1.0.1 sudah hilang (dibuat baru tiap runner), jadi
  v1.0.2 **masih butuh satu kali uninstall** — setelah itu update
  berikutnya bisa menimpa langsung.
- Karena itu: **jangan hapus/uninstall versi terpasang sebelum ada build
  baru yang hijau dan artifact-nya terverifikasi ada.** Urutan yang benar:
  build hijau → artifact terverifikasi → backup → baru install.
- File workflow (`.github/workflows/build-apk.yml`) TIDAK bisa ditulis
  lewat konektor GitHub (izin Workflow) — perubahan workflow v1.0.2
  (step decode keystore) harus ditempel manual via web. Lihat
  IMPLEMENTATION_STATUS.md.

## Supabase (aktif sejak v1.2.5)
- Proyek "yafi" (`https://sqdrswfteyxdzawylpxm.supabase.co`); anon key
  disematkan di `lib/data/supabase_config.dart` (anon key memang dirancang
  aman untuk aplikasi klien).
- Sinkronisasi offline-first di `lib/data/supabase_sync.dart` (REST
  PostgREST via paket `http`): otomatis saat aplikasi dibuka + tombol
  "Sinkronkan sekarang" di Pengaturan (dengan status terakhir sinkron,
  jumlah terkirim/diterima, pesan error). SQLite tetap sumber kebenaran.
- Yang disinkronkan: unit, kategori, rekening, transaksi + jurnal,
  anggaran, piutang/utang + pembayaran, rekonsiliasi. TIDAK disinkronkan:
  pengguna (hash kata sandi + PIN), organisasi, CoA, persetujuan, lampiran,
  notifikasi, audit log, permintaan perubahan. Penghapusan belum tersinkron.
- Jalankan `supabase/migration.sql` (bagian 22: kebijakan anon + kolom
  `updated_at` + trigger) sekali di SQL Editor bila belum.
- Jangan pernah memasukkan service-role key ke aplikasi.
- Sejak v1.2.6: `AndroidManifest.xml` wajib punya izin `INTERNET` +
  `ACCESS_NETWORK_STATE` (tanpa INTERNET, sinkron gagal "Failed host
  lookup"); pesan error sinkronisasi selalu ramah (detail teknis hanya di
  dialog "Lihat detail teknis"); "Terakhir sinkron" hanya berubah bila
  berhasil; ada tombol "Tes koneksi" di kartu Supabase.
- Lihat `DATABASE_SCHEMA.md` dan `IMPLEMENTATION_STATUS.md`.

## Dokumen
- `PROJECT_ANALYSIS.md` — analisis masalah & ruang lingkup
- `SYSTEM_ARCHITECTURE.md` — arsitektur & keputusan teknis
- `DATABASE_SCHEMA.md` — skema SQLite Phase 1 + rencana 27 tabel Supabase
- `BUSINESS_RULES.md` — aturan bisnis yang ditegakkan di kode
- `IMPLEMENTATION_ROADMAP.md` — Phase 1–8
- `IMPLEMENTATION_STATUS.md` — yang selesai vs yang belum (jujur)

## Versi
**v1.2.6 (build 18)** — `id.takterbatas.yayasanfinance`. Akar sinkron
gagal: `AndroidManifest.xml` kini punya izin `INTERNET` +
`ACCESS_NETWORK_STATE` (tanpa INTERNET, Android memblokir DNS aplikasi —
"Failed host lookup" — sejak v1.2.5); UX sinkronisasi: pesan error selalu
ramah (DNS/timeout/HTTP + saran data seluler/DNS; detail teknis hanya di
dialog "Lihat detail teknis"), "Terakhir sinkron" hanya berubah bila
berhasil ("Terakhir gagal" + waktu bila gagal), SnackBar mengambang
supaya FAB tidak menutupi tombol "Sinkronkan sekarang", tombol "Tes
koneksi" di kartu Supabase. Izin notifikasi: `POST_NOTIFICATIONS` di
manifest + permintaan runtime hanya lewat tombol di layar Notifikasi
(dengan penjelasan; penolakan ditangani, tidak ditanya berulang).
Belum terverifikasi di perangkat nyata (sinkronisasi pertama dari HP
masih menunggu user).

**v1.2.5 (build 17)** — `id.takterbatas.yayasanfinance`. Sinkronisasi
Supabase AKTIF (proyek "yafi"): URL + anon key di
`lib/data/supabase_config.dart`; mesin sinkronisasi offline-first
(`lib/data/supabase_sync.dart`, REST PostgREST via paket `http`) —
otomatis saat aplikasi dibuka + tombol "Sinkronkan sekarang" di Pengaturan
dengan status (terakhir sinkron, terkirim/diterima, pesan error); push
upsert 12 tabel + pull last-write-wins (`updated_at` untuk transaksi,
master data dimenangkan lokal); tabel pengguna TIDAK disinkronkan.
`supabase/migration.sql` bagian 22: kebijakan anon permisif + kolom
`updated_at` + trigger. Belum terverifikasi di perangkat nyata
(sinkronisasi pertama dari HP masih menunggu user).

**v1.2.4 (build 16)** — `id.takterbatas.yayasanfinance`. Logo aplikasi =
logo Yayasan Darul Fiqhi Abadi ("Logo Darul Fiqhi saja", keputusan user
2026-12-10 — logo YaFi YF tidak dipakai): splash/login/drawer memakai
logo yayasan, dan ikon launcher memakai logo yayasan lewat file
`android/yayasan_logo.b64` + langkah decode di workflow yang ditempel
manual oleh user (tanpa langkah itu build tetap berhasil dengan ikon
bawaan); "Hapus data contoh" dirapikan (bug hapus jurnal reversal
user diperbaiki); saldo awal per unit (DB v6) — saldo unit = saldo awal +
pemasukan − pengeluaran, global kini sama dengan Saldo Dashboard; seeding
transaksi contoh dihentikan untuk instalasi baru (database baru mulai
kosong, akun demo tetap ada); persiapan Supabase (`supabase/migration.sql`
+ lapisan sinkronisasi offline-first yang nonaktif sampai user mengirim
URL + anon key proyek baru "yafi").

**v1.2.3 (build 15)** — `id.takterbatas.yayasanfinance`. Akar sidik jari
ketemu dan diperbaiki: MainActivity dulu `FlutterActivity`, kini
`FlutterFragmentActivity` — sebelumnya BiometricPrompt tidak pernah bisa
tampil (kode `no_fragment_activity`) sehingga sidik jari tidak pernah bisa
diaktifkan sejak v1.0.0. Pesan "Aplikasi sedang tidak aktif..." yang
menyesatkan diganti penjelasan bahwa layar aplikasi tidak bisa menampilkan
dialog sidik jari. Terverifikasi: `flutter create` TIDAK menimpa
MainActivity.kt (SHA256 identik). `flutter analyze` 0 error, test 101/101
hijau (97 lama + 4 baru v1.2.3).

**v1.2.1 (build 13)** — `id.takterbatas.yayasanfinance`, minSdk 21, targetSdk 34,
Flutter 3.35.7. Spesifikasi Kebutuhan (`REQUIREMENTS_SPEC.md`): login USERNAME,
layar kunci PIN + sidik jari (PIN salah 5x → kunci 5 menit + wajib kata sandi),
Profil & Ubah Password, Kelola Pengguna, filter lengkap + export mengikuti
filter, Grafik batang/garis + filter harian/mingguan/bulanan/tahunan/rentang,
Analisis Kategori, permintaan edit/hapus ke Admin, loading skeleton. TIDAK ADA
laporan 3 halaman (dihapus). PDF A4 saja. Desain filter tersembunyi (tombol
Filter + bottom sheet) dan urutkan satu tombol ⇅ + menu dropdown. DB versi 5
(migrasi otomatis: username + tabel change_requests).

**v1.1.0 (build 11)** — `id.takterbatas.yayasanfinance`, minSdk 21, targetSdk 34,
Flutter 3.35.7. Alur persetujuan dihapus (transaksi langsung Tercatat),
Laporan hanya Grafik → Kesimpulan → Rincian dalam 3 halaman berganti (struktur
ini DIBATALKAN di v1.2.0),
Dashboard/Pengaturan diringkas, nama YaFi di semua tempat. DB versi 4
(migrasi otomatis: status lama → Tercatat).

**v1.0.2 (build 3)** — `id.takterbatas.yayasanfinance`, minSdk 21, targetSdk 34,
Flutter 3.35.7.

### Yang berubah di v1.0.2 (satu tujuan: update bisa menimpa)
- Kunci debug TETAP (`android/debug.keystore.b64`, alias
  `androiddebugkey`, fingerprint SHA256 sertifikat
  `42:D9:F0:55:2F:AF:9E:E4:60:1D:26:99:2A:38:59:B9:D1:5D:18:23:65:BB:57:14:A2:32:65:B5:2E:E1:DD:E7`)
  di-decode workflow ke `~/.android/debug.keystore` sebelum build.
  Mulai v1.0.2, update berikutnya bisa menimpa tanpa uninstall.
- Jujur: v1.0.2 sendiri MASIH butuh satu kali uninstall dari
  v1.0.0/v1.0.1 (kunci lama sudah hilang). Urutan aman: Backup di
  v1.0.1 → uninstall → install v1.0.2 → Pulihkan Data.
- Tidak ada perubahan fitur lain di v1.0.2.

### Yang berubah di v1.0.1 (dari screenshot HP user v1.0.0)
1. Filter Transaksi tidak lagi meluber — baris chip + dropdown unit bisa
   di-scroll horizontal, semua terlihat penuh.
2. Daftar transaksi punya padding bawah 96px — item terakhir tidak lagi
   tertutup tombol +.
3. Donat Realisasi Anggaran mengikuti periode yang dipilih (Bulanan:
   anggaran/12 vs pengeluaran bulan itu; Tahunan: anggaran penuh vs
   pengeluaran tahun itu) + label periode jelas ("Realisasi Anggaran —
   Januari 2025"). Export CSV juga mengikuti periode yang dipilih.
   Catatan jujur: karena pengeluaran bulanan data contoh Jan–Mei
   (Rp 37.494.000) lebih besar dari 1/12 anggaran tahunan (Rp 25.000.000),
   donat Januari menampilkan ~150% + peringatan ≥ 90%. Itu hasil hitung
   yang benar dari data contoh, bukan angka hardcode. Juni menampilkan
   7,8% dan Tahunan 63%.
4. Lampiran di Detail Transaksi hanya menampilkan nama file (1 baris,
   ellipsis), tanpa path mentah `/data/user/0/...`. Tombol Lihat tetap ada.
5. **Baru: Backup & Pulihkan Data** di Pengaturan (lihat di atas).
6. **Baru: tombol + di tengah bawah** — lingkaran navy dengan ikon +
   putih, menonjol ke atas dari bar navigasi (BottomAppBar ber-notch),
   2 item navigasi di kiri dan 2 di kanan. Ketuk + membuka Tambah
   Transaksi dari semua tab (kecuali Auditor yang read-only).
