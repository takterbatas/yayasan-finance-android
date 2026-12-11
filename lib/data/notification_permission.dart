import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Status izin notifikasi sistem (v1.2.6).
enum NotificationPermissionStatus {
  /// Diizinkan. Termasuk perangkat Android < 13 (izin tidak diperlukan).
  granted,

  /// Ditolak, tapi masih bisa diminta lagi lewat tombol.
  denied,

  /// Ditolak permanen / dibatasi — hanya bisa diubah lewat Pengaturan HP.
  permanentlyDenied,

  /// Channel native tidak tersedia (mis. di test) — kartu disembunyikan.
  notApplicable,
}

/// Kunci: sudah pernah meminta izin (supaya tidak ditanya berulang-ulang).
const String kNotifPermAskedKey = 'yafi_notif_perm_asked';

/// Channel ke MainActivity (v1.2.6, ganti permission_handler yang merusak
/// build — lihat catatan di bawah).
const MethodChannel _channel =
    MethodChannel('yafi/notification_permission');

/// Petakan jawaban string dari channel native ke status aplikasi
/// (fungsi murni).
///
/// Native mengirim: 'granted' | 'denied' | 'deniedNeverAskAgain' |
/// 'notApplicable'. 'deniedNeverAskAgain' ambigu di Android — pertama kali
/// (belum pernah diminta) artinya masih bisa diminta, jadi dipetakan ke
/// denied; bila sudah pernah diminta, berarti ditolak permanen.
NotificationPermissionStatus mapNotificationStatus(String raw,
    {bool hasAsked = false}) {
  switch (raw) {
    case 'granted':
      return NotificationPermissionStatus.granted;
    case 'denied':
      return NotificationPermissionStatus.denied;
    case 'deniedNeverAskAgain':
      return hasAsked
          ? NotificationPermissionStatus.permanentlyDenied
          : NotificationPermissionStatus.denied;
    default:
      return NotificationPermissionStatus.notApplicable;
  }
}

/// Apakah tombol "Aktifkan notifikasi" perlu ditampilkan (fungsi murni):
/// hanya bila status masih bisa diminta (denied). Bila granted → tampilkan
/// status aktif; bila permanen → tombol "Buka Pengaturan HP".
bool shouldShowNotificationRequest(NotificationPermissionStatus status) =>
    status == NotificationPermissionStatus.denied;

/// Pembantu izin notifikasi sistem (v1.2.6).
///
/// Aturan (DESIGN_STANDARDS.md — izin hanya saat dibutuhkan, dengan
/// penjelasan; tangani penolakan):
/// - Android < 13: izin tidak diperlukan → status selalu granted.
/// - Android 13+: diminta HANYA saat pengguna mengetuk "Aktifkan
///   notifikasi" di layar Notifikasi (dengan penjelasan) — TIDAK pernah
///   diminta di splash / sebelum login / otomatis.
/// - Bila ditolak: notifikasi dalam aplikasi tetap jalan; tidak ada
///   permintaan ulang otomatis (hanya tombol di layar Notifikasi).
/// - Semua pemanggilan channel dibungkus try/catch: bila channel tidak
///   tersedia → notApplicable (kartu disembunyikan), tidak pernah crash.
///
/// Implementasi (v1.2.6 revisi): MethodChannel kecil di MainActivity.kt,
/// BUKAN paket permission_handler. Alasannya: permission_handler ^13.0.2
/// menarik permission_handler_android 14.1.1 yang memakai blok Gradle
/// `kotlin { compilerOptions { jvmTarget = JVM_17 } }` — butuh Kotlin
/// Gradle Plugin 2.0+, sedangkan proyek ini memakai KGP 1.9.22, sehingga
/// Build APK run #105 gagal (3 errors). Menurunkan permission_handler ke
/// 11.x juga tidak andal: permission_handler_android 12.0.1 memakai
/// buildscript AGP 4.1.0 + compileSdk 33 yang sudah tidak cocok dengan
/// proyek ini. Channel native hanya butuh POST_NOTIFICATIONS — satu izin —
/// jadi tidak ada alasan membawa plugin sebesar itu.
class NotificationPermission {
  NotificationPermission._();

  /// Status izin saat ini.
  static Future<NotificationPermissionStatus> status() async {
    try {
      final raw = await _channel.invokeMethod<String>('status');
      final asked = await hasAsked();
      return mapNotificationStatus(raw ?? 'notApplicable',
          hasAsked: asked);
    } catch (_) {
      return NotificationPermissionStatus.notApplicable;
    }
  }

  /// Minta izin (dipanggil hanya dari tombol di layar Notifikasi).
  /// Menandai sudah-pernah-diminta. Mengembalikan status sesudahnya.
  static Future<NotificationPermissionStatus> request() async {
    try {
      final askedBefore = await hasAsked();
      final raw = await _channel.invokeMethod<String>('request');
      await _markAsked();
      return mapNotificationStatus(raw ?? 'notApplicable',
          hasAsked: askedBefore);
    } catch (_) {
      await _markAsked();
      return NotificationPermissionStatus.notApplicable;
    }
  }

  /// Apakah izin ini sudah pernah diminta (supaya tidak ditanya berulang).
  static Future<bool> hasAsked() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(kNotifPermAskedKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Buka Pengaturan notifikasi aplikasi di HP (untuk izin yang ditolak
  /// permanen).
  static Future<void> openSettings() async {
    try {
      await _channel.invokeMethod<void>('openSettings');
    } catch (_) {
      // Abaikan — pengguna tetap bisa membuka Pengaturan HP manual.
    }
  }

  static Future<void> _markAsked() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kNotifPermAskedKey, true);
    } catch (_) {
      // Menandai sudah-diminta hanya catatan — kegagalannya tidak boleh
      // mengubah hasil permintaan izin.
    }
  }
}
