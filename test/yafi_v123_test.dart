import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yayasan_finance/data/pin_store.dart';

/// Test v1.2.3 — sidik jari tidak pernah bisa diaktifkan (bukti HP user:
/// Diagnostik "weak, strong" terdeteksi tapi pemeriksaan terakhir
/// no_fragment_activity):
/// - Akar: MainActivity extends FlutterActivity, padahal local_auth_android
///   butuh FragmentActivity untuk menampilkan BiometricPrompt; authenticate()
///   selalu melempar PlatformException 'no_fragment_activity'.
/// - Perbaikan: MainActivity : FlutterFragmentActivity (file Kotlin —
///   diverifikasi TIDAK ditimpa `flutter create`, lihat IMPLEMENTATION_STATUS).
/// - Pesan "Aplikasi sedang tidak aktif..." yang menyesatkan diganti dengan
///   penjelasan bahwa layar aplikasi tidak bisa menampilkan dialog sidik jari.
/// - Test di sini: pemetaan kode no_fragment_activity / no_activity ke
///   BioAuthResult.unavailable dengan kode mentah dibawa (bukan generik),
///   dan TIDAK ada percobaan ke-2 yang sia-sia (lingkungan tidak memungkinkan).

/// Antrean hasil untuk pemanggilan 'authenticate' berikutnya pada channel
/// local_auth. Elemen bisa berupa bool (hasil) atau Exception (dilempar).
/// Bila antrean kosong, authenticate mengembalikan true.
final List<dynamic> _authScript = [];

/// Mock channel local_auth ('plugins.flutter.io/local_auth').
void _mockLocalAuth() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/local_auth'),
    (MethodCall call) async {
      switch (call.method) {
        case 'isDeviceSupported':
          return true;
        case 'canCheckBiometrics':
          return true;
        case 'getAvailableBiometrics':
          return ['fingerprint'];
        case 'authenticate':
          if (_authScript.isNotEmpty) {
            final next = _authScript.removeAt(0);
            if (next is Exception) throw next;
            return next;
          }
          return true;
        case 'stopAuthentication':
          return false;
        default:
          return null;
      }
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    _authScript.clear();
    _mockLocalAuth();
  });

  group('BiometricAuth v1.2.3 — no_fragment_activity', () {
    test('no_fragment_activity → unavailable, kode mentah dibawa', () async {
      _authScript.add(PlatformException(code: 'no_fragment_activity'));
      final outcome = await BiometricAuth().authenticateDetailed();
      expect(outcome.result, BioAuthResult.unavailable);
      expect(outcome.code, 'no_fragment_activity');
      expect(outcome.isSuccess, isFalse);
    });

    test('no_fragment_activity TIDAK dicoba ulang (percobaan ke-2 sia-sia)', () async {
      // Bila percobaan ke-2 (longgar) dijalankan, mock mengembalikan true
      // dari antrean kosong dan hasilnya jadi success — yang TIDAK boleh
      // terjadi untuk lingkungan yang tidak memungkinkan.
      _authScript.add(PlatformException(code: 'no_fragment_activity'));
      final outcome = await BiometricAuth().authenticateDetailed();
      expect(outcome.result, BioAuthResult.unavailable);
      expect(_authScript, isEmpty);
    });

    test('no_activity → unavailable, kode mentah dibawa', () async {
      _authScript.add(PlatformException(code: 'no_activity'));
      final outcome = await BiometricAuth().authenticateDetailed();
      expect(outcome.result, BioAuthResult.unavailable);
      expect(outcome.code, 'no_activity');
    });

    test('authenticate() (bool) false bila dialog tidak bisa ditampilkan', () async {
      _authScript.add(PlatformException(code: 'no_fragment_activity'));
      expect(await BiometricAuth().authenticate(), isFalse);
    });
  });
}
