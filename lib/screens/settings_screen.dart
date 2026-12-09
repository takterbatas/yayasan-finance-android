import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/logo.dart';
import '../core/theme.dart';
import '../data/pin_store.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;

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
      await Share.shareXFiles([XFile(tmp.path)], text: 'Backup YaFi — simpan file ini sebelum uninstall/update.');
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
      // Padding bawah 112px: konten terakhir tidak tertutup FAB (+) / bar bawah.
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 112), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              const CircleAvatar(radius: 28, backgroundColor: AppColors.primary, child: Icon(Icons.person, color: Colors.white, size: 30)),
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
        _menu(context, Icons.info_outline, 'Tentang Aplikasi', () => _about(context)),
        _menu(context, Icons.logout_outlined, 'Keluar', () async {
          final ok = await confirmDialog(context, 'Keluar?', 'Anda akan keluar dari aplikasi.');
          if (ok == true) {
            await PinStore().clearLastUserId();
            await app.logout();
            if (context.mounted) Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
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
              const Text('Data Contoh', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text('Aplikasi ini dimuat dengan data contoh (42 transaksi tercatat) agar tampilan awal sama dengan mockup. Setelah pengujian, hapus data contoh untuk mulai dari nol.', style: TextStyle(fontSize: 14, color: AppColors.muted)),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final ok = await confirmDialog(context, 'Hapus data contoh?',
                        'Semua transaksi contoh akan dihapus dan saldo kas/bank direset ke Rp 0. Data transaksi ASLI yang Anda buat tidak ikut terhapus.');
                    if (ok != true) return;
                    try {
                      final n = await app.repo.clearSeedData(user);
                      if (context.mounted) showSnack(context, '$n transaksi contoh dihapus. Saldo direset ke Rp 0.');
                    } catch (e) {
                      if (context.mounted) showSnack(context, '$e', error: true);
                    }
                  },
                  icon: const Icon(Icons.delete_forever_outlined),
                  label: const Text('Hapus Data Contoh'),
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.error, minimumSize: const Size.fromHeight(48)),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        const Center(child: Text('YaFi v1.2.0 • Mode offline (SQLite lokal)', style: TextStyle(fontSize: 12, color: AppColors.muted))),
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

  void _about(BuildContext context) {
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Tentang Aplikasi'),
        content: Column(mainAxisSize: MainAxisSize.min, children: const [
          const YayasanLogo(size: 64),
          SizedBox(height: 10),
          Text('YaFi', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          Text('v1.2.0 (build 12)', style: TextStyle(color: AppColors.muted)),
          SizedBox(height: 8),
          Text('Sistem Keuangan Yayasan\nTransparan • Akuntabel • Profesional\n\nMode offline (SQLite lokal).\nSupabase menyusul di fase berikutnya.', textAlign: TextAlign.center),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Tutup'))],
      ),
    );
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
                const CircleAvatar(radius: 28, backgroundColor: AppColors.primary, child: Icon(Icons.person, color: Colors.white, size: 30)),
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
      await context.read<AppState>().repo.changePassword(context.read<AppState>().user!.id, _old.text, _new.text);
      if (mounted) {
        showSnack(context, 'Password berhasil diubah. Silakan login kembali bila diminta.');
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
    if (mounted) setState(() { _hasPin = hasPin; _bioEnabled = bioEnabled; _bioAvailable = bioAvailable; _loading = false; });
  }

  Future<String?> _askPin(String title, {bool confirm = false}) async {
    final c1 = TextEditingController();
    final c2 = TextEditingController();
    final result = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: c1, keyboardType: TextInputType.number, maxLength: 6, obscureText: true, decoration: const InputDecoration(labelText: 'PIN (4–6 digit angka)', counterText: '')),
          if (confirm) ...[
            const SizedBox(height: 8),
            TextField(controller: c2, keyboardType: TextInputType.number, maxLength: 6, obscureText: true, decoration: const InputDecoration(labelText: 'Ulangi PIN', counterText: '')),
          ],
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () {
              if (confirm && c1.text != c2.text) {
                showSnack(ctx, 'PIN tidak sama.', error: true);
                return;
              }
              Navigator.pop(ctx, c1.text);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    return result;
  }

  Future<void> _setupPin() async {
    final user = context.read<AppState>().user!;
    final pin = await _askPin(_hasPin ? 'Ubah PIN' : 'Buat PIN', confirm: true);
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
      final ok = await BiometricAuth().authenticate(reason: 'Aktifkan sidik jari untuk YaFi');
      setState(() => _checkingBio = false);
      if (!ok) {
        if (mounted) showSnack(context, 'Sidik jari tidak berhasil diverifikasi.', error: true);
        return;
      }
      await PinStore().setBiometricEnabled(user.id, true);
      if (mounted) showSnack(context, 'Sidik jari diaktifkan. Pastikan PIN juga aktif.');
    } else {
      await PinStore().setBiometricEnabled(user.id, false);
      if (mounted) showSnack(context, 'Sidik jari dinonaktifkan.');
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return Scaffold(appBar: AppBar(title: const Text('Keamanan')), body: const Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(title: const Text('Keamanan')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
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
                !_bioAvailable
                    ? 'Perangkat ini tidak mendukung sidik jari (tidak ada sensor atau belum ada sidik jari terdaftar). Opsi ini disembunyikan.'
                    : _hasPin
                        ? 'Buka kunci dengan sidik jari perangkat. Hanya lapisan tambahan — sesi dan otorisasi tetap dikelola aplikasi.'
                        : 'Aktifkan PIN dulu — sidik jari hanya membuka kunci bila PIN sudah aktif.',
                style: const TextStyle(fontSize: 14, color: AppColors.muted),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                value: _bioEnabled && _bioAvailable,
                onChanged: (!_bioAvailable || !_hasPin || _checkingBio) ? null : _toggleBio,
                title: const Text('Masuk dengan sidik jari'),
                contentPadding: EdgeInsets.zero,
              ),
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

  static const _roles = [
    ('bendahara', 'Bendahara'),
    ('ketua', 'Ketua Yayasan'),
    ('auditor', 'Auditor'),
    ('unit_admin', 'Admin Unit'),
    ('super_admin', 'Super Admin'),
  ];

  Future<void> _editUser(AppUser u) async {
    final name = TextEditingController(text: u.name);
    final username = TextEditingController(text: u.username);
    final email = TextEditingController(text: u.email);
    String role = u.role;
    bool active = u.active;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Ubah ${u.name}'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Nama lengkap')),
              const SizedBox(height: 8),
              TextField(controller: username, decoration: const InputDecoration(labelText: 'Username (login)', hintText: 'huruf kecil, angka, . _ -')),
              const SizedBox(height: 8),
              TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email (kontak)')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: role,
                decoration: const InputDecoration(labelText: 'Peran'),
                items: _roles.map((r) => DropdownMenuItem(value: r.$1, child: Text(r.$2))).toList(),
                onChanged: (v) => setD(() => role = v ?? role),
              ),
              SwitchListTile(
                value: active,
                onChanged: (v) => setD(() => active = v),
                title: const Text('Akun aktif'),
                contentPadding: EdgeInsets.zero,
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await context.read<AppState>().repo.updateUser(
                        id: u.id, name: name.text, username: username.text, email: email.text,
                        role: role, unit: u.unit, active: active, by: context.read<AppState>().user!);
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (ctx.mounted) showSnack(ctx, '$e', error: true);
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      _refresh();
      if (mounted) showSnack(context, 'Pengguna diperbarui.');
    }
  }

  Future<void> _addUser() async {
    final name = TextEditingController();
    final username = TextEditingController();
    final email = TextEditingController();
    final pass = TextEditingController();
    String role = 'bendahara';
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Tambah Pengguna'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Nama lengkap')),
              const SizedBox(height: 8),
              TextField(controller: username, decoration: const InputDecoration(labelText: 'Username (login)', hintText: 'huruf kecil, angka, . _ -')),
              const SizedBox(height: 8),
              TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email (kontak)')),
              const SizedBox(height: 8),
              TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'Password awal', hintText: 'Min. 8 karakter, huruf + angka')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: role,
                decoration: const InputDecoration(labelText: 'Peran'),
                items: _roles.map((r) => DropdownMenuItem(value: r.$1, child: Text(r.$2))).toList(),
                onChanged: (v) => setD(() => role = v ?? role),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await context.read<AppState>().repo.createUser(
                        name: name.text, username: username.text, email: email.text,
                        password: pass.text, role: role, by: context.read<AppState>().user!);
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (ctx.mounted) showSnack(ctx, '$e', error: true);
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      _refresh();
      if (mounted) showSnack(context, 'Pengguna baru ditambahkan.');
    }
  }

  Future<void> _resetPassword(AppUser u) async {
    final pass = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reset password ${u.name}'),
        content: TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'Password baru', hintText: 'Min. 8 karakter, huruf + angka')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () async {
              try {
                await context.read<AppState>().repo.resetPassword(u.id, pass.text, context.read<AppState>().user!);
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) showSnack(ctx, '$e', error: true);
              }
            },
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (saved == true && mounted) showSnack(context, 'Password ${u.name} direset. Beritahukan password baru kepadanya.');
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
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: u.active ? AppColors.primary.withOpacity(.1) : AppColors.border,
                    child: Icon(Icons.person, color: u.active ? AppColors.primary : AppColors.muted),
                  ),
                  title: Text('${u.name}${u.id == me.id ? ' (Anda)' : ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('@${u.username} • ${u.email}${u.active ? '' : ' • NONAKTIF'}'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(color: AppColors.primary.withOpacity(.1), borderRadius: BorderRadius.circular(20)),
                      child: Text(u.roleLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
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
