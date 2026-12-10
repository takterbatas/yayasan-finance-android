import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yayasan_finance/data/notification_permission.dart';

/// Test v1.2.6 — Izin notifikasi sistem (POST_NOTIFICATIONS, Android 13+).
///
/// Yang diuji (tanpa perangkat — plugin tidak tersedia di `flutter test`,
/// jadi pemanggilan plugin harus jatuh ke notApplicable tanpa crash):
/// - Pemetaan status permission_handler → status aplikasi.
/// - Tombol "Aktifkan notifikasi" hanya tampil bila status denied.
/// - `request()` menandai sudah-pernah-diminta (tidak ditanya berulang)
///   dan `status()` tidak pernah throw di lingkungan tanpa plugin.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('mapNotificationStatus', () {
    test('granted/limited/provisional → granted', () {
      expect(mapNotificationStatus(PermissionStatus.granted),
          NotificationPermissionStatus.granted);
      expect(mapNotificationStatus(PermissionStatus.limited),
          NotificationPermissionStatus.granted);
      expect(mapNotificationStatus(PermissionStatus.provisional),
          NotificationPermissionStatus.granted);
    });

    test('denied → denied', () {
      expect(mapNotificationStatus(PermissionStatus.denied),
          NotificationPermissionStatus.denied);
    });

    test('permanentlyDenied/restricted → permanentlyDenied', () {
      expect(mapNotificationStatus(PermissionStatus.permanentlyDenied),
          NotificationPermissionStatus.permanentlyDenied);
      expect(mapNotificationStatus(PermissionStatus.restricted),
          NotificationPermissionStatus.permanentlyDenied);
    });
  });

  group('shouldShowNotificationRequest', () {
    test('hanya denied yang menampilkan tombol minta izin', () {
      expect(
          shouldShowNotificationRequest(
              NotificationPermissionStatus.denied),
          isTrue);
      expect(
          shouldShowNotificationRequest(
              NotificationPermissionStatus.granted),
          isFalse);
      expect(
          shouldShowNotificationRequest(
              NotificationPermissionStatus.permanentlyDenied),
          isFalse);
      expect(
          shouldShowNotificationRequest(
              NotificationPermissionStatus.notApplicable),
          isFalse);
    });
  });

  group('tanpa plugin (lingkungan test)', () {
    test('status() → notApplicable, tidak throw', () async {
      expect(await NotificationPermission.status(),
          NotificationPermissionStatus.notApplicable);
    });

    test('request() menandai sudah-diminta, tidak throw, tidak minta ulang', () async {
      expect(await NotificationPermission.hasAsked(), isFalse);
      final result = await NotificationPermission.request();
      expect(result, NotificationPermissionStatus.notApplicable);
      expect(await NotificationPermission.hasAsked(), isTrue);
    });
  });
}
