import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/theme.dart';
import '../data/database.dart';
import '../data/pin_store.dart';
import '../data/profile_photo.dart';
import '../data/supabase_auth.dart';
import '../data/supabase_sync.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';
import 'form_pages.dart';
import 'splash_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;

  /// Status sinkronisasi Supabase terakhir (v1.2.5).
  SyncStatusInfo? _syncInfo;
  bool _syncConfigured = false;
  bool _syncLoading = true;
  bool _syncing = false;

  /// Status keterhubungan Supabase Auth pengguna saat ini (v1.3.0).
  String _authStatus = AuthLinkStatus.unregistered;

  /// Hasil tes koneksi terakhir (v1.2.6).
  bool _testingConn = false;
  String? _connTestMessage;
  bool? _connTestOk;

  @override
  void initState() {
    super.initState();
    _loadSyncStatus();
  }

  /// Muat status sinkronisasi terakhir dari SupabaseSync + status
  /// keterhubungan Auth pengguna saat ini (v1.3.0).
  Future<void> _loadSyncStatus() async {
    try {
      final sync = SupabaseSync();
      final configured = await sync.isConfigured();
      final info = await sync.lastStatus();
      var authStatus = AuthLinkStatus.unregistered;
      final me = context.read<AppState>().user;
      if (me != null) {
        authStatus = (await AppDb.instance.authState(me.id)).status;
      }
      if (mounted) setState(() {
        _syncConfigured = configured;
        _syncInfo = info;
        _authStatus = authStatus;
        _syncLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _syncLoading = false);
    }
  }

  /// Label ramah status Auth (v1.3.0).
  String _authStatusLabel(String status) {
    switch (status) {
      case AuthLinkStatus.registered:
        return 'Terhubung';
      case AuthLinkStatus.outOfSync:
        return 'Perlu dihubungkan ulang';
      case AuthLinkStatus.pending:
        return 'Menunggu online';
      case AuthLinkStatus.unregistered:
      default:
        return 'Belum terdaftar';
    }
  }

  /// Buka halaman hubungkan ulang sinkronisasi (v1.3.0), lalu muat
  /// ulang status saat kembali.
  Future<void> _openRelink() async {
    final me = context.read<AppState>().user;
    if (me == null) return;
    await Navigator.pushNamed(
      context,
      '/relink-auth',
      arguments: {'user': me, 'newPassword': null},
    );
    await _loadSyncStatus();
  }

  /// Sinkronisasi manual: jalankan sekarang, beri kabar lewat SnackBar,
  /// lalu muat ulang status dari SupabaseSync().lastStatus().
  /// v1.2.6: SnackBar memakai pesan ramah dari [SyncResult.message] —
  /// tidak pernah mentahan exception/URI. Detail teknis hanya ada di
  /// kartu (dialog "Lihat detail teknis").
  Future<void> _syncNow() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      // v1.3.0: sinkronisasi memakai sesi Auth pengguna yang login.
      final result = await SupabaseSync(
        userId: context.read<AppState>().user?.id,
      ).syncNow();
      if (mounted) {
        showSnack(
          context,
          result.isSuccess
              ? 'Sinkronisasi berhasil — Terkirim: ${result.pushed} • Diterima: ${result.pulled}.'
              : result.message,
          error: result.isError,
        );
      }
    } catch (_) {
      // syncNow() sendiri tidak pernah throw; pengaman terakhir dengan
      // pesan ramah (tanpa mentahan exception).
      if (mounted) {
        showSnack(
            context,
            'Sinkronisasi gagal: tidak dapat terhubung ke server. Periksa koneksi internet, lalu coba lagi.',
            error: true);
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
      await _loadSyncStatus();
      // v1.3.6: cek versi terbaru setelah sinkron (fire-and-forget) —
      // spanduk/lencana/notifikasi update muncul bila ada versi baru.
      unawaited(context.read<AppState>().checkForUpdate());
    }
  }

  /// Tes koneksi ringan ke Supabase (v1.2.6): ping GET master_units
  /// limit 1 — diagnosis tanpa menjalankan sinkronisasi penuh. Hasil
  /// tampil inline di kartu (bukan SnackBar).
  Future<void> _testConnection() async {
    if (_testingConn) return;
    setState(() {
      _testingConn = true;
      _connTestMessage = null;
      _connTestOk = null;
    });
    try {
      // v1.3.0: tes koneksi memakai sesi Auth pengguna yang login.
      final result = await SupabaseSync(
        userId: context.read<AppState>().user?.id,
      ).testConnection();
      if (mounted) {
        setState(() {
          _connTestMessage = result.message;
          _connTestOk = result.success;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _connTestMessage =
              'Tes koneksi gagal: tidak dapat terhubung ke server. Periksa koneksi internet, lalu coba lagi.';
          _connTestOk = false;
        });
      }
    } finally {
      if (mounted) setState(() => _testingConn = false);
    }
  }

  /// Periksa pembaruan manual (v1.3.6): cek versi di Supabase sekarang,
  /// beri kabar lewat SnackBar. Tidak pernah throw.
  Future<void> _checkUpdate() async {
    try {
      await context.read<AppState>().checkForUpdate();
      if (!mounted) return;
      final app = context.read<AppState>();
      if (app.updateMandatory) {
        showSnack(
            context, 'Versi ini sudah di bawah minimum — update wajib.',
            error: true);
      } else if (app.updateAvailable && app.updateInfo != null) {
        showSnack(context,
            'Versi baru DaFin v${app.updateInfo!.latestVersion} tersedia.');
      } else if (app.updateInfo == null) {
        showSnack(context,
            'Belum ada info pembaruan (periksa koneksi / migrasi app_info).');
      } else {
        showSnack(context, 'Aplikasi sudah versi terbaru.');
      }
    } catch (_) {
      if (mounted) {
        showSnack(context, 'Gagal memeriksa pembaruan.', error: true);
      }
    }
  }

  /// Dialog detail teknis kegagalan sinkronisasi terakhir (v1.2.6):
  /// mentahan exception/URI hanya tampil di sini, bukan di teks utama.
  Future<void> _showSyncErrorDetail(String detail) async {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Detail teknis'),
        content: SingleChildScrollView(
          child: SelectableText(
            detail,
            style: const TextStyle(fontSize: 13),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c), child: const Text('Tutup')),
        ],
      ),
    );
  }

  /// Waktu sinkron terakhir dalam waktu lokal HP, atau 'Belum pernah'.
  String _formatSyncTime(DateTime? at) {
    if (at == null) return 'Belum pernah';
    final local = at.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} ${two(local.hour)}:${two(local.minute)}';
  }

  /// Satu baris status di kartu Supabase (pola _diagRow di SecurityScreen).
  Widget _syncRow(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 140, child: Text(label, style: const TextStyle(fontSize: 14, color: AppColors.muted))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
        ]),
      );

  /// Backup semua data keuangan ke satu file JSON (disimpan/dibagikan).
  Future<void> _backup() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = await context.read<AppState>().repo.exportBackup();
      final jsonStr = const JsonEncoder.withIndent('  ').convert(data);
      final stamp = DateTime.now().toIso8601String().substring(0, 16).replaceAll(RegExp(r'[-:]'), '').replaceAll('T', '-');
      final fileName = 'yayasan-finance-backup-$stamp.json';
      // Simpan lewat pemilih file sistem (SAF) — file JSON nyata di HP pengguna.
      final saved = await FilePicker.platform.saveFile(fileName: fileName, type: FileType.custom, allowedExtensions: ['json'], bytes: Uint8List.fromList(utf8.encode(jsonStr)));
      if (saved != null) {
        if (mounted) showSnack(context, 'Backup tersimpan: $saved');
        return;
      }
      // Fallback: bagikan file lewat share sheet.
      final tmp = File('${Directory.systemTemp.path}/$fileName');
      await tmp.writeAsString(jsonStr);
      await Share.shareXFiles([XFile(tmp.path)], text: 'Backup DaFin — simpan file ini sebelum uninstall/update.');
    } catch (e) {
      if (mounted) showSnack(context, 'Backup gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Pulihkan data dari file JSON backup. MENGGANTI semua data saat ini.
  Future<void> _restore() async {
    if (_busy) return;
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
    if (res == null || res.files.single.path == null) return;
    Map<String, Object?> data;
    try {
      final text = await File(res.files.single.path!).readAsString();
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) throw const FormatException('Format file tidak valid.');
      data = Map<String, Object?>.from(decoded);
    } catch (e) {
      if (mounted) showSnack(context, 'File backup tidak bisa dibaca: $e', error: true);
      return;
    }
    if (!mounted) return;
    final tables = data['tables'];
    final txCount = tables is Map && tables['transactions'] is List ? (tables['transactions'] as List).length : 0;
    final ok = await confirmDialog(context, 'Pulihkan data?',
        'Isi backup ($txCount transaksi) akan MENGGANTI semua data yang ada di aplikasi saat ini. Lanjutkan?');
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final user = context.read<AppState>().user!;
      final n = await context.read<AppState>().repo.importBackup(data, user);
      if (mounted) showSnack(context, 'Data dipulihkan: $n transaksi. Saldo dihitung ulang.');
    } catch (e) {
      if (mounted) showSnack(context, 'Pulihkan gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.user!;
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      // Padding bawah 112px + inset sistem (v1.2.6): konten terakhir
      // tidak tertutup FAB (+) / bar bawah. Dipakai scrollBottomPadding()
      // supaya inset navigasi sistem ikut dihitung — padding 112 mentah
      // saja tidak cukup di perangkat dengan navigation bar sistem.
      body: ListView(padding: scrollBottomPadding(context, base: 112), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              UserAvatar(name: user.name, photoPath: user.photoPath, radius: 28),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(user.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                Text('@${user.username} • ${user.email}', style: const TextStyle(color: AppColors.muted)),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(color: AppColors.primary.withOpacity(.1), borderRadius: BorderRadius.circular(20)),
                  child: Text(user.roleLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
                ),
              ])),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        // v1.3.6: kartu update (hanya bila ada versi baru) — pintu masuk
        // yang sama dengan spanduk Beranda.
        if (app.updateAvailable && app.updateInfo != null) ...[
          Card(
            color: const Color(0xFFFFF3E0),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                const Icon(Icons.system_update_outlined,
                    color: Color(0xFFEF6C00)),
                const SizedBox(width: 12),
                Expanded(
                    child: Text(
                        'Versi baru DaFin v${app.updateInfo!.latestVersion} tersedia',
                        style: const TextStyle(fontWeight: FontWeight.w700))),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () =>
                      Navigator.pushNamed(context, '/app-update'),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFEF6C00),
                      minimumSize: const Size(0, 48)),
                  child: const Text('Update'),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 12),
        ],
        _sectionHeader('Akun & Peran'),
        _menu(context, Icons.person_outline, 'Profil Saya', () => Navigator.pushNamed(context, '/profile')),
        _menu(context, Icons.lock_outline, 'Ubah Password', () => Navigator.pushNamed(context, '/change-password')),
        _menu(context, Icons.security_outlined, 'Keamanan (PIN & Sidik Jari)', () => Navigator.pushNamed(context, '/security')),
        if (user.canManageUsers)
          _menu(context, Icons.group_outlined, 'Kelola Pengguna', () => Navigator.pushNamed(context, '/users')),
        _sectionHeader('Kelola Yayasan'),
        _menu(context, Icons.category_outlined, 'Master Data', () => Navigator.pushNamed(context, '/master-data')),
        _menu(context, Icons.business_outlined, 'Profil Yayasan', () => Navigator.pushNamed(context, '/org-profile')),
        _menu(context, Icons.account_balance_outlined, 'Rekening Bank', () => Navigator.pushNamed(context, '/cash-bank')),
        _sectionHeader('Aplikasi'),
        _menu(context, Icons.notifications_outlined, 'Notifikasi', () => Navigator.pushNamed(context, '/notifications')),
        _menu(context, Icons.update_outlined, 'Periksa Pembaruan', _checkUpdate),
        // v1.3.6: hanya Super Admin yang mengatur versi aplikasi.
        if (user.isAdmin)
          _menu(context, Icons.system_update_outlined, 'Versi Aplikasi', () => Navigator.pushNamed(context, '/app-version')),
        _menu(context, Icons.info_outline, 'Tentang Aplikasi', () => _about(context)),
        _menu(context, Icons.logout_outlined, 'Keluar', () async {
          final ok = await confirmDialog(context, 'Keluar?', 'Anda akan keluar dari aplikasi.');
          if (ok == true) {
            // v1.2.1: JANGAN hapus yafi_last_user_id — PIN/layar kunci
            // harus tetap muncul saat aplikasi dibuka lagi.
            await app.logout();
            // v1.3.0: JANGAN hardcode '/login' — pengguna terakhir ber-PIN
            // harus ke layar kunci ('/pin-unlock'), bukan form login.
            if (!context.mounted) return;
            final route = await resolveRouteAfterLogout();
            if (context.mounted) Navigator.pushNamedAndRemoveUntil(context, route, (_) => false);
          }
        }, danger: true),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Backup & Pulihkan Data', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text('PENTING sebelum update/uninstall: backup dulu, simpan file JSON-nya, lalu Pulihkan setelah install versi baru.', style: TextStyle(fontSize: 14, color: AppColors.muted)),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _busy ? null : _backup,
                  icon: const Icon(Icons.backup_outlined),
                  label: Text(_busy ? 'Memproses...' : 'Backup Data'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _restore,
                  icon: const Icon(Icons.restore_outlined),
                  label: const Text('Pulihkan Data'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                ),
              ),
              const SizedBox(height: 6),
              const Text('Backup berisi semua transaksi, jurnal, kas/bank, anggaran, audit log, dan permintaan perubahan. Akun pengguna tidak ikut (akun demo sudah ada di instalasi baru). Pulihkan MENGGANTI semua data saat ini dengan isi backup.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Supabase (Sinkronisasi)', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text('Data dicadangkan ke Supabase saat ada internet. Data di HP (SQLite) tetap menjadi sumber utama.', style: TextStyle(fontSize: 14, color: AppColors.muted)),
              const SizedBox(height: 10),
              if (_syncLoading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: CircularProgressIndicator(),
                  ),
                )
              else ...[
                _syncRow('Status', _syncConfigured ? 'Terhubung' : 'Belum dikonfigurasi'),
                // v1.3.0: status akun sinkronisasi pengguna yang login.
                _syncRow('Akun sinkronisasi', _authStatusLabel(_authStatus)),
                if (_authStatus == AuthLinkStatus.outOfSync) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'Kata sandi sinkronisasi tidak cocok dengan kata sandi saat ini (mis. setelah reset oleh Admin). Hubungkan ulang dengan kata sandi sinkronisasi lama.',
                    style: TextStyle(fontSize: 14, color: AppColors.error),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _openRelink,
                      icon: const Icon(Icons.link_outlined),
                      label: const Text('Hubungkan ulang sinkronisasi'),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    ),
                  ),
                ],
                // v1.2.6: "Terakhir sinkron" HANYA menunjukkan
                // keberhasilan terakhir (atau 'Belum pernah') — kegagalan
                // tidak lagi memperbaruinya.
                _syncRow('Terakhir sinkron', _formatSyncTime(_syncInfo?.lastSyncAt)),
                Text(
                  'Terkirim: ${_syncInfo?.lastPushed ?? 0} • Diterima: ${_syncInfo?.lastPulled ?? 0}',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                if (_syncInfo?.lastError != null) ...[
                  const SizedBox(height: 6),
                  // v1.2.6: "Terakhir gagal" + waktunya, dengan pesan
                  // ramah (bukan mentahan exception/URI).
                  _syncRow('Terakhir gagal', _formatSyncTime(_syncInfo?.lastErrorAt)),
                  Text(
                    _syncInfo!.lastError!,
                    style: const TextStyle(fontSize: 14, color: AppColors.error),
                  ),
                  if (_syncInfo?.lastErrorDetail != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => _showSyncErrorDetail(_syncInfo!.lastErrorDetail!),
                        child: const Text('Lihat detail teknis'),
                      ),
                    ),
                ],
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _syncing ? null : _syncNow,
                  icon: _syncing
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.sync),
                  label: Text(_syncing ? 'Menyinkronkan...' : 'Sinkronkan sekarang'),
                  style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                ),
              ),
              // v1.2.6: tes koneksi ringan — diagnosis tanpa sinkronisasi
              // penuh (mis. membedakan DNS mati vs server mati).
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _testingConn ? null : _testConnection,
                  icon: _testingConn
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.wifi_find_outlined),
                  label: Text(_testingConn ? 'Menguji koneksi...' : 'Tes koneksi'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                ),
              ),
              if (_connTestMessage != null) ...[
                const SizedBox(height: 8),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(
                    _connTestOk == true ? Icons.check_circle_outline : Icons.error_outline,
                    color: _connTestOk == true ? AppColors.success : AppColors.error,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _connTestMessage!,
                      style: TextStyle(
                        fontSize: 14,
                        color: _connTestOk == true ? AppColors.success : AppColors.error,
                      ),
                    ),
                  ),
                ]),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 12),
        const Center(child: Text('DaFin v1.4.0 • SQLite lokal + Supabase', style: TextStyle(fontSize: 12, color: AppColors.muted))),
      ]),
    );
  }

  Widget _sectionHeader(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
        child: Text(title.toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.muted, letterSpacing: 1.2)),
      );

  Widget _menu(BuildContext context, IconData icon, String title, VoidCallback onTap, {bool danger = false}) => Card(
        child: ListTile(
          leading: Icon(icon, color: danger ? AppColors.error : AppColors.primary),
          title: Text(title, style: TextStyle(color: danger ? AppColors.error : null)),
          trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
          onTap: onTap,
        ),
      );

  // v1.2.1: Tentang Aplikasi adalah HALAMAN, bukan dialog.
  void _about(BuildContext context) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutPage()));
  }
}

/// Profil Saya (v1.2.0): lihat & ubah nama sendiri. Username hanya bisa
/// diubah admin (Kelola Pengguna) — ditampilkan read-only dengan penjelasan.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final TextEditingController _name;
  bool _saving = false;
  bool _photoBusy = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: context.read<AppState>().user!.name);
  }

  @override
  void dispose() { _name.dispose(); super.dispose(); }

  Future<void> _save() async {
    final app = context.read<AppState>();
    final user = app.user!;
    if (_name.text.trim().isEmpty) { showSnack(context, 'Nama tidak boleh kosong.', error: true); return; }
    if (_name.text.trim() == user.name) { showSnack(context, 'Tidak ada perubahan.'); return; }
    setState(() => _saving = true);
    try {
      await app.repo.updateOwnName(user.id, _name.text.trim(), user);
      final fresh = await app.repo.getUserById(user.id);
      if (fresh != null) await app.refreshUser(fresh);
      if (mounted) showSnack(context, 'Profil diperbarui.');
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Ganti foto profil (v1.3.3): pilih dari galeri → simpan salinan
  /// lokal → simpan path di DB → muat ulang sesi supaya avatar di semua
  /// tempat (drawer, layar kunci) ikut berubah. Foto TIDAK disinkronkan.
  Future<void> _changePhoto() async {
    final app = context.read<AppState>();
    final user = app.user!;
    setState(() => _photoBusy = true);
    try {
      final picked = await ProfilePhoto.pickFromGallery();
      if (picked == null) return; // Pengguna membatalkan pilihan.
      final path = await ProfilePhoto.saveForUser(user.id, picked);
      await app.repo.setUserPhotoPath(user.id, path, user);
      final fresh = await app.repo.getUserById(user.id);
      if (fresh != null) await app.refreshUser(fresh);
      if (mounted) showSnack(context, 'Foto profil diperbarui.');
    } catch (e) {
      if (mounted) showSnack(context, 'Gagal menyimpan foto: $e', error: true);
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  /// Hapus foto profil (v1.3.3): file dihapus, path di DB jadi null,
  /// avatar kembali ke inisial nama. Konfirmasi Ya/Tidak dulu.
  Future<void> _removePhoto() async {
    final ok = await confirmDialog(context, 'Hapus foto profil?', 'Foto profil dihapus dan avatar kembali ke inisial nama.');
    if (ok != true) return;
    final app = context.read<AppState>();
    final user = app.user!;
    setState(() => _photoBusy = true);
    try {
      await ProfilePhoto.deleteForUser(user.id);
      await app.repo.setUserPhotoPath(user.id, null, user);
      final fresh = await app.repo.getUserById(user.id);
      if (fresh != null) await app.refreshUser(fresh);
      if (mounted) showSnack(context, 'Foto profil dihapus.');
    } catch (e) {
      if (mounted) showSnack(context, 'Gagal menghapus foto: $e', error: true);
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user!;
    return Scaffold(
      appBar: AppBar(title: const Text('Profil Saya')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                UserAvatar(name: user.name, photoPath: user.photoPath, radius: 28),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(user.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  Text('@${user.username}', style: const TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 4),
                  Text(user.roleLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
                ])),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          // Foto profil (v1.3.3): ganti dari galeri / hapus ke inisial.
          // Tombol min 48dp (DESIGN_STANDARDS); halaman penuh, bukan dialog.
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _photoBusy ? null : _changePhoto,
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(_photoBusy ? 'Memproses...' : 'Ganti Foto Profil'),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              ),
            ),
            if (user.photoPath != null) ...[
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _photoBusy ? null : _removePhoto,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Hapus Foto'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: AppColors.error),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 4),
          const Text('Foto hanya tersimpan di HP ini (tidak disinkronkan) dan tampil di layar kunci, drawer, dan profil.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 16),
          const Text('Nama Lengkap', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          const SizedBox(height: 6),
          TextField(controller: _name, textInputAction: TextInputAction.done, decoration: const InputDecoration(hintText: 'Nama lengkap')),
          const SizedBox(height: 12),
          const Text('Username (login)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          const SizedBox(height: 6),
          TextField(
            controller: TextEditingController(text: user.username),
            readOnly: true,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.person_outline)),
          ),
          const SizedBox(height: 6),
          const Text('Username hanya bisa diubah oleh Admin di Kelola Pengguna.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 12),
          const Text('Email (kontak)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          const SizedBox(height: 6),
          TextField(
            controller: TextEditingController(text: user.email),
            readOnly: true,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.mail_outline)),
          ),
          const SizedBox(height: 6),
          const Text('Email hanya data kontak — login memakai username.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          if (user.unit != null) ...[
            const SizedBox(height: 12),
            const Text('Unit', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 6),
            TextField(controller: TextEditingController(text: user.unit), readOnly: true, decoration: const InputDecoration(prefixIcon: Icon(Icons.business_outlined))),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Menyimpan...' : 'Simpan Profil')),
          ),
        ]),
      ),
    );
  }
}

/// Ubah Password (v1.2.0): password lama + baru + konfirmasi.
/// Password baru minimal 8 karakter, mengandung huruf + angka.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;

  @override
  void dispose() { _old.dispose(); _new.dispose(); _confirm.dispose(); super.dispose(); }

  Future<void> _save() async {
    if (_new.text != _confirm.text) { showSnack(context, 'Konfirmasi password baru tidak sama.', error: true); return; }
    if (!isStrongPassword(_new.text)) { showSnack(context, 'Password baru minimal 8 karakter dan mengandung huruf + angka.', error: true); return; }
    setState(() => _saving = true);
    try {
      final me = context.read<AppState>().user!;
      // v1.3.0: bila akun Auth pengguna ini sudah terdaftar, kata sandi
      // Auth (lama) kini berbeda dengan kata sandi lokal → coba
      // hubungkan ulang langsung dengan kata sandi lama (online).
      final before = await AppDb.instance.authState(me.id);
      await context.read<AppState>().repo.changePassword(me.id, _old.text, _new.text);
      var extra = '';
      if (before.status == AuthLinkStatus.registered) {
        final link = await SupabaseAuthLink().relink(
          user: me,
          oldPassword: _old.text,
          newPassword: _new.text,
        );
        extra = link.isLinked
            ? ' Sinkronisasi terhubung kembali.'
            : ' ${link.message}';
      }
      if (mounted) {
        showSnack(context, 'Password berhasil diubah.$extra');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ubah Password')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Password lama', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          const SizedBox(height: 6),
          TextField(controller: _old, obscureText: true, decoration: const InputDecoration(prefixIcon: Icon(Icons.lock_outline))),
          const SizedBox(height: 12),
          const Text('Password baru', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          const SizedBox(height: 6),
          TextField(controller: _new, obscureText: true, decoration: const InputDecoration(prefixIcon: Icon(Icons.lock_outline), hintText: 'Min. 8 karakter, huruf + angka')),
          const SizedBox(height: 12),
          const Text('Konfirmasi password baru', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          const SizedBox(height: 6),
          TextField(controller: _confirm, obscureText: true, decoration: const InputDecoration(prefixIcon: Icon(Icons.lock_outline))),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Menyimpan...' : 'Ubah Password')),
          ),
        ]),
      ),
    );
  }
}

/// Keamanan (v1.2.0): PIN 4–6 digit + sidik jari sebagai lapisan tambahan.
/// PIN disimpan ter-hash di secure storage; sidik jari hanya membuka kunci
/// sesi pengguna terakhir dan hanya muncul bila perangkat mendukung.
class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key});
  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  bool _loading = true;
  bool _hasPin = false;
  bool _bioEnabled = false;
  bool _bioAvailable = false;
  bool _checkingBio = false;
  /// Status diagnostik perangkat (v1.2.2) + hasil pemeriksaan terakhir,
  /// supaya penyebab gagal bisa dilaporkan user apa adanya.
  BioDeviceStatus? _bioStatus;
  String? _lastBioCheck;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final user = context.read<AppState>().user!;
    final hasPin = await PinStore().hasPin(user.id);
    final bioEnabled = await PinStore().biometricEnabled(user.id);
    final bioAvailable = await BiometricAuth().isAvailable;
    final bioStatus = await BiometricAuth().deviceStatus();
    if (mounted) setState(() { _hasPin = hasPin; _bioEnabled = bioEnabled; _bioAvailable = bioAvailable; _bioStatus = bioStatus; _loading = false; });
  }

  // v1.2.1: atur PIN adalah HALAMAN (PinSetupPage), bukan dialog.
  Future<void> _setupPin() async {
    final user = context.read<AppState>().user!;
    final pin = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => PinSetupPage(isChange: _hasPin)),
    );
    if (pin == null || pin.isEmpty) return;
    try {
      await PinStore().setPin(user.id, pin);
      await PinStore().setLastUserId(user.id);
      if (mounted) {
        showSnack(context, 'PIN ${_hasPin ? 'diubah' : 'diaktifkan'}. Saat aplikasi dibuka lagi, Anda bisa masuk dengan PIN.');
        _load();
      }
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    }
  }

  Future<void> _disablePin() async {
    final user = context.read<AppState>().user!;
    final ok = await confirmDialog(context, 'Nonaktifkan PIN?', 'Anda harus login dengan username dan password setiap kali membuka aplikasi.');
    if (ok != true) return;
    await PinStore().clearPin(user.id);
    if (mounted) {
      showSnack(context, 'PIN dinonaktifkan.');
      _load();
    }
  }

  Future<void> _toggleBio(bool value) async {
    final user = context.read<AppState>().user!;
    if (value) {
      setState(() => _checkingBio = true);
      final outcome = await BiometricAuth().authenticateDetailed(reason: 'Aktifkan sidik jari untuk DaFin');
      setState(() => _checkingBio = false);
      if (!mounted) return;
      // Simpan hasil pemeriksaan terakhir untuk diagnostik (v1.2.2).
      setState(() => _lastBioCheck = _describeOutcome(outcome));
      switch (outcome.result) {
        case BioAuthResult.success:
          await PinStore().setBiometricEnabled(user.id, true);
          showSnack(
            context,
            outcome.usedDeviceCredentialFallback
                ? 'Sidik jari diaktifkan. Catatan: HP ini memakai mode kompatibilitas (sidik jari / kunci perangkat).'
                : 'Sidik jari diaktifkan. Pastikan PIN juga aktif.',
          );
        case BioAuthResult.notEnrolled:
          showSnack(
            context,
            'Belum ada sidik jari terdaftar di Pengaturan Android HP ini. Daftarkan sidik jari dulu di Pengaturan → Keamanan, lalu aktifkan di sini.',
            error: true,
          );
        case BioAuthResult.notAvailable:
          showSnack(context, 'Perangkat ini tidak mendukung sidik jari.', error: true);
        case BioAuthResult.lockedOut:
          showSnack(context, 'Sidik jari terkunci sementara karena terlalu banyak percobaan gagal. Coba lagi nanti atau pakai PIN.', error: true);
        case BioAuthResult.canceled:
          showSnack(context, 'Verifikasi sidik jari dibatalkan.');
        case BioAuthResult.busy:
          showSnack(context, 'Autentikasi lain sedang berjalan. Tunggu sebentar lalu coba lagi.', error: true);
        case BioAuthResult.unavailable:
          // v1.2.3: pesan lama ("Aplikasi sedang tidak aktif...") MENYESATKAN
          // — kode no_fragment_activity berarti layar aplikasi tidak bisa
          // menampilkan dialog sidik jari karena MainActivity bukan
          // FragmentActivity. Setelah perbaikan v1.2.3 kode ini seharusnya
          // tidak muncul lagi; bila muncul, tampilkan kode mentahnya.
          showSnack(
            context,
            'Layar aplikasi tidak bisa menampilkan dialog sidik jari (pengaturan aplikasi).${outcome.code != null ? ' (Kode: ${outcome.code})' : ''} Perbarui DaFin ke versi terbaru lalu coba lagi.',
            error: true,
          );
        case BioAuthResult.failed:
          // v1.2.2: tampilkan kode error mentah — JANGAN sembunyikan di
          // balik pesan generik; kode itu yang dibutuhkan untuk diagnosis.
          showSnack(
            context,
            'Sidik jari tidak berhasil diverifikasi.${outcome.code != null ? ' (Kode: ${outcome.code})' : ''} Coba lagi — pastikan jari bersih dan tempelkan dengan benar.',
            error: true,
          );
      }
      _load();
      return;
    }
    await PinStore().setBiometricEnabled(user.id, false);
    if (mounted) showSnack(context, 'Sidik jari dinonaktifkan.');
    _load();
  }

  /// Ringkasan hasil pemeriksaan biometrik terakhir untuk diagnostik.
  String _describeOutcome(BioAuthOutcome o) {
    final base = switch (o.result) {
      BioAuthResult.success => 'berhasil',
      BioAuthResult.notEnrolled => 'belum terdaftar',
      BioAuthResult.notAvailable => 'tidak didukung',
      BioAuthResult.lockedOut => 'terkunci sementara',
      BioAuthResult.canceled => 'dibatalkan pengguna',
      BioAuthResult.failed => 'gagal',
      BioAuthResult.busy => 'sibuk (autentikasi lain berjalan)',
      // v1.2.3: BUKAN "aplikasi tidak aktif" — dialog sidik jari tidak
      // bisa ditampilkan (dulu: MainActivity bukan FragmentActivity).
      BioAuthResult.unavailable => 'dialog sidik jari tidak bisa ditampilkan',
    };
    final code = o.code != null ? ' (kode: ${o.code})' : '';
    final fallback = o.usedDeviceCredentialFallback ? ' • mode kompatibilitas' : '';
    return '$base$code$fallback';
  }

  /// Satu baris status di kartu diagnostik.
  Widget _diagRow(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 150, child: Text(label, style: const TextStyle(fontSize: 13, color: AppColors.muted))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    if (_loading) return Scaffold(appBar: AppBar(title: const Text('Keamanan')), body: const Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(title: const Text('Keamanan')),
      body: ListView(padding: scrollBottomPadding(context), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('PIN', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(_hasPin ? 'PIN aktif (4–6 digit). Dipakai untuk masuk cepat saat aplikasi dibuka lagi.' : 'PIN belum aktif. Buat PIN 4–6 digit untuk masuk cepat tanpa mengetik password.', style: const TextStyle(fontSize: 14, color: AppColors.muted)),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _setupPin,
                  icon: const Icon(Icons.pin_outlined),
                  label: Text(_hasPin ? 'Ubah PIN' : 'Buat PIN'),
                ),
              ),
              if (_hasPin) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _disablePin,
                    icon: const Icon(Icons.pin_outlined),
                    label: const Text('Nonaktifkan PIN'),
                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.error, minimumSize: const Size.fromHeight(48)),
                  ),
                ),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Sidik Jari', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(
                !_hasPin
                    ? 'Aktifkan PIN dulu — sidik jari hanya membuka kunci bila PIN sudah aktif.'
                    : 'Buka kunci dengan sidik jari perangkat. Hanya lapisan tambahan — sesi dan otorisasi tetap dikelola aplikasi.',
                style: const TextStyle(fontSize: 14, color: AppColors.muted),
              ),
              const SizedBox(height: 8),
              // v1.2.2: toggle TIDAK lagi dimatikan oleh hasil deteksi
              // (_bioAvailable) — deteksi bisa salah di perangkat vendor;
              // biarkan percobaan authenticate yang memutuskan, dan
              // hasilnya dijelaskan lewat pesan + kartu diagnostik.
              SwitchListTile(
                value: _bioEnabled,
                onChanged: (!_hasPin || _checkingBio) ? null : _toggleBio,
                title: const Text('Masuk dengan sidik jari'),
                contentPadding: EdgeInsets.zero,
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        // Kartu diagnostik (v1.2.2): status perangkat apa adanya supaya
        // penyebab gagal bisa dilaporkan user tanpa menebak.
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Diagnostik perangkat', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              _diagRow('Perangkat mendukung', _bioStatus == null ? '…' : (_bioStatus!.supported ? 'Ya' : 'Tidak')),
              _diagRow('Bisa cek biometrik', _bioStatus == null ? '…' : (_bioStatus!.canCheck ? 'Ya' : 'Tidak')),
              _diagRow(
                'Biometrik terdeteksi',
                _bioStatus == null
                    ? '…'
                    : (_bioStatus!.enrolled.isEmpty
                        ? 'tidak terdeteksi (bukan berarti belum terdaftar)'
                        : _bioStatus!.enrolled.join(', ')),
              ),
              if (_bioStatus?.errorCode != null)
                _diagRow('Kode error cek', _bioStatus!.errorCode!),
              if (_lastBioCheck != null)
                _diagRow('Pemeriksaan terakhir', _lastBioCheck!),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text('PIN dan sidik jari HANYA lapisan tambahan untuk masuk cepat di HP ini. Keduanya bukan pengganti pengelolaan sesi dan otorisasi — peran dan hak akses tetap ditentukan akun Anda.', style: TextStyle(fontSize: 14, color: AppColors.muted)),
          ),
        ),
      ]),
    );
  }
}

/// Kelola Pengguna (v1.2.0, hanya Super Admin): daftar pengguna, tambah
/// pengguna baru (username diatur di sini), ubah nama/username/email/peran/
  /// aktif, dan reset password pengguna.
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});
  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  Future<List<AppUser>>? _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().repo.listUsers();
  }

  void _refresh() => setState(() => _future = context.read<AppState>().repo.listUsers());

  // v1.2.1: tambah/ubah pengguna adalah HALAMAN (UserFormPage),
  // bukan dialog — "Halaman semua".
  Future<void> _editUser(AppUser u) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => UserFormPage(user: u)),
    );
    if (saved == true) {
      _refresh();
      if (mounted) showSnack(context, 'Pengguna diperbarui.');
    }
  }

  Future<void> _addUser() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const UserFormPage()),
    );
    if (saved == true) {
      _refresh();
      if (mounted) showSnack(context, 'Pengguna baru ditambahkan.');
    }
  }

  // v1.2.1: reset password adalah HALAMAN (TextInputPage), bukan dialog.
  Future<void> _resetPassword(AppUser u) async {
    final repo = context.read<AppState>().repo;
    final me = context.read<AppState>().user!;
    final pass = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => const TextInputPage(
          title: 'Reset password',
          label: 'Password baru',
          hint: 'Min. 8 karakter, huruf + angka',
          buttonLabel: 'Reset',
          required: true,
          obscureText: true,
        ),
      ),
    );
    if (pass == null || pass.isEmpty) return;
    try {
      await repo.resetPassword(u.id, pass, me);
      // v1.3.0: tanpa service_role, aplikasi TIDAK BISA mengubah kata
      // sandi Auth pengguna lain — bila akun Auth-nya sudah terdaftar,
      // ia perlu menghubungkan ulang di login berikutnya (lihat
      // SupabaseAuthLink.onAdminResetPassword). Bila belum terdaftar,
      // coba daftarkan sekarang dengan kata sandi baru (online).
      final link = await SupabaseAuthLink().onAdminResetPassword(user: u, newPassword: pass);
      if (mounted) {
        showSnack(context, 'Password ${u.name} direset. Beritahukan password baru kepadanya. ${link.message}');
      }
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppState>().user!;
    return Scaffold(
      appBar: AppBar(title: const Text('Kelola Pengguna')),
      floatingActionButton: FloatingActionButton(
        onPressed: _addUser,
        backgroundColor: AppColors.navy,
        shape: const CircleBorder(),
        child: const Icon(Icons.add, color: Colors.white, size: 30),
      ),
      body: FutureBuilder<List<AppUser>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) return Center(child: Text('Gagal memuat: ${snap.error}'));
          final users = snap.data!;
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
            itemCount: users.length,
            itemBuilder: (c, i) {
              final u = users[i];
              return Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(children: [
                    CircleAvatar(
                      backgroundColor: u.active ? AppColors.primary.withOpacity(.1) : AppColors.border,
                      child: Icon(Icons.person, color: u.active ? AppColors.primary : AppColors.muted),
                    ),
                    const SizedBox(width: 12),
                    // v1.2.1: nama + email di-ellipsis 1 baris — sebelumnya
                    // email panjang ("admin@yayasan.or.id") terpotong di
                    // tepi kartu tanpa ellipsis.
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(
                          '${u.name}${u.id == me.id ? ' (Anda)' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '@${u.username} • ${u.email}${u.active ? '' : ' • NONAKTIF'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.muted, fontSize: 13),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(color: AppColors.primary.withOpacity(.1), borderRadius: BorderRadius.circular(20)),
                          child: Text(u.roleLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
                        ),
                      ]),
                    ),
                    PopupMenuButton<String>(
                      onSelected: (v) {
                        if (v == 'edit') _editUser(u);
                        if (v == 'reset') _resetPassword(u);
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Ubah data')),
                        PopupMenuItem(value: 'reset', child: Text('Reset password')),
                      ],
                    ),
                  ]),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
