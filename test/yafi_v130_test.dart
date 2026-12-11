import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yayasan_finance/data/supabase_auth.dart';
import 'package:yayasan_finance/data/supabase_sync.dart';
import 'package:yayasan_finance/models/models.dart';

import 'test_auth_helper.dart';

/// Test v1.3.0 — Login per pengguna (Supabase Auth + RLS).
///
/// Pure Dart: sqflite TIDAK bisa dibuka di `flutter test`, jadi
/// penyimpanan lokal diganti fake ([AuthLinkStore] palsu +
/// [MemoryAuthSessionStore]) dan jaringan diganti [MockClient].
/// TIDAK ADA kredensial nyata di file ini — URL + key + JWT semuanya
/// PALSU; konfigurasi produksi (hardcode) TIDAK PERNAH dipakai di test.
///
/// Yang diuji:
/// - email sintetis `<username>@yafi.local` (bukan email asli pengguna).
/// - sign-up / sign-in / refresh GoTrue (REST) + pemetaan error
///   (kredensial salah, sudah terdaftar, confirm email, jaringan).
/// - [SupabaseAuthLink]: login online pertama membuat akun Auth;
///   reset Admin → out_of_sync → hubungkan ulang dengan kata sandi lama;
///   offline → status tidak berubah, login lokal tetap jalan.
/// - syncNow TANPA sesi Auth → notAuthenticated, NOL request HTTP.
/// - syncNow dengan sesi pengguna A memakai JWT A (bukan JWT B, bukan
///   anon key) — sesi terikat per pengguna.
/// - testConnection tanpa sesi → ditolak, bukan "tidak terjangkau".
/// - migration.sql bagian 23: RLS hanya untuk peran `authenticated`,
///   policy `anon_all` dihapus dari tabel yang disinkronkan.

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

const _ketua = AppUser(
  id: 'u-ketua',
  name: 'H. Mahmud',
  email: 'ketua@yayasan.example',
  username: 'ketua',
  role: 'ketua',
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

/// Fake penyimpanan lokal untuk sync (tabel kosong — hanya untuk
/// membuktikan header + status; isi tabel diuji di test v1.2.5).
class _EmptyStore implements SyncLocalStore {
  @override
  Future<List<Map<String, Object?>>> readTable(String table) async => [];

  @override
  Future<Map<String, Object?>?> readRow(String table, String id) async =>
      null;

  @override
  Future<void> upsertRows(String table, List<Map<String, Object?>> rows) async {}
}

/// Jawaban GoTrue sukses: sesi dengan token + user.
Map<String, Object?> _sessionBody(String uid, String email) => {
      'access_token': 'jwt-baru-untuk-test',
      'refresh_token': 'refresh-baru-untuk-test',
      'expires_in': 3600,
      'token_type': 'bearer',
      'user': {'id': uid, 'email': email},
    };

/// MockClient GoTrue: menjawab signup / token(password) /
/// token(refresh_token) / user (PUT ubah password) sesuai parameter.
MockClient _mockGoTrue({
  int signUpStatus = 200,
  Map<String, Object?>? signUpBody,
  int signInStatus = 200,
  Map<String, Object?>? signInBody,
  int refreshStatus = 200,
  Map<String, Object?>? refreshBody,
  bool throwOnRequest = false,
  List<http.Request>? requests,
}) {
  return MockClient((request) async {
    requests?.add(request);
    if (throwOnRequest) throw http.ClientException('jaringan putus');
    final path = request.url.path;
    final grant = request.url.queryParameters['grant_type'];
    if (path.endsWith('/auth/v1/signup')) {
      final body = signUpBody ?? _sessionBody('auth-uid-1', 'bendahara@yafi.local');
      return http.Response(jsonEncode(body), signUpStatus,
          headers: {'content-type': 'application/json'});
    }
    if (path.endsWith('/auth/v1/token') && grant == 'password') {
      final body = signInBody ?? _sessionBody('auth-uid-1', 'bendahara@yafi.local');
      return http.Response(jsonEncode(body), signInStatus,
          headers: {'content-type': 'application/json'});
    }
    if (path.endsWith('/auth/v1/token') && grant == 'refresh_token') {
      final body = refreshBody ?? _sessionBody('auth-uid-1', 'bendahara@yafi.local');
      return http.Response(jsonEncode(body), refreshStatus,
          headers: {'content-type': 'application/json'});
    }
    if (path.endsWith('/auth/v1/user') && request.method == 'PUT') {
      return http.Response(jsonEncode({'id': 'auth-uid-1'}), 200,
          headers: {'content-type': 'application/json'});
    }
    return http.Response('endpoint tidak dikenal', 404);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('email sintetis', () {
    test('username → <username>@yafi.local, lowercase, bukan email asli', () {
      expect(authEmailFor('bendahara'), 'bendahara@yafi.local');
      expect(authEmailFor('Bendahara'), 'bendahara@yafi.local');
      expect(authEmailFor('bendahara.1'), 'bendahara.1@yafi.local');
      expect(authEmailFor('Bendahara_2'), 'bendahara_2@yafi.local');
      // Email asli pengguna TIDAK PERNAH dipakai sebagai email Auth.
      expect(authEmailFor('bendahara'), isNot(contains('yayasan.example')));
      expect(authEmailFor('bendahara'), isNot(contains('@gmail')));
    });

    test('karakter aneh dibuang supaya email selalu valid', () {
      expect(authEmailFor('  Bendahara!@# '), 'bendahara@yafi.local');
    });
  });

  group('AuthSession', () {
    test('fromJson: parse sesi GoTrue; tanpa access_token → null', () {
      final s = AuthSession.fromJson(_sessionBody('uid-1', 'bendahara@yafi.local'));
      expect(s, isNotNull);
      expect(s!.accessToken, 'jwt-baru-untuk-test');
      expect(s.authUid, 'uid-1');
      expect(s.email, 'bendahara@yafi.local');
      expect(s.isExpired(), isFalse);
      expect(AuthSession.fromJson({'user': {'id': 'x'}}), isNull);
      // Sign-up saat "Confirm email" aktif: tidak ada access_token.
      expect(AuthSession.fromJson({'id': 'uid-1', 'email': 'bendahara@yafi.local'}), isNull);
    });

    test('isExpired: sesi kedaluwarsa + tenggang 60 detik', () {
      final expired = AuthSession(
        accessToken: 't',
        refreshToken: 'r',
        expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
        authUid: 'u',
        email: 'e@yafi.local',
      );
      expect(expired.isExpired(), isTrue);
      final almost = AuthSession(
        accessToken: 't',
        refreshToken: 'r',
        expiresAt: DateTime.now().add(const Duration(seconds: 30)),
        authUid: 'u',
        email: 'e@yafi.local',
      );
      expect(almost.isExpired(), isTrue,
          reason: 'sesi yang tinggal < 60 detik dianggap kedaluwarsa');
      final fresh = AuthSession(
        accessToken: 't',
        refreshToken: 'r',
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
        authUid: 'u',
        email: 'e@yafi.local',
      );
      expect(fresh.isExpired(), isFalse);
    });

    test('round-trip JSON tersimpan', () {
      final s = fakeAuthSession();
      final restored = AuthSession.fromStoredJson(jsonEncode(s.toJson()));
      expect(restored, isNotNull);
      expect(restored!.accessToken, s.accessToken);
      expect(restored.authUid, s.authUid);
      expect(AuthSession.fromStoredJson('bukan-json'), isNull);
      expect(AuthSession.fromStoredJson('{}'), isNull);
    });
  });

  group('SupabaseAuth (GoTrue REST)', () {
    test('signIn sukses → sesi + email sintetis dipakai di body', () async {
      final requests = <http.Request>[];
      final auth = SupabaseAuth(
        client: _mockGoTrue(requests: requests),
        config: _fakeConfig,
        sessionStore: MemoryAuthSessionStore(),
      );
      final result = await auth.signIn(username: 'bendahara', password: 'rahasia123');
      expect(result.isSuccess, isTrue);
      expect(result.session, isNotNull);
      expect(result.session!.email, 'bendahara@yafi.local');
      final req = requests.single;
      expect(req.url.path, contains('/auth/v1/token'));
      expect(req.url.queryParameters['grant_type'], 'password');
      final body = jsonDecode(req.body) as Map;
      expect(body['email'], 'bendahara@yafi.local');
      expect(body['password'], 'rahasia123');
      expect(req.headers['apikey'], _fakeAnonKey);
    });

    test('signIn kredensial salah (invalid_grant) → invalidCredentials', () async {
      final auth = SupabaseAuth(
        client: _mockGoTrue(
          signInStatus: 400,
          signInBody: {
            'code': 400,
            'error_code': 'invalid_grant',
            'msg': 'Invalid login credentials',
          },
        ),
        config: _fakeConfig,
        sessionStore: MemoryAuthSessionStore(),
      );
      final result = await auth.signIn(username: 'bendahara', password: 'salah');
      expect(result.outcome, AuthOutcome.invalidCredentials);
      expect(result.session, isNull);
    });

    test('signIn kredensial salah (format OAuth error/error_description) → invalidCredentials', () async {
      final auth = SupabaseAuth(
        client: _mockGoTrue(
          signInStatus: 400,
          signInBody: {
            'error': 'invalid_grant',
            'error_description': 'Invalid login credentials',
          },
        ),
        config: _fakeConfig,
        sessionStore: MemoryAuthSessionStore(),
      );
      final result = await auth.signIn(username: 'bendahara', password: 'salah');
      expect(result.outcome, AuthOutcome.invalidCredentials);
      expect(result.session, isNull);
    });

    test('signUp akun sudah ada (422) → userAlreadyExists', () async {
      final auth = SupabaseAuth(
        client: _mockGoTrue(
          signUpStatus: 422,
          signUpBody: {'msg': 'User already registered'},
        ),
        config: _fakeConfig,
        sessionStore: MemoryAuthSessionStore(),
      );
      final result = await auth.signUp(username: 'bendahara', password: 'rahasia123');
      expect(result.outcome, AuthOutcome.userAlreadyExists);
    });

    test('signUp tanpa sesi (Confirm email aktif) → emailConfirmationRequired', () async {
      final auth = SupabaseAuth(
        client: _mockGoTrue(
          signUpStatus: 200,
          signUpBody: {'id': 'uid-baru', 'email': 'bendahara@yafi.local'},
        ),
        config: _fakeConfig,
        sessionStore: MemoryAuthSessionStore(),
      );
      final result = await auth.signUp(username: 'bendahara', password: 'rahasia123');
      expect(result.outcome, AuthOutcome.emailConfirmationRequired);
      expect(result.session, isNull);
    });

    test('signUp domain .local ditolak saat Confirm email aktif (email_address_invalid) → emailConfirmationRequired', () async {
      final auth = SupabaseAuth(
        client: _mockGoTrue(
          signUpStatus: 400,
          signUpBody: {
            'code': 400,
            'error_code': 'email_address_invalid',
            'msg': 'Email address "bendahara@yafi.local" is invalid',
          },
        ),
        config: _fakeConfig,
        sessionStore: MemoryAuthSessionStore(),
      );
      final result = await auth.signUp(username: 'bendahara', password: 'rahasia123');
      expect(result.outcome, AuthOutcome.emailConfirmationRequired);
      expect(result.message, contains('Confirm email'));
    });

    test('jaringan putus → networkError (bukan invalidCredentials)', () async {
      final auth = SupabaseAuth(
        client: _mockGoTrue(throwOnRequest: true),
        config: _fakeConfig,
        sessionStore: MemoryAuthSessionStore(),
      );
      final result = await auth.signIn(username: 'bendahara', password: 'rahasia123');
      expect(result.outcome, AuthOutcome.networkError);
    });

    test('validSession: sesi kedaluwarsa di-refresh sekali, gagal refresh hapus sesi', () async {
      final store = MemoryAuthSessionStore();
      final expired = AuthSession(
        accessToken: 'jwt-lama',
        refreshToken: 'refresh-lama',
        expiresAt: DateTime.now().subtract(const Duration(minutes: 5)),
        authUid: 'auth-uid-1',
        email: 'bendahara@yafi.local',
      );
      store.sessions['u-bendahara'] = expired;
      final auth = SupabaseAuth(
        client: _mockGoTrue(
          refreshBody: _sessionBody('auth-uid-1', 'bendahara@yafi.local'),
        ),
        config: _fakeConfig,
        sessionStore: store,
      );
      final fresh = await auth.validSession('u-bendahara');
      expect(fresh, isNotNull);
      expect(fresh!.accessToken, 'jwt-baru-untuk-test');
      expect(store.sessions['u-bendahara']!.accessToken, 'jwt-baru-untuk-test');

      // Refresh ditolak (token dicabut) → sesi dihapus, null.
      store.sessions['u-bendahara'] = expired;
      final authBad = SupabaseAuth(
        client: _mockGoTrue(
          refreshStatus: 400,
          refreshBody: {'error': 'invalid_grant', 'error_description': 'Invalid Refresh Token'},
        ),
        config: _fakeConfig,
        sessionStore: store,
      );
      expect(await authBad.validSession('u-bendahara'), isNull);
      expect(store.sessions.containsKey('u-bendahara'), isFalse);
    });

    test('validSession: refresh gagal karena jaringan → sesi lama dipertahankan', () async {
      final store = MemoryAuthSessionStore();
      final expired = AuthSession(
        accessToken: 'jwt-lama',
        refreshToken: 'refresh-lama',
        expiresAt: DateTime.now().subtract(const Duration(minutes: 5)),
        authUid: 'auth-uid-1',
        email: 'bendahara@yafi.local',
      );
      store.sessions['u-bendahara'] = expired;
      final auth = SupabaseAuth(
        client: _mockGoTrue(throwOnRequest: true),
        config: _fakeConfig,
        sessionStore: store,
      );
      expect(await auth.validSession('u-bendahara'), isNull);
      expect(store.sessions['u-bendahara']!.accessToken, 'jwt-lama',
          reason: 'jaringan putus bukan alasan menghapus sesi tersimpan');
    });
  });

  group('SupabaseAuthLink — alur penghubungan', () {
    test('login online pertama (belum terdaftar): sign-in gagal → sign-up → linked + registered', () async {
      final store = _FakeLinkStore();
      final sessions = MemoryAuthSessionStore();
      final link = SupabaseAuthLink(
        auth: SupabaseAuth(
          client: _mockGoTrue(
            signInStatus: 400,
            signInBody: {'error': 'invalid_grant', 'error_description': 'Invalid login credentials'},
          ),
          config: _fakeConfig,
          sessionStore: sessions,
        ),
        store: store,
      );
      final result = await link.linkOnLogin(user: _bendahara, password: 'rahasia123');
      expect(result.isLinked, isTrue);
      expect((await store.authState('u-bendahara')).status, AuthLinkStatus.registered);
      expect((await store.authState('u-bendahara')).uid, 'auth-uid-1');
      expect(sessions.sessions['u-bendahara'], isNotNull);
    });

    test('login online pengguna sudah terdaftar: sign-in langsung → linked', () async {
      final store = _FakeLinkStore();
      store.states['u-bendahara'] = (status: AuthLinkStatus.registered, uid: 'auth-uid-1');
      final sessions = MemoryAuthSessionStore();
      final link = SupabaseAuthLink(
        auth: SupabaseAuth(
          client: _mockGoTrue(),
          config: _fakeConfig,
          sessionStore: sessions,
        ),
        store: store,
      );
      final result = await link.linkOnLogin(user: _bendahara, password: 'rahasia123');
      expect(result.isLinked, isTrue);
      expect((await store.authState('u-bendahara')).status, AuthLinkStatus.registered);
    });

    test('reset Admin lalu login: sign-in gagal pada akun terdaftar → out_of_sync + needsRelink', () async {
      final store = _FakeLinkStore();
      store.states['u-bendahara'] = (status: AuthLinkStatus.registered, uid: 'auth-uid-1');
      final sessions = MemoryAuthSessionStore();
      final link = SupabaseAuthLink(
        auth: SupabaseAuth(
          client: _mockGoTrue(
            signInStatus: 400,
            signInBody: {'error': 'invalid_grant', 'error_description': 'Invalid login credentials'},
          ),
          config: _fakeConfig,
          sessionStore: sessions,
        ),
        store: store,
      );
      final result = await link.linkOnLogin(user: _bendahara, password: 'kata-sandi-baru-admin');
      expect(result.outcome, LinkOutcome.needsRelink);
      expect((await store.authState('u-bendahara')).status, AuthLinkStatus.outOfSync);
      expect(sessions.sessions.containsKey('u-bendahara'), isFalse,
          reason: 'sesi lama TIDAK BOLEH dipakai untuk sinkronisasi');
    });

    test('relink: sign-in kata sandi lama + ubah password Auth → linked + registered', () async {
      final store = _FakeLinkStore();
      store.states['u-bendahara'] = (status: AuthLinkStatus.outOfSync, uid: 'auth-uid-1');
      final sessions = MemoryAuthSessionStore();
      final requests = <http.Request>[];
      final link = SupabaseAuthLink(
        auth: SupabaseAuth(
          client: _mockGoTrue(requests: requests),
          config: _fakeConfig,
          sessionStore: sessions,
        ),
        store: store,
      );
      final result = await link.relink(
        user: _bendahara,
        oldPassword: 'kata-sandi-lama',
        newPassword: 'kata-sandi-baru-admin',
      );
      expect(result.isLinked, isTrue);
      expect((await store.authState('u-bendahara')).status, AuthLinkStatus.registered);
      final put = requests.where((r) => r.method == 'PUT').single;
      expect(put.url.path, contains('/auth/v1/user'));
      expect((jsonDecode(put.body) as Map)['password'], 'kata-sandi-baru-admin');
    });

    test('relink dengan kata sandi lama salah → failed, status tetap out_of_sync', () async {
      final store = _FakeLinkStore();
      store.states['u-bendahara'] = (status: AuthLinkStatus.outOfSync, uid: 'auth-uid-1');
      final link = SupabaseAuthLink(
        auth: SupabaseAuth(
          client: _mockGoTrue(
            signInStatus: 400,
            signInBody: {'error': 'invalid_grant', 'error_description': 'Invalid login credentials'},
          ),
          config: _fakeConfig,
          sessionStore: MemoryAuthSessionStore(),
        ),
        store: store,
      );
      final result = await link.relink(
        user: _bendahara,
        oldPassword: 'salah',
        newPassword: 'kata-sandi-baru-admin',
      );
      expect(result.isLinked, isFalse);
      expect((await store.authState('u-bendahara')).status, AuthLinkStatus.outOfSync);
    });

    test('offline saat login pertama: status pending, outcome offline (login lokal tetap jalan)', () async {
      final store = _FakeLinkStore();
      final link = SupabaseAuthLink(
        auth: SupabaseAuth(
          client: _mockGoTrue(throwOnRequest: true),
          config: _fakeConfig,
          sessionStore: MemoryAuthSessionStore(),
        ),
        store: store,
      );
      final result = await link.linkOnLogin(user: _bendahara, password: 'rahasia123');
      expect(result.outcome, LinkOutcome.offline);
      expect((await store.authState('u-bendahara')).status, AuthLinkStatus.pending);
    });

    test('Admin buat pengguna saat offline → pending; saat online → linked', () async {
      final store = _FakeLinkStore();
      final linkOffline = SupabaseAuthLink(
        auth: SupabaseAuth(
          client: _mockGoTrue(throwOnRequest: true),
          config: _fakeConfig,
          sessionStore: MemoryAuthSessionStore(),
        ),
        store: store,
      );
      final off = await linkOffline.registerUser(user: _ketua, password: 'rahasia123');
      expect(off.outcome, LinkOutcome.offline);
      expect((await store.authState('u-ketua')).status, AuthLinkStatus.pending);

      final sessions = MemoryAuthSessionStore();
      final linkOnline = SupabaseAuthLink(
        auth: SupabaseAuth(
          client: _mockGoTrue(
            signUpBody: _sessionBody('auth-uid-2', 'ketua@yafi.local'),
          ),
          config: _fakeConfig,
          sessionStore: sessions,
        ),
        store: store,
      );
      final on = await linkOnline.registerUser(user: _ketua, password: 'rahasia123');
      expect(on.isLinked, isTrue);
      expect((await store.authState('u-ketua')).status, AuthLinkStatus.registered);
      expect((await store.authState('u-ketua')).uid, 'auth-uid-2');
    });

    test('reset Admin pada pengguna SUDAH terdaftar → needsRelink (tanpa service_role)', () async {
      final store = _FakeLinkStore();
      store.states['u-bendahara'] = (status: AuthLinkStatus.registered, uid: 'auth-uid-1');
      final link = SupabaseAuthLink(
        auth: SupabaseAuth(
          client: _mockGoTrue(),
          config: _fakeConfig,
          sessionStore: MemoryAuthSessionStore(),
        ),
        store: store,
      );
      final result = await link.onAdminResetPassword(user: _bendahara, newPassword: 'baru12345');
      expect(result.outcome, LinkOutcome.needsRelink);
    });
  });

  group('sync memakai JWT pengguna (bukan anon key)', () {
    test('tanpa sesi Auth → notAuthenticated, NOL request HTTP', () async {
      SharedPreferences.setMockInitialValues({});
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response('[]', 200);
      });
      final sync = SupabaseSync(
        client: client,
        store: _EmptyStore(),
        config: _fakeConfig,
        auth: SupabaseAuth(
          client: client,
          config: _fakeConfig,
          sessionStore: MemoryAuthSessionStore(),
        ),
        userId: 'u-bendahara',
      );
      final result = await sync.syncNow();
      expect(result.status, SyncStatus.notAuthenticated);
      expect(result.isNotAuthenticated, isTrue);
      expect(result.isError, isFalse);
      expect(requests, isEmpty,
          reason: 'tanpa sesi, jangan kirim request apa pun dengan anon key');
      expect(result.message, contains('Belum masuk'));
    });

    test('dengan sesi pengguna A → semua request memakai JWT A, bukan JWT B / anon key', () async {
      SharedPreferences.setMockInitialValues({});
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response('[]', 200,
            headers: {'content-type': 'application/json'});
      });
      final sessions = MemoryAuthSessionStore();
      sessions.sessions['u-bendahara'] = AuthSession(
        accessToken: 'jwt-bendahara',
        refreshToken: 'refresh-bendahara',
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
        authUid: 'auth-uid-bendahara',
        email: 'bendahara@yafi.local',
      );
      sessions.sessions['u-ketua'] = AuthSession(
        accessToken: 'jwt-ketua',
        refreshToken: 'refresh-ketua',
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
        authUid: 'auth-uid-ketua',
        email: 'ketua@yafi.local',
      );
      final sync = SupabaseSync(
        client: client,
        store: _EmptyStore(),
        config: _fakeConfig,
        auth: SupabaseAuth(
          client: client,
          config: _fakeConfig,
          sessionStore: sessions,
        ),
        userId: 'u-bendahara',
      );
      final result = await sync.syncNow();
      expect(result.isSuccess, isTrue);
      expect(requests, isNotEmpty);
      for (final req in requests) {
        expect(req.headers['Authorization'], 'Bearer jwt-bendahara');
        expect(req.headers['Authorization'], isNot('Bearer jwt-ketua'),
            reason: 'satu pengguna TIDAK BOLEH memakai JWT pengguna lain');
        expect(req.headers['Authorization'], isNot('Bearer $_fakeAnonKey'),
            reason: 'anon key TIDAK BOLEH lagi dipakai sebagai Authorization');
        expect(req.headers['apikey'], _fakeAnonKey);
      }
    });

    test('testConnection tanpa sesi → ditolak, bukan "tidak terjangkau"', () async {
      SharedPreferences.setMockInitialValues({});
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response('[]', 200);
      });
      final sync = SupabaseSync(
        client: client,
        store: _EmptyStore(),
        config: _fakeConfig,
        auth: SupabaseAuth(
          client: client,
          config: _fakeConfig,
          sessionStore: MemoryAuthSessionStore(),
        ),
        userId: 'u-bendahara',
      );
      final result = await sync.testConnection();
      expect(result.success, isFalse);
      expect(result.message, contains('Belum masuk'));
      expect(requests, isEmpty);
    });

    test('syncInBackground tanpa sesi tidak throw', () async {
      SharedPreferences.setMockInitialValues({});
      final client = MockClient((request) async => http.Response('[]', 200));
      final sync = SupabaseSync(
        client: client,
        store: _EmptyStore(),
        config: _fakeConfig,
        auth: SupabaseAuth(
          client: client,
          config: _fakeConfig,
          sessionStore: MemoryAuthSessionStore(),
        ),
        userId: 'u-bendahara',
      );
      await sync.syncInBackground(); // tidak throw
    });
  });

  group('RLS migration.sql bagian 23', () {
    test('hanya peran authenticated yang boleh akses; anon_all dihapus', () async {
      final sql = await File('supabase/migration.sql').readAsString();

      // Bagian 23 ada.
      expect(sql, contains('BAGIAN 23'));
      expect(sql, contains('member_all'));

      // Kebijakan untuk peran authenticated, bukan anon.
      expect(sql, contains('FOR ALL TO authenticated USING (true) WITH CHECK (true)'));
      expect(sql, contains('GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO authenticated'));

      // Policy lama anon_all TIDAK BOLEH lagi ada untuk tabel yang disinkronkan.
      for (final table in [
        'transactions',
        'master_units',
        'master_categories',
        'accounts',
        'organizations',
      ]) {
        expect(sql, isNot(contains("CREATE POLICY anon_all ON $table")),
            reason: 'policy anon_all di $table harus dihapus di v1.3.0');
      }
      // Bagian 23 mencabut hak anon SETELAH bagian 22 memberikannya
      // (file dijalankan berurutan, jadi hasil akhirnya: anon tidak
      // punya akses) dan memberi hak ke authenticated.
      expect(sql, contains('REVOKE ALL ON ALL TABLES IN SCHEMA public FROM anon'));
      expect(
        sql.indexOf('REVOKE ALL ON ALL TABLES IN SCHEMA public FROM anon'),
        greaterThan(sql.indexOf(
            'GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO anon')),
        reason: 'REVOKE anon (bagian 23) harus sesudah GRANT anon (bagian 22)',
      );
      expect(
        sql.indexOf('CREATE POLICY "member_all"'),
        greaterThan(sql.indexOf('CREATE POLICY "anon_all"')),
        reason: 'member_all (bagian 23) harus sesudah anon_all (bagian 22)',
      );
    });
  });
}
