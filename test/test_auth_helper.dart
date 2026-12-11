import 'package:http/http.dart' as http;
import 'package:yayasan_finance/data/supabase_auth.dart';
import 'package:yayasan_finance/data/supabase_sync.dart';

/// Helper test v1.3.0 — BUKAN file test (tidak berakhiran `_test.dart`,
/// jadi tidak dijalankan sebagai test).
///
/// v1.3.0 menolak sinkronisasi tanpa sesi Supabase Auth
/// ([SyncStatus.notAuthenticated]). Test lama (v1.2.5/v1.2.6) yang
/// memanggil syncNow()/testConnection() perlu sesi palsu supaya tetap
/// menguji jalur push/pull — helper ini membangun [SupabaseSync] dengan
/// sesi Auth palsu yang masih berlaku untuk satu pengguna test.
///
/// TIDAK ADA kredensial nyata di file ini: JWT dan anon key semuanya
/// PALSU.

/// JWT PALSU untuk test — bukan token nyata dari proyek mana pun.
const String kFakeJwt = 'fake-jwt-untuk-test-saja';
const String kFakeAuthUid = 'auth-uid-test';
const String kTestUserId = 'u-test';

/// Sesi Auth palsu yang masih berlaku 1 jam.
AuthSession fakeAuthSession({String userId = kTestUserId}) => AuthSession(
      accessToken: kFakeJwt,
      refreshToken: 'fake-refresh-untuk-test',
      expiresAt: DateTime.now().add(const Duration(hours: 1)),
      authUid: kFakeAuthUid,
      email: '$userId@yafi.local',
    );

/// [SupabaseSync] dengan sesi Auth palsu untuk pengguna test — meniru
/// pengguna yang sudah login online. [config] wajib dioper (test selalu
/// memakai konfigurasi PALSU, tidak pernah konfigurasi produksi).
SupabaseSync syncWithFakeSession({
  required http.Client client,
  SyncLocalStore? store,
  required SupabaseConfig config,
  String userId = kTestUserId,
}) {
  final sessions = MemoryAuthSessionStore();
  sessions.sessions[userId] = fakeAuthSession(userId: userId);
  final auth = SupabaseAuth(
    client: client,
    config: config,
    sessionStore: sessions,
  );
  return SupabaseSync(
    client: client,
    store: store,
    config: config,
    auth: auth,
    userId: userId,
  );
}
