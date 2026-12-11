import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/app_update.dart';
import '../data/database.dart';
import '../data/local_notifications.dart';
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

  /// Info versi terbaru dari Supabase (v1.3.6, null = belum dicek /
  /// tidak ada info). Diisi [checkForUpdate]; UI (spanduk Beranda,
  /// lencana drawer/Pengaturan, blokir wajib) membaca lewat getter di
  /// bawah dan rebuild otomatis via notifyListeners().
  AppUpdateInfo? _updateInfo;
  AppUpdateInfo? get updateInfo => _updateInfo;

  /// Ada versi baru (opsional) — tampilkan spanduk + lencana.
  bool get updateAvailable =>
      updateStatusFor(installedVersion: kAppVersion, info: _updateInfo) ==
      AppUpdateStatus.available;

  /// Di bawah min_version — BLOKIR WAJIB (halaman penuh sampai update).
  bool get updateMandatory =>
      updateStatusFor(installedVersion: kAppVersion, info: _updateInfo) ==
      AppUpdateStatus.mandatory;

  /// Cek versi terbaru di Supabase (v1.3.6). Dipanggil saat aplikasi
  /// dibuka (splash) dan setelah sinkron berhasil. GAGAL LUNAK: bila
  /// tabel belum ada / offline / tanpa sesi, info lama (atau null)
  /// dipertahankan dan tidak ada yang berubah di UI. Tidak pernah throw.
  /// Notifikasi lokal dikirim SEKALI per versi (kunci
  /// `yafi_update_notified_version`); tanpa izin notifikasi, spanduk
  /// dan lencana tetap tampil.
  Future<void> checkForUpdate() async {
    try {
      final info = await AppUpdateService(userId: _user?.id).fetchLatest();
      if (info == null) return;
      _updateInfo = info;
      notifyListeners();
      final status =
          updateStatusFor(installedVersion: kAppVersion, info: info);
      if (status == AppUpdateStatus.none) return;
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getString(kUpdateNotifiedVersionKey);
      if (!shouldNotifyForVersion(
          latestVersion: info.latestVersion, lastNotifiedVersion: last)) {
        return;
      }
      final shown = await LocalNotifications.showAppUpdate(
        latestVersion: info.latestVersion,
        message: info.message.isEmpty ? null : info.message,
      );
      if (shown) {
        await prefs.setString(kUpdateNotifiedVersionKey, info.latestVersion);
        try {
          await AppDb.instance.notify(
            'Versi baru DaFin ${info.latestVersion} tersedia',
            'Ketuk untuk memperbarui aplikasi.',
          );
        } catch (_) {
          // Pencatatan dalam aplikasi gagal — notifikasi sistem sudah tampil.
        }
      }
    } catch (_) {
      // Cek versi tidak boleh merusak alur utama.
    }
  }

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
