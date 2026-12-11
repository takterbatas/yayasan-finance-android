import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'supabase_auth.dart';
import 'supabase_config.dart';

/// Notifikasi update aplikasi (v1.3.6, diminta user 2026-12-11 04:31 WIB
/// + koreksi 04:32 WIB).
///
/// IDE: bila Super Admin menerbitkan versi baru, Bendahara dan pengguna
/// lain di HP masing-masing mendapat peringatan/notifikasi update +
/// simbol update di aplikasi.
///
/// CARA KERJA (tanpa FCM — cek saat aplikasi dibuka / setelah sinkron):
/// 1. Versi terbaru disimpan di Supabase, tabel `app_info` (satu baris,
///    id='dafin') — migrasi section 24. Super Admin mengisinya lewat
///    layar "Versi Aplikasi" (Pengaturan).
/// 2. Aplikasi mengambil info itu (GET kecil, pakai JWT seperti sync)
///    saat dibuka (splash) dan setelah sinkron berhasil. GAGAL LUNAK:
///    tabel belum ada / offline / tanpa sesi → null, tanpa spanduk,
///    tanpa notifikasi, tanpa crash.
/// 3. Bila terinstall < latest_version → spanduk di Beranda + lencana +
///    notifikasi lokal sekali per versi. Bila terinstall < min_version →
///    BLOKIR WAJIB (halaman penuh sampai update).
///
/// ALUR UPDATE (koreksi user 2026-12-11 04:32 WIB — JANGAN buka browser):
/// ketuk "Update" → aplikasi MENGUNDUH APK di dalam aplikasi (progress
/// %) → verifikasi sidik jari sertifikat APK = keystore tetap → jalankan
/// installer sistem → pengguna ketuk "Install" sekali.
///
/// BATASAN ANDROID (jujur — jangan klaim instalasi tanpa interaksi):
/// instalasi dari luar Play Store TIDAK BISA sepenuhnya silent — sistem
/// selalu menampilkan layar installer + tombol "Install". Pertama kali,
/// aplikasi perlu izin "Install aplikasi tidak dikenal"
/// (REQUEST_INSTALL_PACKAGES) — bila belum ada, pengguna diarahkan ke
/// layar pengaturan sistem itu sekali saja.
///
/// KEAMANAN: sidik jari sertifikat APK unduhan HARUS sama dengan keystore
/// tetap proyek ([kApkExpectedFingerprint]); bila tidak cocok, instalasi
/// DIBATALKAN + pesan jelas. Verifikasi dilakukan di sisi native
/// (PackageManager) sebelum Intent installer dijalankan.
///
/// TIDAK ADA plugin Flutter baru di v1.3.6: unduhan memakai paket `http`
/// yang sudah ada (streamed GET + progress), instalasi memakai
/// MethodChannel kecil di MainActivity.kt (pola channel
/// yafi/notification_permission) — pelajaran permission_handler /
/// flutter_timezone: plugin baru berisiko merusak Build APK.

/// Versi aplikasi yang terinstall. HARUS sama dengan `version:` di
/// pubspec.yaml (bagian sebelum '+') — perbarui keduanya di setiap rilis.
const String kAppVersion = '1.4.1';

/// Kunci SharedPreferences: versi terakhir yang sudah dinotifikasi
/// (notifikasi update dikirim SEKALI per versi).
const String kUpdateNotifiedVersionKey = 'yafi_update_notified_version';

/// Sidik jari sertifikat keystore tetap proyek (SHA-256, format keytool).
/// APK unduhan yang sidik jarinya tidak sama DITOLAK sebelum installer
/// dijalankan.
const String kApkExpectedFingerprint =
    '42:D9:F0:55:2F:AF:9E:E4:60:1D:26:99:2A:38:59:B9:D1:5D:18:23:65:BB:57:14:A2:32:65:B5:2E:E1:DD:E7';

/// Channel native untuk instalasi APK (MainActivity.kt).
const String kAppUpdateChannel = 'yafi/app_update';

/// Info versi terbaru dari Supabase (tabel `app_info`, id='dafin').
class AppUpdateInfo {
  final String latestVersion;
  final String minVersion;
  final String apkUrl;
  final String message;
  final DateTime? updatedAt;

  const AppUpdateInfo({
    required this.latestVersion,
    required this.minVersion,
    required this.apkUrl,
    this.message = '',
    this.updatedAt,
  });

  factory AppUpdateInfo.fromJson(Map<String, Object?> json) =>
      AppUpdateInfo(
        latestVersion: (json['latest_version'] as String? ?? '').trim(),
        minVersion: (json['min_version'] as String? ?? '').trim(),
        apkUrl: (json['apk_url'] as String? ?? '').trim(),
        message: (json['message'] as String? ?? '').trim(),
        updatedAt: json['updated_at'] is String
            ? DateTime.tryParse(json['updated_at'] as String)
            : null,
      );

  Map<String, Object?> toJson() => {
        'id': 'dafin',
        'latest_version': latestVersion,
        'min_version': minVersion,
        'apk_url': apkUrl,
        'message': message,
      };

  bool get hasValidVersions =>
      latestVersion.isNotEmpty && minVersion.isNotEmpty;
}

/// Status pembaruan untuk versi terinstall.
enum AppUpdateStatus {
  /// Tidak ada info / sudah versi terbaru / lebih baru.
  none,

  /// Ada versi baru (opsional) — spanduk + lencana + notifikasi.
  available,

  /// Di bawah min_version — BLOKIR WAJIB sampai update.
  mandatory,
}

/// Urai "1.3.6+25" → [1, 3, 6] (bagian '+build' diabaikan; bagian yang
/// bukan angka → 0; kurang dari 3 bagian dilengkapi 0). Fungsi murni.
List<int> parseVersionParts(String version) {
  final main = version.split('+').first.trim();
  if (main.isEmpty) return [0, 0, 0];
  final parts =
      main.split('.').map((p) => int.tryParse(p.trim()) ?? 0).toList();
  while (parts.length < 3) {
    parts.add(0);
  }
  return parts.take(3).toList();
}

/// Bandingkan dua versi (major.minor.patch, numerik; '+build' diabaikan):
/// -1 bila a < b, 0 bila sama, 1 bila a > b. Fungsi murni.
int compareVersion(String a, String b) {
  final pa = parseVersionParts(a);
  final pb = parseVersionParts(b);
  for (var i = 0; i < 3; i++) {
    if (pa[i] != pb[i]) return pa[i] < pb[i] ? -1 : 1;
  }
  return 0;
}

/// true bila teks versi valid: 2–3 bagian angka dipisah titik
/// (mis. "1.3.6", "1.3"). Fungsi murni — dipakai validasi form admin.
bool isValidVersionText(String version) {
  final main = version.split('+').first.trim();
  if (main.isEmpty) return false;
  final parts = main.split('.');
  if (parts.length < 2 || parts.length > 3) return false;
  return parts.every((p) => p.isNotEmpty && int.tryParse(p) != null);
}

/// Status pembaruan untuk versi terinstall (fungsi murni).
AppUpdateStatus updateStatusFor({
  required String installedVersion,
  AppUpdateInfo? info,
}) {
  if (info == null || !info.hasValidVersions) return AppUpdateStatus.none;
  if (compareVersion(installedVersion, info.minVersion) < 0) {
    return AppUpdateStatus.mandatory;
  }
  if (compareVersion(installedVersion, info.latestVersion) < 0) {
    return AppUpdateStatus.available;
  }
  return AppUpdateStatus.none;
}

/// Apakah notifikasi update perlu dikirim untuk versi ini (fungsi murni):
/// hanya bila versi ini belum pernah dinotifikasi.
bool shouldNotifyForVersion({
  required String latestVersion,
  required String? lastNotifiedVersion,
}) =>
    lastNotifiedVersion != latestVersion;

/// Hanya Super Admin yang boleh mengatur versi aplikasi (fungsi murni).
bool canManageAppVersion(String role) => role == 'super_admin';

/// Ubah tautan Google Drive apa pun (halaman berbagi view/open, tautan
/// unduh lama `uc?export=download`) menjadi tautan UNDUH LANGSUNG
/// `drive.usercontent.google.com/download?id=<id>&export=download&confirm=t`.
/// PENTING (v1.3.7): bentuk lama `uc?export=download` TERBUKTI dibalas
/// Drive dengan halaman HTML peringatan virus-scan untuk file APK
/// (dicek langsung dengan curl 2026-12-11: `uc?export=download` dan
/// `uc?export=download&confirm=t` sama-sama mengembalikan `text/html`;
/// hanya bentuk usercontent + `confirm=t` yang mengembalikan biner APK
/// `application/octet-stream`). Tautan lain dikembalikan apa adanya.
/// Fungsi murni.
String normalizeDownloadUrl(String url) {
  final u = url.trim();
  // Sudah bentuk usercontent yang benar → idempotent (tambah confirm=t
  // bila belum ada).
  final usercontentMatch = RegExp(
          r'drive\.usercontent\.google\.com/download\?id=([^&]+)')
      .firstMatch(u);
  if (usercontentMatch != null) {
    return _driveUserContentUrl(usercontentMatch.group(1)!);
  }
  // Tautan unduh Drive lama (uc?export=download&id=...) → usercontent.
  final ucMatch =
      RegExp(r'drive\.google\.com/uc\?export=download&id=([^&]+)')
          .firstMatch(u);
  if (ucMatch != null) {
    return _driveUserContentUrl(ucMatch.group(1)!);
  }
  // Tautan berbagi Drive (view / open) → usercontent.
  final fileMatch =
      RegExp(r'drive\.google\.com/file/d/([^/]+)').firstMatch(u);
  if (fileMatch != null) {
    return _driveUserContentUrl(fileMatch.group(1)!);
  }
  final openMatch =
      RegExp(r'drive\.google\.com/open\?id=([^&]+)').firstMatch(u);
  if (openMatch != null) {
    return _driveUserContentUrl(openMatch.group(1)!);
  }
  return u;
}

/// Tautan unduh langsung APK dari GitHub Release (v1.3.9).
///
/// Workflow Build APK menerbitkan setiap build hijau ke GitHub Release
/// dengan tag `v<versi>` dan asset `DaFin-v<versi>.apk` — jadi tautan ini
/// bisa diisi otomatis dari kolom Versi terbaru di layar Versi Aplikasi,
/// tanpa upload manual ke Drive. Nama asset memakai versi (diputuskan
/// user 2026-12-11 07:14 WIB) supaya tidak membingungkan bila beberapa
/// versi ada di folder Download. Awalan 'v'/'V' dan suffix build '+...'
/// dibuang; versi kosong/tidak valid → string kosong. Fungsi murni.
String githubReleaseApkUrl(String version) {
  var v = version.trim();
  if (v.startsWith('v') || v.startsWith('V')) v = v.substring(1).trim();
  if (!isValidVersionText(v)) return '';
  final main = v.split('+').first;
  return 'https://github.com/takterbatas/yayasan-finance-android/releases/download/v$main/DaFin-v$main.apk';
}

/// Bentuk tautan unduh langsung Drive yang terbukti mengembalikan biner
/// APK (bukan halaman HTML peringatan virus-scan): usercontent + `confirm=t`.
String _driveUserContentUrl(String fileId) =>
    'https://drive.usercontent.google.com/download?id=$fileId&export=download&confirm=t';

/// true bila tautan tampaknya mengarah LANGSUNG ke file APK (bukan halaman
/// web): tautan unduh Drive (drive.usercontent.google.com/download; bentuk
/// lama uc?export=download juga diterima — normalisasi mengubahnya sebelum
/// diunduh), path berakhiran .apk, asset GitHub Release
/// (releases/download atau objects.githubusercontent).
/// Fungsi murni — dipakai peringatan di layar admin + pemeriksaan unduhan.
bool isDirectDownloadUrl(String url) {
  final u = url.trim().toLowerCase();
  if (u.isEmpty) return false;
  final uri = Uri.tryParse(u);
  if (uri == null ||
      !(uri.isScheme('https') || uri.isScheme('http'))) {
    return false;
  }
  if (u.contains('drive.google.com/uc?export=download')) return true;
  if (u.contains('drive.usercontent.google.com/download')) return true;
  if (uri.path.endsWith('.apk')) return true;
  if (u.contains('objects.githubusercontent.com')) return true;
  if (u.contains('github.com') && u.contains('/releases/download/')) {
    return true;
  }
  return false;
}

/// Format ukuran byte menjadi "12,4 MB" / "850 KB" (fungsi murni).
String formatBytes(int bytes) {
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// true bila pembaruan progress unduhan boleh menggambar ulang layar
/// (v1.4.1): sudah >=150ms sejak gambar terakhir, ATAU unduhan selesai
/// (`downloaded >= total`). Tanpa throttle, `onProgress` memanggil
/// `setState` untuk SETIAP chunk (ribuan kali untuk 62 MB) — gambar
/// ulang terus-menerus membebani UI dan memperlambat unduhan dibanding
/// Chrome (temuan 2026-12-11 08:38 WIB). Nilai `_downloaded`/`_total`
/// tetap diperbarui selalu; hanya `setState`-nya yang dibatasi.
/// Fungsi murni.
bool shouldRefreshProgress({
  required int downloaded,
  required int? total,
  required DateTime lastRefresh,
  required DateTime now,
}) {
  if (total != null && total > 0 && downloaded >= total) return true;
  return now.difference(lastRefresh).inMilliseconds >= 150;
}

/// Layanan cek + simpan info versi aplikasi di Supabase.
///
/// Mirip pola [SupabaseSync]: REST langsung via `http`, JWT sesi Auth
/// pengguna yang login (bukan anon key). TIDAK PERNAH throw — semua
/// kegagalan (tabel belum ada / offline / tanpa sesi / HTTP >= 400)
/// menjadi null / (ok: false, pesan). Parameter `client`/`config`/
/// `jwtProvider` HANYA seam untuk test.
class AppUpdateService {
  final http.Client _client;
  final SupabaseConfig _config;
  final Future<String?> Function() _jwtProvider;

  AppUpdateService({
    http.Client? client,
    SupabaseConfig? config,
    Future<String?> Function()? jwtProvider,
    String? userId,
  })  : _client = client ?? http.Client(),
        _config = config ?? const SupabaseConfig(),
        _jwtProvider =
            jwtProvider ?? _defaultJwtProvider(userId);

  static Future<String?> Function() _defaultJwtProvider(String? userId) =>
      () async {
        final id = userId ?? await SupabaseAuth.currentUserId();
        if (id == null) return null;
        return (await SupabaseAuth().validSession(id))?.accessToken;
      };

  Map<String, String> _headersFor(String jwt) => {
        'apikey': _config.endpointKey,
        'Authorization': 'Bearer $jwt',
        'Content-Type': 'application/json',
      };

  /// Ambil info versi terbaru (satu baris id='dafin'). null bila: tidak
  /// ada konfigurasi, tidak ada sesi Auth, tabel belum ada (HTTP 404),
  /// offline, jawaban bukan daftar / kosong, atau versi tidak valid.
  /// Tidak pernah throw.
  Future<AppUpdateInfo?> fetchLatest() async {
    try {
      if (!_config.isValid) return null;
      final jwt = await _jwtProvider();
      if (jwt == null) return null;
      final response = await _client
          .get(
            Uri.parse(
                '${_config.restUrlFor('app_info')}?select=*&id=eq.dafin'),
            headers: _headersFor(jwt),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode >= 400) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! List || decoded.isEmpty) return null;
      final first = decoded.first;
      if (first is! Map) return null;
      final info =
          AppUpdateInfo.fromJson(Map<String, Object?>.from(first));
      return info.hasValidVersions ? info : null;
    } catch (_) {
      return null;
    }
  }

  /// Simpan info versi (upsert baris id='dafin', pola yang sama dengan
  /// push sinkronisasi). Mengembalikan (berhasil, pesan ramah).
  /// Tidak pernah throw.
  Future<({bool ok, String message})> saveAppInfo(
      AppUpdateInfo info) async {
    try {
      if (!_config.isValid) {
        return (
          ok: false,
          message: 'Supabase belum dikonfigurasi.',
        );
      }
      final jwt = await _jwtProvider();
      if (jwt == null) {
        return (
          ok: false,
          message:
              'Belum masuk dengan akun sinkronisasi. Masuk (online) sekali sebagai pengguna, lalu coba lagi.',
        );
      }
      final response = await _client
          .post(
            Uri.parse('${_config.restUrlFor('app_info')}?on_conflict=id'),
            headers: {
              ..._headersFor(jwt),
              'Prefer': 'resolution=merge-duplicates,return=minimal',
            },
            body: jsonEncode([info.toJson()]),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode >= 400) {
        return (
          ok: false,
          message: response.statusCode == 404
              ? 'Tabel app_info belum ada di Supabase. Jalankan migrasi section 24 di SQL Editor dulu.'
              : 'Gagal menyimpan versi (HTTP ${response.statusCode}). Periksa koneksi, lalu coba lagi.',
        );
      }
      return (ok: true, message: 'Versi aplikasi diperbarui.');
    } catch (e) {
      return (
        ok: false,
        message:
            'Gagal menyimpan versi: tidak dapat terhubung ke server. Periksa koneksi internet, lalu coba lagi.',
      );
    }
  }
}

/// Kesalahan unduhan APK (pesan ramah untuk pengguna).
class AppUpdateDownloadError implements Exception {
  final String message;
  AppUpdateDownloadError(this.message);
  @override
  String toString() => message;
}

/// Unduhan dibatalkan pengguna (bukan error — UI kembali ke idle).
class AppUpdateDownloadCancelled implements Exception {}

/// Kemajuan unduhan: byte terunduh + total (null bila server tidak
/// mengirim Content-Length).
typedef DownloadProgress = void Function(int downloaded, int? total);

/// Pengunduh APK di dalam aplikasi (tanpa plugin baru — paket `http`
/// streamed GET + progress). `targetPath` dihitung pemanggil (biasanya
/// getTemporaryDirectory) supaya bisa di-test tanpa platform channel.
/// Tidak pernah menyimpan file bila: HTTP != 200/206, Content-Type HTML
/// (tautan halaman web), atau isi bukan APK (4 byte awal bukan "PK").
///
/// RESUME (v1.4.1): file parsial di [targetPath] TIDAK dihapus saat
/// unduhan gagal atau dibatalkan — percobaan berikutnya mengirim header
/// `Range: bytes=<sudah ada>-` dan melanjutkan dari sana (server
/// menjawab 206). Bila server mengabaikan Range (200) atau menjawab
/// 416, parsial dibuang dan unduhan dimulai dari 0. Tanpa resume,
/// koneksi yang putus sebentar saja membuat unduhan 62 MB gagal total
/// dan "Coba lagi" mengulang dari 0% (terbukti di HP user 2026-12-11:
/// unduhan putus di ~50%, sementara Chrome mengunduh file yang sama
/// dalam 15 detik).
class AppUpdateDownloader {
  http.Client? _client;
  bool _cancelled = false;

  /// Batalkan unduhan yang sedang berjalan (UI: tombol "Batal").
  /// File parsial tetap disimpan supaya bisa dilanjutkan (v1.4.1).
  void cancel() {
    _cancelled = true;
    _client?.close();
  }

  /// Ukuran file parsial yang tersimpan di [targetPath] (0 bila tidak
  /// ada) — dipakai layar Update untuk menampilkan "tersimpan sebagian".
  static Future<int> partialBytes(String targetPath) async {
    final file = File(targetPath);
    if (await file.exists()) return file.length();
    return 0;
  }

  /// Unduh [url] ke [targetPath]. Mengembalikan path file bila berhasil.
  /// Bila file parsial sudah ada di [targetPath], unduhan dilanjutkan
  /// dari sana (HTTP Range). Melempar [AppUpdateDownloadError] (pesan
  /// ramah) atau [AppUpdateDownloadCancelled].
  Future<String> download({
    required String url,
    required String targetPath,
    required DownloadProgress onProgress,
    http.Client? client,
  }) async {
    final c = client ?? http.Client();
    _client = c;
    _cancelled = false;
    try {
      final file = File(targetPath);
      var existing = 0;
      if (await file.exists()) {
        existing = await file.length();
      }

      http.StreamedResponse response;
      if (existing > 0) {
        // Coba lanjutkan dari byte yang sudah ada.
        final resumeRequest = http.Request('GET', Uri.parse(url))
          ..headers['Range'] = 'bytes=$existing-';
        response = await c
            .send(resumeRequest)
            .timeout(const Duration(seconds: 30));
        if (response.statusCode == 416) {
          // Range tidak berlaku lagi (mis. parsial sudah sama besar
          // dengan file di server): buang parsial, unduh ulang dari 0.
          try {
            await file.delete();
          } catch (_) {}
          existing = 0;
          response = await c
              .send(http.Request('GET', Uri.parse(url)))
              .timeout(const Duration(seconds: 30));
        }
      } else {
        response = await c
            .send(http.Request('GET', Uri.parse(url)))
            .timeout(const Duration(seconds: 30));
      }
      if (response.statusCode != 200 && response.statusCode != 206) {
        throw AppUpdateDownloadError(
            'Server menjawab HTTP ${response.statusCode}. Periksa tautan unduh di Pengaturan → Versi Aplikasi.');
      }
      final contentType = response.headers['content-type'] ?? '';
      if (contentType.contains('text/html')) {
        throw AppUpdateDownloadError(
            'Tautan mengarah ke halaman web, bukan file APK langsung. Minta Admin memakai tautan unduh langsung Drive (drive.usercontent.google.com/download) atau asset GitHub Release.');
      }
      // Server mengabaikan Range (200 padahal parsial ada): mulai dari 0.
      final resumed = existing > 0 && response.statusCode == 206;
      if (!resumed) existing = 0;
      final total = response.contentLength == null
          ? null
          : response.contentLength! + existing;
      final sink = file.openWrite(
          mode: resumed ? FileMode.append : FileMode.write);
      var downloaded = existing;
      try {
        await for (final chunk in response.stream) {
          if (_cancelled) {
            throw AppUpdateDownloadCancelled();
          }
          sink.add(chunk);
          downloaded += chunk.length;
          onProgress(downloaded, total);
        }
      } finally {
        await sink.close();
      }
      // APK adalah ZIP — 4 byte awal harus "PK\x03\x04". Bila bukan,
      // yang terunduh kemungkinan halaman error/login.
      final raf = await file.open();
      final head = await raf.read(4);
      await raf.close();
      if (head.length < 4 ||
          head[0] != 0x50 ||
          head[1] != 0x4B ||
          head[2] != 0x03 ||
          head[3] != 0x04) {
        try {
          await file.delete();
        } catch (_) {}
        throw AppUpdateDownloadError(
            'File yang terunduh bukan APK yang valid. Periksa tautan unduh di Pengaturan → Versi Aplikasi.');
      }
      return file.path;
    } on AppUpdateDownloadError {
      rethrow;
    } on AppUpdateDownloadCancelled {
      // Parsial DISIMPAN (v1.4.1) — percobaan berikutnya melanjutkan
      // dari byte yang sudah ada, bukan dari 0.
      rethrow;
    } on TimeoutException {
      throw AppUpdateDownloadError(
          'Waktu habis saat mengunduh. Periksa koneksi internet, lalu coba lagi.');
    } catch (e) {
      if (_cancelled) throw AppUpdateDownloadCancelled();
      throw AppUpdateDownloadError(
          'Unduhan gagal: tidak dapat terhubung ke server. Periksa koneksi internet, lalu coba lagi.');
    } finally {
      if (client == null) c.close();
      _client = null;
    }
  }
}

/// Hasil verifikasi + peluncuran installer native.
enum InstallLaunchResult {
  /// Installer sistem berhasil dibuka.
  ok,

  /// Sidik jari sertifikat APK TIDAK COCOK — instalasi dibatalkan.
  fingerprintMismatch,

  /// Gagal lain (pesan ada di [InstallLaunchOutcome.detail]).
  error,
}

/// Hasil lengkap [AppUpdateInstaller.verifyAndInstall].
class InstallLaunchOutcome {
  final InstallLaunchResult result;
  final String? detail;
  const InstallLaunchOutcome(this.result, [this.detail]);
}

/// Pembungkus MethodChannel `yafi/app_update` (MainActivity.kt):
/// - `canInstallUnknownApps` → bool (izin "Install aplikasi tidak
///   dikenal" — Android 8+; di bawah itu selalu true).
/// - `openInstallSettings` → buka layar pengaturan sistem itu.
/// - `verifyAndInstall` {path, expectedFingerprint} → 'ok' |
///   'mismatch:<sidik jari asli>' | 'error:<pesan>'. Verifikasi sidik
///   jari dilakukan native SEBELUM Intent installer dijalankan.
///
/// `testHandler` (hanya untuk test): bila diisi, pemanggilan channel
/// diganti handler ini — plugin asli tidak pernah dipanggil di test.
class AppUpdateInstaller {
  AppUpdateInstaller._();

  static const MethodChannel _channel =
      MethodChannel(kAppUpdateChannel);

  static Future<Object?> Function(String method, Map<String, Object?>? args)?
      testHandler;

  static void resetForTest() {
    testHandler = null;
  }

  static Future<Object?> _invoke(
      String method, Map<String, Object?> args) async {
    if (testHandler != null) return testHandler!(method, args);
    try {
      return await _channel.invokeMethod<Object?>(method, args);
    } on MissingPluginException {
      return 'error:channel tidak tersedia di perangkat ini';
    } catch (e) {
      return 'error:$e';
    }
  }

  /// Apakah aplikasi boleh meng-install APK dari sumber tidak dikenal.
  /// Tidak pernah throw (gagal cek → false = tampilkan panduan izin).
  static Future<bool> canInstallUnknownApps() async {
    try {
      final r = await _invoke('canInstallUnknownApps', {});
      if (r is bool) return r;
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Buka layar pengaturan sistem "Install aplikasi tidak dikenal"
  /// untuk aplikasi ini. Tidak pernah throw.
  static Future<void> openInstallSettings() async {
    try {
      await _invoke('openInstallSettings', {});
    } catch (_) {}
  }

  /// Verifikasi sidik jari APK di [apkPath] lalu jalankan installer
  /// sistem bila cocok. Tidak pernah throw.
  static Future<InstallLaunchOutcome> verifyAndInstall(
      String apkPath) async {
    try {
      final r = await _invoke('verifyAndInstall', {
        'path': apkPath,
        'expectedFingerprint': kApkExpectedFingerprint,
      });
      final text = r?.toString() ?? '';
      if (text == 'ok') {
        return const InstallLaunchOutcome(InstallLaunchResult.ok);
      }
      if (text.startsWith('mismatch:')) {
        return InstallLaunchOutcome(
          InstallLaunchResult.fingerprintMismatch,
          text.substring('mismatch:'.length),
        );
      }
      if (text.startsWith('error:')) {
        return InstallLaunchOutcome(
          InstallLaunchResult.error,
          text.substring('error:'.length),
        );
      }
      return InstallLaunchOutcome(
        InstallLaunchResult.error,
        text.isEmpty ? 'jawaban tidak dikenal' : text,
      );
    } catch (e) {
      return InstallLaunchOutcome(InstallLaunchResult.error, '$e');
    }
  }
}
