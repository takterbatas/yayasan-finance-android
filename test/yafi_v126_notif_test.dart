import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yayasan_finance/data/notification_permission.dart';

/// Test v1.2.6 — Izin notifikasi sistem (POST_NOTIFICATIONS, Android 13+).
///
/// Revisi v1.2.6: permission_handler DIHAPUS (merusak build — lihat catatan
/// di lib/data/notification_permission.dart). Izin kini lewat MethodChannel
/// 'yafi/notification_permission' ke MainActivity.kt. Yang diuji:
/// - Pemetaan jawaban string channel → status aplikasi (termasuk ambiguitas
///   'deniedNeverAskAgain': denied bila belum pernah diminta, permanen bila
///   sudah pernah diminta).
/// - Tombol "Aktifkan notifikasi" hanya tampil bila status denied.
/// - `status()`/`request()` memakai channel yang di-mock; tanpa handler
///   channel → notApplicable tanpa throw; `request()` menandai
///   sudah-pernah-diminta.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('yafi/notification_permission');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  void mockChannel(Object? Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(
        channel, (MethodCall call) async => handler(call));
  }

  group('mapNotificationStatus', () {
    test("'granted' → granted", () {
      expect(mapNotificationStatus('granted'),
          NotificationPermissionStatus.granted);
    });

    test("'denied' → denied", () {
      expect(mapNotificationStatus('denied'),
          NotificationPermissionStatus.denied);
    });

    test("'deniedNeverAskAgain' + belum pernah diminta → denied", () {
      expect(
          mapNotificationStatus('deniedNeverAskAgain', hasAsked: false),
          NotificationPermissionStatus.denied);
    });

    test("'deniedNeverAskAgain' + sudah pernah diminta → permanentlyDenied",
        () {
      expect(
          mapNotificationStatus('deniedNeverAskAgain', hasAsked: true),
          NotificationPermissionStatus.permanentlyDenied);
    });

    test("jawaban tidak dikenal → notApplicable", () {
      expect(mapNotificationStatus('aneh'),
          NotificationPermissionStatus.notApplicable);
      expect(mapNotificationStatus(''),
          NotificationPermissionStatus.notApplicable);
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

  group('dengan channel di-mock', () {
    test("status() 'granted' → granted", () async {
      mockChannel((_) => 'granted');
      expect(await NotificationPermission.status(),
          NotificationPermissionStatus.granted);
    });

    test("status() 'deniedNeverAskAgain' + belum diminta → denied", () async {
      mockChannel((_) => 'deniedNeverAskAgain');
      expect(await NotificationPermission.status(),
          NotificationPermissionStatus.denied);
    });

    test("status() 'deniedNeverAskAgain' + sudah diminta → permanentlyDenied",
        () async {
      SharedPreferences.setMockInitialValues({kNotifPermAskedKey: true});
      mockChannel((_) => 'deniedNeverAskAgain');
      expect(await NotificationPermission.status(),
          NotificationPermissionStatus.permanentlyDenied);
    });

    test("request() menandai sudah-diminta dan mengembalikan hasil channel",
        () async {
      mockChannel((call) {
        expect(call.method, 'request');
        return 'granted';
      });
      expect(await NotificationPermission.hasAsked(), isFalse);
      expect(await NotificationPermission.request(),
          NotificationPermissionStatus.granted);
      expect(await NotificationPermission.hasAsked(), isTrue);
    });

    test("openSettings() memanggil method channel tanpa throw", () async {
      var called = false;
      mockChannel((call) {
        if (call.method == 'openSettings') called = true;
        return null;
      });
      await NotificationPermission.openSettings();
      expect(called, isTrue);
    });
  });

  group('tanpa channel (lingkungan test)', () {
    test('status() → notApplicable, tidak throw', () async {
      expect(await NotificationPermission.status(),
          NotificationPermissionStatus.notApplicable);
    });

    test('request() menandai sudah-diminta, tidak throw', () async {
      expect(await NotificationPermission.hasAsked(), isFalse);
      final result = await NotificationPermission.request();
      expect(result, NotificationPermissionStatus.notApplicable);
      expect(await NotificationPermission.hasAsked(), isTrue);
    });
  });
}
