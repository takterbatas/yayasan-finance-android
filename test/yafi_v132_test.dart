import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yayasan_finance/data/supabase_auth.dart';
import 'package:yayasan_finance/data/supabase_config.dart';
import 'package:yayasan_finance/models/models.dart';

/// Test v1.3.2 — dua perbaikan kecil (disetujui user 2026-12-10):
///
/// 1) Kartu akun demo DIHAPUS dari layar login — TIDAK ADA test widget
///    di sini; verifikasi lewat review kode + analyze: `demoAccounts`,
///    `_fillDemo`, dan teks "Akun demo" tidak lagi ada di
///    login_screen.dart, sementara akun demo-nya sendiri tetap ada di
///    database (hanya tampilannya yang dihapus).
/// 2) Pemetaan error `email_provider_disabled` (provider Email dimatikan
///    di Supabase Auth): GoTrue menolak sign-up HTTP 400 "Email signups
///    are disabled" dan sign-in HTTP 422 "Email logins are disabled".
///    Tanpa pemetaan, keduanya jatuh ke pesan generik "Gagal menghubungi
///    layanan login Supabase (HTTP 400)" dan penyebabnya tidak ketahuan.
///
/// Pure Dart + MockClient (seperti test v1.3.0): TIDAK ADA kredensial
/// nyata — URL + key semuanya PALSU.

/// URL + anon key PALSU untuk test — bukan key nyata.
const String _fakeAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.fake-payload-untuk-test-saja-bukan-key-nyata';
const _fakeConfig = SupabaseConfig(
  url: 'https://abcdefghijklmnopqrst.supabase.co',
  anonKey: _fakeAnonKey,
);

const _bendahara = AppUser(
  id: 'u-bendahara',
  name: 'Ahmad Fauzi',
  email: 'bendahara@yayasan.example',
  username: 'bendahara',
  role: 'bendahara',
);

/// Fake penyimpanan status Auth lokal (menggantikan tabel users di SQLite).
class _FakeLinkStore implements AuthLinkStore {
  final Map<String, ({String status, String? uid})> states = {};

  @override
  Future<({String status, String? uid})> authState(String userId) async =>
      states[userId] ?? (status: AuthLinkStatus.unregistered, uid: null);

  @override
  Future<void> setAuthState(String userId,
      {required String status, String? uid}) async {
    final old = states[userId];
    states[userId] = (status: status, uid: uid ?? old?.uid);
  }
}

/// MockClient GoTrue minimal: hanya signup + token(password).
MockClient _mockGoTrue({
  int signUpStatus = 200,
  Map<String, Object?>? signUpBody,
  int signInStatus = 200,
  Map<String, Object?>? signInBody,
  List<http.Request>? requests,
}) {
  return MockClient((request) async {
    requests?.add(request);
    final path = request.url.path;
    if (path.endsWith('/auth/v1/signup')) {
      return http.Response(jsonEncode(signUpBody ?? {}), signUpStatus,
          headers: {'content-type': 'application/json'});
    }
    if (path.endsWith('/auth/v1/token') &&
        request.url.queryParameters['grant_type'] == 'password') {
      return http.Response(jsonEncode(signInBody ?? {}), signInStatus,
          headers: {'content-type': 'application/json'});
    }
    return http.Response('endpoint tidak dikenal', 404);
  });
}

SupabaseAuth _authWithMock(MockClient client) => SupabaseAuth(
      client: client,
      config: _fakeConfig,
      sessionStore: MemoryAuthSessionStore(),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('v1.3.2 — email_provider_disabled', () {
    test('signUp 400 "Email signups are disabled" → emailProviderDisabled + pesan jelas',
        () async {
      final auth = _authWithMock(_mockGoTrue(
        signUpStatus: 400,
        signUpBody: {
          'code': 400,
          'error_code': 'email_provider_disabled',
          'msg': 'Email signups are disabled',
        },
      ));
      final result =
          await auth.signUp(username: 'bendahara', password: 'rahasia123');
      expect(result.outcome, AuthOutcome.emailProviderDisabled);
      expect(result.code, 'email_provider_disabled');
      expect(result.message, contains('nyalakan provider Email'));
      expect(result.message, contains('Confirm email'));
    });

    test('signIn 422 "Email logins are disabled" → emailProviderDisabled + pesan jelas',
        () async {
      final auth = _authWithMock(_mockGoTrue(
        signInStatus: 422,
        signInBody: {
          'code': 422,
          'error_code': 'email_provider_disabled',
          'msg': 'Email logins are disabled',
        },
      ));
      final result =
          await auth.signIn(username: 'bendahara', password: 'rahasia123');
      expect(result.outcome, AuthOutcome.emailProviderDisabled);
      expect(result.code, 'email_provider_disabled');
      expect(result.message, contains('nyalakan provider Email'));
    });

    test('signIn 400 tanpa error_code, pesan "Email logins are disabled" → tetap dipetakan',
        () async {
      final auth = _authWithMock(_mockGoTrue(
        signInStatus: 400,
        signInBody: {'msg': 'Email logins are disabled'},
      ));
      final result =
          await auth.signIn(username: 'bendahara', password: 'rahasia123');
      expect(result.outcome, AuthOutcome.emailProviderDisabled);
      expect(result.message, contains('nyalakan provider Email'));
    });

    test('linkOnLogin saat provider dimatikan → failed + pesan jelas, status tetap unregistered',
        () async {
      final store = _FakeLinkStore();
      final sessions = MemoryAuthSessionStore();
      final requests = <http.Request>[];
      final link = SupabaseAuthLink(
        auth: SupabaseAuth(
          client: _mockGoTrue(
            signInStatus: 422,
            signInBody: {
              'code': 422,
              'error_code': 'email_provider_disabled',
              'msg': 'Email logins are disabled',
            },
            signUpStatus: 400,
            signUpBody: {
              'code': 400,
              'error_code': 'email_provider_disabled',
              'msg': 'Email signups are disabled',
            },
            requests: requests,
          ),
          config: _fakeConfig,
          sessionStore: sessions,
        ),
        store: store,
      );
      final result =
          await link.linkOnLogin(user: _bendahara, password: 'rahasia123');
      expect(result.isLinked, isFalse);
      expect(result.outcome, LinkOutcome.failed);
      expect(result.message, contains('nyalakan provider Email'));
      expect((await store.authState('u-bendahara')).status,
          AuthLinkStatus.unregistered);
      expect(sessions.sessions['u-bendahara'], isNull);
      // Short-circuit v1.3.2: sign-in gagal karena provider dimatikan →
      // tidak ada percobaan sign-up yang sia-sia.
      expect(requests.length, 1);
    });

    test('registerUser (Admin buat pengguna) saat provider dimatikan → failed + pesan jelas',
        () async {
      final store = _FakeLinkStore();
      final link = SupabaseAuthLink(
        auth: SupabaseAuth(
          client: _mockGoTrue(
            signUpStatus: 400,
            signUpBody: {
              'code': 400,
              'error_code': 'email_provider_disabled',
              'msg': 'Email signups are disabled',
            },
          ),
          config: _fakeConfig,
          sessionStore: MemoryAuthSessionStore(),
        ),
        store: store,
      );
      final result =
          await link.registerUser(user: _bendahara, password: 'rahasia123');
      expect(result.isLinked, isFalse);
      expect(result.outcome, LinkOutcome.failed);
      expect(result.message, contains('nyalakan provider Email'));
    });
  });
}
