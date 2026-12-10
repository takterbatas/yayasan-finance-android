import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'database.dart';
import 'supabase_config.dart';

/// Login per pengguna v1.3.0 — Supabase Auth DI BAWAH login username.
///
/// Model:
/// - Login di aplikasi TETAP pakai username (bukan email), seperti yang
///   diminta user sejak awal. Di bawahnya, tiap pengguna lokal dipetakan
///   ke SATU Supabase Auth user dengan email sintetis `<username>@yafi.local`
///   (JANGAN pakai email asli pengguna — email di profil hanya kontak).
/// - Satu username = satu akun Auth = satu peran. Akun Bendahara tidak
///   bisa login sebagai Ketua, dst. — tidak ada akun bersama.
/// - Sesi Auth (JWT) dipakai HANYA untuk sinkronisasi saat online
///   (header Authorization di PostgREST). Login offline tetap jalan
///   (kata sandi/PIN lokal); tanpa sesi Auth, sinkronisasi DITOLAK
///   (lihat [SupabaseSync] — tidak ada lagi fallback ke anon key).
/// - Tanpa service_role key: aplikasi TIDAK BISA mengubah kata sandi
///   Auth pengguna LAIN. Karena itu reset password oleh Admin hanya
///   mengubah kata sandi LOKAL; bila akun Auth pengguna itu sudah
///   terdaftar, statusnya menjadi `out_of_sync` dan pengguna
///   menghubungkan ulang sekali di login berikutnya (memasukkan kata
///   sandi sinkronisasi lama — lihat [SupabaseAuthLink.relink]).
/// - Migrasi akun lama (demo + akun buatan Admin): TIDAK perlu langkah
///   khusus — saat pengguna login online pertama kali setelah v1.3.0,
///   aplikasi otomatis membuat akun Auth-nya dengan kata sandi yang
///   dipakai saat itu ([SupabaseAuthLink.linkOnLogin]). Alternatif:
///   Admin mengatur ulang kata sandi pengguna saat online — akun Auth
///   dibuat saat itu juga ([SupabaseAuthLink.registerUser]).
///
/// PRASYARAT DI DASHBOARD SUPABASE (lihat supabase/SETUP.md):
/// - Jalankan BAGIAN 23 supabase/migration.sql (RLS hanya untuk peran
///   `authenticated`; anon key tidak lagi bisa membaca tabel).
/// - Matikan "Confirm email" (Authentication → Providers → Email).
///   WAJIB, bukan opsional — dua alasan:
///   (a) email sintetis `@yafi.local` tidak bisa menerima email
///       konfirmasi, jadi sign-up harus langsung mengembalikan sesi;
///   (b) validator email Supabase (aktif di proyek hosted) MENOLAK
///       domain `.local` saat Auth hendak mengirim email
///       (error `email_address_invalid`) — dengan "Confirm email" mati,
///       sign-up tidak mengirim email sehingga validator tidak berjalan
///       dan `@yafi.local` diterima.
/// - Provider Email itu sendiri harus NYALA (toggle yang sama).
///   Bila provider dimatikan, GoTrue menolak sign-up (HTTP 400) dan
///   sign-in (HTTP 422) dengan `error_code: email_provider_disabled`
///   — dipetakan ke pesan jelas di [_resultFromAuthResponse] (v1.3.2).

/// Domain email sintetis untuk akun Auth (bukan domain nyata).
const String kAuthEmailDomain = 'yafi.local';

/// Status keterhubungan akun Auth di tabel `users` lokal (kolom
/// `auth_status`, DB v7). `auth_uid` menyimpan id Auth user bila ada.
class AuthLinkStatus {
  static const String unregistered = 'unregistered';
  static const String registered = 'registered';
  static const String outOfSync = 'out_of_sync';
  static const String pending = 'pending';
}

/// Email sintetis Supabase Auth untuk satu username lokal.
///
/// Username sudah divalidasi admin (3–30 karakter: huruf kecil, angka,
/// titik, underscore, dash) — di sini tetap dibersihkan (lowercase +
/// buang karakter lain) supaya tidak pernah menghasilkan email invalid.
/// Fungsi murni — bisa di-test tanpa jaringan.
String authEmailFor(String username) {
  final clean = username
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9._-]'), '');
  return '$clean@$kAuthEmailDomain';
}

/// Sesi Supabase Auth (JWT) satu pengguna.
class AuthSession {
  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final String authUid;
  final String email;

  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.authUid,
    required this.email,
  });

  /// Parse jawaban GoTrue (sign-up / sign-in / refresh):
  /// {access_token, refresh_token, expires_in (detik), user: {id, email}}.
  /// null bila tidak ada access_token (mis. sign-up saat "Confirm email"
  /// masih aktif — pengguna dibuat tapi sesi tidak diberikan).
  static AuthSession? fromJson(Map<String, Object?> json) {
    final access = json['access_token'];
    if (access is! String || access.isEmpty) return null;
    final user = json['user'];
    final uid =
        user is Map ? user['id'] as String? : null;
    final email = user is Map ? user['email'] as String? : null;
    final expiresIn = json['expires_in'];
    final seconds = expiresIn is num ? expiresIn.toInt() : 3600;
    return AuthSession(
      accessToken: access,
      refreshToken: json['refresh_token'] as String? ?? '',
      expiresAt:
          DateTime.now().add(Duration(seconds: seconds > 0 ? seconds : 3600)),
      authUid: uid ?? '',
      email: email ?? '',
    );
  }

  Map<String, Object?> toJson() => {
        'access_token': accessToken,
        'refresh_token': refreshToken,
        'expires_at': expiresAt.toIso8601String(),
        'auth_uid': authUid,
        'email': email,
      };

  static AuthSession? fromStoredJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = Map<String, Object?>.from(decoded);
      final access = map['access_token'];
      final expiresRaw = map['expires_at'];
      if (access is! String || access.isEmpty) return null;
      if (expiresRaw is! String) return null;
      final expiresAt = DateTime.tryParse(expiresRaw);
      if (expiresAt == null) return null;
      return AuthSession(
        accessToken: access,
        refreshToken: map['refresh_token'] as String? ?? '',
        expiresAt: expiresAt,
        authUid: map['auth_uid'] as String? ?? '',
        email: map['email'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }

  /// true bila sesi sudah kedaluwarsa (dengan tenggang [leeway] —
  /// sesi yang tinggal < 60 detik dianggap kedaluwarsa supaya sempat
  /// di-refresh sebelum dipakai).
  bool isExpired({Duration leeway = const Duration(seconds: 60)}) =>
      DateTime.now().add(leeway).isAfter(expiresAt);
}

/// Hasil satu percobaan Auth (sign-up / sign-in / refresh).
enum AuthOutcome {
  /// Berhasil — [AuthResult.session] terisi.
  success,

  /// Kredensial salah (GoTrue `invalid_grant`).
  invalidCredentials,

  /// Email sudah terdaftar (sign-up pada akun yang sudah ada).
  userAlreadyExists,

  /// Sign-up berhasil tapi TIDAK mengembalikan sesi — "Confirm email"
  /// masih aktif di dashboard Supabase (lihat header file ini).
  emailConfirmationRequired,

  /// Provider Email DIMATIKAN di dashboard Supabase — GoTrue menolak
  /// sign-up (HTTP 400 "Email signups are disabled") maupun sign-in
  /// (HTTP 422 "Email logins are disabled") dengan
  /// `error_code: email_provider_disabled`. Bukan salah kredensial dan
  /// bukan soal "Confirm email" — providernya sendiri harus dinyalakan
  /// (Authentication → Providers → Email).
  emailProviderDisabled,

  /// Gagal jaringan / timeout — bukan salah kredensial; coba lagi nanti.
  networkError,

  /// Gagal lain (HTTP lain / jawaban tak terduga).
  unknown,
}

/// Hasil satu percobaan Auth. [message] SELALU ramah untuk pengguna.
class AuthResult {
  final AuthOutcome outcome;
  final AuthSession? session;
  final String message;
  final String? code;

  const AuthResult({
    required this.outcome,
    this.session,
    this.message = '',
    this.code,
  });

  bool get isSuccess => outcome == AuthOutcome.success;
}

/// Penyimpanan sesi Auth per pengguna (abstraksi supaya bisa di-test:
/// produksi memakai secure storage, test memakai memori).
abstract class AuthSessionStore {
  Future<AuthSession?> read(String userId);
  Future<void> write(String userId, AuthSession session);
  Future<void> delete(String userId);
}

/// Implementasi produksi: FlutterSecureStorage (EncryptedSharedPreferences
/// di Android) — token TIDAK PERNAH disimpan di SharedPreferences biasa.
class SecureAuthSessionStore implements AuthSessionStore {
  static const _storage = FlutterSecureStorage();
  static String keyFor(String userId) => 'yafi_sb_session_$userId';

  @override
  Future<AuthSession?> read(String userId) async {
    final raw = await _storage.read(key: keyFor(userId));
    if (raw == null || raw.isEmpty) return null;
    return AuthSession.fromStoredJson(raw);
  }

  @override
  Future<void> write(String userId, AuthSession session) async {
    await _storage.write(key: keyFor(userId), value: jsonEncode(session.toJson()));
  }

  @override
  Future<void> delete(String userId) async {
    await _storage.delete(key: keyFor(userId));
  }
}

/// Implementasi memori (SEAM TEST — bukan untuk produksi).
class MemoryAuthSessionStore implements AuthSessionStore {
  final Map<String, AuthSession> sessions = {};

  @override
  Future<AuthSession?> read(String userId) async => sessions[userId];

  @override
  Future<void> write(String userId, AuthSession session) async {
    sessions[userId] = session;
  }

  @override
  Future<void> delete(String userId) async {
    sessions.remove(userId);
  }
}

/// Klien Supabase Auth (GoTrue) via REST langsung — pola yang sama
/// dengan [SupabaseSync] (paket `http`, tanpa supabase_flutter).
///
/// Parameter `client`/`config`/`sessionStore` HANYA seam untuk test:
/// produksi memakai default (client nyata + konfigurasi hardcode +
/// secure storage). Test WAJIB mengoper ketiganya dengan nilai palsu
/// supaya tidak pernah menyentuh proyek nyata.
class SupabaseAuth {
  final http.Client _client;
  final SupabaseConfig _config;
  final AuthSessionStore _sessions;

  SupabaseAuth({http.Client? client, SupabaseConfig? config, AuthSessionStore? sessionStore})
      : _client = client ?? http.Client(),
        _config = config ?? const SupabaseConfig(),
        _sessions = sessionStore ?? SecureAuthSessionStore();

  String get _authBase => '${_config.baseUrl}/auth/v1';

  Map<String, String> get _headers => {
        'apikey': _config.endpointKey,
        'Content-Type': 'application/json',
      };

  /// Sesi tersimpan yang masih berlaku untuk [userId]; bila sudah
  /// kedaluwarsa, coba refresh sekali (refresh token tersimpan).
  /// null bila tidak ada sesi / refresh gagal. Tidak pernah throw.
  /// - Refresh gagal karena jaringan → null TANPA menghapus sesi
  ///   tersimpan (coba lagi saat online).
  /// - Refresh gagal karena kredensial tidak valid (token dicabut) →
  ///   sesi tersimpan DIHAPUS, null.
  Future<AuthSession?> validSession(String userId) async {
    AuthSession? session;
    try {
      session = await _sessions.read(userId);
    } catch (_) {
      return null;
    }
    if (session == null) return null;
    if (!session.isExpired()) return session;
    if (session.refreshToken.isEmpty) {
      await _deleteQuietly(userId);
      return null;
    }
    final refreshed = await refresh(session);
    if (refreshed.isSuccess && refreshed.session != null) {
      await _saveQuietly(userId, refreshed.session!);
      return refreshed.session;
    }
    if (refreshed.outcome == AuthOutcome.networkError) return null;
    await _deleteQuietly(userId);
    return null;
  }

  Future<void> saveSession(String userId, AuthSession session) async {
    await _sessions.write(userId, session);
    await _setCurrentUserId(userId);
  }

  Future<void> clearSession(String userId) async {
    await _deleteQuietly(userId);
  }

  Future<void> _saveQuietly(String userId, AuthSession session) async {
    try {
      await _sessions.write(userId, session);
      await _setCurrentUserId(userId);
    } catch (_) {}
  }

  Future<void> _deleteQuietly(String userId) async {
    try {
      await _sessions.delete(userId);
    } catch (_) {}
  }

  /// Pengguna lokal terakhir yang menyimpan sesi Auth — dipakai
  /// sinkronisasi otomatis (splash) saat id pengguna tidak diteruskan
  /// eksplisit. Disimpan di SharedPreferences (bukan rahasia — hanya id).
  static const _currentUserKey = 'yafi_sb_current_user_id';

  static Future<void> _setCurrentUserId(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_currentUserKey, userId);
    } catch (_) {}
  }

  static Future<String?> currentUserId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_currentUserKey);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearCurrentUserId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_currentUserKey);
    } catch (_) {}
  }

  /// Daftarkan akun Auth baru (POST /auth/v1/signup).
  /// Email sintetis dari [username]; kata sandi = kata sandi lokal pengguna.
  Future<AuthResult> signUp({
    required String username,
    required String password,
  }) async {
    final email = authEmailFor(username);
    if (email.startsWith('@') || password.isEmpty) {
      return const AuthResult(
        outcome: AuthOutcome.unknown,
        message: 'Username tidak valid untuk akun sinkronisasi.',
      );
    }
    http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('$_authBase/signup'),
            headers: _headers,
            body: jsonEncode({'email': email, 'password': password}),
          )
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      return const AuthResult(
        outcome: AuthOutcome.networkError,
        message:
            'Waktu habis saat menghubungi server. Periksa koneksi internet, lalu coba lagi.',
      );
    } catch (e) {
      return AuthResult(
        outcome: AuthOutcome.networkError,
        message:
            'Tidak dapat terhubung ke server. Periksa koneksi internet, lalu coba lagi.',
        code: e.toString(),
      );
    }
    return _resultFromAuthResponse(response, email: email);
  }

  /// Masuk ke akun Auth (POST /auth/v1/token?grant_type=password).
  Future<AuthResult> signIn({
    required String username,
    required String password,
  }) async {
    final email = authEmailFor(username);
    if (email.startsWith('@') || password.isEmpty) {
      return const AuthResult(
        outcome: AuthOutcome.unknown,
        message: 'Username tidak valid untuk akun sinkronisasi.',
      );
    }
    http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('$_authBase/token?grant_type=password'),
            headers: _headers,
            body: jsonEncode({'email': email, 'password': password}),
          )
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      return const AuthResult(
        outcome: AuthOutcome.networkError,
        message:
            'Waktu habis saat menghubungi server. Periksa koneksi internet, lalu coba lagi.',
      );
    } catch (e) {
      return AuthResult(
        outcome: AuthOutcome.networkError,
        message:
            'Tidak dapat terhubung ke server. Periksa koneksi internet, lalu coba lagi.',
        code: e.toString(),
      );
    }
    return _resultFromAuthResponse(response, email: email);
  }

  /// Perbarui sesi dengan refresh token (POST /auth/v1/token).
  Future<AuthResult> refresh(AuthSession session) async {
    http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('$_authBase/token?grant_type=refresh_token'),
            headers: _headers,
            body: jsonEncode({'refresh_token': session.refreshToken}),
          )
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      return const AuthResult(outcome: AuthOutcome.networkError);
    } catch (_) {
      return const AuthResult(outcome: AuthOutcome.networkError);
    }
    final result = _resultFromAuthResponse(response, email: session.email);
    if (result.isSuccess && result.session != null) {
      // GoTrue kadang tidak mengembalikan refresh_token baru — pakai yang lama.
      final fresh = result.session!;
      if (fresh.refreshToken.isEmpty && session.refreshToken.isNotEmpty) {
        return AuthResult(
          outcome: AuthOutcome.success,
          session: AuthSession(
            accessToken: fresh.accessToken,
            refreshToken: session.refreshToken,
            expiresAt: fresh.expiresAt,
            authUid: fresh.authUid.isNotEmpty ? fresh.authUid : session.authUid,
            email: fresh.email.isNotEmpty ? fresh.email : session.email,
          ),
        );
      }
    }
    return result;
  }

  /// Ubah kata sandi akun Auth MILIK SENDIRI (PUT /auth/v1/user dengan
  /// JWT pengguna itu sendiri). Dipakai saat pengguna mengubah kata
  /// sandi sendiri / menghubungkan ulang setelah reset oleh Admin.
  /// false bila gagal (sesi tidak berlaku / jaringan).
  Future<bool> updateOwnPassword({
    required AuthSession session,
    required String newPassword,
  }) async {
    try {
      final response = await _client
          .put(
            Uri.parse('$_authBase/user'),
            headers: {
              ..._headers,
              'Authorization': 'Bearer ${session.accessToken}',
            },
            body: jsonEncode({'password': newPassword}),
          )
          .timeout(const Duration(seconds: 15));
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  /// Keluar dari Auth (POST /auth/v1/logout) — best effort, abaikan gagal.
  Future<void> signOut(AuthSession session) async {
    try {
      await _client.post(
        Uri.parse('$_authBase/logout'),
        headers: {
          ..._headers,
          'Authorization': 'Bearer ${session.accessToken}',
        },
      ).timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  /// Terjemahkan jawaban GoTrue menjadi [AuthResult] (fungsi internal —
  /// dipakai signUp/signIn/refresh yang polanya sama).
  AuthResult _resultFromAuthResponse(http.Response response,
      {required String email}) {
    Map<String, Object?> body = {};
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map) body = Map<String, Object?>.from(decoded);
    } catch (_) {}
    // Format jawaban error GoTrue: {"code":400,
    // "error_code":"invalid_grant","msg":"Invalid login credentials"}.
    // Fallback `error`/`error_description` (format OAuth) juga diterima
    // supaya pemetaan tidak gagal bila Supabase mengubah bentuk jawaban.
    final code = _stringField(body, 'error_code') ??
        _stringField(body, 'code') ??
        _stringField(body, 'error');
    final msg = _stringField(body, 'msg') ??
        _stringField(body, 'message') ??
        _stringField(body, 'error_description') ??
        '';
    final msgLower = msg.toLowerCase();
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final session = AuthSession.fromJson(body);
      if (session == null) {
        // Pengguna dibuat tapi sesi TIDAK diberikan — "Confirm email"
        // masih aktif di dashboard (email sintetis tidak bisa dikonfirmasi).
        return const AuthResult(
          outcome: AuthOutcome.emailConfirmationRequired,
          message:
              'Akun sinkronisasi dibuat tapi belum aktif: matikan "Confirm email" di pengaturan Auth Supabase (lihat panduan).',
          code: 'email_confirmation_required',
        );
      }
      return AuthResult(
        outcome: AuthOutcome.success,
        session: AuthSession(
          accessToken: session.accessToken,
          refreshToken: session.refreshToken,
          expiresAt: session.expiresAt,
          authUid: session.authUid,
          email: session.email.isNotEmpty ? session.email : email,
        ),
      );
    }
    if (response.statusCode == 400 ||
        response.statusCode == 401 ||
        response.statusCode == 422) {
      if (code == 'email_provider_disabled' ||
          msgLower.contains('email_provider_disabled') ||
          msgLower.contains('email signups are disabled') ||
          msgLower.contains('email logins are disabled')) {
        // v1.3.2 — provider Email DIMATIKAN di dashboard Supabase
        // (bukan "Confirm email" yang aktif): sign-up ditolak HTTP 400
        // "Email signups are disabled", sign-in ditolak HTTP 422
        // "Email logins are disabled". Tanpa pemetaan ini, jawaban
        // jatuh ke pesan generik "Gagal menghubungi layanan login
        // Supabase (HTTP 400)" dan penyebabnya tidak ketahuan.
        return const AuthResult(
          outcome: AuthOutcome.emailProviderDisabled,
          message:
              'Layanan login email dimatikan di Supabase: nyalakan provider Email di Authentication → Providers → Email (dan pastikan "Confirm email" tetap mati), lalu masuk lagi.',
          code: 'email_provider_disabled',
        );
      }
    }
    if (response.statusCode == 400 || response.statusCode == 401) {
      if (code == 'invalid_grant' ||
          msgLower.contains('invalid login credentials')) {
        return const AuthResult(
          outcome: AuthOutcome.invalidCredentials,
          message: 'Kata sandi sinkronisasi tidak cocok.',
          code: 'invalid_grant',
        );
      }
      if (code == 'email_address_invalid' ||
          msgLower.contains('email address') && msgLower.contains('is invalid')) {
        // Validator email Supabase menolak domain `.local` — hanya
        // terjadi saat Auth hendak mengirim email konfirmasi, alias
        // saat "Confirm email" masih aktif di dashboard.
        return const AuthResult(
          outcome: AuthOutcome.emailConfirmationRequired,
          message:
              'Email sinkronisasi ditolak server: matikan "Confirm email" di pengaturan Auth Supabase (email @yafi.local tidak bisa menerima email konfirmasi).',
          code: 'email_address_invalid',
        );
      }
      if (msgLower.contains('email not confirmed')) {
        return const AuthResult(
          outcome: AuthOutcome.emailConfirmationRequired,
          message:
              'Akun sinkronisasi belum dikonfirmasi: matikan "Confirm email" di pengaturan Auth Supabase (lihat panduan).',
          code: 'email_not_confirmed',
        );
      }
    }
    if (response.statusCode == 422 || response.statusCode == 400) {
      if (msgLower.contains('already registered') ||
          msgLower.contains('already exists') ||
          msgLower.contains('user already registered')) {
        return const AuthResult(
          outcome: AuthOutcome.userAlreadyExists,
          message: 'Akun sinkronisasi untuk pengguna ini sudah ada.',
          code: 'user_already_exists',
        );
      }
    }
    return AuthResult(
      outcome: AuthOutcome.unknown,
      message: 'Gagal menghubungi layanan login Supabase (HTTP ${response.statusCode}).',
      code: code ?? 'http_${response.statusCode}',
    );
  }

  String? _stringField(Map<String, Object?> body, String key) {
    final v = body[key];
    return v is String && v.isNotEmpty ? v : null;
  }
}

/// Hasil penghubungan akun Auth (dipakai UI: login, Kelola Pengguna,
/// kartu Supabase). [message] ramah untuk pengguna.
enum LinkOutcome {
  /// Akun Auth terhubung + sesi tersimpan — sinkronisasi bisa jalan.
  linked,

  /// Kata sandi Auth tidak cocok dengan kata sandi lokal (mis. setelah
  /// reset oleh Admin) — pengguna harus menghubungkan ulang dengan kata
  /// sandi sinkronisasi lama.
  needsRelink,

  /// Tidak ada internet — status lokal tidak berubah; coba lagi nanti.
  offline,

  /// Gagal lain (bukan jaringan/kredensial) — lihat [LinkResult.message].
  failed,
}

class LinkResult {
  final LinkOutcome outcome;
  final String message;
  const LinkResult(this.outcome, this.message);

  bool get isLinked => outcome == LinkOutcome.linked;
}

/// Abstraksi status Auth lokal (supaya logika penghubungan bisa di-test
/// tanpa SQLite: produksi memakai [AppDb], test memakai fake).
abstract class AuthLinkStore {
  Future<({String status, String? uid})> authState(String userId);
  Future<void> setAuthState(String userId,
      {required String status, String? uid});
}

/// Implementasi produksi [AuthLinkStore] di atas [AppDb].
class AppDbAuthLinkStore implements AuthLinkStore {
  final AppDb _db;
  AppDbAuthLinkStore([AppDb? db]) : _db = db ?? AppDb.instance;

  @override
  Future<({String status, String? uid})> authState(String userId) =>
      _db.authState(userId);

  @override
  Future<void> setAuthState(String userId,
          {required String status, String? uid}) =>
      _db.setAuthState(userId, status: status, uid: uid);
}

/// Logika tingkat tinggi penghubungan akun Auth — dipakai login,
/// Kelola Pengguna (buat/reset), dan hubungkan-ulang.
///
/// Aturan (lihat header file):
/// - Pengguna yang BELUM terdaftar: coba sign-in dulu (akunnya mungkin
///   sudah dibuat dari perangkat lain), bila kredensial salah coba sign-up.
/// - Pengguna yang SUDAH terdaftar tapi sign-in gagal: status menjadi
///   `out_of_sync` → butuh hubungkan-ulang dengan kata sandi lama.
/// - Offline: status TIDAK berubah (kecuali `unregistered` → `pending`
///   supaya jelas belum pernah dicoba saat online).
class SupabaseAuthLink {
  final SupabaseAuth _auth;
  final AuthLinkStore _store;

  SupabaseAuthLink({SupabaseAuth? auth, AuthLinkStore? store})
      : _auth = auth ?? SupabaseAuth(),
        _store = store ?? AppDbAuthLinkStore();

  /// Dipanggil SETELAH login lokal berhasil (kata sandi lokal sudah
  /// benar). Tidak pernah throw. Mengembalikan [LinkResult].
  Future<LinkResult> linkOnLogin({
    required AppUser user,
    required String password,
  }) async {
    final state = await _safeState(user.id);
    final status = state.status;
    // 1) Coba masuk dengan akun Auth yang ada.
    final signIn = await _safeSignIn(user.username, password);
    if (signIn.isSuccess && signIn.session != null) {
      await _auth.saveSession(user.id, signIn.session!);
      await _setState(user.id,
          status: AuthLinkStatus.registered, uid: signIn.session!.authUid);
      return const LinkResult(
          LinkOutcome.linked, 'Akun sinkronisasi terhubung.');
    }
    if (signIn.outcome == AuthOutcome.networkError) {
      if (status == AuthLinkStatus.unregistered) {
        await _setState(user.id, status: AuthLinkStatus.pending);
      }
      return const LinkResult(
          LinkOutcome.offline,
          'Tidak ada internet — sinkronisasi ditunda. Login tetap berjalan offline.');
    }
    if (signIn.outcome == AuthOutcome.emailConfirmationRequired) {
      return const LinkResult(
          LinkOutcome.failed,
          'Akun sinkronisasi belum aktif: matikan "Confirm email" di pengaturan Auth Supabase.');
    }
    if (signIn.outcome == AuthOutcome.emailProviderDisabled) {
      // v1.3.2 — provider Email dimatikan: percobaan sign-up di bawah
      // pasti gagal juga; langsung sampaikan penyebabnya.
      return LinkResult(LinkOutcome.failed, signIn.message);
    }
    // 2) Sign-in gagal karena kredensial.
    if (status == AuthLinkStatus.registered ||
        status == AuthLinkStatus.outOfSync) {
      // Akun Auth ADA tapi kata sandinya beda dengan kata sandi lokal
      // (mis. setelah reset oleh Admin) → hubungkan ulang.
      await _setState(user.id, status: AuthLinkStatus.outOfSync);
      return const LinkResult(
          LinkOutcome.needsRelink,
          'Kata sandi sinkronisasi tidak cocok dengan kata sandi saat ini. Hubungkan ulang dengan kata sandi sinkronisasi lama.');
    }
    // 3) Belum terdaftar → daftarkan sekarang dengan kata sandi ini.
    final signUp = await _safeSignUp(user.username, password);
    if (signUp.isSuccess && signUp.session != null) {
      await _auth.saveSession(user.id, signUp.session!);
      await _setState(user.id,
          status: AuthLinkStatus.registered, uid: signUp.session!.authUid);
      return const LinkResult(
          LinkOutcome.linked, 'Akun sinkronisasi dibuat dan terhubung.');
    }
    if (signUp.outcome == AuthOutcome.networkError) {
      await _setState(user.id, status: AuthLinkStatus.pending);
      return const LinkResult(
          LinkOutcome.offline,
          'Tidak ada internet — pendaftaran akun sinkronisasi ditunda.');
    }
    if (signUp.outcome == AuthOutcome.userAlreadyExists) {
      // Akun Auth sudah ada (dibuat dari perangkat lain) tapi kata
      // sandinya beda → hubungkan ulang.
      await _setState(user.id, status: AuthLinkStatus.outOfSync);
      return const LinkResult(
          LinkOutcome.needsRelink,
          'Akun sinkronisasi sudah ada dengan kata sandi berbeda. Hubungkan ulang dengan kata sandi sinkronisasi lama.');
    }
    if (signUp.outcome == AuthOutcome.emailConfirmationRequired) {
      return const LinkResult(
          LinkOutcome.failed,
          'Akun sinkronisasi belum aktif: matikan "Confirm email" di pengaturan Auth Supabase.');
    }
    if (signUp.outcome == AuthOutcome.emailProviderDisabled) {
      return LinkResult(LinkOutcome.failed, signUp.message);
    }
    return LinkResult(
        LinkOutcome.failed, signUp.message.isNotEmpty ? signUp.message : 'Gagal menghubungkan akun sinkronisasi.');
  }

  /// Dipanggil Admin saat MEMBUAT pengguna baru (kata sandi baru saja
  /// diatur, masih diketahui). Bila offline → status `pending`.
  Future<LinkResult> registerUser({
    required AppUser user,
    required String password,
  }) async {
    final signUp = await _safeSignUp(user.username, password);
    if (signUp.isSuccess && signUp.session != null) {
      await _auth.saveSession(user.id, signUp.session!);
      await _setState(user.id,
          status: AuthLinkStatus.registered, uid: signUp.session!.authUid);
      return const LinkResult(
          LinkOutcome.linked, 'Akun Supabase terdaftar.');
    }
    if (signUp.outcome == AuthOutcome.networkError) {
      await _setState(user.id, status: AuthLinkStatus.pending);
      return const LinkResult(
          LinkOutcome.offline,
          'Belum terdaftar di Supabase (offline) — akan didaftarkan saat pengguna login online.');
    }
    if (signUp.outcome == AuthOutcome.userAlreadyExists) {
      await _setState(user.id, status: AuthLinkStatus.outOfSync);
      return const LinkResult(
          LinkOutcome.needsRelink,
          'Akun Supabase sudah ada — pengguna perlu menghubungkan ulang saat login.');
    }
    if (signUp.outcome == AuthOutcome.emailConfirmationRequired) {
      return const LinkResult(
          LinkOutcome.failed,
          'Akun Supabase belum aktif: matikan "Confirm email" di pengaturan Auth Supabase.');
    }
    if (signUp.outcome == AuthOutcome.emailProviderDisabled) {
      return LinkResult(LinkOutcome.failed, signUp.message);
    }
    return LinkResult(
        LinkOutcome.failed, signUp.message.isNotEmpty ? signUp.message : 'Gagal mendaftarkan akun Supabase.');
  }

  /// Dipanggil Admin saat MERESET kata sandi pengguna. Tanpa
  /// service_role, aplikasi TIDAK BISA mengubah kata sandi Auth pengguna
  /// lain — jadi:
  /// - Bila pengguna BELUM terdaftar di Auth: daftarkan dengan kata
  ///   sandi baru (sign-up).
  /// - Bila SUDAH terdaftar: status sudah diubah repo menjadi
  ///   `out_of_sync`; pengguna menghubungkan ulang di login berikutnya
  ///   (lihat [relink]).
  Future<LinkResult> onAdminResetPassword({
    required AppUser user,
    required String newPassword,
  }) async {
    final state = await _safeState(user.id);
    if (state.status == AuthLinkStatus.registered ||
        state.status == AuthLinkStatus.outOfSync) {
      return const LinkResult(
          LinkOutcome.needsRelink,
          'Pengguna perlu menghubungkan ulang sinkronisasi saat login berikutnya (kata sandi sinkronisasi lama).');
    }
    return registerUser(user: user, password: newPassword);
  }

  /// Hubungkan ulang setelah kata sandi lokal berubah (reset Admin /
  /// ubah sendiri): masuk Auth dengan kata sandi LAMA, lalu ubah kata
  /// sandi Auth menjadi kata sandi BARU (lokal). Tidak pernah throw.
  Future<LinkResult> relink({
    required AppUser user,
    required String oldPassword,
    required String newPassword,
  }) async {
    final signIn = await _safeSignIn(user.username, oldPassword);
    if (signIn.outcome == AuthOutcome.networkError) {
      return const LinkResult(
          LinkOutcome.offline,
          'Tidak ada internet — coba lagi saat online.');
    }
    if (!signIn.isSuccess || signIn.session == null) {
      if (signIn.outcome == AuthOutcome.emailConfirmationRequired) {
        return const LinkResult(
            LinkOutcome.failed,
            'Akun sinkronisasi belum aktif: matikan "Confirm email" di pengaturan Auth Supabase.');
      }
      if (signIn.outcome == AuthOutcome.emailProviderDisabled) {
        return LinkResult(LinkOutcome.failed, signIn.message);
      }
      return const LinkResult(
          LinkOutcome.failed, 'Kata sandi sinkronisasi lama salah.');
    }
    final ok = await _auth.updateOwnPassword(
        session: signIn.session!, newPassword: newPassword);
    if (!ok) {
      return const LinkResult(
          LinkOutcome.failed,
          'Gagal memperbarui kata sandi sinkronisasi. Coba lagi saat online.');
    }
    await _auth.saveSession(user.id, signIn.session!);
    await _setState(user.id,
        status: AuthLinkStatus.registered, uid: signIn.session!.authUid);
    return const LinkResult(
        LinkOutcome.linked, 'Sinkronisasi terhubung kembali.');
  }

  Future<({String status, String? uid})> _safeState(String userId) async {
    try {
      return await _store.authState(userId);
    } catch (_) {
      return (status: AuthLinkStatus.unregistered, uid: null);
    }
  }

  Future<void> _setState(String userId,
      {required String status, String? uid}) async {
    try {
      await _store.setAuthState(userId, status: status, uid: uid);
    } catch (_) {}
  }

  Future<AuthResult> _safeSignIn(String username, String password) async {
    try {
      return await _auth.signIn(username: username, password: password);
    } catch (_) {
      return const AuthResult(
          outcome: AuthOutcome.networkError,
          message: 'Tidak dapat terhubung ke server.');
    }
  }

  Future<AuthResult> _safeSignUp(String username, String password) async {
    try {
      return await _auth.signUp(username: username, password: password);
    } catch (_) {
      return const AuthResult(
          outcome: AuthOutcome.networkError,
          message: 'Tidak dapat terhubung ke server.');
    }
  }
}
