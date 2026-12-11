import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yayasan_finance/data/pin_store.dart';
import 'package:yayasan_finance/data/repository.dart';
import 'package:yayasan_finance/models/models.dart';
import 'package:yayasan_finance/providers/app_state.dart';
import 'package:yayasan_finance/screens/form_pages.dart';
import 'package:yayasan_finance/screens/splash_screen.dart';
import 'package:yayasan_finance/screens/transaction_detail_screen.dart';

/// Test v1.2.1:
/// - Routing splash: tanpa sesi tapi PIN ada → layar kunci.
/// - logout() mempertahankan PIN/lastUser/biometrik (hanya kunci sesi yang
///   dihapus).
/// - TextInputPage mengembalikan nilai yang diketik (pengganti dialog input).
/// - Detail transaksi dengan txId yang tidak ada → halaman "tidak
///   ditemukan", BUKAN crash/layar blank (bug notifikasi 2026-12-10).

class _FakePinStore extends PinStore {
  final String? lastId;
  final bool pin;
  _FakePinStore({this.lastId, this.pin = false});
  @override
  Future<bool> hasPin(String userId) async => pin;
  @override
  Future<String?> lastUserId() async => lastId;
}

/// Repo palsu: getTx selalu null (transaksi tidak ada / sudah dihapus).
/// Metode lain tidak pernah dipanggil layar detail dalam kondisi ini.
class _NullTxRepo implements FinanceRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  @override
  Future<Tx?> getTx(String id) async => null;
}

void main() {
  group('resolveStartRoute v1.2.1 — layar kunci tanpa sesi', () {
    test('tanpa sesi + pengguna terakhir punya PIN → /pin-unlock', () async {
      final route = await resolveStartRoute(
        loggedIn: false,
        sessionUserId: null,
        store: _FakePinStore(lastId: 'u-bendahara', pin: true),
      );
      expect(route, '/pin-unlock');
    });

    test('tanpa sesi + pengguna terakhir tanpa PIN → /login', () async {
      final route = await resolveStartRoute(
        loggedIn: false,
        sessionUserId: null,
        store: _FakePinStore(lastId: 'u-bendahara', pin: false),
      );
      expect(route, '/login');
    });

    test('tanpa sesi + tanpa pengguna terakhir → /login', () async {
      final route = await resolveStartRoute(
        loggedIn: false,
        sessionUserId: null,
        store: _FakePinStore(lastId: null),
      );
      expect(route, '/login');
    });

    test('sesi hidup + PIN aktif → /pin-unlock', () async {
      final route = await resolveStartRoute(
        loggedIn: true,
        sessionUserId: 'u-bendahara',
        store: _FakePinStore(pin: true),
      );
      expect(route, '/pin-unlock');
    });

    test('sesi hidup tanpa PIN → /home', () async {
      final route = await resolveStartRoute(
        loggedIn: true,
        sessionUserId: 'u-bendahara',
        store: _FakePinStore(pin: false),
      );
      expect(route, '/home');
    });
  });

  group('logout() v1.2.1 — PIN/lastUser/biometrik dipertahankan', () {
    test('hanya kunci sesi yang dihapus', () async {
      SharedPreferences.setMockInitialValues({
        'session_user_id': 'u-bendahara',
        'session_user_name': 'Ahmad Fauzi',
        'session_user_email': 'bendahara@yayasan.or.id',
        'session_username': 'bendahara',
        'session_user_role': 'bendahara',
        'session_user_unit': 'MTs Al-Ihsan',
        'yafi_last_user_id': 'u-bendahara',
        'yafi_bio_enabled_u-bendahara': true,
      });
      final app = AppState();
      await app.logout();
      final prefs = await SharedPreferences.getInstance();
      for (final k in [
        'session_user_id',
        'session_user_name',
        'session_user_email',
        'session_username',
        'session_user_role',
        'session_user_unit',
      ]) {
        expect(prefs.get(k), isNull, reason: 'kunci sesi $k harus terhapus');
      }
      expect(prefs.getString('yafi_last_user_id'), 'u-bendahara',
          reason: 'pengguna terakhir harus dipertahankan untuk layar kunci');
      expect(prefs.getBool('yafi_bio_enabled_u-bendahara'), isTrue,
          reason: 'pengaturan biometrik harus dipertahankan');
    });
  });

  group('TextInputPage v1.2.1 — halaman pengganti dialog input', () {
    testWidgets('mengembalikan nilai yang diketik', (tester) async {
      String? returned;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  returned = await Navigator.push<String>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const TextInputPage(
                        title: 'Alasan perubahan',
                        label: 'Alasan',
                        hint: 'Contoh: jumlah salah ketik',
                        required: true,
                        buttonLabel: 'Kirim Permintaan',
                      ),
                    ),
                  );
                },
                child: const Text('Buka'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Buka'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Jumlah salah ketik');
      await tester.tap(find.text('Kirim Permintaan'));
      await tester.pumpAndSettle();
      expect(returned, 'Jumlah salah ketik');
    });

    testWidgets('field wajib yang kosong menampilkan error dan tidak menutup halaman',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: TextInputPage(
          title: 'Alasan perubahan',
          label: 'Alasan',
          required: true,
          buttonLabel: 'Kirim Permintaan',
        ),
      ));
      await tester.tap(find.text('Kirim Permintaan'));
      await tester.pump();
      expect(find.text('Alasan wajib diisi.'), findsOneWidget);
      expect(find.text('Alasan perubahan'), findsOneWidget);
    });
  });

  group('TransactionDetailScreen v1.2.1 — txId tidak ditemukan', () {
    testWidgets('menampilkan halaman "tidak ditemukan", bukan crash/layar blank',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'session_user_id': 'u-admin',
        'session_user_name': 'Administrator',
        'session_user_email': 'admin@yayasan.or.id',
        'session_username': 'admin',
        'session_user_role': 'super_admin',
      });
      final app = AppState(repo: _NullTxRepo());
      await app.restoreSession();
      expect(app.user, isNotNull);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: const MaterialApp(
            home: TransactionDetailScreen(txId: 'tx-sudah-dihapus'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Transaksi tidak ditemukan'), findsOneWidget);
      expect(find.text('Kembali'), findsOneWidget);
      // Tombol Kembali berfungsi (menutup halaman tanpa crash).
      await tester.tap(find.text('Kembali'));
      await tester.pumpAndSettle();
    });
  });
}
