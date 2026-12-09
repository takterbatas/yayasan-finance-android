import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yayasan_finance/data/pin_store.dart';
import 'package:yayasan_finance/data/repository.dart';
import 'package:yayasan_finance/models/models.dart';
import 'package:yayasan_finance/providers/app_state.dart';
import 'package:yayasan_finance/screens/pin_unlock_screen.dart';

/// Test v1.2.2 — bug PIN 5/6 digit selalu "PIN salah":
/// - Panjang PIN tersimpan saat setup; layar kunci memverifikasi HANYA saat
///   digit == panjang tersimpan (bukan di digit ke-4).
/// - PIN lama tanpa panjang tersimpan → kirim manual (tombol ✓) dan panjang
///   tersimpan setelah berhasil dibuka.
/// - PIN salah → pesan + sisa percobaan (aturan kunci 5 menit tetap).

/// Repo palsu: hanya getUserById + loginAudit yang dipakai alur kunci.
class _PinTestRepo implements FinanceRepository {
  final AppUser user;
  _PinTestRepo(this.user);
  @override
  Future<AppUser?> getUserById(String id) async => id == user.id ? user : null;
  @override
  Future<void> loginAudit(AppUser u) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _testUser = AppUser(
  id: 'u1',
  name: 'Ahmad Fauzi',
  email: 'bendahara@yayasan.or.id',
  username: 'bendahara',
  role: 'bendahara',
);

/// Secure storage tiruan (in-memory) untuk method channel
/// 'plugins.it_nomads.com/flutter_secure_storage'.
final Map<String, String> _secure = {};

void _mockSecureStorage() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (MethodCall call) async {
      final args = (call.arguments as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
      switch (call.method) {
        case 'read':
          return _secure[args['key'] as String?];
        case 'write':
          _secure[args['key'] as String] = args['value'] as String;
          return null;
        case 'delete':
          _secure.remove(args['key'] as String?);
          return null;
        case 'deleteAll':
          _secure.clear();
          return null;
        case 'readAll':
          return Map<String, String>.from(_secure);
        case 'containsKey':
          return _secure.containsKey(args['key'] as String?);
        default:
          return null;
      }
    },
  );
}

/// Antrean hasil untuk pemanggilan 'authenticate' berikutnya pada channel
/// local_auth. Elemen bisa berupa bool (hasil) atau Exception (dilempar).
/// Bila antrean kosong, authenticate mengembalikan true.
final List<dynamic> _authScript = [];

/// Mock channel local_auth ('plugins.flutter.io/local_auth').
/// WAJIB ada: PinUnlockScreen._init memanggil BiometricAuth().isAvailable,
/// dan tanpa mock, pemanggilan channel yang tidak ditangani menggantung
/// di lingkungan test sehingga layar kunci tidak pernah selesai dimuat.
void _mockLocalAuth({bool supported = true, List<String> enrolled = const ['fingerprint']}) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/local_auth'),
    (MethodCall call) async {
      switch (call.method) {
        case 'isDeviceSupported':
          return supported;
        case 'getAvailableBiometrics':
          return enrolled;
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

Future<void> _pumpLockScreen(WidgetTester tester, AppState app) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: app,
      child: MaterialApp(
        initialRoute: '/pin-unlock',
        routes: {
          '/pin-unlock': (_) => const PinUnlockScreen(),
          '/home': (_) => const Scaffold(body: Center(child: Text('BERANDA'))),
          '/login': (_) => const Scaffold(body: Center(child: Text('LOGIN'))),
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  // Layar kunci termuat dengan nama pengguna terakhir.
  expect(find.text('Ahmad Fauzi'), findsOneWidget);
}

Future<void> _tapDigits(WidgetTester tester, String digits) async {
  for (final d in digits.split('')) {
    await tester.tap(find.text(d));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    _secure.clear();
    _authScript.clear();
    _mockSecureStorage();
    _mockLocalAuth();
  });

  group('shouldAutoVerifyPin — logika murni v1.2.2', () {
    test('verifikasi tepat saat digit == panjang tersimpan', () {
      expect(shouldAutoVerifyPin(typedLength: 4, storedLength: 4), isTrue);
      expect(shouldAutoVerifyPin(typedLength: 3, storedLength: 4), isFalse);
      expect(shouldAutoVerifyPin(typedLength: 4, storedLength: 5), isFalse,
          reason: 'PIN 5 digit TIDAK boleh diverifikasi di digit ke-4');
      expect(shouldAutoVerifyPin(typedLength: 5, storedLength: 5), isTrue);
      expect(shouldAutoVerifyPin(typedLength: 5, storedLength: 6), isFalse);
      expect(shouldAutoVerifyPin(typedLength: 6, storedLength: 6), isTrue);
    });

    test('PIN lama tanpa panjang tersimpan tidak pernah auto-verifikasi', () {
      expect(shouldAutoVerifyPin(typedLength: 4, storedLength: null), isFalse);
      expect(shouldAutoVerifyPin(typedLength: 5, storedLength: null), isFalse);
      expect(shouldAutoVerifyPin(typedLength: 6, storedLength: null), isFalse);
    });
  });

  group('BiometricAuth v1.2.2', () {
    test('isAvailable true bila perangkat mendukung + bisa dicek', () async {
      expect(await BiometricAuth().isAvailable, isTrue);
    });

    test('authenticateDetailed berhasil walaupun daftar biometrik kosong', () async {
      // Inti perbaikan v1.2.2: getAvailableBiometrics() yang kosong BUKAN
      // vonis "belum terdaftar" — jalur aktivasi tidak lagi memeriksa
      // daftar itu sama sekali, jadi authenticate langsung berhasil.
      // (Di lingkungan test, platform default menurunkan canCheckBiometrics
      // dari daftar, sehingga isAvailable tidak bisa dipakai untuk kasus
      // ini; di Android asli canCheckBiometrics = ada hardware.)
      _mockLocalAuth(enrolled: const []);
      final outcome = await BiometricAuth().authenticateDetailed();
      expect(outcome.isSuccess, isTrue);
    });

    test('isAvailable false bila isDeviceSupported false', () async {
      _mockLocalAuth(supported: false);
      expect(await BiometricAuth().isAvailable, isFalse);
    });

    test('authenticateDetailed: ketat gagal lalu longgar berhasil (sensor lemah)', () async {
      _authScript.addAll([false, true]);
      final outcome = await BiometricAuth().authenticateDetailed();
      expect(outcome.isSuccess, isTrue);
      expect(outcome.usedDeviceCredentialFallback, isTrue);
    });

    test('authenticateDetailed: kedua percobaan gagal → failed', () async {
      _authScript.addAll([false, false]);
      final outcome = await BiometricAuth().authenticateDetailed();
      expect(outcome.result, BioAuthResult.failed);
      expect(outcome.isSuccess, isFalse);
    });

    test('authenticateDetailed: notEnrolled pada mode ketat dicoba ulang longgar', () async {
      // Mode ketat melaporkan NotEnrolled bila hanya biometrik LEMAH yang
      // terdaftar; percobaan longgar harus tetap dicoba.
      _authScript.add(PlatformException(code: 'NotEnrolled'));
      final outcome = await BiometricAuth().authenticateDetailed();
      expect(outcome.isSuccess, isTrue);
      expect(outcome.usedDeviceCredentialFallback, isTrue);
    });

    test('authenticateDetailed: LockedOut tidak dicoba ulang', () async {
      _authScript.add(PlatformException(code: 'LockedOut'));
      final outcome = await BiometricAuth().authenticateDetailed();
      expect(outcome.result, BioAuthResult.lockedOut);
      expect(outcome.code, 'LockedOut');
      expect(_authScript, isEmpty); // tidak ada percobaan ke-2
    });

    test('authenticateDetailed: kode tak terpetakan dibawa mentah (bukan generik)', () async {
      _authScript.add(PlatformException(code: 'auth_in_progress'));
      final outcome = await BiometricAuth().authenticateDetailed();
      expect(outcome.result, BioAuthResult.busy);
      expect(outcome.code, 'auth_in_progress');
    });

    test('authenticateDetailed: perangkat tidak didukung → notAvailable', () async {
      _mockLocalAuth(supported: false);
      final outcome = await BiometricAuth().authenticateDetailed();
      expect(outcome.result, BioAuthResult.notAvailable);
    });

    test('deviceStatus mengembalikan status perangkat apa adanya', () async {
      final status = await BiometricAuth().deviceStatus();
      expect(status.supported, isTrue);
      expect(status.canCheck, isTrue);
      expect(status.enrolled, ['fingerprint']);
      expect(status.errorCode, isNull);
    });
  });

  group('PinStore v1.2.2 — panjang PIN tersimpan', () {
    test('setPin menyimpan panjang; clearPin menghapusnya', () async {
      SharedPreferences.setMockInitialValues({'yafi_last_user_id': 'u1'});
      final store = PinStore();
      await store.setPin('u1', '12345');
      expect(await store.pinLength('u1'), 5);
      expect(await store.hasPin('u1'), isTrue);
      expect(await store.verifyPin('u1', '12345'), isTrue);
      expect(await store.verifyPin('u1', '1234'), isFalse);
      await store.clearPin('u1');
      expect(await store.pinLength('u1'), isNull);
      expect(await store.hasPin('u1'), isFalse);
    });

    test('setPinLength menolak panjang di luar 4–6', () async {
      SharedPreferences.setMockInitialValues({});
      final store = PinStore();
      await store.setPinLength('u1', 3);
      expect(await store.pinLength('u1'), isNull);
      await store.setPinLength('u1', 6);
      expect(await store.pinLength('u1'), 6);
    });
  });

  group('PinUnlockScreen v1.2.2 — buka kunci PIN 4/5/6 digit', () {
    testWidgets('PIN 4 digit berhasil dibuka', (tester) async {
      SharedPreferences.setMockInitialValues({'yafi_last_user_id': 'u1'});
      await PinStore().setPin('u1', '1234');
      await _pumpLockScreen(tester, AppState(repo: _PinTestRepo(_testUser)));
      await _tapDigits(tester, '1234');
      expect(find.text('BERANDA'), findsOneWidget);
    });

    testWidgets('PIN 5 digit berhasil dibuka (bug: dulu salah di digit ke-4)',
        (tester) async {
      SharedPreferences.setMockInitialValues({'yafi_last_user_id': 'u1'});
      await PinStore().setPin('u1', '12345');
      await _pumpLockScreen(tester, AppState(repo: _PinTestRepo(_testUser)));
      // Setelah 4 digit: TIDAK boleh ada error dan TIDAK boleh masuk —
      // verifikasi baru terjadi di digit ke-5.
      await _tapDigits(tester, '1234');
      expect(find.text('BERANDA'), findsNothing);
      expect(find.textContaining('PIN salah'), findsNothing);
      await _tapDigits(tester, '5');
      expect(find.text('BERANDA'), findsOneWidget);
    });

    testWidgets('PIN 6 digit berhasil dibuka', (tester) async {
      SharedPreferences.setMockInitialValues({'yafi_last_user_id': 'u1'});
      await PinStore().setPin('u1', '123456');
      await _pumpLockScreen(tester, AppState(repo: _PinTestRepo(_testUser)));
      await _tapDigits(tester, '12345');
      expect(find.text('BERANDA'), findsNothing);
      expect(find.textContaining('PIN salah'), findsNothing);
      await _tapDigits(tester, '6');
      expect(find.text('BERANDA'), findsOneWidget);
    });

    testWidgets('PIN salah menampilkan pesan + sisa percobaan', (tester) async {
      SharedPreferences.setMockInitialValues({'yafi_last_user_id': 'u1'});
      await PinStore().setPin('u1', '12345');
      await _pumpLockScreen(tester, AppState(repo: _PinTestRepo(_testUser)));
      await _tapDigits(tester, '12344');
      expect(find.text('PIN salah. Sisa percobaan: 4.'), findsOneWidget);
      expect(find.text('BERANDA'), findsNothing);
    });

    testWidgets('PIN lama tanpa panjang tersimpan: kirim manual berhasil dan panjang tersimpan',
        (tester) async {
      SharedPreferences.setMockInitialValues({'yafi_last_user_id': 'u1'});
      // Tulis hash PIN langsung TANPA panjang (seperti PIN v1.2.0/v1.2.1).
      const storage = FlutterSecureStorage();
      await storage.write(key: 'yafi_pin_hash_u1', value: PinStore.pinHash('1234', 'u1'));
      expect(await PinStore().pinLength('u1'), isNull);
      await _pumpLockScreen(tester, AppState(repo: _PinTestRepo(_testUser)));
      // Ketik 4 digit: tidak ada verifikasi otomatis.
      await _tapDigits(tester, '1234');
      expect(find.text('BERANDA'), findsNothing);
      expect(find.textContaining('PIN salah'), findsNothing);
      // Kirim manual lewat tombol centang di keypad (layar kunci yang
      // diperbesar perlu di-scroll dulu di viewport test 800×600).
      await tester.ensureVisible(find.byIcon(Icons.check).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.check).first);
      await tester.pumpAndSettle();
      expect(find.text('BERANDA'), findsOneWidget);
      // Panjang PIN kini tersimpan untuk buka berikutnya.
      expect(await PinStore().pinLength('u1'), 4);
    });
  });
}
