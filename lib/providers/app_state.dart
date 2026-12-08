import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/repository.dart';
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
  static const _kUserRole = 'session_user_role';
  static const _kUserUnit = 'session_user_unit';

  Future<bool> login(String email, String password) async {
    final u = await repo.login(email, password);
    if (u == null) return false;
    _user = u;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUserId, u.id);
    await prefs.setString(_kUserName, u.name);
    await prefs.setString(_kUserEmail, u.email);
    await prefs.setString(_kUserRole, u.role);
    if (u.unit != null) await prefs.setString(_kUserUnit, u.unit!);
    await repo.loginAudit(u);
    notifyListeners();
    return true;
  }

  Future<void> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_kUserId);
    if (id == null) return;
    _user = AppUser(
      id: id,
      name: prefs.getString(_kUserName) ?? '',
      email: prefs.getString(_kUserEmail) ?? '',
      role: prefs.getString(_kUserRole) ?? 'auditor',
      unit: prefs.getString(_kUserUnit),
    );
    notifyListeners();
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    _user = null;
    notifyListeners();
  }
}
