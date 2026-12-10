import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Status izin notifikasi sistem (v1.2.6).
enum NotificationPermissionStatus {
  /// Diizinkan. Termasuk perangkat Android < 13 (izin tidak diperlukan).
  granted,

  /// Ditolak, tapi masih bisa diminta lagi lewat tombol.
  denied,

  /// Ditolak permanen / dibatasi — hanya bisa diubah lewat Pengaturan HP.
  permanentlyDenied,

  /// Plugin tidak tersedia (mis. di test) — kartu disembunyikan.
  notApplicable,
}

/// Kunci: sudah pernah meminta izin (supaya tidak ditanya berulang-ulang).
const String kNotifPermAskedKey = 'yafi_notif_perm_asked';

/// Petakan status permission_handler ke status aplikasi (fungsi murni).
NotificationPermissionStatus mapNotificationStatus(PermissionStatus status) {
  switch (status) {
    case PermissionStatus.granted:
    case PermissionStatus.limited:
    case PermissionStatus.provisional:
      return NotificationPermissionStatus.granted;
    case PermissionStatus.permanentlyDenied:
    case PermissionStatus.restricted:
      return NotificationPermissionStatus.permanentlyDenied;
    case PermissionStatus.denied:
      return NotificationPermissionStatus.denied;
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
/// - Semua pemanggilan plugin dibungkus try/catch: bila plugin tidak
///   tersedia → notApplicable (kartu disembunyikan), tidak pernah crash.
class NotificationPermission {
  NotificationPermission._();

  /// Status izin saat ini.
  static Future<NotificationPermissionStatus> status() async {
    try {
      return mapNotificationStatus(await Permission.notification.status);
    } catch (_) {
      return NotificationPermissionStatus.notApplicable;
    }
  }

  /// Minta izin (dipanggil hanya dari tombol di layar Notifikasi).
  /// Menandai sudah-pernah-diminta. Mengembalikan status sesudahnya.
  static Future<NotificationPermissionStatus> request() async {
    try {
      final result =
          mapNotificationStatus(await Permission.notification.request());
      await _markAsked();
      return result;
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

  /// Buka Pengaturan aplikasi di HP (untuk izin yang ditolak permanen).
  static Future<void> openSettings() async {
    try {
      await openAppSettings();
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
