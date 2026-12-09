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

  static String pinHash(String pin, String userId) =>
      AppDb.hashPassword(pin, 'pin-$userId');

  Future<bool> hasPin(String userId) async =>
      (await _storage.read(key: _pinKey(userId))) != null;

  Future<void> setPin(String userId, String pin) async {
    if (pin.length < 4 || pin.length > 6 || int.tryParse(pin) == null) {
      throw StateError('PIN harus 4–6 digit angka.');
    }
    await _storage.write(key: _pinKey(userId), value: pinHash(pin, userId));
  }

  Future<bool> verifyPin(String userId, String pin) async {
    final stored = await _storage.read(key: _pinKey(userId));
    if (stored == null) return false;
    return stored == pinHash(pin, userId);
  }

  Future<void> clearPin(String userId) async {
    await _storage.delete(key: _pinKey(userId));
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

/// Hasil autentikasi biometrik yang dibedakan (v1.2.1): agar pesan ke
/// pengguna jelas — "belum ada sidik jari terdaftar" TIDAK boleh tampil
/// sebagai "verifikasi gagal".
enum BioAuthResult {
  success,
  notEnrolled, // perangkat mendukung, tapi belum ada sidik jari terdaftar
  notAvailable, // perangkat tidak mendukung biometrik
  lockedOut, // sidik jari terkunci sementara (terlalu banyak gagal)
  canceled, // pengguna membatalkan dialog biometrik
  failed, // verifikasi gagal (tidak cocok / error lain)
}

/// Pemeriksa biometrik perangkat (sidik jari / wajah). Semua pemanggilan
/// dibungkus try/catch — perangkat tanpa sensor atau tanpa kunci layar
/// mengembalikan false, dan opsi sidik jari disembunyikan dengan penjelasan.
class BiometricAuth {
  final LocalAuthentication _auth = LocalAuthentication();

  /// Perangkat mendukung biometrik DAN ada biometrik yang terdaftar.
  Future<bool> get isAvailable async {
    try {
      final supported = await _auth.isDeviceSupported();
      if (!supported) return false;
      final canCheck = await _auth.canCheckBiometrics;
      if (!canCheck) return false;
      final available = await _auth.getAvailableBiometrics();
      return available.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Minta autentikasi biometrik. Mengembalikan true bila berhasil.
  Future<bool> authenticate({String reason = 'Buka kunci YaFi dengan sidik jari'}) async =>
      (await authenticateDetailed(reason: reason)) == BioAuthResult.success;

  /// Seperti [authenticate], tapi membedakan penyebab gagal (v1.2.1).
  /// Periksa ketersediaan dulu: bila tidak ada biometrik terdaftar,
  /// kembalikan [BioAuthResult.notEnrolled] TANPA memanggil dialog sistem
  /// (yang pada sebagian perangkat langsung gagal dengan pesan generik).
  Future<BioAuthResult> authenticateDetailed({String reason = 'Buka kunci YaFi dengan sidik jari'}) async {
    try {
      final supported = await _auth.isDeviceSupported();
      if (!supported) return BioAuthResult.notAvailable;
      final canCheck = await _auth.canCheckBiometrics;
      if (!canCheck) return BioAuthResult.notAvailable;
      final available = await _auth.getAvailableBiometrics();
      if (available.isEmpty) return BioAuthResult.notEnrolled;
      final ok = await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
      );
      return ok ? BioAuthResult.success : BioAuthResult.failed;
    } on PlatformException catch (e) {
      switch (e.code) {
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
        default:
          return BioAuthResult.failed;
      }
    } catch (_) {
      return BioAuthResult.failed;
    }
  }
}
