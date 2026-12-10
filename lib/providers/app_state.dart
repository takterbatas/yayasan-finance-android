import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/repository.dart';
import '../data/supabase_auth.dart';
import '../models/models.dart';

/// State global (Provider) — pengganti Riverpod di Phase 1 demi build stabil.
/// Alasan: dependensi minimal; migrasi ke Riverpod tetap dimungkinkan karena
/// semua akses data lewat [FinanceRepository], bukan langsung dari UI.
class AppState extends ChangeNotifier {
  final FinanceRepository repo;
  AppState({FinanceRepository? repo}) : repo = repo ?? SqliteFinanceRepository();

  AppUser? _user;
  AppUser? get user => _user;
  bool get loggedIn => _user != null;

  static const _kUserId = 'session_user_id';
  static const _kUserName = 'session_user_name';
  static const _kUserEmail = 'session_user_email';
  static const _kUsername = 'session_username';
  static const _kUserRole = 'session_user_role';
  static const _kUserUnit = 'session_user_unit';

  /// Login username + password (v1.2.0: username, bukan email).
  Future<bool> login(String username, String password) async {
    final u = await repo.login(username, password);
    if (u == null) return false;
    await _setSession(u);
    await repo.loginAudit(u);
    notifyListeners();
    return true;
  }

  /// Masuk sebagai pengguna yang sudah terverifikasi lewat PIN/sidik jari
  /// (layar buka kunci) — tanpa memeriksa password lagi.
  Future<void> loginAs(AppUser u) async {
    await _setSession(u);
    await repo.loginAudit(u);
    notifyListeners();
  }

  Future<void> _setSession(AppUser u) async {
    _user = u;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUserId, u.id);
    await prefs.setString(_kUserName, u.name);
    await prefs.setString(_kUserEmail, u.email);
    await prefs.setString(_kUsername, u.username);
    await prefs.setString(_kUserRole, u.role);
    if (u.unit != null) {
      await prefs.setString(_kUserUnit, u.unit!);
    } else {
      await prefs.remove(_kUserUnit);
    }
  }

  /// Perbarui nama pengguna di sesi (setelah ubah profil) tanpa login ulang.
  Future<void> refreshUser(AppUser u) async {
    _user = u;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUserName, u.name);
    await prefs.setString(_kUserEmail, u.email);
    await prefs.setString(_kUsername, u.username);
    notifyListeners();
  }

  Future<void> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_kUserId);
    if (id == null) return;
    _user = AppUser(
      id: id,
      name: prefs.getString(_kUserName) ?? '',
      email: prefs.getString(_kUserEmail) ?? '',
      username: prefs.getString(_kUsername) ?? '',
      role: prefs.getString(_kUserRole) ?? 'auditor',
      unit: prefs.getString(_kUserUnit),
    );
    // v1.3.3: ambil data terbaru dari DB lokal (foto profil, status Auth)
    // supaya avatar & status tidak ketinggalan setelah aplikasi dibuka
    // ulang. Gagal baca DB → pakai data sesi tersimpan (foto tampil
    // inisial); perilaku offline tidak berubah.
    try {
      final fresh = await repo.getUserById(id);
      if (fresh != null) _user = fresh;
    } catch (_) {
      // Abaikan — sesi tersimpan tetap dipakai.
    }
    notifyListeners();
  }

  /// Keluar: hapus HANYA kunci sesi (v1.2.1).
  /// JANGAN sentuh `yafi_last_user_id` dan `yafi_bio_enabled_*` (juga
  /// bukan PIN di secure storage): layar kunci harus tetap muncul saat
  /// aplikasi dibuka lagi bila PIN sudah diatur. Dulu `prefs.clear()`
  /// menghapus semuanya, sehingga layar kunci tidak pernah muncul
  /// setelah logout dan pengguna selalu dilempar ke form login.
  /// v1.3.0: keluar JUGA menghapus sesi Supabase Auth pengguna ini
  /// (sinkronisasi berhenti memakai JWT-nya) — login berikutnya (kata
  /// sandi) membuat sesi baru. Buka kunci PIN setelah logout tetap
  /// jalan, tapi sinkronisasi ditunda sampai login kata sandi berikutnya.
  Future<void> logout() async {
    final userId = _user?.id;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kUserId);
    await prefs.remove(_kUserName);
    await prefs.remove(_kUserEmail);
    await prefs.remove(_kUsername);
    await prefs.remove(_kUserRole);
    await prefs.remove(_kUserUnit);
    if (userId != null) {
      await SupabaseAuth().clearSession(userId);
    }
    await SupabaseAuth.clearCurrentUserId();
    _user = null;
    notifyListeners();
  }
}
