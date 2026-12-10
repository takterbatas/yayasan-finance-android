import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'database.dart';

/// PIN + Fingerprint (v1.2.0) — lapisan autentikasi TAMBAHAN, bukan
/// pengganti sesi/otorisasi. PIN disimpan ter-hash di secure storage
/// (EncryptedSharedPreferences di Android); sidik jari hanya membuka
/// kunci sesi pengguna terakhir lewat biometrik perangkat.
///
/// Alur KUNCI LAYAR (koreksi user 2026-12-09): bila PIN sudah diatur,
/// setiap kali aplikasi dibuka HANYA tampil layar kunci (avatar + nama,
/// titik PIN, keypad angka, tombol sidik jari) — TANPA form
/// username/password. Login username+password hanya saat login pertama
/// kali (belum ada sesi/PIN) atau lewat tautan "Masuk dengan kata sandi"
/// dari layar kunci. PIN salah 5x → kunci sementara 5 menit + wajib kata
/// sandi. Splash mengarahkan ke layar kunci bila sesi ada DAN PIN aktif.
class PinStore {
  static const _storage = FlutterSecureStorage();
  static String _pinKey(String userId) => 'yafi_pin_hash_$userId';
  static String _bioKey(String userId) => 'yafi_bio_enabled_$userId';
  static String _lockoutKey(String userId) => 'yafi_pin_lockout_$userId';
  static const _lastUserKey = 'yafi_last_user_id';
  // Panjang PIN tersimpan (v1.2.2): agar layar kunci tahu kapan harus
  // memverifikasi otomatis. PIN yang dibuat sebelum v1.2.2 tidak punya
  // kunci ini → layar kunci memakai mode kirim manual (tombol ✓).
  static String _pinLenKey(String userId) => 'yafi_pin_len_$userId';

  static String pinHash(String pin, String userId) =>
      AppDb.hashPassword(pin, 'pin-$userId');

  Future<bool> hasPin(String userId) async =>
      (await _storage.read(key: _pinKey(userId))) != null;

  Future<void> setPin(String userId, String pin) async {
    if (pin.length < 4 || pin.length > 6 || int.tryParse(pin) == null) {
      throw StateError('PIN harus 4–6 digit angka.');
    }
    await _storage.write(key: _pinKey(userId), value: pinHash(pin, userId));
    // Simpan juga panjangnya (v1.2.2) supaya layar kunci memverifikasi
    // tepat saat digit ke-N diketik, bukan di digit ke-4.
    await setPinLength(userId, pin.length);
  }

  /// Panjang PIN tersimpan (4–6). null = PIN lama (dibuat sebelum v1.2.2)
  /// yang belum menyimpan panjangnya — layar kunci memakai mode kirim manual.
  Future<int?> pinLength(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final len = prefs.getInt(_pinLenKey(userId));
    if (len == null || len < 4 || len > 6) return null;
    return len;
  }

  /// Simpan panjang PIN tanpa mengubah PIN-nya (dipakai setelah PIN lama
  /// berhasil dibuka lewat kirim manual, agar buka berikutnya otomatis).
  Future<void> setPinLength(String userId, int length) async {
    if (length < 4 || length > 6) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_pinLenKey(userId), length);
  }

  Future<bool> verifyPin(String userId, String pin) async {
    final stored = await _storage.read(key: _pinKey(userId));
    if (stored == null) return false;
    return stored == pinHash(pin, userId);
  }

  Future<void> clearPin(String userId) async {
    await _storage.delete(key: _pinKey(userId));
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pinLenKey(userId));
    await setBiometricEnabled(userId, false);
  }

  Future<bool> biometricEnabled(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_bioKey(userId)) ?? false;
  }

  Future<void> setBiometricEnabled(String userId, bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_bioKey(userId), enabled);
  }

  Future<String?> lastUserId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastUserKey);
  }

  Future<void> setLastUserId(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastUserKey, userId);
  }

  Future<void> clearLastUserId() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_lastUserKey);
  }

  /// Kunci sementara PIN setelah 5x salah (v1.2.0, koreksi alur kunci):
  /// mengembalikan waktu berakhirnya kunci, atau null bila tidak terkunci.
  /// Kunci yang sudah kedaluwarsa dihapus otomatis.
  Future<DateTime?> lockoutUntil(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_lockoutKey(userId));
    if (ms == null) return null;
    final until = DateTime.fromMillisecondsSinceEpoch(ms);
    if (until.isBefore(DateTime.now())) {
      await prefs.remove(_lockoutKey(userId));
      return null;
    }
    return until;
  }

  /// Kunci PIN selama [duration] (default 5 menit) setelah 5x salah.
  Future<void> setLockout(String userId, {Duration duration = const Duration(minutes: 5)}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lockoutKey(userId), DateTime.now().add(duration).millisecondsSinceEpoch);
  }

  /// Hapus kunci (dipanggil setelah login kata sandi berhasil / buka kunci berhasil).
  Future<void> clearLockout(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_lockoutKey(userId));
  }
}

/// Kapan PIN yang diketik harus diverifikasi otomatis (tanpa tombol kirim).
/// - Panjang tersimpan ada → verifikasi tepat saat digit == panjang itu
///   (PIN 5 digit diverifikasi di digit ke-5, PIN 6 digit di digit ke-6).
/// - PIN lama tanpa panjang tersimpan → JANGAN verifikasi otomatis; pengguna
///   mengirim manual lewat tombol ✓ (4–6 digit).
/// Fungsi murni agar mudah diuji (v1.2.2 — bug PIN 5/6 digit selalu salah).
bool shouldAutoVerifyPin({required int typedLength, required int? storedLength}) {
  if (storedLength != null) return typedLength == storedLength;
  return false;
}

/// Hasil autentikasi biometrik yang dibedakan (v1.2.1, diperluas v1.2.2):
/// agar pesan ke pengguna jelas — "belum ada sidik jari terdaftar" TIDAK
/// boleh tampil sebagai "verifikasi gagal", dan kode error platform TIDAK
/// boleh hilang menjadi pesan generik.
enum BioAuthResult {
  success,
  notEnrolled, // perangkat mendukung, tapi belum ada sidik jari terdaftar
  notAvailable, // perangkat tidak mendukung biometrik
  lockedOut, // sidik jari terkunci sementara (terlalu banyak gagal)
  canceled, // pengguna membatalkan dialog biometrik
  failed, // verifikasi gagal (tidak cocok / error lain)
  busy, // autentikasi lain sedang berjalan (auth_in_progress)
  // v1.2.3: lingkungan tidak memungkinkan (no_activity /
  // no_fragment_activity). no_fragment_activity berarti MainActivity
  // BUKAN FlutterFragmentActivity sehingga BiometricPrompt tidak bisa
  // ditampilkan — BUKAN "aplikasi sedang tidak aktif". Setelah v1.2.3
  // (MainActivity : FlutterFragmentActivity) kode ini seharusnya tidak
  // muncul lagi; kartu Diagnostik tetap menampilkan kode mentahnya.
  unavailable,
}

/// Hasil lengkap satu percobaan autentikasi biometrik (v1.2.2). Membawa
/// kode error mentah dari platform supaya layar Keamanan bisa menampilkan
/// penyebab persisnya, bukan snackbar generik.
class BioAuthOutcome {
  final BioAuthResult result;
  final String? code; // kode PlatformException mentah, bila ada
  /// true bila keberhasilan didapat lewat percobaan ke-2 (longgar:
  /// biometrik lemah + kredensial perangkat).
  final bool usedDeviceCredentialFallback;
  const BioAuthOutcome(this.result, {this.code, this.usedDeviceCredentialFallback = false});
  bool get isSuccess => result == BioAuthResult.success;
}

/// Status perangkat untuk diagnostik layar Keamanan (v1.2.2): hanya
/// informasi, BUKAN gerbang keputusan — daftar biometrik yang kosong TIDAK
/// boleh memvonis "belum terdaftar".
class BioDeviceStatus {
  final bool supported; // isDeviceSupported (perangkat aman / ada biometrik)
  final bool canCheck; // bisa memeriksa biometrik (ada hardware)
  final List<String> enrolled; // daftar dari getAvailableBiometrics (bisa kosong di vendor tertentu)
  final String? errorCode; // kode error terakhir saat pemeriksaan, bila ada
  const BioDeviceStatus({
    required this.supported,
    required this.canCheck,
    required this.enrolled,
    this.errorCode,
  });
}

/// Pemeriksa biometrik perangkat (sidik jari / wajah). Semua pemanggilan
/// dibungkus try/catch — perangkat tanpa sensor atau tanpa kunci layar
/// mengembalikan false, dan opsi sidik jari disembunyikan dengan penjelasan.
///
/// v1.2.2 — PELAJARAN DARI HP USER: sidik jari TERDAFTAR dan berfungsi di
/// aplikasi lain, tapi YaFi gagal mengaktifkannya. Dua kesalahan lama:
/// (1) getAvailableBiometrics() yang kosong dijadikan vonis "belum
/// terdaftar" — padahal di sebagian perangkat vendor daftar itu kosong
/// walaupun sidik jari terdaftar; (2) authenticate() dipanggil HANYA
/// dengan biometricOnly: true (BIOMETRIC_STRONG) — sensor sidik jari
/// kelas lemah (Class 2, umum di HP vendor) ditolak, sementara aplikasi
/// lain memakai mode longgar dan berhasil. Perbaikan: JANGAN jadikan
/// daftar kosong sebagai gerbang; coba authenticate langsung, dan bila
/// percobaan ketat gagal, coba sekali lagi dengan mode longgar
/// (biometrik lemah + kredensial perangkat).
/// v1.2.3 — AKAR KETIGA (bukti dari HP user: Diagnostik menunjukkan
/// "weak, strong" terdeteksi tapi pemeriksaan terakhir
/// no_fragment_activity): MainActivity dulu extends FlutterActivity,
/// padahal local_auth_android butuh FragmentActivity untuk menampilkan
/// BiometricPrompt. Akibatnya authenticate() SELALU gagal di langkah
/// menampilkan dialog, di semua versi sejak v1.0.0 — bukan soal izin,
/// bukan soal sensor. Perbaikan: MainActivity : FlutterFragmentActivity.
/// (Catatan: useErrorDialogs: false di _attempt tetap dipertahankan —
/// dialog error sistem tidak boleh menutupi kode aslinya.)
class BiometricAuth {
  final LocalAuthentication _auth = LocalAuthentication();

  /// Perangkat mendukung biometrik DAN ada hardware-nya.
  /// v1.2.2: TIDAK lagi mensyaratkan getAvailableBiometrics() tidak kosong
  /// — daftar itu kosong di sebagian perangkat vendor padahal sidik jari
  /// terdaftar dan berfungsi di aplikasi lain.
  Future<bool> get isAvailable async {
    try {
      final supported = await _auth.isDeviceSupported();
      if (!supported) return false;
      final canCheck = await _auth.canCheckBiometrics;
      return canCheck;
    } catch (_) {
      return false;
    }
  }

  /// Status perangkat untuk diagnostik layar Keamanan (v1.2.2).
  /// Hanya informasi — hasilnya TIDAK dipakai untuk memblokir percobaan.
  Future<BioDeviceStatus> deviceStatus() async {
    var supported = false;
    var canCheck = false;
    var enrolled = <String>[];
    String? errorCode;
    try {
      supported = await _auth.isDeviceSupported();
    } on PlatformException catch (e) {
      errorCode = e.code;
    } catch (_) {
      errorCode ??= 'error';
    }
    try {
      canCheck = await _auth.canCheckBiometrics;
    } on PlatformException catch (e) {
      errorCode ??= e.code;
    } catch (_) {
      errorCode ??= 'error';
    }
    try {
      final list = await _auth.getAvailableBiometrics();
      enrolled = list.map((b) => b.name).toList();
    } on PlatformException catch (e) {
      errorCode ??= e.code;
    } catch (_) {
      errorCode ??= 'error';
    }
    return BioDeviceStatus(
      supported: supported,
      canCheck: canCheck,
      enrolled: enrolled,
      errorCode: errorCode,
    );
  }

  /// Minta autentikasi biometrik. Mengembalikan true bila berhasil.
  Future<bool> authenticate({String reason = 'Buka kunci DaFin dengan sidik jari'}) async =>
      (await authenticateDetailed(reason: reason)).isSuccess;

  /// Seperti [authenticate], tapi membedakan penyebab gagal (v1.2.1, v1.2.2)
  /// dan mengembalikan kode error mentah platform.
  ///
  /// Alur v1.2.2:
  /// 1. isDeviceSupported false → notAvailable (satu-satunya gerbang keras).
  ///    canCheckBiometrics TIDAK dijadikan gerbang — perangkat vendor bisa
  ///    melaporkannya salah; biarkan percobaan authenticate yang memutuskan.
  /// 2. Percobaan 1 — ketat (biometricOnly: true, BIOMETRIC_STRONG).
  /// 3. Bila percobaan 1 gagal (failed) atau "belum terdaftar" (notEnrolled,
  ///    yang pada mode ketat bisa berarti "tidak ada biometrik KUAT" padahal
  ///    sidik jari lemah terdaftar) → percobaan 2 — longgar
  ///    (biometricOnly: false: biometrik lemah + kredensial perangkat).
  ///    Percobaan 2 TIDAK dilakukan bila pengguna membatalkan, terkunci,
  ///    atau lingkungan tidak memungkinkan.
  /// 4. Semua kode PlatformException dipetakan; kode yang tidak dikenal
  ///    tetap dibawa mentah di [BioAuthOutcome.code] (tidak hilang menjadi
  ///    pesan generik).
  Future<BioAuthOutcome> authenticateDetailed({String reason = 'Buka kunci DaFin dengan sidik jari'}) async {
    try {
      final supported = await _auth.isDeviceSupported();
      if (!supported) {
        return const BioAuthOutcome(BioAuthResult.notAvailable, code: 'isDeviceSupported=false');
      }
      // Percobaan 1 — ketat.
      final first = await _attempt(reason, biometricOnly: true);
      if (first.isSuccess) return first;
      if (first.result == BioAuthResult.failed || first.result == BioAuthResult.notEnrolled) {
        // Percobaan 2 — longgar (cara aplikasi lain di HP yang sama).
        final second = await _attempt(reason, biometricOnly: false);
        if (second.isSuccess) {
          return const BioAuthOutcome(BioAuthResult.success, usedDeviceCredentialFallback: true);
        }
        return second;
      }
      return first;
    } on PlatformException catch (e) {
      return BioAuthOutcome(_mapCode(e.code), code: e.code);
    } catch (_) {
      return const BioAuthOutcome(BioAuthResult.failed, code: 'unknown');
    }
  }

  /// Satu percobaan authenticate. useErrorDialogs: false (v1.2.2) — JANGAN
  /// biarkan sistem menampilkan dialog "ke Pengaturan" sendiri; kesalahan
  /// dipetakan dan dijelaskan oleh YaFi.
  Future<BioAuthOutcome> _attempt(String reason, {required bool biometricOnly}) async {
    try {
      final ok = await _auth.authenticate(
        localizedReason: reason,
        options: AuthenticationOptions(
          biometricOnly: biometricOnly,
          stickyAuth: true,
          useErrorDialogs: false,
        ),
      );
      return ok
          ? const BioAuthOutcome(BioAuthResult.success)
          : const BioAuthOutcome(BioAuthResult.failed);
    } on PlatformException catch (e) {
      return BioAuthOutcome(_mapCode(e.code), code: e.code);
    } catch (_) {
      return const BioAuthOutcome(BioAuthResult.failed, code: 'unknown');
    }
  }

  /// Petakan SEMUA kode PlatformException yang bisa muncul dari local_auth
  /// Android (implementasi pigeon) maupun implementasi lama. Kode yang
  /// tidak dikenal → failed, tapi kodenya tetap dibawa di outcome.
  static BioAuthResult _mapCode(String code) {
    switch (code) {
      case 'NotEnrolled':
        return BioAuthResult.notEnrolled;
      case 'NotAvailable':
        return BioAuthResult.notAvailable;
      case 'LockedOut':
      case 'PermanentlyLockedOut':
        return BioAuthResult.lockedOut;
      case 'UserCanceled':
      case 'userCanceled':
      case 'Canceled':
        return BioAuthResult.canceled;
      case 'auth_in_progress':
      case 'authInProgress':
        return BioAuthResult.busy;
      case 'no_activity':
      case 'no_fragment_activity':
        return BioAuthResult.unavailable;
      default:
        return BioAuthResult.failed;
    }
  }
}
