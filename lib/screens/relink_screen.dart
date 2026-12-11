import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../data/database.dart';
import '../data/supabase_auth.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// Halaman hubungkan ulang sinkronisasi (v1.3.0) — HALAMAN penuh
/// (aturan "Halaman semua"), bukan dialog.
///
/// Kapan halaman ini muncul:
/// - Setelah login, bila kata sandi sinkronisasi (Supabase Auth) tidak
///   cocok dengan kata sandi lokal saat ini — biasanya karena Admin
///   mengatur ulang kata sandi pengguna. Aplikasi tanpa service_role
///   TIDAK BISA mengubah kata sandi Auth pengguna lain, jadi pengguna
///   menghubungkan ulang sendiri: masuk Auth dengan kata sandi
///   sinkronisasi LAMA, lalu kata sandi Auth diubah menjadi kata sandi
///   lokal saat ini.
/// - Dari Pengaturan → Supabase → "Hubungkan ulang sinkronisasi".
///
/// Bila dibuka dari login, kata sandi lokal saat ini sudah diketahui
/// ([newPassword]) — pengguna hanya mengisi kata sandi sinkronisasi
/// lama. Bila dibuka dari Pengaturan, kedua kata sandi diisi sendiri
/// (kata sandi saat ini diperiksa dulu secara lokal).
/// Tombol "Lewati dulu" kembali ke Beranda — sinkronisasi ditunda
/// sampai pengguna menghubungkan ulang; login lokal tetap jalan.
class RelinkAuthPage extends StatefulWidget {
  final AppUser user;
  final String? newPassword;
  const RelinkAuthPage({super.key, required this.user, this.newPassword});
  @override
  State<RelinkAuthPage> createState() => _RelinkAuthPageState();
}

class _RelinkAuthPageState extends State<RelinkAuthPage> {
  final _old = TextEditingController();
  final _current = TextEditingController();
  bool _saving = false;
  String? _error;

  bool get _needsCurrent => widget.newPassword == null;

  @override
  void dispose() {
    _old.dispose();
    _current.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_old.text.isEmpty || (_needsCurrent && _current.text.isEmpty)) {
      setState(() => _error = 'Isi semua kata sandi.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final currentPassword = widget.newPassword ?? _current.text;
    try {
      // Bila kata sandi saat ini diisi sendiri, periksa dulu secara
      // lokal (tanpa audit login) — kata sandi Auth harus diubah
      // menjadi kata sandi lokal yang BENAR.
      if (_needsCurrent) {
        final ok = await AppDb.instance
            .login(widget.user.username, currentPassword);
        if (ok == null) {
          if (mounted) {
            setState(() {
              _error = 'Kata sandi saat ini salah.';
              _saving = false;
            });
          }
          return;
        }
      }
      final result = await SupabaseAuthLink().relink(
        user: widget.user,
        oldPassword: _old.text,
        newPassword: currentPassword,
      );
      if (!mounted) return;
      setState(() => _saving = false);
      if (result.isLinked) {
        showSnack(context, 'Sinkronisasi terhubung kembali.');
        Navigator.pushReplacementNamed(context, '/home');
      } else {
        setState(() => _error = result.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Tidak dapat terhubung ke server. Periksa koneksi internet, lalu coba lagi.';
          _saving = false;
        });
      }
    }
  }

  void _skip() {
    Navigator.pushReplacementNamed(context, '/home');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Hubungkan Ulang Sinkronisasi')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: const Text(
              'Kata sandi sinkronisasi tidak cocok dengan kata sandi Anda saat ini — biasanya karena Admin mengatur ulang kata sandi Anda. Masukkan kata sandi sinkronisasi LAMA Anda di bawah; kata sandi sinkronisasi akan diubah menjadi kata sandi Anda saat ini. Bila Anda lupa kata sandi lama, hubungi Admin.',
              style: TextStyle(fontSize: 14),
            ),
          ),
          const SizedBox(height: 20),
          const Text('Kata sandi sinkronisasi lama',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          const SizedBox(height: 6),
          TextField(
            controller: _old,
            obscureText: true,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.lock_outline),
              hintText: 'Kata sandi sebelum direset Admin',
            ),
          ),
          if (_needsCurrent) ...[
            const SizedBox(height: 12),
            const Text('Kata sandi saat ini',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 6),
            TextField(
              controller: _current,
              obscureText: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.lock_outline),
                hintText: 'Kata sandi yang dipakai sekarang',
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.error.withOpacity(.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(_error!,
                  style: const TextStyle(color: AppColors.error, fontSize: 14)),
            ),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saving ? null : _submit,
              style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : const Text('Hubungkan Ulang'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _saving ? null : _skip,
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: const Text('Lewati dulu'),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Melewati langkah ini tidak mengunci Anda: pencatatan dan laporan tetap jalan offline, dan sinkronisasi bisa dihubungkan ulang nanti dari Pengaturan → Supabase.',
            style: TextStyle(fontSize: 13, color: AppColors.muted),
          ),
        ]),
      ),
    );
  }
}
