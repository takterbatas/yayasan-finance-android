# IMPLEMENTATION_STATUS — DaFin v1.4.1+30 (dulu: YaFi)

Status per 2026-12-11. **Login per pengguna AKTIF (v1.3.0): sinkronisasi
memakai JWT Supabase Auth pengguna yang login — anon key TIDAK LAGI
bisa membaca tabel (RLS `member_all`, bagian 23 migration.sql).**
SQLite lokal tetap sumber kebenaran; Supabase proyek "yafi" sebagai
cadangan/sinkronisasi. Syarat v1.3.0 (sinkron v1.2.6 terverifikasi dari
HP nyata 2026-12-10 12:03 WIB, 62 baris) sudah terpenuhi saat v1.3.0
dikerjakan.

## ✅ BARU di v1.4.1+30 — Unduhan update bisa dilanjutkan (resume) + rename asset ke DaFin-v (diminta user 2026-12-11 08:31 WIB)

- **PERMINTAAN.** "Wah lalu apa gunanya fitur update di aplikasi kalo harus lewat chrome dulu.." — user benar: tanpa resume, fitur update di aplikasi gagal total di koneksi putus-putus sehingga Chrome jadi jalan keluar. Bukti kunci (user, 08:33 WIB): unduh via Chrome hanya butuh 15 detik (~4 MB/detik) — koneksi HP cepat dan file baik-baik saja; yang membunuh unduhan aplikasi adalah koneksi yang putus sebentar di tengah jalan (Chrome pulih sendiri tanpa terasa, pengunduh aplikasi tidak bisa dan mengulang dari 0%).
- **PERUBAHAN.** (1) Resume di `AppUpdateDownloader.download` (`lib/data/app_update.dart`): file parsial di path target TIDAK lagi dihapus saat gagal atau dibatalkan; percobaan berikutnya mengirim header `Range: bytes=<sudah ada>-`; server menjawab 206 → lanjut menulis (append), progress = byte lama + byte baru, total = byte lama + contentLength; server menjawab 200 (mengabaikan Range) → buang parsial, mulai dari 0; server menjawab 416 → buang parsial, minta ulang tanpa Range. Semua pemeriksaan lama tetap: status bukan 200/206 → error HTTP; Content-Type HTML → error tautan web; 4 byte awal harus PK (gagal → file dihapus, seperti sebelumnya); verifikasi sidik jari sebelum install tidak berubah. Helper baru `AppUpdateDownloader.partialBytes(path)` (ukuran parsial, 0 bila tidak ada). (2) UI (`lib/screens/app_update_screen.dart`): tombol "Coba lagi" kini langsung memanggil `_start()` (satu ketuk untuk melanjutkan, bukan kembali ke idle dulu); bila ada parsial, tampil teks kecil "Unduhan tersimpan sebagian (X) — ketuk Coba lagi untuk melanjutkan."; progress awal saat percobaan ulang menunjukkan byte yang sudah ada. **Throttle progress (tambahan 08:41 WIB):** `onProgress` memperbarui `_downloaded`/`_total` selalu, tapi `setState` hanya bila sudah >=150ms sejak gambar terakhir atau unduhan selesai (helper murni `shouldRefreshProgress` di `app_update.dart`) — sebelumnya tiap chunk (ribuan kali untuk 62 MB) memicu gambar ulang dan memperlambat unduhan dibanding Chrome. (3) Rename asset (patch `~/workspace/yayasan-finance-rename-v139.patch`, basis `2dec9b2f`, diterapkan di versi ini — 4 file via `patch`, hunk README gagal karena butir v1.4.0 menyisip di tengah konteks → diterapkan manual dengan isi yang sama; judul satu test v1.3.9 disesuaikan ke nama baru): helper `githubReleaseApkUrl` kini mengembalikan `.../releases/download/v<versi>/DaFin-v<versi>.apk`; hint + test + README + IMPLEMENTATION_STATUS diperbarui. Unduh paralel (multi-Range) TIDAK termasuk — itu v1.4.2 setelah resume terbukti; server sudah terverifikasi mendukung Range (HTTP 206, Accept-Ranges: bytes).
- **KOREKSI CATATAN v1.4.0.** Butir "NAMA ASSET SENGAJA TETAP LAMA" di bagian v1.4.0 mengira workflow remote masih menerbitkan `app-release.apk` — ternyata user SUDAH menempel YAML baru pukul 07:21 WIB (commit `e8151563`), jadi Release v1.4.0 hanya berisi `DaFin-v1.4.0.apk` (tombol isi-otomatis di HP v1.3.9 yang menghasilkan URL lama akan 404; user harus tempel manual tautan DaFin-v). Mulai v1.4.1 ini helper dan workflow sudah cocok (keduanya DaFin-v).
- **FILE.** Diubah: `lib/data/app_update.dart` (resume + rename helper + `kAppVersion`), `lib/screens/app_update_screen.dart` (Coba lagi + teks parsial), `lib/screens/app_version_screen.dart` (hint DaFin-v), `test/yafi_v139_test.dart` (URL + judul test), `pubspec.yaml` (1.4.1+30), string versi (login/settings/home/form_pages), `README.md`, `IMPLEMENTATION_STATUS.md`. Baru: `test/yafi_v141_test.dart` (7 test). TIDAK disentuh: `.github/workflows/build-apk.yml` (ditempel user), `android/app/build.gradle.kts`, `android/debug.keystore.b64`, `assets/yafi_logo.webp`.
- **VERIFIKASI.** `flutter analyze` 0 error (124 info/warning lama, sama seperti baseline); `flutter test` **357/357 hijau** (345 lama + 12 baru di `test/yafi_v141_test.dart`: resume putus→Range→lengkap, server 200 atas Range, server 416, batal menyimpan parsial, `partialBytes`, helper DaFin-v, throttle `shouldRefreshProgress` 4 kasus).
- **BATASAN JUJUR.** Memasang v1.4.1 SEKALI ini masih butuh Chrome/unduh manual (atau coba ulang di aplikasi — pengunduh v1.4.0 belum punya resume); setelah v1.4.1 terpasang, semua update berikutnya sudah tahan putus. Resume bergantung pada server yang mendukung Range (GitHub Release mendukung; tautan Drive usercontent juga mendukung Range). Uji unduhan nyata dengan koneksi putus-putus hanya bisa di HP user.

## ✅ BARU di v1.4.0+29 — Bump versi untuk uji alur update (diminta user 2026-12-11 07:48 WIB)

- **PERMINTAAN.** "Faktanya saya berkali kali bisa donlod lebih dari itu.. Saya tidak GOBLOK... Dan SAYA HANYA MAU TES" — user hanya mau mengetes alur update di aplikasi ke versi yang benar-benar ada. Ia sudah mengisi Versi terbaru `1.4.0` di Supabase `app_info`, tapi Release v1.4.0 belum ada sehingga unduhan gagal (404). Versi ini dibuat sebagai BUILD UJI murni naik versi supaya tes itu bisa jalan.
- **PERUBAHAN.** TIDAK ADA perubahan fungsional — hanya bump versi: `pubspec.yaml` (1.4.0+29), `kAppVersion` (`lib/data/app_update.dart`), string versi di footer login/pengaturan/Beranda/halaman info (`login_screen.dart`, `settings_screen.dart`, `home_screen.dart`, `form_pages.dart` → "v1.4.0 (build 29)"), plus entri ini dan butir README.
- **NAMA ASSET SENGAJA TETAP LAMA.** Perubahan rename ke `DaFin-v<versi>.apk` (sudah selesai di tree lokal, tersimpan di `~/workspace/yayasan-finance-rename-v139.patch`) TIDAK ikut di versi ini — HP user masih di v1.3.9 push pertama yang tombol isi-otomatisnya menghasilkan URL `.../app-release.apk`, dan workflow remote saat ini menerbitkan `app-release.apk`. Jadi v1.4.0 memakai nama lama supaya tautan otomatis di HP cocok. Rename ditunda ke versi berikutnya.
- **VERIFIKASI.** `flutter analyze` 0 error; `flutter test` hijau (jumlah sama seperti v1.3.9 push pertama).

## ✅ BARU di v1.3.9+28 — Unduhan update pindah ke GitHub Release + tombol isi-otomatis (diminta user 2026-12-11 06:43 WIB)

- **PERMINTAAN.** "Lalu bisa nggak unduhan bukan lagi dari google drive tapi github sehingga saya tidak perlu upload lagi ke drive.. Menurutmu gimana apakah lebih efektif dan efisien atau malah merepotkan.. Dan butuh banyak perubahan?" — dijawab: ya, lebih efektif/efisien setelah setup satu kali; disetujui user ("Ya, pindahkan ke GitHub Release (v1.3.9)") plus permintaan tambahan "ymlnya sekalian buat utuh dan ganti logo darfiq".
- **WORKFLOW (ditempel USER via GitHub web, commit `9f5b0918`, BUKAN oleh agen — connector tidak bisa menulis workflow).** Remote head saat v1.3.9 dikerjakan sudah `9f5b0918` (parent `37efcd5e`), isinya HANYA `.github/workflows/build-apk.yml` (+33 baris): izin `contents: write` untuk membuat Release + langkah decode logo Darul Fiqhi (`android/yayasan_logo.b64` → PNG `ic_launcher.png` di tiap mipmap + `rm -rf mipmap-anydpi-v26`, supaya launcher memakai logo yayasan, bukan ikon Flutter) + langkah "Publish APK to GitHub Release" (`gh release view` → `upload --clobber` bila Release versi itu sudah ada, else `gh release create`; tag `v<versi>` dibaca dari `pubspec.yaml`, asset `DaFin-v<versi>.apk`). NAMA ASSET diubah atas permintaan user 2026-12-11 07:14 WIB ("nama file di Release bukan 'app-release' melainkan 'DaFin versi terbaru'") — semula `app-release.apk`, user menempel ulang blok langkah Release dengan nama baru pukul 07:21 WIB (commit `e8151563`, memicu build #127). CATATAN JUJUR: push v1.3.9 pertama (`2dec9b2f`) sudah terlanjur berjalan dengan YAML lama sehingga Release `v1.3.9` sempat terbit dengan asset lama `app-release.apk`; build #127 (YAML baru) menerbitkan ulang asset `DaFin-v1.3.9.apk` ke Release yang sama — kedua asset ada di Release, yang dipakai aplikasi adalah nama baru. Release `v1.4.0` (build #128, YAML baru) hanya berisi `DaFin-v1.4.0.apk`.
- **PERUBAHAN APLIKASI.** (1) Helper murni baru `githubReleaseApkUrl(version)` (`lib/data/app_update.dart`, dekat `normalizeDownloadUrl`): memangkas spasi, membuang awalan 'v'/'V' dan suffix build '+...', mengembalikan `https://github.com/takterbatas/yayasan-finance-android/releases/download/v<versi>/DaFin-v<versi>.apk`; versi kosong/tidak valid (hanya angka+titik, 2–3 bagian) → string kosong. (2) Tombol baru "Pakai tautan GitHub Release" di layar Versi Aplikasi (`lib/screens/app_version_screen.dart`, `OutlinedButton.icon`, tinggi 48dp), di bawah kolom Tautan unduh APK: diketuk → kolom tautan terisi dari Versi terbaru; Versi terbaru kosong → snackbar "Isi Versi terbaru dulu (contoh: 1.3.9)."; bila kolom tautan sudah terisi, tombol MENIMPA isinya; TIDAK menyimpan otomatis — pengguna tetap menekan Simpan. (3) Teks petunjuk diperbarui: GitHub Release disarankan; Google Drive tetap didukung (normalisasi usercontent v1.3.7 TIDAK berubah). (4) `isDirectDownloadUrl` sudah menerima tautan GitHub Release sejak v1.3.6 dan `normalizeDownloadUrl` membiarkannya apa adanya — keduanya TIDAK diubah. (5) File vector YF lama (`drawable/ic_launcher_foreground.xml`, `ic_launcher_foreground_emblem.xml`): diperiksa di remote → 404 (tidak ada di repo — hanya sisa lokal dari `flutter create`) → TIDAK dihapus/ditambah, file lokal hasil flutter create (termasuk `mipmap-anydpi-v26`) TIDAK disentuh dan TIDAK ikut ter-push.
- **FILE.** Diubah: `lib/data/app_update.dart` (helper + `kAppVersion`), `lib/screens/app_version_screen.dart` (tombol + hint + komentar), `pubspec.yaml` (1.3.9+28), string versi (login/settings/home/form_pages), `README.md`, `IMPLEMENTATION_STATUS.md`. Baru: `test/yafi_v139_test.dart` (11 test). TIDAK disentuh: `.github/workflows/build-apk.yml` (ditempel user), `android/app/build.gradle.kts`, `android/debug.keystore.b64`, `assets/yafi_logo.webp`, file drawable YF lokal.
- **VERIFIKASI.** `flutter analyze` 0 error (124 info/warning lama, sama seperti sebelum v1.3.9); `flutter test` 345/345 hijau (334 lama + 11 baru di `test/yafi_v139_test.dart`: helper murni + widget test tombol).
- **BATASAN JUJUR.** Tautan Release baru ada setelah satu build berjalan dengan YAML baru — build v1.3.9 ini menerbitkannya karena YAML sudah ditempel sebelum push; bila YAML belum ditempel, tautan akan 404 dan aplikasi menampilkan pesan HTTP yang jelas (bukan bug). Repo publik → tautan Release bisa dibuka siapa saja, tapi APK sudah praktis publik (repo publik, tautan Drive) dan data dilindungi login per pengguna + RLS. Uji unduhan nyata + ikon launcher logo yayasan hanya bisa di HP user. Temuan saat widget test: `FlutterSecureStorage.read` tidak pernah selesai di lingkungan test (MethodChannel secure storage tanpa mock menggantung) sehingga `_load()` layar tidak selesai dan `pumpAndSettle` timeout — diatasi dengan mock MethodChannel `plugins.it_nomads.com/flutter_secure_storage` di setUp test; ini keterbatasan test, bukan bug aplikasi (di HP asli secure storage bekerja normal). Tombol ada di bawah lipatan form (SingleChildScrollView) — test memakai `ensureVisible` sebelum ketuk.

## ✅ BARU di v1.3.8+27 — Kartu Pemasukan/Pengeluaran Beranda ke Analisis Kategori dulu (diminta user 2026-12-11 06:39 WIB)

- **PERMINTAAN.** "Versi sekarang kan ketika klik card pemasukan dan pengeluaran di beranda kan diarahkan langsung ke rincian transaksi ya? Bagaimana diarahkan dulu ke kategori dulu? Jadi semua konsisten dari Global-Kesimpulan-rincian-detail."
- **PERUBAHAN.** (1) `_sumCard` Beranda (`lib/screens/home_screen.dart`) kini membuka route '/category-analysis' dengan argumen record `(unit: null, type: 'pemasukan'/'pengeluaran')` — semua unit + jenis sesuai kartu — bukan lagi '/transactions' dengan TxFilter bulan berjalan. Teks petunjuk kartu berubah dari "Ketuk untuk rincian" menjadi "Ketuk untuk rincian per kategori" (kartu biru Saldo TIDAK berubah — itu alur unit). (2) `CategoryAnalysisScreen` menerima parameter baru `initialType` (default 'pemasukan' bila null/tidak valid — perilaku pemanggil lama tidak berubah); pemilih jenis Pemasukan↔Pengeluaran di halaman itu tetap ada, jadi pengguna tetap bisa beralih jenis di sana. (3) Route '/category-analysis' (`lib/main.dart`) memakai helper baru `categoryAnalysisArgs` yang kompatibel mundur: String polos tetap berarti nama unit (pemanggil lama v1.3.1/v1.3.5 dari halaman Unit/Lembaga — tanpa perubahan), record `({unit, type})` membawa unit + jenis (pemanggil baru v1.3.8), selain itu = semua unit + jenis default. Helper murni lain: `categoryAnalysisInitialType` (normalisasi jenis awal) dan `categoryAnalysisArgsForSumCard` (argumen kartu Beranda). (4) Alur lain TIDAK berubah: ketuk unit (kartu biru Saldo → halaman Unit/Lembaga → unit) → Analisis Kategori unit itu; ketuk kategori → Rincian unit + kategori; ketuk transaksi → Detail. (5) Perbaikan sampingan yang ketemu saat widget test: `_reload()` di halaman kategori memakai `setState(() => _future = repo...)` — closure assignment mengembalikan Future sehingga assert debug "setState() callback argument returned a Future" meledak saat layar dipompa di test (di release tidak terasa, tapi ini bug laten sejak v1.2.0 yang belum pernah ketahuan karena belum ada test yang memompa layar ini); diubah ke block body.
- **TEMUAN + PERBAIKAN ANGKA (penting).** Saat implementasi ketemu: kartu Beranda ternyata menampilkan total SEPANJANG WAKTU (`summary()` tanpa filter tanggal), sementara ketukannya SUDAH memfilter bulan berjalan sejak v1.2.0 — angkanya bisa berbeda begitu ada data bulan lalu, dan total default halaman Analisis Kategori (Bulanan, bulan berjalan) juga bulan berjalan. Supaya "total di kartu = total di Analisis Kategori" benar-benar cocok (bukan hanya kebetulan saat semua data masih di bulan berjalan), kartu kini memakai baris bulan berjalan dari `monthly()` — data yang sama dengan grafik, pengecualian yang sama (status 'tercatat', tanpa 'Pindah Saldo'/'Reversal Pindah Saldo') — tanpa query tambahan. Saldo (kartu biru, `s.balance`) tetap sepanjang waktu + saldo awal unit, karena saldo memang bukan total bulanan. Untuk data user saat ini (semua transaksi Desember 2026) angka kartu TIDAK berubah: Pemasukan Rp 10.000.000, Pengeluaran Rp 258.000.
- **FILE.** Diubah: `lib/screens/home_screen.dart` (target ketuk + angka kartu bulan berjalan + teks petunjuk + import), `lib/screens/category_analysis_screen.dart` (`initialType` + 3 helper murni), `lib/main.dart` (route memakai `categoryAnalysisArgs`), `pubspec.yaml` (1.3.8+27), string versi (login/settings/home/form_pages + `kAppVersion`), `README.md`, `IMPLEMENTATION_STATUS.md`. Baru: `test/yafi_v138_test.dart`.
- **VERIFIKASI.** `flutter analyze` 0 error (124 info/warning lama, sama seperti sebelum v1.3.8); `flutter test` 334/334 hijau (315 lama + 19 baru di `test/yafi_v138_test.dart`: parse argumen rute, normalisasi jenis awal, argumen kartu, rentang periode, widget Beranda bulan berjalan + ketuk kartu, widget halaman kategori initialType + total bulan berjalan).
- **BATASAN JUJUR.** Konsistensi angka dibuktikan di test dengan repo palsu; uji alur lengkap di HP user yang menentukan (ketuk kartu → kategori → rincian → detail, kedua jenis, plus alur ketuk unit tetap jalan).

## ✅ BARU di v1.3.7+26 — Perbaiki tautan unduh Drive: normalisasi ke drive.usercontent (disetujui user 2026-12-11 06:24 WIB)

- **PERMINTAAN.** User mengetuk "Update" di v1.3.6 → gagal: "Tautan mengarah ke halaman web, bukan file APK langsung" — padahal tautan yang dipakai adalah tautan berbagi Drive biasa (`https://drive.google.com/file/d/1QerWJXc5ElAitwt78UHmoSy8rHY-ex4P/view?usp=drivesdk`).
- **AKAR MASALAH (TERBUKTI, bukan tebakan).** Aplikasi v1.3.6 memang sudah menormalisasi tautan berbagi itu menjadi `uc?export=download`, TAPI endpoint itu dibalas Google Drive dengan halaman HTML peringatan virus-scan untuk file APK. Dicek langsung dengan curl 2026-12-11: `uc?export=download` → `text/html` (2.556 byte); `uc?export=download&confirm=t` → tetap `text/html`. Hanya `https://drive.usercontent.google.com/download?id=<id>&export=download&confirm=t` yang mengembalikan biner APK (`application/octet-stream`, 64.954.396 byte, diawali `PK\x03\x04`, APK Flutter asli 449 entri, 3 ABI, AGP 8.3.0). Jadi bentuk `uc?export=download` TIDAK BERFUNGSI untuk APK — semua petunjuk/error yang menyarankannya salah.
- **PERBAIKAN.** `normalizeDownloadUrl` (`lib/data/app_update.dart`) sekarang mengubah SEMUA bentuk tautan Drive — berbagi `/file/d/<id>/view` (termasuk `?usp=drivesdk` dari aplikasi Drive), `open?id=<id>`, DAN `uc?export=download` yang sudah tersimpan dari v1.3.6 — menjadi `https://drive.usercontent.google.com/download?id=<id>&export=download&confirm=t`. Bentuk usercontent yang sudah benar dikembalikan apa adanya (idempotent; `confirm=t` ditambahkan bila belum ada). `isDirectDownloadUrl` menerima usercontent sebagai tautan langsung (uc lama tetap diterima — normalisasi mengubahnya sebelum diunduh). Semua teks petunjuk/error yang menyebut `uc?export=download` diperbarui (pesan error downloader, layar Versi Aplikasi, `supabase/migration.sql`, `supabase/SETUP.md`). Perilaku lain TIDAK berubah: penolakan Content-Type HTML tetap ada, pemeriksaan 4 byte awal "PK" tetap ada, verifikasi sidik jari native tetap ada, fail-soft cek versi tetap ada.
- **FILE.** Diubah: `lib/data/app_update.dart` (normalisasi + deteksi + pesan error + `kAppVersion`), `lib/screens/app_version_screen.dart` (komentar + hint + teks petunjuk), `test/yafi_v136_test.dart` (ekspektasi lama uc → usercontent), `pubspec.yaml` (1.3.7+26), string versi (login/settings/home/form_pages), `supabase/migration.sql`, `supabase/SETUP.md`, `README.md`, `IMPLEMENTATION_STATUS.md`. Baru: `test/yafi_v137_test.dart` (11 test: /view?usp=drivesdk, /view?usp=sharing, /view, open?id=, uc lama, idempotent usercontent, tambah confirm=t, .apk/GitHub tidak berubah, deteksi usercontent vs halaman view).
- **VERIFIKASI.** `flutter analyze` 0 error (124 info/warning lama); `flutter test` 315/315 hijau (304 + 11 baru di `test/yafi_v137_test.dart`).
- **BATASAN JUJUR.** Unduhan nyata hanya bisa diuji di HP user (sandbox tidak bisa install APK). Sidik jari file APK di Drive belum bisa diverifikasi dari sandbox (tanpa apksigner, tanpa v1 signature) — verifikasi sidik jari di aplikasi akan menolaknya sendiri bila bukan APK resmi.

## ✅ BARU di v1.3.6+25 — Notifikasi update aplikasi (diminta user 2026-12-11 04:31 WIB + koreksi 04:32 WIB)

- **PERMINTAAN.** "Bila Super Admin update aplikasi, Bendahara dan yang lain ada peringatan atau notifikasi untuk update dan ada simbol update di aplikasi masing-masing HP?" + koreksi: "update HARUS langsung di dalam aplikasi TANPA tautan keluar — user hanya menyetujui update, lalu ada loading untuk update."
- **DESAIN.** (1) Supabase: tabel baru `app_info` (satu baris id='dafin': latest_version, min_version, apk_url, message, updated_at) — migrasi section 24 IDEMPOTEN + dokumentasi di `supabase/SETUP.md`; RLS `member_all` (authenticated SELECT; tulis dibatasi di aplikasi saja — Super Admin — karena peran tidak ada di JWT Auth, didokumentasikan jujur di migration.sql). Nilai awal baris: latest=min='1.3.5' supaya HP v1.3.6 tidak melihat spanduk sampai Admin mengisi versi baru. (2) Layar admin "Versi Aplikasi" (route '/app-version', halaman penuh, HANYA Super Admin; Pengaturan → Versi Aplikasi): isi latest/min/apk_url/message + petunjuk tautan unduh langsung (Drive uc?export=download / asset GitHub Release; tautan berbagi Drive diubah otomatis); simpan via JWT (upsert, pola push sinkronisasi) + audit log lokal. (3) Cek versi saat aplikasi dibuka (splash, fire-and-forget) DAN setelah sinkron berhasil (manual + auto) + saat Beranda dibuka bila belum ada info: GET kecil app_info pakai JWT; GAGAL LUNAK (tabel belum ada / offline / tanpa sesi → null, tanpa spanduk/notifikasi/crash). (4) Tampilan: spanduk PERSISTEN di Beranda + lencana "Update" di drawer + kartu update di Pengaturan bila terinstall < latest; BLOKIR WAJIB (halaman penuh "Wajib Update", tanpa kembali) bila < min_version — dijaga di splash (bila cek sudah selesai) + HomeScreen (begitu hasil cek masuk). (5) Notifikasi lokal sekali per versi (kunci `yafi_update_notified_version`, via infrastruktur v1.3.4, id 1005, ketuk → Beranda); tanpa izin → spanduk/lencana saja. (6) Update DI DALAM APLIKASI (koreksi user — JANGAN buka browser): ketuk "Update" → unduh APK via `http` streamed GET (progress % + MB, bisa dibatalkan) → cek Content-Type HTML + magic bytes PK → verifikasi sidik jari sertifikat native (MainActivity.kt, channel `yafi/app_update`: `getPackageArchiveInfo` + GET_SIGNING_CERTIFICATES, bandingkan SHA-256 dengan keystore tetap 42:D9:F0:55:...:E7; tidak cocok → BATALKAN + pesan jelas) → Intent ACTION_VIEW FileProvider → pengguna ketuk "Install" sekali di layar sistem. Izin REQUEST_INSTALL_PACKAGES: bila belum ada, layar mengarahkan ke pengaturan sistem sekali saja. TIDAK ADA plugin Flutter baru (url_launcher TIDAK ditambahkan — tidak ada tautan yang dibuka di browser; pelajaran permission_handler/flutter_timezone). Native: izin + FileProvider di AndroidManifest + res/xml/file_paths.xml (flutter create tidak menimpa manifest — sudah terbukti).
- **BATASAN JUJUR.** Tanpa FCM, peringatan baru muncul setelah aplikasi dibuka (tidak bisa membangunkan HP yang aplikasinya tertutup). Instalasi dari luar Play Store tidak bisa sepenuhnya silent — sistem selalu menampilkan layar installer + tombol "Install". Uji instalasi nyata TIDAK BISA di sandbox/emulator — menunggu HP user.
- **FILE.** Baru: `lib/data/app_update.dart` (versi murni, checker, downloader, installer channel), `lib/screens/app_update_screen.dart` (layar unduh/install + widget `AppUpdateBanner`), `lib/screens/app_version_screen.dart` (layar admin), `test/yafi_v136_test.dart`, `android/app/src/main/res/xml/file_paths.xml`. Diubah: `lib/providers/app_state.dart` (state update + `checkForUpdate`), `lib/data/local_notifications.dart` (id 1005 + konten update), `lib/main.dart` (route '/app-version' + '/app-update'), `lib/screens/splash_screen.dart` (cek + rute wajib), `lib/screens/home_screen.dart` (spanduk + lencana drawer + penjaga wajib), `lib/screens/settings_screen.dart` (menu Versi Aplikasi/Periksa Pembaruan + kartu update + cek setelah sinkron), `android/.../MainActivity.kt` (channel yafi/app_update), `android/app/src/main/AndroidManifest.xml` (REQUEST_INSTALL_PACKAGES + FileProvider), `supabase/migration.sql` (section 24), `supabase/SETUP.md`, `pubspec.yaml` (1.3.6+25), string versi, `README.md`, `IMPLEMENTATION_STATUS.md`.
- **VERIFIKASI.** `flutter analyze` 0 error; `flutter test` hijau (catat jumlah akhir saat push). Test baru `test/yafi_v136_test.dart`: perbandingan versi, status update, tautan unduh, gagal lunak checker, notifikasi sekali per versi, admin hanya Super Admin, downloader (fake HTTP), installer (fake channel), widget spanduk.

## ✅ BARU di v1.3.5+24 — Beranda ringkas: kartu Saldo Global → halaman Unit/Lembaga (ide user 2026-12-10 18:45 WIB, agar lebih efektif dan efisien)

- **PERMINTAAN.** "Nggak perlu ada lagi [section Saldo per Unit] cukup klik card biru Saldo Global saat ini.. Maka diarahkan ke halaman Unit/Lembaga."
- **PERUBAHAN.** (1) Section "Saldo per Unit" (ExpansionTile + daftar unit) DIHAPUS dari Beranda — Beranda jadi lebih ringkas. (2) Kartu biru "Saldo Saat Ini" (Saldo Global) bisa diketuk (InkWell, petunjuk "Ketuk untuk rincian per unit" + chevron; desain biru tetap sama) → halaman baru "Unit / Lembaga" (route '/units', halaman penuh + AppBar). (3) Halaman Unit/Lembaga memakai ulang desain v1.3.3: Saldo Global di atas, daftar semua unit dengan saldo + bar horizontal + % pangsa Global, urut terbesar → terkecil (helper `unitShare`/`formatSharePercent`/`sortUnitsByBalanceDesc`); ketuk unit → Analisis Kategori unit itu (drill-down v1.3.1); Global 0 → semua 0%, saldo negatif → bar 0. (4) Alur lain tidak berubah: kartu Pemasukan/Pengeluaran → Rincian tetap; drill-down unit → kategori → transaksi tetap jalan.
- **FILE.** Baru: `lib/screens/units_screen.dart` (+ fungsi murni `unitsPageRows` untuk test). Diubah: `lib/screens/home_screen.dart` (hapus section + `_unitBalances`; kartu biru jadi InkWell), `lib/main.dart` (route '/units'), `pubspec.yaml` (1.3.5+24), string versi (login/pengaturan/Beranda/drawer/Tentang), `README.md`, `IMPLEMENTATION_STATUS.md`. Test baru: `test/yafi_v135_test.dart`.
- **VERIFIKASI.** `flutter analyze` 0 error (120 info/warning yang sudah ada sebelumnya); `flutter test` 271/271 hijau (265 lama + 6 baru di `test/yafi_v135_test.dart`: `unitsPageRows` urut/pangsa/kasus tepi + widget halaman Unit/Lembaga + widget Beranda tanpa section). **REBASE + PUSH (2026-12-10):** kode dibuat di atas d90612c7, lalu di-rebase ke atas c69d8d74 (v1.3.4+23, Build APK HIJAU run 48553198972) — desugaring 2.1.5 + tanpa flutter_timezone dipertahankan; komentar usang soal desugar 2.0.4 di build.gradle.kts diperbaiki. Belum diuji live di HP (cek: Beranda tanpa section; ketuk kartu biru → halaman Unit/Lembaga; ketuk unit → Analisis Kategori).

## ✅ BARU di v1.3.4+23 — Notifikasi lokal sistem + pengingat harian Bendahara (diminta user 2026-12-10 18:04 + 18:10 WIB)

- **PERMINTAAN.** (1) Notifikasi lokal dulu (bukan FCM): notifikasi
  sistem yang muncul di bilah status walau aplikasi tertutup. (2)
  Ingatkan Bendahara setiap hari untuk input transaksi, "Pakai bahasa
  yg enak lah".
- **PLUGIN.** `flutter_local_notifications: 20.1.0` (pin eksak).
  Kompatibilitas dicek sebelum dipakai: 20.1.0 butuh Flutter
  >=3.32.0 (proyek 3.35.7) dan `android/build.gradle`-nya masih Groovy
  TANPA blok `kotlin { compilerOptions }` — aman dengan KGP 1.9.22 /
  AGP 8.3.0 / compileSdk 36 (pelajaran permission_handler v1.2.6).
  Versi 21.x (butuh Flutter >=3.38.1) dan 23.x (butuh Flutter
  >=3.44.0) TIDAK cocok. Penjadwalan harian memakai `timezone`
  0.10.1 (pure Dart) dengan zona Asia/Jakarta (WIB) — paket
  `flutter_timezone` DIHAPUS (buildscript Android-nya AGP 7.3.0 +
  Kotlin 1.7.10 sempat dicurigai merusak build; penyebab pasti
  kegagalan Build APK pertama ternyata BUKAN itu — lihat catatan
  desugaring di bawah).
- **DESUGARING (perbaikan Build APK run #117, 2026-12-10).** Build APK
  pertama v1.3.4 (run 48538200018) gagal di `:app:checkReleaseAarMetadata`:
  "Dependency ':flutter_local_notifications' requires core library
  desugaring to be enabled for :app." Penyebab: plugin memakai API
  Java 8+ (java.time) sehingga butuh core library desugaring.
  Perbaikan: `android/app/build.gradle.kts` — `compileOptions`
  `isCoreLibraryDesugaringEnabled = true` (source/targetCompatibility
  Java 17 tetap) + `coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")`.
  Versi 2.0.4 dipilih (bukan 2.1.5): 2.1.x butuh R8 yang lebih baru
  (AGP 8.4+, gagal di AGP <=8.2 menurut Issue Tracker Google) sementara
  proyek memakai AGP 8.3.0; dokumentasi resmi Android merekomendasikan
  lini 2.0.x untuk AGP 7.4+. **Koreksi run #118 (commit 97d26ccf):**
  build gagal lagi karena plugin menuntut desugar_jdk_libs >= 2.1.4
  ("requires desugar_jdk_libs version to be 2.1.4 or above... currently
  2.0.4") — versi dinaikkan ke 2.1.5 (commit c69d8d74), Build APK run
  48553198972 HIJAU. Komentar usang soal 2.0.4 di build.gradle.kts
  diperbaiki di v1.3.5.
- **PEMICU (semua juga dicatat ke tabel notifications dalam aplikasi).**
  Hasil sinkronisasi: berhasil ("Terkirim: n • Diterima: n") dan gagal
  (alasan singkat) — sistem selalu; dalam aplikasi hanya bila manual
  (auto-sync sukses tidak memenuhi daftar). Tanpa sesi Auth: hanya
  bila manual; auto-sync diam. Tanpa konfigurasi: diam. Permintaan
  ubah/hapus masuk (Admin) + hasilnya (Bendahara pengaju). Pengingat
  laporan bulanan: SENGAJA tanpa alarm — dicek saat aplikasi dibuka di
  minggu pertama bulan, sekali sebulan (alasan: alarm eksak butuh izin
  SCHEDULE_EXACT_ALARM yang berisiko).
- **PENGINGAT HARIAN BENDAHARA.** Terjadwal setiap hari (zonedSchedule
  INEXACT — tanpa izin exact-alarm), default 08:00 WIB; hanya bila
  peran pengguna yang login adalah Bendahara (Ketua/Admin/Auditor/
  Super Admin tidak dapat). Pengaturan di Notifikasi (hanya tampil
  untuk Bendahara): nyalakan/matikan + ubah jam (disimpan di
  SharedPreferences). Bahasa ramah menyemangati, 3 varian bergantian
  per hari, mis. "Selamat pagi! Ada transaksi yang perlu dicatat hari
  ini? Yuk input pemasukan dan pengeluaran yayasan, biar pembukuan
  selalu rapi." Ketuk → Tambah Transaksi. Dijadwalkan ulang setiap
  kali aplikasi dibuka (Android menghapus jadwal saat HP restart).
- **KETUK NOTIFIKASI.** Payload = nama rute (sinkron → Pengaturan,
  permintaan → Permintaan Perubahan, pengingat → Laporan/Tambah
  Transaksi). Bila sesi masih terkunci/login, rute disimpan sebagai
  pendingRoute dan dibuka Beranda setelah lolos kunci — tidak pernah
  membuka rute terlindungi tanpa PIN, tidak pernah crash.
- **IZIN.** POST_NOTIFICATIONS tetap HANYA diminta saat pengguna
  mengetuk "Aktifkan notifikasi" di layar Notifikasi (alur MethodChannel
  v1.2.6) — tidak pernah otomatis di splash/login/main. Bila izin
  belum ada, notifikasi sistem dilewati diam-diam; aplikasi dan
  notifikasi dalam aplikasi tetap jalan. Semua method notifikasi tidak
  pernah throw.
- **VERSI.** pubspec `1.3.4+23`; string versi di login/pengaturan/
  Beranda/Tentang → v1.3.4. Nama aplikasi tetap DaFin.

## ✅ BARU di v1.3.3+22 — Foto profil pengguna (diminta user 2026-12-10 17:26 WIB)

- **PERMINTAAN.** Siti Masruha (Bendahara, akun asli) ingin foto
  profilnya tampil, bukan inisial "SM" saja. Data contoh sudah dihapus
  user lewat Pengaturan sebelum rilis ini; kartu "Data Contoh" di
  Pengaturan (judul + narasi + tombol "Hapus Data Contoh") ikut
  DIHAPUS seluruhnya dari layar Pengaturan atas permintaan user
  2026-12-10 17:42 WIB (narasinya dinilai tidak berguna). Fungsi
  `clearSeedData` di `database.dart` + repository TETAP ada di kode
  (hanya UI-nya yang dihapus).
- **PILIH FOTO.** Profil Saya → "Ganti Foto Profil" → pemilih gambar
  sistem Android (`file_picker` yang SUDAH ada — tanpa dependensi
  `image_picker` baru, supaya build tetap stabil). Opsi kamera tidak
  ada (galeri saja). Membatalkan pilihan = tidak ada perubahan.
- **SIMPAN LOKAL SAJA.** File disalin ke direktori dokumen aplikasi
  (`profile_photos/<userId>.<ekstensi>`, satu file per pengguna —
  foto lama dihapus dulu); path-nya di kolom baru `users.photo_path`
  (DB v7→v8, migrasi idempotent cek PRAGMA; instalasi baru mendapat
  kolomnya langsung dari CREATE TABLE). Foto TIDAK disinkronkan ke
  Supabase — tabel `users` memang tidak ikut sinkron (hash kata sandi
  + PIN juga tidak), dan `supabase/migration.sql` SENGAJA tidak
  ditambah kolom photo_path. Bila file foto hilang, avatar kembali ke
  inisial (dicek `usablePhotoPath`).
- **TAMPIL DI:** layar kunci PIN (`pin_unlock_screen.dart`, radius
  48), header drawer (`home_screen.dart`, radius 22, di samping nama
  & peran), kartu pengguna di Pengaturan + Profil Saya
  (`settings_screen.dart`, radius 28). Tanpa foto, avatar tetap
  inisial nama (widget bersama `UserAvatar` di `lib/widgets/common.dart`).
  "Hapus Foto" (konfirmasi Ya/Tidak) menghapus file + mengosongkan
  kolom → kembali ke inisial. Tombol min 48dp; pengaturan foto di
  halaman penuh Profil Saya (bukan dialog) — sesuai "Halaman semua".
- **SESI.** `AppState.restoreSession` kini memuat ulang pengguna dari
  DB lokal setelah pulihkan sesi tersimpan, supaya foto (dan status
  Auth) tidak ketinggalan setelah aplikasi dibuka ulang; gagal baca
  DB → pakai data sesi (foto tampil inisial), perilaku offline sama.
- **VERSI.** pubspec `1.3.3+22`; string versi di login/pengaturan/
  Beranda/Tentang/drawer → v1.3.3. Nama aplikasi tetap DaFin.
- **BAR + PERSEN + URUTAN DI SALDO PER UNIT (tambahan 2026-12-10
  17:58 WIB).** Tiap baris unit di Beranda kini punya bar horizontal
  tipis (biru primer, `LinearProgressIndicator`) di bawah nama/saldo
  + persentase pangsa terhadap Saldo Global di samping nominal
  (mis. Putra Rp 6.892.000 ≈ 70,7%, Putri Rp 2.850.000 ≈ 29,3% dari
  Global Rp 9.742.000) — panjang bar SELARAS dengan persennya
  (`unitShare` dipakai keduanya). Baris diurutkan saldo TERBESAR →
  TERKECIL (saldo 0 ke bawah). Baris tetap bisa diketuk (InkWell +
  chevron → drill-down Analisis Kategori unit itu, v1.3.1); baris
  "Saldo Global Yayasan" tetap sebagai total di bawah. Kasus tepi:
  Global 0/negatif → semua 0,0% + bar kosong (tanpa bagi nol); saldo
  unit negatif → bar 0 + persen 0,0% (konsisten, bukan persen
  negatif); satu unit melebihi global (unit lain negatif) → pangsa
  dijepit 1,0. Logika murni di `models.dart`
  (`sortUnitsByBalanceDesc`, `unitShare`, `formatSharePercent`).
- **VERIFIKASI.** `flutter analyze` 0 error; `flutter test` hijau
  (213 lama + 27 baru `test/yafi_v133_test.dart`: inisial, path foto
  bisa dipakai/hilang, nama file + ekstensi, SQL + keputusan migrasi
  v8, AppUser.photoPath, widget UserAvatar foto/inisial, urut menurun,
  pangsa + kasus tepi + label persen).
- **HARUS DICEK DI HP (di luar jangkauan test):** upgrade DB v7→v8
  (kolom muncul, data lama utuh), pilih foto dari galeri lalu foto
  tampil di layar kunci + drawer + Profil Saya, ganti foto (file lama
  tertimpa), hapus foto (kembali ke inisial), buka-tutup aplikasi
  (foto tetap tampil setelah restore sesi), Saldo per Unit: baris
  terurut besar → kecil, bar + persen selaras (Putra paling panjang),
  ketuk unit tetap membuka Analisis Kategori unit itu.

## ✅ BARU di v1.3.2+21 — Hapus kartu akun demo + pesan jelas saat provider Email dimatikan (disetujui user 2026-12-10 17:19 WIB)

- **KARTU DEMO DIHAPUS.** `lib/screens/login_screen.dart`: kartu
  "Akun demo — ketuk untuk mengisi" beserta daftar admin/admin123,
  bendahara/bendahara123, ketua/ketua123, auditor/auditor123 dan logika
  ketuk-untuk-mengisi (`demoAccounts`, `_fillDemo`) dihapus — kata sandi
  tidak lagi terpampang di layar login. Akun demo-nya SENDIRI tetap ada
  di database (hanya tampilannya yang dihapus). Pesan error login
  menjadi 'Username atau password salah.' (tanpa "Coba akun demo di
  bawah"). Layar login tetap rapi: tombol Masuk → "Lupa Password?" →
  footer.
- **PESAN JELAS `email_provider_disabled`.** Diagnosis 2026-12-10:
  GoTrue mengembalikan `email_provider_disabled` ("Email signups are
  disabled" HTTP 400 / "Email logins are disabled" HTTP 422) saat
  provider Email di Supabase Auth dimatikan, tapi pemetaan error tidak
  mengenalinya — jatuh ke pesan generik "Gagal menghubungi layanan
  login Supabase (HTTP 400)". `lib/data/supabase_auth.dart`: outcome
  baru `AuthOutcome.emailProviderDisabled` + pemetaan di
  `_resultFromAuthResponse` (cocok `error_code` ATAU pesan, status
  400/401/422) dengan pesan: 'Layanan login email dimatikan di
  Supabase: nyalakan provider Email di Authentication → Providers →
  Email (dan pastikan "Confirm email" tetap mati), lalu masuk lagi.'
  Alur `linkOnLogin`/`registerUser`/`relink` short-circuit ke pesan
  itu (tidak ada percobaan sign-up sia-sia setelah sign-in gagal).
- **VERSI.** pubspec `1.3.2+21`; string versi di login/pengaturan/
  Beranda/Tentang → v1.3.2. Nama aplikasi tetap DaFin.
- **VERIFIKASI.** `flutter analyze` 0 error; `flutter test` hijau
  (208 lama + 5 baru `test/yafi_v132_test.dart`: sign-up 400, sign-in
  422, pemetaan via pesan tanpa error_code, linkOnLogin failed +
  status tetap unregistered, registerUser failed).
- **SUDAH SELESAI OLEH USER (2026-12-10 17:23 WIB, sebelum v1.3.2
  ter-push):** provider Email DINYALAKAN lagi (Confirm email tetap
  mati), login kata sandi online, akun Auth terdaftar, sinkron
  berhasil ("Ok sudah sinkron"). Migrasi v1.3.0 kini TERVERIFIKASI
  LIVE: akun Auth per pengguna + sinkron JWT + anon diblokir bagian
  23 + Confirm email off. Setelah install v1.3.2, sinkron tinggal
  jalan seperti biasa — tidak ada lagi langkah dashboard.

## ✅ BARU di v1.3.1+20 — Laporan per Unit (drill-down, diminta user 2026-12-10 16:42 WIB)

- **ALUR.** Beranda → "Saldo per Unit" → ketuk unit → Analisis Kategori
  unit itu (pemasukan/pengeluaran per kategori, periode + jenis seperti
  biasa) → ketuk kategori → Rincian Transaksi unit + kategori itu.
- **YANG DIUBAH.** `lib/screens/home_screen.dart`: baris unit di Saldo
  per Unit menjadi InkWell (min 48dp, chevron) → `pushNamed(
  '/category-analysis', arguments: namaUnit)`, subtitel menjelaskan
  ketuk unit. `lib/screens/category_analysis_screen.dart`:
  `CategoryAnalysisScreen({initialUnit})`, state `_unit` ('Semua' =
  semua unit); `_filter` menyertakan unit (fungsi murni
  `categoryAnalysisFilter(...)` supaya bisa diuji); chip "Unit: …"
  dengan ✕ kembali ke semua unit; pemilih Unit di panel Filter
  (dari `repo.listUnits()`); label export PDF menyebut unit bila ada.
  `lib/main.dart`: rute '/category-analysis' pindah dari `routes` ke
  `onGenerateRoute` dan meneruskan arguments via fungsi murni
  `categoryAnalysisUnitArg` (String → nama unit; null/bukan String →
  semua unit) — pola sama seperti '/transactions'. Ketuk kategori tetap
  `_filter.copyWith(category: ...)` sehingga unit ikut terbawa ke
  Rincian Transaksi (diverifikasi test; `listTransactionsFiltered`
  di DB sudah memfilter `unit = ?` sejak v1.2.0).
- **VERSI.** pubspec `1.3.1+20`; string versi di login/pengaturan/
  Beranda/Tentang → v1.3.1. Nama aplikasi tetap DaFin.
- **VERIFIKASI.** `flutter analyze` 0 error (116 info/warning yang
  sudah ada sebelumnya); `flutter test` 208/208 hijau (196 lama + 12
  baru `test/yafi_v131_test.dart`: filter per unit, drill-down
  unit+kategori, parse arguments rute). Yang HARUS dicek di HP: ketuk
  baris unit membuka Analisis Kategori unit itu, chip Unit tampil dan
  ✕-nya kembali ke semua unit, pemilih unit di Filter, Rincian
  Transaksi menampilkan transaksi unit + kategori itu.

## ✅ BARU di v1.3.0+19 — Login per pengguna (Supabase Auth + RLS)

- **TUJUAN (disetujui user 2026-12-10 08:05 WIB).** (1) Hanya akun
  yang dibuat Admin yang bisa masuk; orang luar yang memegang APK
  tidak bisa masuk sama sekali. (2) Tiap akun terikat ke satu orang
  dan satu peran — Bendahara tidak bisa login sebagai Ketua, Ketua
  tidak bisa sebagai Admin; tidak ada akun bersama. (3) Login aplikasi
  TETAP pakai username (bukan email). (4) Login offline tetap jalan
  (kata sandi/PIN lokal); sesi Supabase hanya untuk sinkronisasi saat
  online.
- **DESAIN — `lib/data/supabase_auth.dart` baru (GoTrue REST via paket
  `http`, tanpa supabase_flutter; pola sama dengan sync).** Tiap
  pengguna lokal dipetakan ke SATU Supabase Auth user dengan email
  sintetis `<username>@yafi.local` (JANGAN pakai email asli pengguna —
  email di profil hanya kontak). Sesi Auth (JWT) disimpan di
  FlutterSecureStorage per pengguna (`yafi_sb_session_<userId>`),
  di-refresh otomatis bila kedaluwarsa; token TIDAK PERNAH di
  SharedPreferences. Status keterhubungan per pengguna di kolom baru
  `users.auth_status` / `auth_uid` (DB v6→v7, migrasi idempotent):
  `unregistered` / `registered` / `out_of_sync` / `pending`.
- **SINKRONISASI MEMAKAI JWT (`lib/data/supabase_sync.dart`).**
  Header `Authorization` kini JWT sesi Auth pengguna yang login —
  anon key hanya tersisa sebagai header `apikey` yang wajib ada.
  Tanpa sesi Auth yang berlaku → status baru
  `SyncStatus.notAuthenticated`, NOL request HTTP dikirim ("Belum
  masuk dengan akun sinkronisasi..."). `testConnection()` juga memakai
  JWT. Satu pengguna TIDAK BISA memakai JWT pengguna lain (di-test:
  semua request memakai JWT A, bukan JWT B / anon key).
- **ALUR PENGHUBUNGAN (`SupabaseAuthLink`).** Login online pertama:
  coba sign-in dulu (akun mungkin sudah dibuat dari HP lain), gagal →
  sign-up dengan kata sandi itu → `registered`. Admin buat pengguna
  baru (Kelola Pengguna) → coba daftarkan Auth saat itu juga; offline
  → `pending`, didaftarkan saat pengguna login online. Admin reset
  kata sandi → karena aplikasi TANPA service_role TIDAK BISA mengubah
  kata sandi Auth pengguna lain, status jadi `out_of_sync` dan
  pengguna menghubungkan ulang sekali: masuk Auth dengan kata sandi
  sinkronisasi LAMA, lalu kata sandi Auth diubah menjadi kata sandi
  lokal saat ini (halaman penuh baru `RelinkAuthPage`, rute
  `/relink-auth`; muncul otomatis setelah login bila perlu, atau dari
  Pengaturan → Supabase → "Hubungkan ulang sinkronisasi"). Ubah
  password sendiri → otomatis coba relink dengan kata sandi lama.
  Ganti username → keterhubungan Auth direset (email sintetis ikut
  berubah). Logout → sesi Auth pengguna itu dihapus (PIN/biometrik/
  lastUser TETAP dipertahankan seperti v1.2.1); buka kunci PIN setelah
  logout tetap jalan, sinkronisasi ditunda sampai login kata sandi
  berikutnya.
- **MIGRASI AKUN LAMA — tidak perlu langkah khusus.** Kata sandi lokal
  hanya tersimpan sebagai hash dan tidak bisa dipulihkan, jadi akun
  Auth dibuat OTOMATIS saat pengguna login online pertama kali setelah
  v1.3.0, dengan kata sandi yang dipakai saat itu (demo admin/
  bendahara/ketua/auditor + akun buatan Admin — semuanya). Alternatif:
  Admin mengatur ulang kata sandi pengguna saat online → akun Auth
  dibuat saat itu juga. Tabel `users` (hash + PIN) TETAP tidak
  disinkronkan.
- **RLS — `supabase/migration.sql` BAGIAN 23 (idempotent).**
  Mencabut kebijakan permisif `anon_all` (bagian 22) dari semua tabel
  + `REVOKE ALL ... FROM anon`, dan membuat kebijakan `member_all`
  (`FOR ALL TO authenticated USING (true) WITH CHECK (true)`) +
  `GRANT ... TO authenticated`. Semua anggota berbagi data yayasan
  yang sama — batasnya "hanya anggota yang login", bukan per-baris.
  Aplikasi LAMA (v1.2.6 ke bawah) TIDAK BISA lagi sinkron setelah
  bagian 23 dijalankan — pastikan semua HP sudah v1.3.0+19 dulu.
- **PRASYARAT DASHBOARD (langkah user, lihat supabase/SETUP.md).**
  (1) Jalankan BAGIAN 23 migration.sql di SQL Editor (atau jalankan
  ulang seluruh file). (2) Matikan "Confirm email" (Authentication →
  Providers → Email) — WAJIB: email `@yafi.local` tidak bisa menerima
  email konfirmasi, DAN validator email Supabase menolak domain
  `.local` saat hendak mengirim email (`email_address_invalid`).
  Dengan "Confirm email" mati, sign-up tidak mengirim email sehingga
  validator tidak berjalan dan `@yafi.local` diterima.
- **PROBE LIVE 2026-12-10 (jujur — sebagian TERBLOKIR).** Baseline:
  anon GET `master_units` → HTTP 200 (bagian 23 memang belum
  dijalankan — wajar). Sign-up `probe-v130@yafi.local` → HTTP 400
  `email_address_invalid` ("Email address ... is invalid") —
  MEMBUKTIKAN "Confirm email" masih AKTIF di proyek 'yafi' (validator
  menolak `.local` saat hendak mengirim konfirmasi). Probe lanjutan
  (4 domain alternatif) → HTTP 429 `over_email_send_rate_limit`
  (batas kirim email proyek). **Jadi verifikasi JWT anggota
  (GET master_units dengan JWT harus berhasil; dengan anon key harus
  ditolak) BELUM BISA dilakukan sampai user mematikan "Confirm email"
  + menjalankan bagian 23.** Akun probe TIDAK JADI dibuat (sign-up
  yang ditolak tidak menyimpan user) — tidak ada yang perlu dihapus.
  Setelah kedua langkah dashboard itu selesai, probe ulang akan
  dilakukan (atau user menguji dari HP: login Bendahara → Sinkronkan
  sekarang harus berhasil).
- **TEST.** `test/yafi_v130_test.dart` baru (26 test) + helper
  `test/test_auth_helper.dart` (sesi Auth palsu untuk test lama):
  email sintetis, parse/kedaluwarsa sesi, sign-up/sign-in/refresh
  GoTrue + pemetaan error (kredensial salah, sudah terdaftar, confirm
  email, `email_address_invalid`, jaringan), alur link (pertama,
  terdaftar, reset→out_of_sync, relink, offline→pending), sync tanpa
  sesi → notAuthenticated NOL request, JWT per pengguna, testConnection
  tanpa sesi, dan isi migration.sql bagian 23. Test lama v1.2.5/v1.2.6
  diperbarui memakai sesi palsu (Authorization kini JWT, bukan anon
  key). Verifikasi lokal: `flutter analyze` 0 error,
  `flutter test` 193/193 hijau.
- **PERBAIKAN BUILD (run #107/#108 gagal, 2026-12-10).** Push pertama
  v1.3.0 (commit `d16ec22c`, 21 file) TIDAK MEMUAT 5 file yang sudah
  diubah di lokal — manifest push ketinggalan: `lib/models/models.dart`
  (field `authStatus`/`authUid` di `AppUser`), `lib/main.dart` (rute
  `/relink-auth`), `lib/screens/form_pages.dart` (daftar Auth saat buat
  pengguna), `lib/screens/home_screen.dart` (string versi),
  `test/yafi_v124_supabase_test.dart` (sesi palsu). Akibatnya build
  remote gagal kompilasi: `database.dart:500: No named parameter with
  the name 'authStatus'` (remote `AppUser` masih konstruktor lama).
  Analisis lokal lolos karena file lokal sudah benar — celahnya ada di
  manifest push, bukan di kode. Perbaikan: 5 file itu di-push menyusul;
  sebelum push, isi lokal dibandingankan blob-per-blob dengan tree
  remote commit `d16ec22c` (hanya 5 file + `build.gradle.kts` lokal
  yang berbeda — file terakhir itu TIDAK disentuh/didorong karena
  dilarang). Verifikasi ulang pada file final: analyze 0 error,
  test 193/193 hijau. **Hasil: Build APK run #109 SUCCESS** (head
  `50f118e0`, 09:30–09:34 UTC 2026-12-10, ~4 mnt 30 dtk, artifact
  `yayasan-finance-apk` 28.958.872 byte / 27,6 MB, aktif) — perbaikan
  kompilasi terkonfirmasi hijau.
- **PERBAIKAN LOGOUT (layar kunci setelah "Keluar") — SIAP DI LOKAL,
  BELUM TER-PUSH (push terpisah).** Laporan user 2026-12-10: setelah
  menekan "Keluar" muncul form login padahal PIN + biometrik sudah
  diatur. PIN tidak hilang (`logout()` sudah benar — hanya hapus 6
  kunci sesi); kedua handler "Keluar" (drawer `home_screen.dart` dan
  Pengaturan `settings_screen.dart`) hardcode navigasi ke '/login' dan
  melewati `resolveStartRoute()`. Perbaikan: helper baru
  `resolveRouteAfterLogout()` (`splash_screen.dart`, = `resolveStartRoute`
  tanpa sesi) dipakai kedua handler — pengguna ber-PIN → '/pin-unlock',
  tanpa PIN → '/login'. Test baru `test/yafi_v130_logout_test.dart`
  (3 test). Verifikasi: analyze 0 error, test 196/196 hijau.
- **RENAME YaFi → DaFin — SIAP DI LOKAL, BELUM TER-PUSH (push terpisah,
  ikut v1.3.0+19).** Keputusan user 2026-12-10: nama tampil menjadi
  **DaFin** (D besar, F besar), singkatan **Darul Fiqhi Financial
  Management** (koreksi: "Financial", BUKAN "Finance"); nama formal
  **Sistem Informasi Manajemen Keuangan Yayasan Darul Fiqhi Abadi**.
  Yang berubah HANYA nama tampil: label launcher (`AndroidManifest.xml`
  `android:label="DaFin"`), judul splash/login/drawer/layar kunci/
  Tentang, subtitel formal dua baris di splash/login/Tentang, footer
  versi ("DaFin v1.3.0 • SQLite lokal + Supabase"), teks berbagi/backup/
  error, alasan sidik jari sistem, footer PDF ("DaFin • ..."), judul
  `MaterialApp`, README + header dokumen ini. Yang TIDAK berubah:
  package Android `id.takterbatas.yayasanfinance`, nama paket Dart
  `yayasan_finance`, nama repo, logo yayasan, nama organisasi, kunci
  penyimpanan internal (`yafi_*`), channel notifikasi, email sintetis
  `@yafi.local`, nama file test. Kata "Finance" TIDAK dipakai sebagai
  kepanjangan nama di mana pun (cek grep "Finance" — yang tersisa hanya
  nama historis "Yayasan Finance" di catatan riwayat lama).
- **BELUM TERBUKTI (butuh user + HP nyata):** baca sidik jari APK dari
  log run (harus `42:D9:F0:55:...:E7`); install v1.3.0 menimpa tanpa
  uninstall; login Bendahara online pertama (akun Auth dibuat
  otomatis) → "Sinkronkan sekarang" berhasil; anon key ditolak setelah
  bagian 23; hubungkan ulang setelah reset Admin.

## ✅ BARU di v1.2.6+18 — Akar sinkron gagal + UX sinkronisasi

- **AKAR SINKRON GAGAL (prioritas utama).** `AndroidManifest.xml`
  TIDAK PUNYA izin `android.permission.INTERNET` sama sekali (hanya
  `USE_BIOMETRIC` + `USE_FINGERPRINT`) — Android memblokir DNS aplikasi
  ("Failed host lookup / No address associated with hostname") sementara
  browser HP bisa mencapai server. Gotcha Flutter: izin internet hanya
  ada di manifest debug, bukan release; YaFi tidak pernah butuh internet
  sebelum sinkron v1.2.5, jadi baru ketahuan sekarang. v1.2.6 menambah
  `INTERNET` + `ACCESS_NETWORK_STATE` ke manifest. Terverifikasi:
  `flutter create --platforms=android .` TIDAK menghapus izin baru
  (SHA256 manifest identik sebelum/sesudah). Bukti akhir: sinkron dari
  HP user berhasil setelah install v1.2.6 (masih menunggu user).
- **PESAN ERROR RAMAH.** `friendlySyncErrorBody` / `friendlyHttpErrorBody`
  (murni, di-test): SocketException DNS/timeout → "Tidak dapat menemukan
  server Supabase (masalah DNS). Coba pakai data seluler (matikan WiFi)
  atau periksa pengaturan DNS HP." / "Waktu habis..."; HTTP 401/403/404/
  429/5xx → pesan singkat + saran sesuai kode. Mentahan exception/URI
  TIDAK PERNAH tampil sebagai teks utama/SnackBar — hanya tersimpan di
  `SyncResult.technicalDetail` / `SyncStatusInfo.lastErrorDetail` dan
  ditampilkan lewat dialog "Lihat detail teknis" di kartu Supabase.
- **"TERAKHIR SINKRON" HANYA BILA BERHASIL.** `_saveStatus` v1.2.6:
  sukses → perbarui lastSyncAt + terkirim/diterima + hapus catatan error;
  gagal → lastSyncAt/terkirim/diterima TIDAK disentuh (tetap keberhasilan
  terakhir), hanya catat pesan ramah + `lastErrorAt` + detail teknis.
  Kartu menampilkan "Terakhir gagal: <waktu>" + pesan ramah.
- **FAB TIDAK LAGI MENUTUPI TOMBOL.** Akar: SnackBar fixed membuat FAB
  naik setinggi SnackBar (terverifikasi dari sumber SDK: hanya SnackBar
  fixed yang menggeser FAB; floating diposisikan DI ATAS FAB). `showSnack`
  kini `SnackBarBehavior.floating` (global — semua SnackBar aplikasi).
  Padding bawah Pengaturan memakai `scrollBottomPadding(context,
  base: 112)` supaya inset navigasi sistem ikut dihitung.
- **TOMBOL "TES KONEKSI".** Kartu Supabase punya tombol "Tes koneksi":
  `SupabaseSync.testConnection()` (GET master_units limit 1, timeout
  10 dtk) → inline "Server terjangkau." (hijau) atau "Server tidak
  terjangkau — ..." (merah, pesan DNS/HTTP yang sama). Diagnosis tanpa
  sinkronisasi penuh.
- **RETRY.** Tombol "Sinkronkan sekarang" tetap tersedia; tidak ada
  auto-retry berulang (sekali percobaan per ketukan + pesan jelas).
- **IZIN NOTIFIKASI (permintaan user 2026-12-10 10:00).**
  `AndroidManifest.xml` tambah `POST_NOTIFICATIONS` (Android 13+ wajib
  minta saat runtime). `lib/data/notification_permission.dart` baru:
  diminta HANYA saat pengguna mengetuk "Aktifkan notifikasi" di layar
  Notifikasi (dengan penjelasan) — TIDAK pernah di splash / sebelum login
  / otomatis. Layar Notifikasi menampilkan kartu status: aktif / minta
  izin / ditolak permanen (tombol "Buka Pengaturan HP"). Penolakan
  ditangani: notifikasi dalam aplikasi tetap jalan, tidak ada permintaan
  ulang otomatis (ditandai `yafi_notif_perm_asked`). Pemanggilan channel
  dibungkus try/catch — tidak pernah crash bila channel tidak tersedia.
  **Revisi v1.2.6 (setelah run #105 gagal):** izin ini AWALNYA memakai
  paket `permission_handler ^13.0.2`, tapi paket itu menarik
  `permission_handler_android 14.1.1` yang memakai blok Gradle
  `kotlin { compilerOptions { jvmTarget = JVM_17 } }` — butuh Kotlin
  Gradle Plugin 2.0+, sedangkan proyek ini memakai KGP 1.9.22, sehingga
  Build APK run #105 GAGAL (3 errors di build.gradle.kts plugin).
  Menurunkan ke 11.x juga tidak andal (`permission_handler_android`
  12.0.1 memakai buildscript AGP 4.1.0 + compileSdk 33). Karena hanya
  satu izin yang dibutuhkan, `permission_handler` DIHAPUS dari pubspec
  dan izin kini lewat **MethodChannel kecil `yafi/notification_permission`
  di `MainActivity.kt`** (method `status` / `request` / `openSettings`;
  jawaban string `granted` / `denied` / `deniedNeverAskAgain` /
  `notApplicable`; `MainActivity` tetap `FlutterFragmentActivity` —
  perbaikan sidik jari v1.2.3 tidak berubah). Perilaku dari sisi pengguna
  TETAP SAMA: minta izin hanya lewat tombol di layar Notifikasi, flag
  `yafi_notif_perm_asked`, penolakan ditangani. Verifikasi lokal:
  `flutter analyze` 0 error, `flutter test` 166/166 hijau. **Catatan
  jujur:** build APK penuh TIDAK bisa dijalankan lokal — Gradle
  8.7 tidak bisa di-download di lingkungan ini (Broken pipe saat
  download dari services.gradle.org); yang menjadi patokan adalah Build
  APK GitHub.
- **TEST.** `test/yafi_v126_test.dart` baru (13 test: pesan ramah
  DNS/timeout/HTTP, lastSyncAt tidak berubah saat gagal, hapus catatan
  gagal saat sukses kedua, testConnection 200/DNS/500/tanpa konfigurasi)
  + `test/yafi_v126_notif_test.dart` baru (13 test: pemetaan jawaban
  string channel — termasuk `deniedNeverAskAgain` yang jadi denied bila
  belum pernah diminta dan permanen bila sudah — tombol minta izin hanya
  bila denied, flag sudah-diminta, channel di-mock, tanpa channel →
  notApplicable tanpa throw).
  `flutter analyze`: 0 error; `flutter test`: 166/166 hijau.
- **BUILD APK run #106: completed success** (head `3b181ff9`,
  04:53:58–04:59:35 UTC 2026-12-10, ±5 mnt 37 dtk), artifact
  `yayasan-finance-apk` 28.899.621 byte (27,6 MB), aktif. Push perbaikan:
  commit `3b181ff9` (6 file: pubspec tanpa `permission_handler`,
  `MainActivity.kt` MethodChannel `yafi/notification_permission`).
  Sidik jari APK dari log run #106 harus
  `42:D9:F0:55:2F:AF:9E:E4:60:1D:26:99:2A:38:59:B9:D1:5D:18:23:65:BB:57:14:A2:32:65:B5:2E:E1:DD:E7`;
  install v1.2.6 menimpa tanpa uninstall; uji: "Tes koneksi" →
  "Server terjangkau", "Sinkronkan sekarang" berhasil.

## ✅ BARU di v1.2.5+17 — Sinkronisasi Supabase aktif

- **PROYEK + KREDENSIAL.** Proyek Supabase "yafi" dibuat user:
  `https://sqdrswfteyxdzawylpxm.supabase.co` (ref
  `sqdrswfteyxdzawylpxm`). Anon key dikirim user lewat chat dan disematkan
  di `lib/data/supabase_config.dart` (anon key memang dirancang aman untuk
  aplikasi klien). TIDAK ada service_role key. `migration.sql` dijalankan
  user di SQL Editor; blok GRANT + kebijakan anon dijalankan user dan
  terverifikasi live (GET `master_units` → HTTP 200, `[]`).
- **KEBIJAKAN AKSES (bagian 22 `supabase/migration.sql`, idempotent).**
  GRANT untuk anon + RLS aktif dengan policy `anon_all` (FOR ALL TO anon
  USING (true) WITH CHECK (true)) untuk semua tabel public, kolom
  `updated_at` + trigger `yafi_set_updated_at` untuk 10 tabel sinkronisasi
  (transactions sudah punya kolomnya). Model: aplikasi memakai login
  sendiri (bukan Supabase Auth). **Keamanan (jujur):** semua HP yang
  memakai APK memakai DB yang sama dan kebijakan anon permisif — siapa pun
  pemegang APK bisa baca/tulis semua data. Mitigasi saat ini: bagikan APK
  hanya ke yang berhak + ganti kata sandi demo. v1.3.0 (disetujui user):
  login per pengguna terikat Supabase Auth + RLS hanya-authenticated.
- **MESIN SINKRONISASI** (`lib/data/supabase_sync.dart`, ditulis ulang;
  `lib/data/supabase_config.dart` baru; paket `http: ^1.2.0` — REST
  PostgREST langsung, tanpa supabase_flutter). Push 12 tabel sesuai urutan
  FK (master_categories, master_units, cash_bank_accounts, transactions,
  journal_entries, journal_lines, budgets, receivables,
  receivable_payments, payables, payable_payments, reconciliations) via
  POST `?on_conflict=id` + `Prefer: resolution=merge-duplicates`; pull
  GET `?select=*&limit=5000`, diterapkan bila id belum ada lokal atau
  (khusus transactions) `updated_at` remote lebih baru; selain itu lokal
  menang (single-writer v1). Gagal jaringan/timeout/HTTP ≥400 → status
  error menyebut tabel, data lokal utuh, tidak pernah crash. Status
  terakhir di SharedPreferences (`yafi_sync_last_at/pushed/pulled/error`).
  **TIDAK disinkronkan:** users (hash kata sandi + PIN), organizations,
  organizational_units, chart_of_accounts, approvals, attachments,
  notifications, audit_logs, change_requests. **Penghapusan belum
  tersinkron** (tanpa tombstone).
- **WIRING UI.** Otomatis saat aplikasi dibuka (`SplashScreen` →
  `syncInBackground()`, fire-and-forget, tidak menunda navigasi) + kartu
  "Supabase (Sinkronisasi)" di Pengaturan (status Terhubung/Belum
  dikonfigurasi, terakhir sinkron, terkirim/diterima, pesan error) +
  tombol "Sinkronkan sekarang". Footer versi diperbarui (login/Dashboard/
  Pengaturan/Tentang: "SQLite lokal + Supabase").
- **TEST.** `test/yafi_v125_test.dart` baru (10 test, MockClient + fake
  store: notConfigured tanpa request, push/pull, LWW, gagal jaringan);
  `test/yafi_v124_supabase_test.dart` disesuaikan ke API baru. `flutter
  analyze`: 0 error; `flutter test`: 140/140 hijau.
- **BELUM TERBUKTI (jujur):** sinkronisasi pertama dari HP nyata (tekan
  tombol di HP user lalu cek tabel Supabase terisi); pull >5000 baris;
  `AppDb.upsertRows` di SQLite asli. Bagian 22 migrasi (kolom
  `updated_at` + trigger) belum dijalankan user di SQL Editor — tanpa itu
  pull LWW untuk non-transaksi mengandalkan "baris baru saja" (lokal
  menang bila sudah ada).

## ✅ BARU di v1.2.4+16 — Logo YaFi, data contoh + saldo awal, persiapan Supabase

- **LOGO — "Logo Darul Fiqhi saja" (keputusan user 2026-12-10).** Logo
  YaFi YF (flat/emblem v3) TIDAK dipakai — file-file logo YaFi yang sempat
  dibuat di commit sebelumnya dihapus dari repo (widget `YaFiLogo`,
  `lib/data/yafi_logo_asset.dart`, vector foreground flat + emblem,
  adaptive icon XML). Logo aplikasi adalah **logo Yayasan Darul Fiqhi
  Abadi** (`assets/logo.png`, PNG 300×300 kiriman user): di aplikasi
  (splash/login/drawer/Dashboard/kop PDF) dipakai lewat `YayasanLogo`
  (base64 di `lib/data/logo_asset.dart`, sudah ada sejak v1.0.7). **Ikon
  launcher = logo yayasan juga:** file PNG biner tidak bisa di-push lewat
  connector, jadi logo disimpan sebagai base64 teks di
  `android/yayasan_logo.b64` (187.992 byte, round-trip SHA256 identik
  dengan `assets/logo.png`), lalu di-decode di runner menimpa
  `ic_launcher.png` bawaan Flutter di tiap folder mipmap. **Perlu langkah
  manual user (SATU KALI):** tempel blok YAML decode ke
  `.github/workflows/build-apk.yml` lewat GitHub web (lihat blok di bawah
  bagian ini) — file workflow TIDAK bisa ditulis lewat connector, dan
  `build.gradle.kts` TIDAK disentuh. Tanpa langkah itu build tetap
  berhasil (ikon bawaan Flutter); dengan langkah itu ikon launcher adalah
  logo yayasan. Adaptive icon XML yang sempat dibuat dihapus — `flutter
  create` TIDAK membuatnya lagi (diuji di proyek scratch), jadi launcher
  memakai PNG `ic_launcher.png` apa adanya (tanpa risiko terpotong
  masking lingkaran).
- **DATA CONTOH — "Hapus data contoh" sudah ada, kini dirapikan.** Fitur
  Pengaturan → "Hapus data contoh" (confirmDialog Ya/Tidak →
  `clearSeedData`) sudah ada sejak lama: hanya menghapus baris `is_seed=1`
  (transaksi + piutang/utang contoh beserta pembayarannya), jurnal yatim
  dibersihkan, lampiran yatim dibersihkan, saldo dihitung ulang dari
  transaksi tercatat yang tersisa, audit log ditulis. **Bug diperbaiki
  v1.2.4:** baris lama `DELETE journal_entries WHERE description LIKE
  'Reversal%'` ikut menghapus jurnal reversal MILIK PENGGUNA (seed tidak
  punya reversal) — baris itu dihapus. Anggaran contoh `bdg-1` sengaja
  TIDAK dihapus `clearSeedData` (tabel `budgets` tidak punya kolom
  `is_seed`, tidak bisa dibedakan dari anggaran buatan user). Teks kartu
  diperbaiki (teks lama "42 transaksi" dan "saldo direset ke Rp 0" tidak
  akurat — saldo dihitung ulang dari transaksi yang tersisa, bukan reset 0).
- **SALDO AWAL PER UNIT.** Kolom baru `master_units.opening_balance`
  (migrasi DB v5→v6, instalasi baru langsung di skema). Bendahara mengisi
  lewat Master Data → Unit (halaman penuh `UnitFormPage`: nama + saldo awal
  Rp, dengan penjelasan jangan hitung ganda). Saldo unit = saldo awal unit
  + pemasukan tercatat − pengeluaran tercatat; validasi pengeluaran (tidak
  boleh melebihi saldo unit) otomatis memakai saldo awal. **Identitas
  global (v1.2.4):** global = Σ unit (saldo awal + pemasukan −
  pengeluaran) + Σ saldo awal rekening = `summary().balance` — Dashboard,
  Saldo per Unit, dan Saldo Awal laporan kini memakai angka yang sama.
  `summary()` dan `cashFlow()` diperbarui supaya mencakup saldo awal unit
  (keduanya tetap konsisten: `check` arus kas tetap 0). Aturan: dana yang
  sama JANGAN dicatat juga sebagai saldo awal rekening (akan terhitung
  ganda); form Unit memperingatkan ini.
- **SEEDING TRANSAKSI CONTOH DIHENTIKAN untuk instalasi baru.** `_seed()`
  tidak lagi membuat 42 transaksi contoh, anggaran contoh, dan
  `_seedDebts()` tidak lagi dipanggil di `onCreate` — database baru mulai
  kosong. Tetap di-seed: organisasi Yayasan Darul Fiqhi Abadi, 10 unit,
  akun demo (bendahara/ketua/auditor + Super Admin), rekening kas/bank
  (saldo awal 0), CoA, master kategori. Instalasi lama tetap bisa memakai
  "Hapus data contoh" untuk membersihkan data contoh yang sudah ada.
- **SUPABASE — PERSIAPAN (belum aktif).** `supabase/migration.sql` (21
  tabel, mencerminkan skema SQLite: TEXT tetap TEXT, uang INTEGER →
  BIGINT, boolean → BOOLEAN, tanggal → DATE/TIMESTAMPTZ, PK/FK/index;
  tanpa kebijakan RLS palsu — RLS + Auth adalah langkah berikutnya setelah
  user mengirim kredensial). `lib/data/supabase_sync.dart`: lapisan
  offline-first — SQLite tetap sumber kebenaran; `syncNow()` langsung
  return `notConfigured` bila URL/key belum diisi, tanpa menyentuh
  jaringan dan tanpa mengubah perilaku offline; belum di-wire ke mana pun.
  `.env.example` dilengkapi komentar (proyek baru bernama "yafi").
  `supabase/SETUP.md`: instruksi buat proyek baru, jalankan migration.sql
  di SQL Editor, kirim URL + anon key lewat chat (JANGAN kirim
  service_role key). **Supabase baru bisa diaktifkan setelah user
  mengirim URL + anon key proyek barunya — tidak ada kredensial di repo.**
- **TEST.** Test baru `test/yafi_v124_data_test.dart` (invarian hapus-seed,
  rumus saldo awal, instalasi baru kosong) dan
  `test/yafi_v124_supabase_test.dart` (validasi config, restUrl, payload,
  sync tanpa config → notConfigured).
- **BUILD APK run #95: completed success** (head `ba7327ec`, 00:20:01–
  00:24:32 UTC 2026-12-10, ±4,5 menit), artifact `yayasan-finance-apk`
  28.420.352 byte (27,1 MB), aktif. Link:
  https://github.com/takterbatas/yayasan-finance-android/actions/runs/48438761476
  — PERHATIAN: run ini membangun commit `ba7327ec` yang masih memakai
  logo YaFi flat (sebelum koreksi pilihan logo user).
- **BUILD APK run #102 (koreksi logo, FINAL v1.2.4): completed success**
  (head `9487d19f`, 00:37:31–00:42:44 UTC 2026-12-10, ±5 menit), artifact
  `yayasan-finance-apk` 28.318.273 byte (27,0 MB), aktif. Link:
  https://github.com/takterbatas/yayasan-finance-android/actions/runs/48441375917
  — commit ini sudah memakai logo yayasan di splash/login/drawer dan
  sudah tidak berisi file logo YaFi apa pun (6 file dihapus di commit
  `b0b91ab`…`92f36f9`). Catatan jujur: run antara (head `92f36f9`) sempat
  FAILURE — penyebab sementara: commit hapus `yafi_logo_asset.dart`
  mendarat sebelum commit revert yang menghapus import-nya, sehingga
  kompilasi gagal karena import file yang tidak ada; sudah diperbaiki
  oleh commit koreksi `9487d19f` dan run #102 hijau.
- **BELUM TERBUKTI (menunggu user):** ikon launcher logo yayasan tampil
  di HP — HANYA setelah user menempel langkah decode YAML di bawah ke
  workflow (build berikutnya memakai logo yayasan; launcher Android bisa
  memakai cache ikon lama — bila ikon tidak berubah, hapus cache launcher
  / restart HP); "Hapus data contoh" + saldo awal di perangkat nyata;
  Supabase menunggu URL + anon key dari user.

### Langkah manual user — tempel ke `.github/workflows/build-apk.yml`

Tempel blok ini **tepat sebelum** komentar `# Build dengan retry` (langkah
build APK), lewat GitHub web → repo → `.github/workflows/build-apk.yml` →
Edit (tombol pensil) → Commit changes:

```yaml
      # Ikon launcher logo Yayasan Darul Fiqhi Abadi (v1.2.4): file PNG
      # biner tidak bisa di-push lewat GitHub — logo disimpan sebagai
      # base64 teks di android/yayasan_logo.b64, lalu di-decode di runner
      # menimpa ikon bawaan Flutter di tiap folder mipmap. Tanpa langkah
      # ini build tetap berhasil (ikon bawaan Flutter); dengan langkah ini
      # ikon launcher adalah logo yayasan.
      - run: |
          for d in mdpi hdpi xhdpi xxhdpi xxxhdpi; do base64 -d android/yayasan_logo.b64 > android/app/src/main/res/mipmap-$d/ic_launcher.png; done
          ls -l android/app/src/main/res/mipmap-*/ic_launcher.png
```

## ✅ v1.2.3+15 — Sidik jari: MainActivity jadi FlutterFragmentActivity

- **AKAR SEBENARNYA SIDIK JARI KETEMU (bukti HP user 2026-12-10, v1.2.2
  terinstal).** Kartu "Diagnostik perangkat" di layar Keamanan menunjukkan:
  Perangkat mendukung Ya, Bisa cek biometrik Ya, Biometrik terdeteksi
  "weak, strong", Pemeriksaan terakhir "aplikasi tidak aktif (kode:
  no_fragment_activity)". Jadi sensor sidik jari TERLIHAT aplikasi
  (perbaikan deteksi v1.2.2 berhasil) — yang gagal adalah pemanggilan
  dialog biometrik itu sendiri. Akar (diverifikasi dari repo):
  `android/app/src/main/kotlin/id/takterbatas/yayasanfinance/MainActivity.kt`
  isinya `class MainActivity : FlutterActivity()` — BUKAN
  FlutterFragmentActivity. `local_auth_android` membutuhkan FragmentActivity
  untuk menampilkan BiometricPrompt; tanpa itu `authenticate()` SELALU
  melempar PlatformException `no_fragment_activity`. Inilah penyebab sidik
  jari tidak pernah bisa diaktifkan sejak v1.0.0, di semua versi — bukan
  soal izin (sudah ada sejak v1.2.1), bukan soal sensor, bukan soal
  "belum terdaftar".
- **PERBAIKAN.** `MainActivity.kt` diubah menjadi:
  `class MainActivity : FlutterFragmentActivity()` (import
  `io.flutter.embedding.android.FlutterFragmentActivity`), tanpa perubahan
  lain di file itu. **Terverifikasi:** `flutter create --platforms=android .`
  (langkah yang sama dengan workflow) TIDAK mengubah MainActivity.kt yang
  sudah diperbaiki — SHA256 identik sebelum/sesudah
  (`3fee0bbc…`); `AndroidManifest.xml` (`0ee367a7…`) dan
  `android/app/build.gradle.kts` (`a7b612cd…`) juga identik — workflow TIDAK
  menimpa perbaikan ini. Catatan: `flutter create` lokal sempat membuat
  ulang `test/widget_test.dart` (template bawaan, merujuk `MyApp` yang tidak
  ada — file itu TIDAK ada di repo remote, HTTP 404); file itu dihapus
  lokal supaya `flutter analyze` bersih — bukan bagian dari proyek.
- **PESAN MENYESATKAN DIPERBAIKI.** Pesan lama untuk kode
  `no_fragment_activity` / `no_activity` — "Aplikasi sedang tidak aktif
  saat verifikasi. Buka kembali aplikasi lalu coba lagi." — salah: aplikasi
  aktif, yang tidak bisa adalah layar aplikasi menampilkan dialog sidik
  jari. Pesan baru: "Layar aplikasi tidak bisa menampilkan dialog sidik
  jari (pengaturan aplikasi). (Kode: …) Perbarui YaFi ke versi terbaru lalu
  coba lagi." Label diagnostik "aplikasi tidak aktif" diganti "dialog sidik
  jari tidak bisa ditampilkan". Kode mentah tetap ditampilkan di kartu
  Diagnostik; setelah perbaikan ini kode `no_fragment_activity` seharusnya
  tidak muncul lagi.
- **TEST.** 4 test baru v1.2.3 (`test/yafi_v123_test.dart`):
  `no_fragment_activity` → unavailable + kode mentah dibawa; TIDAK ada
  percobaan ke-2 (sia-sia bila lingkungan tidak memungkinkan); `no_activity`
  → unavailable + kode mentah; `authenticate()` (bool) false bila dialog
  tidak bisa ditampilkan. Total suite: **101/101 hijau** (97 lama + 4 baru).
  `flutter analyze`: **0 error**.
- **BUILD APK run #93: completed success** (head `9ff0f286`, 23:31:59–
  23:36:49 UTC 2026-12-09, ±5 menit), artifact `yayasan-finance-apk`
  28.311.801 byte (27,0 MB), aktif. Link:
  https://github.com/takterbatas/yayasan-finance-android/actions/runs/48431356449
- **BELUM TERBUKTI (menunggu user):** sidik jari di perangkat nyata; install
  menimpa v1.2.1/v1.2.2 tanpa uninstall. User diminta: baca sidik jari APK
  dari log run #93 (harus `42:D9:F0:55:…:E7`), install v1.2.3 menimpa tanpa
  uninstall, coba toggle sidik jari di Keamanan.

## ✅ v1.2.2+14 — Perbaikan PIN 5/6 digit, layar kunci besar, sidik jari

- **BUG PIN 5/6 DIGIT DIPERBAIKI (laporan user 2026-12-10).** Layar kunci
  v1.2.1 memverifikasi PIN begitu 4 digit diketik, padahal setup mengizinkan
  4–6 digit — PIN 5/6 digit selalu "PIN salah" di digit ke-4. Kini:
  `PinStore.setPin` menyimpan panjang PIN (`yafi_pin_len_<userId>`,
  `pinLength()`); layar kunci membaca panjang tersimpan, menampilkan titik
  sejumlah itu, dan verifikasi otomatis HANYA saat digit == panjang
  tersimpan. PIN lama tanpa panjang tersimpan: 6 titik + tombol centang "✓"
  kirim manual (aktif bila 4–6 digit diketik); bila berhasil, panjangnya
  disimpan untuk buka berikutnya. Setup/ubah PIN tetap 4–6 digit; semua teks
  konsisten "PIN 4–6 digit". Kunci 5 menit setelah 5x salah + fallback kata
  sandi TIDAK diubah.
- **LAYAR KUNCI DIPERBESAR (permintaan user).** Avatar radius 36→48, inisial
  26→32sp, nama 18→22sp, titik PIN 16→20px (jarak lebih lebar), tombol
  keypad 76×64→88×76, angka keypad 26→32sp, teks error 14→16sp, judul YaFi
  24→28sp. Tetap muat di layar kecil (SingleChildScrollView) dan target
  sentuh ≥48dp.
- **SIDIK JARI — PERBAIKAN AKAR (prioritas tertinggi).** Fakta: sidik jari
  user TERDAFTAR dan berfungsi di aplikasi lain, tapi toggle YaFi di v1.2.1
  gagal dengan snackbar GENERIK "Sidik jari tidak berhasil diverifikasi"
  padahal izin USE_BIOMETRIC sudah ada di manifest v1.2.1. Analisis kode
  `local_auth` 2.3.0 / `local_auth_android` 1.0.56: (1) `authenticate()` dengan
  `biometricOnly: true` memakai BIOMETRIC_STRONG saja — sensor sidik jari
  kelas lemah (Class 2, umum di HP vendor) ditolak, sementara aplikasi lain
  memakai mode longgar; (2) `getAvailableBiometrics()` yang kosong dijadikan
  vonis "belum terdaftar" — padahal daftar itu kosong di sebagian perangkat
  vendor walaupun sidik jari terdaftar; (3) `useErrorDialogs: true` (default)
  menampilkan dialog sistem "ke Pengaturan" yang bila dibatalkan user
  menghasilkan FAILURE generik. Perbaikan v1.2.2: `BiometricAuth` ditulis
  ulang — `isAvailable` hanya `isDeviceSupported + canCheckBiometrics`
  (TANPA gerbang daftar biometrik); `authenticateDetailed()` mengembalikan
  `BioAuthOutcome` (hasil + kode error mentah); percobaan 1 ketat
  (`biometricOnly: true`, `useErrorDialogs: false`), bila gagal/`notEnrolled`
  → percobaan 2 longgar (`biometricOnly: false`: biometrik lemah + kredensial
  perangkat — cara aplikasi lain); SEMUA kode PlatformException dipetakan
  (`NotEnrolled`, `NotAvailable`, `LockedOut`, `PermanentlyLockedOut`,
  `UserCanceled`, `auth_in_progress` → busy, `no_activity` /
  `no_fragment_activity` → unavailable, sisanya failed dengan kode mentah
  dibawa); toggle TIDAK dibatalkan/dimatikan oleh hasil deteksi — percobaan
  yang memutuskan. Layar Keamanan menampilkan **kartu diagnostik**
  (Perangkat mendukung / Bisa cek biometrik / Biometrik terdeteksi /
  Pemeriksaan terakhir + kode) supaya user bisa melaporkan apa yang tertulis
  bila toggle tetap gagal. **Izin di APK terverifikasi:** `flutter create
  --platforms=android .` (langkah yang sama dengan workflow) TIDAK mengubah
  `AndroidManifest.xml` sama sekali (SHA256 identik sebelum/sesudah) — izin
  `USE_BIOMETRIC` + `USE_FINGERPRINT` di manifest repo masuk ke APK.
  Pengujian di perangkat nyata TETAP menunggu user.
- **TEST.** 19 test baru v1.2.2 (PIN 4/5/6 digit buka kunci, PIN salah +
  sisa percobaan, PIN lama kirim manual + panjang tersimpan, biometrik:
  ketat gagal → longgar berhasil, notEnrolled ketat dicoba ulang longgar,
  LockedOut tidak dicoba ulang, kode mentah dibawa, daftar kosong bukan
  vonis). Mock channel `local_auth` ditambahkan — tanpanya `_init` layar
  kunci menggantung di lingkungan test. Total suite: 97/97 hijau.

## ✅ BARU di v1.2.1+13 — Perbaikan layar kunci, visual, halaman & blank
- **BUG LAYAR KUNCI DIPERBAIKI.** v1.2.0: user sudah mengatur PIN tapi buka
  aplikasi tetap muncul form login, karena splash hanya ke layar kunci bila
  sesi masih hidup, dan `logout()` (`prefs.clear()`) menghapus
  `yafi_last_user_id` + `yafi_bio_enabled_*`. Kini: splash (`resolveStartRoute`,
  dapat diuji) mengarahkan ke `/pin-unlock` bila pengguna terakhir punya PIN
  — MESKIPUN tanpa sesi (layar kunci memulihkan sesi lewat `loginAs` setelah
  PIN benar); `logout()` hanya menghapus 6 kunci sesi; handler "Keluar" tidak
  lagi menghapus lastUserId. Alur terverifikasi: login → buat PIN → Keluar →
  tutup → buka → layar kunci → PIN benar → Dashboard tanpa password.
  Nonaktifkan PIN → buka lagi → form login (bukan layar kunci).
- **SIDIK JARI.** `AndroidManifest.xml` kini memuat izin `USE_BIOMETRIC` /
  `USE_FINGERPRINT` (sebelumnya tidak ada — kemungkinan penyebab utama
  verifikasi selalu gagal). `BiometricAuth.authenticateDetailed()` membedakan
  hasil: belum terdaftar di Pengaturan Android → pesan jelas + toggle
  dinonaktifkan; perangkat tidak mendukung; terkunci sementara; dibatalkan;
  gagal. Toggle tidak tampak berhasil bila autentikasi gagal.
- **PERBAIKAN VISUAL (dari screenshot HP user v1.2.0).** Floating label
  `InputDecorationTheme` kini punya latar putih (`floatingLabelStyle` +
  `backgroundColor`) sehingga label tidak lagi tertembus garis border —
  berlaku di semua form/dialog aplikasi. TabBar Master Data dipindah dari
  `AppBar.bottom` ke body dengan warna label eksplisit (putih / putih 70%)
  sehingga teks tab utuh. Tombol bawah dilindungi `SafeArea` + helper
  `scrollBottomPadding()` di semua layar daftar/form (audit seluruh layar);
  FAB Kelola Pengguna terverifikasi sudah aman (Scaffold memposisikannya di
  atas navigation bar). Kartu pengguna memakai layout `Row` + ellipsis
  sehingga email tidak terpotong.
- **ATURAN "HALAMAN SEMUA" (user 2026-12-10).** Semua tampilan berisi
  konten adalah HALAMAN penuh dengan AppBar + tombol kembali, bukan
  dialog/popup. File baru `lib/screens/form_pages.dart`: `TextInputPage`
  (input satu field), `PinSetupPage` (buat/ubah PIN), `AboutPage`,
  `UserFormPage` (tambah/ubah pengguna), `AccountFormPage` (tambah
  rekening), `BudgetFormPage` (tambah anggaran), `TransferPage` (transfer
  internal), `ReconciliationPage` (rekonsiliasi), `DebtFormPage` +
  `DebtPaymentPage` + `DebtDetailPage` (piutang/utang), `ChangeRequestEditPage`
  (ajukan perubahan transaksi). Label di atas field (bukan floating label)
  sehingga kebal terhadap cacat label tertembus border. Dialog yang
  TETAP dialog: konfirmasi singkat Ya/Tidak (`confirmDialog`), pilihan
  format export + dialog progres, `showDatePicker` sistem, dan bottom
  sheet filter (pola yang disetujui user).
- **BUG LAYAR BLANK DARI NOTIFIKASI DIPERBAIKI (laporan user 2026-12-10).**
  Ketuk notifikasi → detail transaksi dengan txId yang sudah tidak ada
  membuat `_tx!` crash saat build → layar abu-abu kosong di mode release.
  Kini `TransactionDetailScreen` menampilkan halaman "Transaksi tidak
  ditemukan" yang rapi (ikon + penjelasan + tombol Kembali). Juga diamankan:
  `user!` → halaman "Sesi Anda berakhir" bila sesi hilang;
  `DateTime.parse(t.date)` → `_safeDate()` (tanggal rusak ditampilkan apa
  adanya, bukan crash). `journalFor()` murni dan tidak bisa throw.
  Catatan: persetujuan hapus oleh admin melakukan reversal (transaksi tetap
  ada, status dibatalkan), bukan hapus fisik — jadi notifikasi lama tetap
  valid; pembersihan notifikasi tidak diperlukan.
- **Test baru** `test/yafi_v121_test.dart` (9 test): 5 kasus
  `resolveStartRoute`, logout mempertahankan PIN/lastUser/biometrik,
  `TextInputPage` mengembalikan nilai + validasi wajib isi, detail txId
  tidak ada → halaman tidak-ditemukan. Total suite: 78 test hijau.
- **Build APK: run #90 SUCCESS** (head 306073d3, 22:07:36 → 22:12:44 UTC
  2026-12-09, ~5 mnt, artifact `yayasan-finance-apk` 28.092.228 byte /
  26,8 MB, aktif) — terverifikasi via GitHub API 2026-12-10 05:03 WIB.
  Sidik jari APK dari log run BELUM dibacakan user (harus
  42:D9:F0:55:2F:AF:9E:E4:60:1D:26:99:2A:38:59:B9:D1:5D:18:23:65:BB:57:14:
  A2:32:65:B5:2E:E1:DD:E7). Overwrite install menimpa versi lama BELUM
  dicoba user.

## ✅ BARU di v1.2.0+12 — Spesifikasi Kebutuhan (REQUIREMENTS_SPEC.md)
Seluruh Spesifikasi Kebutuhan (ditranskrip dari 3 foto catatan user,
`REQUIREMENTS_SPEC.md`) + `DESIGN_STANDARDS.md` (Material Design 3).
- **LOGIN USERNAME (bukan email).** Migrasi DB v4 → v5 (`_migrateToV5`):
  kolom `username` di tabel users; akun demo diberi username `admin`,
  `bendahara`, `ketua`, `auditor` (password tetap sama); pengguna lain
  diturunkan dari bagian depan email (didenda-duplikasi). Login mencari
  user berdasarkan username (`LOWER(username)`, hanya `active = 1`).
  Email lama tetap disimpan sebagai data kontak. Username diatur admin
  di Kelola Pengguna (validasi 3–30 karakter huruf kecil/angka/titik/
  underscore/dash); password kuat min 8 karakter huruf + angka.
- **LAYAR KUNCI (koreksi user 2026-12-09, konsep layar 1).** Bila PIN/
  biometrik sudah diatur, setiap buka aplikasi HANYA tampil layar kunci:
  avatar inisial + nama + peran, titik-titik PIN, keypad angka, tombol
  sidik jari di sel kiri bawah keypad. TIDAK ada form username/password
  di layar ini. Login username + kata sandi hanya saat login pertama
  kali (belum ada sesi/PIN) atau lewat tautan kecil "Masuk dengan kata
  sandi" dari layar kunci. Splash mengarahkan: sesi ada + PIN aktif →
  layar kunci; sesi ada tanpa PIN → Dashboard; tanpa sesi → Login.
  PIN benar / sidik jari cocok → langsung Dashboard. PIN salah 5x →
  kunci sementara 5 menit (keypad nonaktif + hitung mundur) + wajib
  kata sandi; login kata sandi berhasil menghapus kunci. PIN disimpan
  ter-hash di secure storage (`flutter_secure_storage`); sidik jari via
  `local_auth` (biometricOnly) — bila perangkat tidak mendukung, opsi
  disembunyikan dengan penjelasan. PIN/biometrik HANYA lapisan tambahan,
  bukan pengganti sesi/otorisasi.
- **PROFIL & UBAH PASSWORD.** Pengaturan → Profil (ubah nama sendiri;
  username/email read-only), Ubah Password (lama + baru + konfirmasi,
  validasi kekuatan), Keamanan (atur/ubah/nonaktifkan PIN, toggle sidik
  jari). Admin (Super Admin) di Kelola Pengguna: tambah/edit/nonaktifkan
  pengguna, reset password pengguna.
- **FILTER LENGKAP (TxFilter, murni & teruji).** Satu tanggal, rentang
  tanggal, bulan, rentang bulan, tahun, unit, kategori, jenis, pencarian
  teks — semua bisa dikombinasikan (SQL + `matches()` yang sama).
  Total nominal hasil filter tampil di atas daftar. Kartu Pemasukan/
  Pengeluaran di Dashboard bisa diketuk → Rincian dengan filter jenis +
  bulan berjalan. Saldo = saldo awal + pemasukan − pengeluaran (bukan
  hanya jumlah periode tampil) — dihitung lewat `cashFlow` (saldo awal)
  + transaksi periode; tidak berubah di v1.2.0, sudah benar.
- **EXPORT MENGIKUTI FILTER.** Export PDF/Excel/CSV dari Rincian dan
  Laporan memakai filter aktif (bukan seluruh data); judul file & isi
  laporan mencantumkan filter yang dipakai (`TxFilter.label()`).
- **GRAFIK.** Halaman Grafik tersendiri: toggle Batang/Garis (tetap
  terlihat), filter Harian/Mingguan/Bulanan/Tahunan/Rentang di panel
  Filter, donat per kategori, tombol "Lihat Analisis Kategori".
  `aggregateSeries` murni: rentang pendek (≤31 hari) → bucket harian,
  ≤370 hari → bulanan, selebihnya tahunan (sebelumnya rentang jatuh ke
  bucket tahunan — menyesatkan). Pindah Saldo & non-tercatat dikecualikan.
- **ANALISIS KATEGORI (baru).** Daftar kategori pemasukan/pengeluaran:
  nama, total nominal, % terhadap total jenisnya, jumlah transaksi,
  progress bar. Urutkan lewat menu dropdown (lihat "Desain Urutkan").
  Ketuk kategori → Rincian dengan filter kategori itu; ketuk transaksi
  → detail. Export PDF kategori (A4, kop, TTD).
- **PERMINTAAN EDIT/HAPUS KE ADMIN (baru).** BUKAN kembalinya alur
  persetujuan pencatatan: pencatatan baru TETAP langsung Tercatat tanpa
  persetujuan. Bendahara TIDAK bisa langsung edit/hapus transaksi
  tercatat — ia mengajukan PERMINTAAN (alasan wajib; edit: nilai baru
  prefilled) ke Admin. Super Admin menyetujui/menolak di layar
  Permintaan Perubahan (badge jumlah menunggu di drawer). Setujui edit →
  jurnal lama dibalik + transaksi diperbarui di tempat (id/nomor sama,
  validasi saldo unit tanpa transaksi lama); setujui hapus → reversal.
  Semua tercatat di audit log (pengaju, penyetuju/penolak, waktu) +
  notifikasi ke pemohon. Reversal koreksi langsung HANYA Super Admin.
  DB v5: tabel baru `change_requests`; backup formatVersion 4.
- **LOADING & FEEDBACK.** Skeleton saat memuat (Dashboard, Transaksi,
  Laporan, Grafik, Analisis Kategori, Cetak, Permintaan Perubahan);
  snackbar sukses/gagal simpan/edit/ekspor; indikator proses saat
  ekspor berjalan. Notifikasi mencatat transaksi baru, permintaan
  perubahan, dan keputusan admin.
- **KOREKSI 1 — TIDAK ADA Laporan 3 halaman.** Struktur 3 halaman
  berganti v1.1.0 (tab + PageView + Sebelumnya/Berikutnya) DIBATALKAN
  (koreksi user 2026-12-09) dan DIHAPUS. `reports_screen.dart` kini
  HUB: kartu menu Grafik Keuangan, Analisis Kategori, Rincian Transaksi,
  Cetak Laporan — masing-masing layar sendiri. Cetak Laporan tetap ada
  sebagai pratinjau PDF tersendiri (kop, ringkasan, rincian, TTD).
- **KOREKSI 2 — PDF A4 SAJA.** Pilihan kertas F4 dihapus dari semua layar
  dan dari pembuatan PDF (`report_pdf.dart` selalu `PdfPageFormat.a4`).
  Test PDF F4 dihapus; test PDF kini A4 saja.
- **KOREKSI 3 — DESAIN FILTER profesional (konsep layar 4).** Filter
  TIDAK memenuhi halaman — disembunyikan secara default. Halaman utama
  HANYA menampilkan kolom pencarian + tombol "Filter" (badge jumlah
  filter aktif, mis. "Filter • 2 aktif") + tombol "Urutkan". Ketuk Filter
  → bottom sheet berisi SEMUA opsi (jenis, periode, unit, kategori) +
  tombol Reset dan Terapkan Filter (bekerja pada draf — baru diterapkan
  saat Terapkan). Filter aktif tampil sebagai chip kecil yang bisa
  dihapus (✕). Berlaku untuk Rincian Transaksi, Grafik (periode masuk
  panel; toggle Batang/Garis tetap terlihat; baris ringkasan
  "Filter: Bulanan • Des 2026"), dan Analisis Kategori.
- **KOREKSI 4 — DESAIN URUTKAN profesional (konsep layar 6).** Bukan dua
  chip "Terbesar dulu / Terkecil dulu". SATU tombol ikon "⇅ Urutkan" +
  teks kecil status urutan ("Diurutkan: Nominal ↓"); ketuk → menu
  dropdown kecil berjudul "Urutkan berdasarkan" (pilihan aktif
  bertanda centang): "Nominal: Besar → Kecil", "Nominal: Kecil → Besar",
  "Nama: A → Z". Widget bersama `SortMenuButton` di `widgets/common.dart`.
  Pola yang sama di Rincian Transaksi (Tanggal terbaru/terlama, Jumlah
  terbesar/terkecil + teks status di kartu total).
- **KOREKSI 5 — DESAIN PENCARIAN & FILTER (gambar acuan
  `search-filter-design.png`, 3 keadaan).** (A) Normal: kolom pencarian
  paling atas (ikon kaca pembesar + hint "Cari transaksi…"), di bawahnya
  tombol "Filter • n" (badge) + tombol ikon Urutkan, lalu chip filter
  aktif (✕). (B) Mencari: ketik langsung menampilkan hasil (tanpa tombol
  Cari), kolom fokus dengan tombol hapus ✕, "Pencarian terakhir" (riwayat,
  maks 5, tanpa duplikat, tersimpan per layar di SharedPreferences) saat
  kolom kosong, dan jumlah hasil ("4 hasil untuk 'syahriyah'") +
  catatan "Hasil mengikuti filter yang aktif." (C) Filter terbuka:
  bottom sheet (lihat Koreksi 3). Pencarian dan filter saling mengikuti:
  hasil pencarian menghormati filter aktif dan sebaliknya. Berlaku untuk
  Rincian Transaksi (mencari transaksi), Grafik (mencari donat kategori),
  dan Analisis Kategori (mencari daftar kategori).
- **File baru v1.2.0:** `lib/data/pin_store.dart`, `lib/data/tx_export.dart`,
  `lib/data/search_history.dart`,
  `lib/screens/pin_unlock_screen.dart`, `lib/screens/report_chart_screen.dart`,
  `lib/screens/category_analysis_screen.dart`, `lib/screens/print_report_screen.dart`,
  `lib/screens/change_requests_screen.dart`, `test/yafi_v120_test.dart`.
  `REQUIREMENTS_SPEC.md` + `DESIGN_STANDARDS.md` ikut di-push sebagai
  dokumen acuan (gambar konsep `concept-v120.png` hanya di workspace —
  file PNG tidak bisa di-push lewat konektor).
- Verifikasi lokal (Flutter 3.35.7): `flutter analyze` 0 error (120 info
  lint gaya lama yang sudah ada sebelumnya), `flutter test` 69/69 lolos
  (baru `test/yafi_v120_test.dart`: 24 test — TxFilter kombinasi,
  aggregateSeries, ChangeRequest, RecentSearches, validator username/password, PDF A4).
- Build APK: run #88 SUCCESS (head 11ab5321, ~5 mnt, artifact
  `yayasan-finance-apk` 28.066.140 byte / 26,8 MB, aktif) — terverifikasi
  via GitHub API 2026-12-09 10:53 WIB. Sidik jari APK dari log run BELUM
  dibacakan user (harus 42:D9:F0:55:2F:AF:9E:E4:60:1D:26:99:2A:38:59:B9:
  D1:5D:18:23:65:BB:57:14:A2:32:65:B5:2E:E1:DD:E7). Overwrite install
  menimpa versi lama BELUM dicoba user.

## ✅ BARU di v1.1.0+11 — Alur persetujuan DIHAPUS + Laporan disederhanakan + 3 halaman
> **DIBATALKAN di v1.2.0 (koreksi user 2026-12-09):** struktur Laporan 3
> halaman berganti di bawah ini DIHAPUS; Laporan mengikuti
> REQUIREMENTS_SPEC.md (Grafik, Analisis Kategori, Rincian, Cetak Laporan
> sebagai layar sendiri). Pilihan kertas F4 juga dihapus di v1.2.0 (PDF A4 saja).
Koreksi besar user (2026-12-09): aplikasi ini PENCATATAN dana yang SUDAH MASUK
dan SUDAH KELUAR + LAPORAN. Tidak ada persetujuan sama sekali.
- **Transaksi langsung TERCATAT.** Status Draft/Diajukan/Disetujui/Ditolak
  tidak lagi dipakai. Transaksi yang disimpan Bendahara langsung final:
  jurnal double-entry + pergerakan kas diposting SEKALIGUS dalam satu
  transaksi DB (atomik) di `insertTx` / `transferBetweenUnits` /
  `recordReceivablePayment` / `recordPayablePayment` (helper baru
  `_postJournalAndCash`). Layar/menu Persetujuan, badge "menunggu
  persetujuan", tombol Setujui/Tolak, dan semua teks Diajukan/Disetujui
  dihapus dari UI, laporan, PDF, Excel, dan CSV. File
  `lib/screens/approvals_screen.dart` DIHAPUS; route `/approvals` dan
  `/transaction-form-edit` dihapus. `changeStatus`, `_applyStatus`,
  `_syncPaymentLink`, `updateTxDraft`, `deleteTxDraft`, `updateTransfer`,
  `canTransition`, `canApprove`, dan model `Approval` dihapus.
  `summary()` tidak lagi mengembalikan `pending`.
- **Migrasi DB versi 3 → 4 (`_migrateToV4`):** `disetujui` → `tercatat`;
  `draft`/`diajukan` → `tercatat` + jurnal & pergerakan kas DITERAPKAN
  (tanpa validasi saldo unit di migrasi); `ditolak` DIBIARKAN (historis,
  kas tidak pernah bergerak, tidak dihitung di mana pun). Pembayaran
  piutang/utang `diajukan`/`disetujui` → `tercatat`. Skema tabel TIDAK
  berubah (kolom status tetap ada). `importBackup` juga menjalankan
  normalisasi yang sama supaya backup lama (status lama) tetap konsisten.
- **Pembayaran Piutang/Utang langsung Tercatat** saat dibayar (kas bergerak
  saat itu juga). Status piutang/utang (Belum Lunas/Sebagian/Lunas) tetap.
- **Reversal TETAP ADA** untuk koreksi kesalahan input (dengan alasan +
  audit log). Kini hanya berlaku untuk transaksi `tercatat`; bila transaksi
  asal adalah pembayaran piutang/utang, sisa dikembalikan lewat
  `_restorePaymentLink`.
- **Peran disederhanakan:** Bendahara = input + laporan; Ketua = Mengetahui
  (hanya tanda tangan "Mengetahui" di laporan — TIDAK ada tombol/fitur
  persetujuan baru dalam bentuk apa pun); Admin/Super Admin = Master Data +
  pengguna; Auditor tetap read-only. Akun demo tetap 4.
- **Validasi saldo unit TETAP:** pengeluaran ≤ saldo unit, dicek atomik di
  dalam transaksi DB saat pencatatan.
- **Data contoh berubah:** 42 transaksi kini semuanya `tercatat` (2 transaksi
  Juni yang dulu menunggu persetujuan ikut tercatat + jurnal + saldo).
  Total baru: pemasukan Rp 247.250.000, pengeluaran Rp 191.720.000, saldo
  Rp 55.530.000 (BRI 31.200.000, BNI 20.000.000, Kas 4.330.000).
- **LAPORAN DISEDERHANAKAN — hanya 3 hal, urutan Grafik → Kesimpulan →
  Rincian.** Neraca, Trial Balance, Arus Kas, Buku Besar, dan donat
  Realisasi Anggaran DIHAPUS dari layar Laporan, PDF, Excel, dan CSV.
  Metode `balanceSheet`, `ledgerLines`, `trialBalance` dihapus dari
  database + repository; `cashFlow` dipertahankan HANYA untuk saldo awal
  periode di Rincian. Kop, TTD (Ketua "Mengetahui", Bendahara), periode
  Bulanan/Semester/Tahunan, dan pilihan kertas A4/F4 TETAP (F4 dihapus di v1.2.0: PDF A4 saja). Excel kini 2
  sheet: Kesimpulan + Rincian (debet/kredit/saldo berjalan).
- **LAPORAN JADI 3 HALAMAN BERGANTI (tanpa scroll panjang) — DIBATALKAN di
  v1.2.0 (lihat bagian v1.2.0 di atas).** Layar Laporan bukan lagi satu `SingleChildScrollView` panjang, melainkan tab di atas
  (1. Grafik, 2. Kesimpulan, 3. Rincian) + `PageView` (bisa swipe) + tombol
  Sebelumnya/Berikutnya + indikator titik di bawah. Tiap halaman hanya satu
  bagian; yang boleh scroll internal hanyalah daftar (Rincian Transaksi,
  dan daftar kategori/unit bila sangat panjang). Donat kategori di halaman
  Grafik berdampingan dalam mode ringkas (`CategoryDonutWidget compact`).
  Pilihan kertas A4/F4 pindah ke dialog saat Export PDF (tidak lagi
  memakan tempat di header). Export PDF/Excel/CSV pindah ke menu di AppBar.
  Data dimuat sekali dan di-cache (pindah halaman tidak memuat ulang).
- **Dashboard & Pengaturan diringkas juga:** kartu "Saldo per Unit" di
  Dashboard menjadi `ExpansionTile` (dilipat, total global tetap terlihat);
  menu Pengaturan dikelompokkan (Akun & Peran / Kelola Yayasan / Aplikasi).
- **Nama aplikasi YaFi — hasil penyelidikan:** label repo SUDAH "YaFi" sejak
  v1.0.7 — `AndroidManifest.xml` di repo (`android:label="YaFi"`), judul
  `MaterialApp`, splash, login, drawer, dan PDF semuanya sudah YaFi, dan
  string "Yayasan Finansial" TIDAK ADA di repo. Workflow menjalankan
  `flutter create --platforms=android .` TANPA `--overwrite`, dan Flutter
  tanpa flag itu TIDAK menimpa file yang sudah ada — jadi workflow BUKAN
  penyebabnya. Penyebab paling mungkin: HP user masih menjalankan APK lama
  (overwrite belum pernah terbukti berhasil) atau cache launcher. TIDAK ada
  tempelan workflow yang diperlukan. Solusi: install APK v1.1.0 ini
  (backup dulu bila install menolak menimpa), nama akan menjadi YaFi.
- **Audit Standar Desain (DESIGN_STANDARDS.md, Material Design 3) — v1.1.0:**
  layar Laporan, Dashboard, Pengaturan, Form Transaksi, Login, dan widget
  umum diaudit terhadap checklist §10 dan diperbaiki: (a) tipografi — tidak
  ada teks UI di bawah 12 sp (label sumbu grafik 10 sp dan keterangan 11 sp
  dinaikkan), teks isi 13 sp → 14 sp (Body Medium) di layar v1.1.0;
  (b) target sentuh ≥48 dp — indikator titik halaman Laporan (dulu 8×8)
  kini 48×48, tombol Sebelumnya/Berikutnya & "Lihat" 48 dp, segmen tab
  48 dp (ikon cek dihapus supaya label "2. Kesimpulan" muat), tab jenis
  form 46→48 dp, baris akun demo di login 48 dp, tombol aksi empty state
  & "Pilih File" & "Pulihkan/Hapus Data Contoh" 48 dp; (c) bottom
  navigation 80 dp (Material 3 NavigationBar) dengan item memenuhi tinggi
  bar; (d) keyboard — field form & login memakai textInputAction Next/Done
  (jumlah: Done + tutup keyboard), text field ~56 dp (padding vertikal
  tema 13→16), judul AppBar 22 sp (Title Large); (e) error state Laporan
  & Dashboard kini punya tombol "Coba lagi". Pengecualian yang dicatat:
  tombol dialog sekunder (Batal/Tutup) tetap mengikuti M3 (visual 40 dp,
  target sentuh 48 dp via tap-target padding); PDF dikecualikan dari lantai
  12 sp (dokumen cetak, bukan layar); dark mode belum didukung (tema terang
  tetap). Rotasi: state form dipertahankan otomatis oleh Flutter (tidak ada
  penanganan khusus yang diperlukan). Ditemukan & diperbaiki juga saat
  audit: teks Anggaran masih "pengeluaran DISETUJUI" (query-nya sudah
  benar memakai `tercatat`) → diubah ke "TERCATAT".
- Verifikasi lokal (Flutter 3.35.7): `flutter analyze` 0 error (0 warning,
  71 info lint gaya lama yang sudah ada sebelumnya), `flutter test` 45/45
  lolos (grup test `canTransition` diganti test status Tercatat; test PDF
  40 transaksi A4 & F4 tetap hijau dengan format baru).

## ✅ BARU di v1.0.9+10 — Form transaksi disederhanakan + saldo per Unit
Alur input Bendahara (persis permintaan user): Tambah Transaksi → pilih jenis
Pemasukan / Pengeluaran / Pindah Saldo → tanggal → Unit → Kategori → Keterangan
(opsional) → Jumlah → Bukti (opsional) → Simpan.
- **Pilihan Kas/Bank DIHAPUS dari form.** Bendahara tidak lagi ditanya rekening.
  Transaksi baru otomatis memakai satu rekening default di belakang layar
  (`AppDb.defaultAccount`: diutamakan rekening aktif tipe kas bernama
  "Kas Tunai", bila tidak ada, rekening aktif pertama menurut nama; error jelas
  bila tidak ada rekening aktif). **Skema database TIDAK berubah** dan tabel
  rekening TIDAK dihapus — Rekonsiliasi kas/bank tetap ada untuk admin, dan
  transfer antar rekening tetap ada di layar Kas & Bank.
  Field Nama Donatur/Penerima dan Metode Pembayaran juga dihapus dari form
  (metode default "Tunai", party null) — yang dicatat hanya keterangan bebas.
- **Saldo PER UNIT.** Dihitung dari transaksi Disetujui per unit (pemasukan −
  pengeluaran). Tampil di Dashboard (kartu "Saldo per Unit" + Saldo Global
  Yayasan) dan di Laporan Kesimpulan (rincian saldo per unit). Saldo global =
  jumlah saldo semua unit + saldo awal rekening, dan SAMA dengan saldo di
  `summary()`/Neraca (identitas: saldo rekening = saldo awal + arus transaksi
  disetujui) — Dashboard, Laporan, dan Neraca konsisten dari data yang sama.
  Unit Master Data bersaldo 0 tetap tampil; unit lama dari data contoh ikut
  tampil supaya totalnya = saldo global. (v1.1.0: hitungan memakai transaksi
  Tercatat, bukan lagi Disetujui.)
- **Pindah Saldo = pindah antar UNIT** (bukan antar rekening): pilih Unit Asal →
  Unit Tujuan → jumlah → simpan. Saldo global tidak berubah; unit asal
  berkurang, unit tujuan bertambah. (v1.1.0: langsung Tercatat, tidak butuh
  persetujuan Ketua lagi.)
  **Dipilih 2 transaksi berpasangan** (bukan 1 transaksi dengan kolom unit
  asal/tujuan) karena: (1) TANPA mengubah skema database — `Tx` hanya punya
  satu kolom `unit`; (2) jurnal yang sudah ada langsung konsisten — tiap kaki
  memposting jurnalnya sendiri lewat `journalFor` (keluar: Beban Pindah Saldo
  / Kas; masuk: Kas / Pendapatan Pindah Saldo), keduanya seimbang; (3) alur
  persetujuan yang sama berlaku untuk kedua kaki secara atomik. Kedua kaki
  diikat kode pasangan di deskripsi, mis. `[PS-2026-0001] Pindah saldo:
  MTs Al-Ihsan → MA Al-Ihsan` (helper murni di `models.dart`:
  `isInternalTransfer`, `transferPairCode`, `transferPairCodeOf`,
  `transferPairUnitsOf`). Persetujuan/penolakan/pengajuan/ubah/hapus/reversal
  pasangan bersifat atomik (kedua kaki bersamaan).
  Konsekuensi yang disadari: kedua kaki DIKECUALIKAN dari total
  pemasukan/pengeluaran, grafik, kesimpulan per kategori, dan arus kas (bukan
  uang masuk/keluar yayasan), tapi TETAP dihitung di saldo per unit dan tetap
  muncul di rincian debet/kredit.
- **Validasi saldo unit (tanpa pengecualian, semua peran):** pengeluaran tidak
  boleh melebihi saldo unit. Dicek atomik di dalam transaksi DB di `insertTx`,
  `transferBetweenUnits`, dan `recordPayablePayment` (v1.1.0:
  `updateTxDraft`, `_applyStatus`, dan `updateTransfer` sudah dihapus bersama
  alur persetujuan/draft). Pesan error menyebut saldo tersedia vs dibutuhkan.
  Sisa saldo unit ditampilkan live di form saat unit dipilih. Reversal
  DIKECUALIKAN (koreksi harus tetap bisa dilakukan walau saldo sementara
  tidak cukup).
- **Dialog bayar Piutang/Utang** juga tidak lagi menanyakan rekening (pakai
  rekening default; `recordReceivablePayment`/`recordPayablePayment` menerima
  accountId kosong).
- Verifikasi lokal: `flutter analyze` 0 error, `flutter test` 47/47 lolos
  (termasuk test baru `test/unit_balances_test.dart`: agregasi saldo per unit,
  unit 0 tetap tampil, unit lama ikut, transfer & reversal, parser kode pasangan).

## ✅ BARU di v1.0.8+9 — Redesign Visual (referensi aplikasi keuangan profesional)
User mengeluh tampilan v1.0.7 "asal jadi, jelek, tidak layak" ditunjukkan ke
Pimpinan (screenshot layar Laporan: chip meluber, label Periode menabrak border,
grafik hanya teks "Belum ada data", periode default Juni 2025, FAB menutupi isi).
Redesign mengikuti 5 referensi aplikasi keuangan profesional (FinancialMaster,
Dribbble dashboard/statistic, Ryan Sael overview, dark/light statistics):
- **Chip periode & ukuran kertas tidak lagi meluber**: chip periode jadi Wrap
  (semua terlihat), ukuran kertas jadi segmen lebar penuh (A4/F4).
- **Kartu Periode dirapikan**: dropdown dalam kotak ber-border sendiri (tanpa
  labelText yang menabrak garis), pemilih Bulan + Tahun (Bulanan), Semester +
  Tahun, atau Tahun; teks duplikat "Periode: ..." dihapus.
- **Periode default = bulan berjalan** (bukan Juni 2025 hardcode); bila periode
  kosong tapi ada data di bulan lain, tampil banner saran "Data terakhir: ..."
  dengan tombol lompat ke bulan tersebut. Helper murni baru: `latestDataMonth`,
  `countByCategory` (di `report_pdf.dart`, diuji).
- **Empty state dirancang** (ikon + judul + penjelasan + tombol aksi) di grafik,
  donat kategori, dan rincian — bukan teks polos.
- **Hierarki visual ala referensi**: kartu KPI Pemasukan (teal) / Pengeluaran
  (merah) / Saldo navy penuh dengan angka BESAR di bagian Kesimpulan; grafik
  batang kini bersumbu Y berlabel nilai ringkas (Rp 47 jt); donat kategori +
  legenda dengan jumlah transaksi & progress bar; baris "Per Kategori" dengan
  progress bar; rincian transaksi sebagai tile berikon (panah masuk/keluar) +
  debet/kredit + saldo.
- **FAB tidak lagi menutupi konten**: padding bawah 112px di layar Laporan,
  Dashboard, dan Pengaturan (Transaksi sudah 96px sejak v1.0.1).
- **Dashboard**: grafik 6 bulan terakhir s.d. bulan berjalan di tahun berjalan
  (bukan Jan–Jun 2025 hardcode), kartu ringkasan berlatar tint + angka lebih besar.
- Tidak ada perubahan skema database; semua fitur v1.0.7 tetap berfungsi.

## ✅ BARU di v1.0.7+8 — Penyesuaian Yayasan Darul Fiqhi Abadi + Master Data + Laporan resmi + rename YaFi
- **Nama aplikasi menjadi "YaFi"** (ejaan tepat: Y besar, F besar): label launcher
  Android, judul Splash/Login/Dashboard, teks Pengaturan, dan judul MaterialApp.
  **Package TIDAK berubah** (`id.takterbatas.yayasanfinance`) dan namespace tidak
  berubah, supaya update tetap bisa menimpa versi lama.
- **Logo aplikasi YaFi BELUM diganti** — logo v1 (Y emas di navy + koin) dan v2
  (YF gradasi) ditolak user ("jelek", "kurang elegan"); v3 dibuat dua variasi
  (emblem lingkaran emas dan flat geometris) dan **menunggu pilihan user**.
  Sampai user memilih, layar aplikasi masih memakai logo yayasan. Logo yayasan
  (assets/logo.png) TETAP hanya untuk kop PDF, bukan ikon aplikasi.
- **Yayasan Darul Fiqhi Abadi** (bukan lagi contoh "Yayasan Pendidikan
  Al-Muttaqin"): nama + alamat (Dusun Ngepung, Desa Rejosari, Kecamatan Deket,
  Kabupaten Lamongan, Kode Pos 62991) + Telp (0322) 317328 menjadi default di
  Profil Yayasan (Pengaturan → Profil Yayasan, tetap bisa diubah admin) dan
  tampil di kop PDF. Migrasi otomatis mengubah data lama (DB v2 → v3).
- **Master Data** (menu baru, akses Super Admin & Ketua; Bendahara/Auditor hanya
  lihat): Kategori Pemasukan, Kategori Pengeluaran, Unit/Lembaga (10 lembaga:
  Pondok Pesantren Putra/Putri, Kesslog, Litbang, Kesehatan, Pembangunan,
  Lazisda, MTs Al-Ihsan, MA Al-Ihsan, MADIN), Rekening Kas & Bank — tambah /
  ubah nama / nonaktifkan. Tabel baru `master_categories`, `master_units`
  (migrasi v2 → v3, CREATE TABLE IF NOT EXISTS, data lama aman).
- **Form Tambah Transaksi** mengambil kategori & unit dari Master Data dengan
  auto-suggest (Autocomplete); fallback ke daftar lama bila master data kosong.
  Kategori pemasukan mencakup "Syahriyah" / "Pembayaran Santri" sebagai kategori
  AGREGAT (setoran lump-sum dari aplikasi Syahriyah, mis. Rp 5.000.000 sekaligus)
  — **TIDAK ada fitur Pembayaran Santri dan TIDAK ada pemecahan otomatis
  Rp 600.000**: Syahriyah ditangani aplikasi lain; aplikasi ini KHUSUS pelaporan
  dana masuk/keluar seluruh yayasan. Bendahara hanya input nominal + unit +
  kategori + tanggal + keterangan.
- **Akun demo Super Admin** ditambahkan: `admin@yayasan.or.id` / `admin123`
  ("Administrator") — sebelumnya tidak ada yang bisa login sebagai Super Admin,
  padahal hanya Super Admin yang bisa kelola pengguna & master data.
- **Laporan resmi (PDF + layar) dengan urutan cara Pimpinan membaca:
  1) Grafik, 2) Kesimpulan, 3) Rincian** — Kop berlogo di tiap halaman,
  grafik batang Pemasukan vs Pengeluaran per bulan + donat per kategori (top 5
  + "Lainnya"), kesimpulan per kategori (nominal + %), kalimat kesimpulan
  otomatis, rincian transaksi (Debet/Kredit/Saldo berjalan), lalu Neraca,
  Trial Balance, Arus Kas, dan Tanda Tangan (Bendahara Umum + Ketua Yayasan).
- **Periode Semester** ditambahkan (Semester 1: Jan–Jun, Semester 2: Jul–Des,
  dengan pilihan tahun) di samping Bulanan/Tahunan/Kustom. Semester & tahunan
  memakai struktur laporan yang sama dan ikut Export PDF/Excel/CSV dengan judul
  periode yang sesuai ("Laporan Keuangan Semester 1 2026", dst.).
- **Ukuran kertas PDF bisa dipilih** di layar Laporan: A4 (210×297 mm, default)
  atau F4/Folio (210×330 mm). Margin dan tabel rincian muat rapi di keduanya.
- **Kualitas tata letak PDF diuji halaman per halaman** (40 transaksi, A4 5
  halaman & F4 4 halaman, diperiksa visual): judul bagian tidak yatim, tabel
  rincian terpotong rapi dengan baris judul + header kolom berulang di tiap
  halaman, kop + nomor halaman konsisten, blok tanda tangan pindah utuh
  (tidak terbelah), grafik/kesimpulan tidak terpotong. Perbaikan yang sempat
  ditemukan saat pengujian: (a) `pw.Container` TERNYATA masih bisa terpotong
  karena `StatelessWidget` memakai mixin `SpanningWidget` — diganti widget
  `_KeepTogether` khusus (extends `pw.Widget` langsung, tanpa SpanningWidget);
  (b) karakter — • − … tidak bisa digambar font Helvetica bawaan paket pdf
  (hilang saat render) — diganti `-`, `|`, `...`; (c) lebar kolom rincian
  disesuaikan supaya tanggal/nomor/nilai tidak terpotong dua baris.
- **Peran Sekretaris masih BELUM didefinisikan user** — tidak ditambahkan.
- **Versi naik ke 1.0.7+8** — tampil di Drawer, Beranda, Login, Pengaturan.
- **JUJUR: overwrite tetap belum terbukti** — user akan mencoba install v1.0.7
  menimpa versi terpasang tanpa uninstall. Jangan klaim terbukti sebelum uji HP
  itu (sidik jari APK harus sama dengan kunci tetap `42:D9:F0:55:...:E7`).

## ✅ v1.0.6+7 — Laporan Arus Kas formal (Phase 6 offline selesai)
- **Laporan Arus Kas** (Laporan → Laporan Lanjutan → Arus Kas): saldo awal
  kas & bank, arus kas dari aktivitas **Operasi** (masuk: SPP, Donasi, Infaq,
  Hibah, Lainnya; keluar: Gaji & Honorarium, Operasional, Pendidikan,
  Pembangunan, Lainnya), **Investasi** (pembelian/penjualan aset/peralatan),
  **Pendanaan** (pinjaman/hibah modal), kenaikan (penurunan) kas bersih, dan
  saldo akhir. Semua dihitung dari transaksi **Disetujui** pada periode yang
  dipilih (Bulanan/Tahunan/Kustom, sama seperti laporan lain).
- **Klasifikasi per kategori** (contains, tak peduli huruf besar/kecil):
  didahulukan Pendanaan (Pinjaman / Hibah Modal) lalu Investasi (Aset /
  Peralatan / Investasi), sisanya Operasi. Pembayaran piutang/utang TIDAK
  dihitung ganda — pembayarannya sudah menjadi transaksi dan masuk lewat
  situ. Transfer internal tidak mengubah total kas.
- **Rekonsiliasi mandiri:** saldo awal dihitung dari saldo awal rekening +
  arus bersih transaksi disetujui SEBELUM periode (bukan dari saldo akhir),
  sehingga saldo akhir harus = saldo awal + arus bersih periode. Selisih
  ditampilkan; peringatan bila tidak cocok (seharusnya tidak pernah terjadi).
- **Export:** Arus Kas ikut masuk ke Export PDF (bagian baru), Export Excel
  (sheet baru "Arus Kas"), dan CSV (bagian baru).
- **Tidak ada perubahan database** — tidak ada tabel/migrasi baru di v1.0.6.
- **Versi naik ke 1.0.6+7** — tampil di Drawer, Beranda, Login, Pengaturan.
- **JUJUR: v1.0.6 ini sekaligus uji bukti overwrite pertama** — user akan
  mencoba install menimpa v1.0.5 tanpa uninstall. Jangan klaim overwrite
  terbukti sebelum uji HP itu (sidik jari APK v1.0.5 sudah terbukti sama
  dengan kunci tetap di log run #68, tetapi update yang berhasil menimpa
  belum pernah terjadi).

## ⚠️ v1.0.5+6 — Perbaikan signing supaya update bisa menimpa, TIDAK ada fitur baru
- **BUKTI PASTI (log run #52):** sidik jari keystore tetap di runner =
  `42:D9:F0:55:...:E7`, TAPI sidik jari APK hasil build =
  `60aaede283cb7dac1324dfcb4b901f25df8dc9a9fc80a5e871389febed0ebc85`. BERBEDA.
  Jadi Gradle TIDAK memakai `~/.android/debug.keystore` hasil decode — ia membuat
  kunci debug baru sendiri di tiap runner. Mekanisme "taruh di ~/.android dan
  harapkan AGP memakainya" TERBUKTI gagal. Itu sebabnya 1.0.3 tidak bisa menimpa
  1.0.2 dan 1.0.4 tidak bisa menimpa 1.0.3.
- **Perbaikan:** `android/app/build.gradle.kts` kini memakai signing config
  EKSPLISIT (`fixed`) yang membaca `android/key.properties` bila file itu ada;
  bila tidak ada, fallback ke signing debug supaya build tidak pernah gagal
  karena signing. Workflow menambah satu step setelah decode keystore yang
  membuat `android/key.properties` (storeFile = kunci tetap di
  `~/.android/debug.keystore`, storePassword/keyPassword = `android`,
  keyAlias = `androiddebugkey`). Kunci `42:D9...` tetap dipakai; file
  `android/debug.keystore.b64` TIDAK diubah. Step fingerprint apksigner tetap ada.
- **Versi naik ke 1.0.5+6** — tampil di Drawer, Beranda, Login, Pengaturan. Satu-satunya perubahan dari v1.0.4+5 adalah nomor versi + signing.
- **Uji bukti:** setelah workflow baru ditempel dan build dijalankan
  (workflow_dispatch), periksa log step fingerprint — SIDIK JARI APK HARUS
  SAMA PERSIS dengan `42:D9:F0:55:...:E7`. Kalau masih beda, perbaikan ini pun
  gagal dan harus dilaporkan apa adanya.
- **JUJUR — v1.0.5 TETAP tidak bisa menimpa 1.0.3 yang terpasang di HP user,**
  karena 1.0.3 ditandatangani kunci acak yang sudah hilang. Butuh satu kali
  uninstall terakhir, install v1.0.5, dan BARU setelah itu update bisa menimpa.

## ⚠️ v1.0.4+5 — HANYA uji bukti update tanpa uninstall, TIDAK ada fitur baru
- **Versi naik ke 1.0.4+5** — tampil di Drawer, Beranda, Login, Pengaturan. Satu-satunya perubahan dari v1.0.3+4 adalah nomor versi.
- **FAKTA: update v1.0.2 → v1.0.3 GAGAL menimpa** padahal user menginstal 1.0.2 dari run Build APK #24 (build kunci-tetap pertama), dan keystore maupun workflow tidak berubah antara run #24 dan #44. Penyebabnya BELUM diketahui — jangan klaim mekanisme kunci-tetap bekerja sebelum ada satu update yang berhasil menimpa.
- **Uji bukti:** install APK v1.0.4 ini di atas v1.0.3 tanpa uninstall. HASIL: GAGAL juga menimpa (2026-12-08). Penyebabnya lalu terbukti dari log run #52: APK ditandatangani kunci acak `60aaede2...`, bukan kunci tetap `42:D9...`. Lihat bagian v1.0.5 di atas.

## ✅ BARU di v1.0.3+4 — Phase 5 Manajemen + Phase 6 Laporan (offline)
- **Piutang** (layar baru, drawer → Piutang): tambah piutang (SPP / Donasi
  dijanjikan / Infaq / Lainnya, unit, jumlah, jatuh tempo), bayar sebagian
  (tanggal, jumlah, metode, rekening tujuan). Sisa berkurang, status otomatis
  Belum Lunas / Sebagian / Lunas / Jatuh Tempo. Pembayaran piutang dibuat
  sebagai transaksi pemasukan **Diajukan** — kas baru masuk saat Ketua
  menyetujui; bila ditolak, sisa piutang dikembalikan. Piutang yang belum
  dibayar TIDAK dihitung sebagai kas/saldo.
- **Utang** (layar baru, drawer → Utang): sama untuk tagihan vendor/biaya
  operasional (Listrik & Air / Pengadaan / Operasional / Gaji / Lainnya).
  Pembayaran utang dibuat sebagai transaksi pengeluaran **Diajukan**; kas
  baru keluar saat disetujui; bila ditolak, sisa utang dikembalikan.
  Utang belum dibayar TIDAK dihitung sebagai pengeluaran kas.
- **Rekonsiliasi Kas & Bank** (Kas & Bank → tombol Rekonsiliasi per rekening):
  input saldo nyata, tampilkan saldo aplikasi vs nyata vs selisih, simpan
  hasil + audit log. **TIDAK ada penyesuaian saldo diam-diam** — selisih
  hanya dicatat; perbaikan saldo hanya lewat transaksi koreksi yang disetujui.
- **Dashboard**: kartu "Piutang Rp X • Utang Rp Y" (total sisa) + badge
  pengingat jatuh tempo ≤7 hari bila ada.
- **Neraca** (Laporan → Laporan Lanjutan): Aset (Kas & Bank + sisa Piutang)
  = Kewajiban (sisa Utang) + Aset Neto (dihitung). Semua dari DB.
- **Buku Besar** (Laporan → Laporan Lanjutan): jurnal disetujui per akun
  dengan saldo berjalan.
- **Trial Balance** (Laporan → Laporan Lanjutan): debit/kredit per akun,
  total debit = total kredit, peringatan bila tidak seimbang.
- **Export PDF nyata** (paket `pdf` 3.11.1 — dipin eksak, karena 3.13.x
  butuh Dart ≥3.12 dan tidak cocok dengan Flutter 3.35.7/Dart 3.9): kop
  yayasan, periode, ringkasan, neraca, trial balance. **Export Excel nyata**
  (paket `excel` 4.0.6): sheet Ringkasan, Neraca, Trial Balance, Transaksi.
  Keduanya file nyata yang disimpan/dibagikan dari HP; CSV tetap ada.
  **Belum terverifikasi live**: PDF/Excel baru diuji lewat build GitHub
  Actions + uji HP user (seperti fitur-fitur sebelumnya).
- **Database v1 → v2 (migrasi aman)**: tabel baru `receivables`,
  `receivable_payments`, `payables`, `payable_payments`, `reconciliations`
  dibuat dengan `CREATE TABLE IF NOT EXISTS` di `onUpgrade`; data lama
  (transaksi, saldo) tidak disentuh. Seed: 3 piutang + 2 utang contoh
  (konsisten, tidak mengubah total Dashboard — piutang/utang bukan kas).
  Backup JSON naik ke formatVersion 2 (mencakup 5 tabel baru).
- **Versi naik ke 1.0.3+4** — tampil di Drawer, Beranda, Login, Pengaturan.
- **JUJUR: update v1.0.2 → v1.0.3 seharusnya menimpa tanpa uninstall**
  karena kunci debug tetap sudah dipakai sejak v1.0.2 — tetapi ini
  **belum terbukti** sampai user mencoba install v1.0.3 di atas v1.0.2
  yang terpasang. Jangan klaim terbukti sebelum uji HP itu.

## ✅ BARU di v1.0.2+3 — satu tujuan: update bisa menimpa tanpa uninstall
- **Kunci debug TETAP** — keystore debug standar Android (alias
  `androiddebugkey`, RSA 2048, berlaku sampai 2054) disimpan sebagai teks
  base64 di `android/debug.keystore.b64` dan di-decode oleh workflow ke
  `~/.android/debug.keystore` SEBELUM build. Semua build mulai v1.0.2
  memakai tanda tangan yang sama, jadi v1.0.2 → v1.0.3 dst. bisa menimpa
  langsung tanpa uninstall.
  - Fingerprint SHA256 sertifikat:
    `42:D9:F0:55:2F:AF:9E:E4:60:1D:26:99:2A:38:59:B9:D1:5D:18:23:65:BB:57:14:A2:32:65:B5:2E:E1:DD:E7`
  - SHA256 file keystore (terverifikasi hasil decode sama persis):
    `6ced18eb68d1d367a8f7a2ec0f76468f6e1d895487948ea9b104a8da5507cffe`
- **Gradle TIDAK diubah** — `android/app/build.gradle.kts` dibiarkan persis
  seperti v1.0.1 (`signingConfig = signingConfigs.getByName("debug")`).
  Pelajaran dari Berkas Siswa: logika keystore di `build.gradle.kts`
  membuat build gagal 4 kali (#11–13, #16); di sini hanya keystore-nya
  yang diganti, bukan logika Gradle.
- **JUJUR: v1.0.2 MASIH butuh satu kali uninstall.** Kunci debug
  v1.0.0/v1.0.1 dibuat baru tiap runner GitHub dan sudah hilang selamanya
  — tidak ada cara membuat v1.0.2 menimpa v1.0.0/v1.0.1. Yang diperbaiki
  adalah mulai v1.0.2 ke depan. Urutan aman: Backup di v1.0.1 →
  uninstall → install v1.0.2 → Pulihkan Data → cek Dashboard.
  Backup BUKAN solusi update — solusi update-nya adalah kunci tetap ini.
- **Workflow baru (lokal, BELUM di repo)** — step decode keystore
  ditambahkan di `.github/workflows/build-apk.yml` LOKAL, tepat setelah
  checkout. File workflow TIDAK bisa di-push lewat konektor (403 izin
  Workflow, sudah terbukti 2x) — harus ditempel manual via web oleh user.
  **Build Actions v1.0.2 baru jalan setelah workflow baru itu masuk.**
  Jangan klaim build v1.0.2 hijau sebelum ada run-nya.
- **Versi naik ke 1.0.2+3** — tampil di Drawer, Beranda, Login, Pengaturan,
  dan dialog Tentang Aplikasi (v1.0.2, build 3). Tidak ada perubahan
  fitur lain di v1.0.2.

## ✅ BARU di v1.0.1+2 (perbaikan dari screenshot HP user v1.0.0)
- **Filter Transaksi tidak lagi overflow** — baris 3 ChoiceChip + dropdown
  unit dibungkus `SingleChildScrollView` horizontal; semua chip dan dropdown
  terlihat penuh di layar sempit.
- **FAB tidak lagi menutupi item terakhir** — `ListView` daftar transaksi
  punya padding bawah 96px.
- **FAB pindah ke TENGAH bawah** — `FloatingActionButtonLocation.centerDocked`
  + `BottomAppBar` ber-notch (`CircularNotchedRectangle`, notchMargin 6),
  FAB lingkaran navy dengan ikon + putih, menonjol ke atas. Navigasi tetap
  4 item (Beranda, Transaksi di kiri; Laporan, Pengaturan di kanan FAB).
  Ketuk + membuka Tambah Transaksi dari semua tab; Auditor (read-only)
  tidak melihat FAB dan tidak ada notch. Halaman Transaksi standalone
  (dari Dashboard "Lihat Semua") memakai FAB lingkaran tengah bawah juga.
- **Laporan periode sudah nyambung** — donat Realisasi Anggaran + Anggaran /
  Realisasi / Sisa mengikuti periode yang dipilih: Bulanan = anggaran
  tahunan/12 vs pengeluaran disetujui bulan itu; Tahunan = anggaran penuh
  vs pengeluaran disetujui tahun itu. Ada label jelas
  ("Realisasi Anggaran — Januari 2025" / "— Tahun 2025"). Export CSV juga
  mengikuti periode yang dipilih. Tidak ada angka hardcode.
  - Catatan jujur: donat Januari 2025 menampilkan **~150%** + peringatan
    ≥ 90% karena pengeluaran bulanan data contoh (Rp 37.494.000) lebih
    besar dari 1/12 anggaran tahunan (Rp 25.000.000). Juni menampilkan
    7,8%, Tahunan 63%. Itu hasil hitung yang benar, bukan bug rumus.
- **Lampiran di Detail Transaksi** — hanya nama file, 1 baris, ellipsis,
  tanpa path mentah `/data/user/0/...`. Tombol Lihat tetap berfungsi.
- **Backup & Pulihkan Data (BARU)** — Pengaturan → Backup Data mengekspor
  semua data (transaksi, jurnal, kas/bank, anggaran, persetujuan, audit
  log, notifikasi) ke satu file JSON lewat pemilih file sistem (fallback:
  share sheet); Pulihkan Data memilih file JSON itu, memvalidasi
  (`app == 'yayasan-finance'`), MENGGANTI semua data saat ini (dengan
  konfirmasi), lalu menghitung ulang saldo dari transaksi. Akun pengguna
  tidak ikut dibackup (berisi hash password; akun demo sudah ada di
  instalasi baru). Cara pakai ada di README ("Backup dulu").
- **Versi naik ke 1.0.1+2** — tampil di Drawer, Beranda, Login, Pengaturan,
  dan dialog Tentang Aplikasi (v1.0.1, build 2) agar bisa dibedakan dari
  v1.0.0.

## ✅ SELESAI (di kode, di workspace)
- Splash, Login (akun demo tampil di layar), Dashboard, Transaksi,
  Tambah Transaksi, Laporan, Pengaturan, Drawer + versi v1.0.1 — sesuai mockup.
- SQLite: 13 tabel (users, transactions, journal_entries, journal_lines,
  cash_bank_accounts, chart_of_accounts, budgets, approvals, attachments,
  notifications, audit_logs, organizations, organizational_units).
- Saldo/total/grafik/laporan dihitung dari data transaksi nyata (query SQLite).
- Approval workflow: Draft → Diajukan → Disetujui/Ditolak + pemisahan tugas
  + reversal untuk transaksi yang sudah disetujui.
- Double-entry seimbang + test otomatis (`test/accounting_test.dart`:
  jurnal seimbang, transisi status, anggaran, format rupiah).
- Kas & Bank (5 rekening) + transfer internal (bukan pemasukan/pengeluaran).
- Anggaran + realisasi + peringatan ≥ 90%.
- Audit log append-only + notifikasi in-app.
- Export CSV nyata (disimpan/dibagikan sebagai file).
- Lampiran bukti (pilih file lokal + tombol Lihat).
- Workflow GitHub Actions: `flutter create --platforms=android .`, tanpa
  `flutter analyze`, actions v5/v4 terbaru, artifact `yayasan-finance-apk`,
  cache Gradle + retry build 3x.
- Dokumen: PROJECT_ANALYSIS, SYSTEM_ARCHITECTURE, DATABASE_SCHEMA,
  BUSINESS_RULES, IMPLEMENTATION_ROADMAP, README, IMPLEMENTATION_STATUS.
- Struktur siap Supabase: interface `FinanceRepository` + `.env.example`
  kosong (tanpa hardcode key apa pun).

## ❌ BELUM / TIDAK ADA
- **Donat anggaran Tahunan menampilkan 63% (dihitung: realisasi
  Rp 189.420.000 / anggaran Rp 300.000.000), bukan 72% seperti mockup** —
  karena semua angka dihitung dari data contoh yang sama dengan dashboard.
  Ini disengaja: angka laporan tidak di-hardcode agar cocok dengan gambar.
  Donat Bulanan mengikuti bulan yang dipilih (lihat catatan Januari 150%
  di atas).
- **APK v1.0.0 SUDAH jadi dan teruji live** — build #2 HIJAU 6m 19s,
  artifact 22,4 MB, terinstal dan diuji user di HP (Dashboard cocok mockup,
  login Ketua/Bendahara berfungsi, Gaji Guru TRX-2026-0001 Diajukan).
  **APK v1.0.1 SUDAH jadi dan HIJAU** — build #16 sukses 4m 02s,
  artifact 22,4 MB, dan sudah diuji user (tapi install menimpa v1.0.0
  gagal "App not installed" karena kunci debug lama beda tiap run).
  **APK v1.0.2 belum jadi** — build baru jalan setelah user menempel
  workflow baru (step decode keystore) via web. Jangan klaim build
  v1.0.2 hijau sebelum ada run-nya.
- **Supabase belum terintegrasi** — menunggu proyek Supabase dari user.
  (Bukan karena lupa: ini keputusan "offline dulu".)
- **Login Google belum berfungsi** — tombol tampil dengan label jelas
  "(belum terhubung)" dan menampilkan penjelasan saat diketuk.
- **Export PDF/Excel sudah ada sejak v1.0.3** — PDF (kop, ringkasan, neraca,
  trial balance, arus kas) dan Excel (sheet Ringkasan, Neraca, Trial
  Balance, Arus Kas, Transaksi) adalah file nyata; CSV tetap ada.
- **AI generator tidak ada** — tidak diminta di Phase 1 ini.
- Piutang & utang, pembayaran sebagian, aging — **SELESAI di v1.0.3**
  (baris lama ini sempat tertinggal).
- Laporan lanjutan — **SELESAI**: neraca, buku besar, trial balance di
  v1.0.3; arus kas formal di v1.0.6.
- Ganti password, tambah pengguna baru, ubah profil yayasan — belum
  (pengguna hanya bisa dilihat di Kelola Pengguna).
- **Signing debug, kunci TETAP mulai v1.0.2** — v1.0.2 masih butuh satu
  kali uninstall dari v1.0.0/v1.0.1 (kunci lama hilang), tapi mulai
  v1.0.2 update bisa menimpa tanpa uninstall (lihat README "Signing &
  update"). Backup/Pulihkan tetap ada untuk perpindahan satu kali ini.
  Jangan uninstall versi terpasang sebelum build baru hijau + artifact
  terverifikasi.
- **v1.0.1 belum diuji live di HP** — perbaikan di atas diverifikasi di
  kode (keseimbangan kurung, import, matematika periode diverifikasi
  dengan Python: Jan 150,0%, Jun 7,8%, Tahunan 63,14%) dan lewat build
  GitHub Actions + instal di HP user, sama seperti v1.0.0.
- Pemeriksaan yang SUDAH dilakukan tanpa SDK: keseimbangan kurung semua file
  Dart, semua import merujuk file yang ada, semua paket ada di `pubspec.yaml`,
  dan matematika seed diverifikasi dengan Python (pemasukan 245.750.000,
  pengeluaran 189.420.000, saldo 56.330.000, tanpa saldo rekening negatif).

## Yang dibutuhkan dari user
1. **Repo GitHub** — `takterbatas/yayasan-finance-android` (publik, `main`)
   sudah dipakai; push v1.0.0 berhasil via `create_or_update_file` setelah
   user setting All repositories. File `.github/workflows/build-apk.yml`
   tetap tidak bisa ditulis konektor (izin Workflow) — sudah ada di repo
   dari user, jangan disentuh.
2. **Supabase menyusul** — offline dulu (keputusan user). Supabase mulai
   setelah user menyediakan proyek Supabase (URL + anon key, dikirim
   sebagai blok yang bisa dicopy).
3. Setelah workflow baru ditempel: cek run Build APK v1.0.2, lalu
   install dengan urutan Backup di v1.0.1 → uninstall → install
   v1.0.2 → Pulihkan Data. Setelah itu, update berikutnya (v1.0.3)
   harus diuji menimpa langsung tanpa uninstall.
4. **v1.0.9+10 (BARU):** setelah run Build APK hijau + artifact ada, user
   membacakan sidik jari SHA-256 APK dari log run — harus
   `42:D9:F0:55:2F:AF:9E:E4:60:1D:26:99:2A:38:59:B9:D1:5D:18:23:65:BB:57:14:A2:32:65:B5:2E:E1:DD:E7`.
   Lalu uji install MENIMPA versi terpasang tanpa uninstall (overwrite
   BELUM terbukti sampai dicoba). Perhatian: data contoh masih memakai unit
   lama ('Operasional' bersaldo negatif −Rp 53.670.000) sehingga pengeluaran
   baru untuk unit itu ditolak sampai ada pemasukan — itu perilaku yang
   disengaja (disiplin anggaran), bukan bug.
