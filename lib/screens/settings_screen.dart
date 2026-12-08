import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/logo.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.user!;
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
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
                  child: Text(user.roleLabel, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary)),
                ),
              ])),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        _menu(context, Icons.person_outline, 'Profil Saya', () => _info(context, 'Profil Saya', 'Nama: ${user.name}\nEmail: ${user.email}\nPeran: ${user.roleLabel}\n\nPengubahan profil dan password menyusul di fase berikutnya (saat ini akun demo lokal).')),
        _menu(context, Icons.group_outlined, 'Kelola Pengguna', () => Navigator.pushNamed(context, '/users')),
        _menu(context, Icons.business_outlined, 'Pengaturan Yayasan', () => _info(context, 'Pengaturan Yayasan', 'Yayasan Pendidikan Al-Muttaqin\nPeriode: 2025\nJl. Pendidikan No. 1\n\nPengubahan profil yayasan menyusul di fase berikutnya.')),
        _menu(context, Icons.account_balance_outlined, 'Rekening Bank', () => Navigator.pushNamed(context, '/cash-bank')),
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
              const Text('Data Contoh', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text('Aplikasi ini dimuat dengan data contoh (40 transaksi disetujui + 2 diajukan) agar tampilan awal sama dengan mockup. Setelah pengujian, hapus data contoh untuk mulai dari nol.', style: TextStyle(fontSize: 13, color: AppColors.muted)),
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
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.error),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        const Center(child: Text('Yayasan Finance v1.0.0 • Mode offline (SQLite lokal)', style: TextStyle(fontSize: 12, color: AppColors.muted))),
      ]),
    );
  }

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
          YayasanLogo(size: 64),
          SizedBox(height: 10),
          Text('Yayasan Finance', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          Text('v1.0.0 (build 1)', style: TextStyle(color: AppColors.muted)),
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
                    child: Text(u.roleLabel, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary)),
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
