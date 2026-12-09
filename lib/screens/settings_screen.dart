import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/logo.dart';
import '../core/theme.dart';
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
                Text(user.email, style: const TextStyle(color: AppColors.muted)),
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
        _menu(context, Icons.person_outline, 'Profil Saya', () => _info(context, 'Profil Saya', 'Nama: ${user.name}\nEmail: ${user.email}\nPeran: ${user.roleLabel}\n\nPengubahan profil dan password menyusul di fase berikutnya (saat ini akun demo lokal).')),
        _menu(context, Icons.group_outlined, 'Kelola Pengguna', () => Navigator.pushNamed(context, '/users')),
        _sectionHeader('Kelola Yayasan'),
        _menu(context, Icons.category_outlined, 'Master Data', () => Navigator.pushNamed(context, '/master-data')),
        _menu(context, Icons.business_outlined, 'Profil Yayasan', () => Navigator.pushNamed(context, '/org-profile')),
        _menu(context, Icons.account_balance_outlined, 'Rekening Bank', () => Navigator.pushNamed(context, '/cash-bank')),
        _sectionHeader('Aplikasi'),
        _menu(context, Icons.notifications_outlined, 'Notifikasi', () => Navigator.pushNamed(context, '/notifications')),
        _menu(context, Icons.security_outlined, 'Keamanan', () => _info(context, 'Keamanan', '• Login memakai akun lokal (SQLite) di Phase 1.\n• Password demo WAJIB diganti saat pindah ke Supabase Auth.\n• Audit log tidak bisa dihapus dari aplikasi.\n• Jangan bagikan password akun demo.')),
        _menu(context, Icons.info_outline, 'Tentang Aplikasi', () => _about(context)),
        _menu(context, Icons.logout_outlined, 'Keluar', () async {
          final ok = await confirmDialog(context, 'Keluar?', 'Anda akan keluar dari aplikasi.');
          if (ok == true) {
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
              const Text('PENTING sebelum update/uninstall: APK ini masih signing debug, jadi update belum tentu bisa menimpa versi lama — data di HP bisa hilang saat uninstall. Backup dulu, simpan file JSON-nya, lalu Pulihkan setelah install versi baru.', style: TextStyle(fontSize: 14, color: AppColors.muted)),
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
              const Text('Backup berisi semua transaksi, jurnal, kas/bank, anggaran, dan audit log. Akun pengguna tidak ikut (akun demo sudah ada di instalasi baru). Pulihkan MENGGANTI semua data saat ini dengan isi backup.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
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
        const Center(child: Text('YaFi v1.1.0 • Mode offline (SQLite lokal)', style: TextStyle(fontSize: 12, color: AppColors.muted))),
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

  void _info(BuildContext context, String title, String body) {
    showDialog(context: context, builder: (c) => AlertDialog(title: Text(title), content: Text(body), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Tutup'))]));
  }

  void _about(BuildContext context) {
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Tentang Aplikasi'),
        content: Column(mainAxisSize: MainAxisSize.min, children: const [
          const YayasanLogo(size: 64),
          SizedBox(height: 10),
          Text('YaFi', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          Text('v1.1.0 (build 11)', style: TextStyle(color: AppColors.muted)),
          SizedBox(height: 8),
          Text('Sistem Keuangan Yayasan\nTransparan • Akuntabel • Profesional\n\nMode offline (SQLite lokal).\nSupabase menyusul di fase berikutnya.', textAlign: TextAlign.center),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Tutup'))],
      ),
    );
  }
}

class UsersScreen extends StatelessWidget {
  const UsersScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Kelola Pengguna')),
      body: FutureBuilder<List<AppUser>>(
        future: app.repo.listUsers(),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          final users = snap.data!;
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: users.length,
            itemBuilder: (c, i) {
              final u = users[i];
              return Card(
                child: ListTile(
                  leading: CircleAvatar(backgroundColor: AppColors.primary.withOpacity(.1), child: Icon(Icons.person, color: AppColors.primary)),
                  title: Text(u.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(u.email),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(color: AppColors.primary.withOpacity(.1), borderRadius: BorderRadius.circular(20)),
                    child: Text(u.roleLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
