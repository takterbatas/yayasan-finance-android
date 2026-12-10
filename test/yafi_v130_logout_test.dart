import 'package:flutter_test/flutter_test.dart';
import 'package:yayasan_finance/data/pin_store.dart';
import 'package:yayasan_finance/screens/splash_screen.dart';

/// Test v1.3.0 — rute setelah "Keluar" (bug 2026-12-10):
/// handler "Keluar" dulu hardcode '/login', sehingga pengguna yang sudah
/// mengatur PIN malah melihat form username/password, bukan layar kunci.
/// `resolveRouteAfterLogout()` harus mengembalikan '/pin-unlock' bila
/// pengguna terakhir punya PIN — sama seperti buka aplikasi tanpa sesi.

class _FakePinStore extends PinStore {
  final String? lastId;
  final bool pin;
  _FakePinStore({this.lastId, this.pin = false});
  @override
  Future<bool> hasPin(String userId) async => pin;
  @override
  Future<String?> lastUserId() async => lastId;
}

void main() {
  group('resolveRouteAfterLogout v1.3.0 — layar kunci setelah Keluar', () {
    test('pengguna terakhir punya PIN → /pin-unlock', () async {
      final route = await resolveRouteAfterLogout(
        store: _FakePinStore(lastId: 'u-bendahara', pin: true),
      );
      expect(route, '/pin-unlock');
    });

    test('pengguna terakhir tanpa PIN → /login', () async {
      final route = await resolveRouteAfterLogout(
        store: _FakePinStore(lastId: 'u-bendahara', pin: false),
      );
      expect(route, '/login');
    });

    test('tanpa pengguna terakhir → /login', () async {
      final route = await resolveRouteAfterLogout(
        store: _FakePinStore(lastId: null),
      );
      expect(route, '/login');
    });
  });
}
