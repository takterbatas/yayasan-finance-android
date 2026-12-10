import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/logo.dart';
import '../core/theme.dart';
import '../data/pin_store.dart';
import '../data/supabase_auth.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

/// Login v1.2.0: memakai USERNAME (bukan email). Username dibuat/diatur
/// admin. Feedback sukses/gagal + indikator loading saat memeriksa kredensial.
///
/// Alur KUNCI LAYAR (koreksi user 2026-12-09): layar ini HANYA muncul saat
/// login pertama kali (belum ada sesi/PIN) atau sebagai fallback dari layar
/// kunci lewat tautan "Masuk dengan kata sandi". Bila PIN sudah diatur,
/// buka aplikasi langsung menampilkan layar kunci — bukan layar ini.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _username = TextEditingController();
  final _pass = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  Future<void> _submit() async {
    if (_username.text.trim().isEmpty || _pass.text.isEmpty) {
      setState(() => _error = 'Username dan password wajib diisi.');
      return;
    }
    setState(() { _loading = true; _error = null; });
    final ok = await context.read<AppState>().login(_username.text.trim(), _pass.text);
    if (!mounted) return;
    setState(() => _loading = false);
    if (ok) {
      final user = context.read<AppState>().user!;
      await PinStore().setLastUserId(user.id);
      // Login kata sandi berhasil → hapus kunci sementara PIN (bila ada).
      await PinStore().clearLockout(user.id);
      // v1.3.0: hubungkan akun Supabase Auth (online) dengan kata sandi
      // yang baru dipakai — login lokal TETAP jalan bila offline.
      // Dibatasi 8 detik supaya login tidak tertahan jaringan yang
      // menggantung; percobaan yang terpotong tidak mengubah apa pun
      // (sesi/status hanya ditulis bila percobaan selesai).
      LinkResult linkResult;
      try {
        linkResult = await SupabaseAuthLink()
            .linkOnLogin(user: user, password: _pass.text)
            .timeout(const Duration(seconds: 8));
      } on TimeoutException {
        linkResult = const LinkResult(
            LinkOutcome.offline, 'Tidak ada internet — sinkronisasi ditunda.');
      } catch (_) {
        linkResult = const LinkResult(
            LinkOutcome.offline, 'Tidak ada internet — sinkronisasi ditunda.');
      }
      if (!mounted) return;
      if (linkResult.outcome == LinkOutcome.needsRelink) {
        // Kata sandi sinkronisasi tidak cocok (mis. setelah reset
        // Admin) → halaman hubungkan ulang (bukan Beranda).
        Navigator.pushReplacementNamed(context, '/relink-auth',
            arguments: {'user': user, 'newPassword': _pass.text});
        return;
      }
      if (mounted) {
        showSnack(
          context,
          linkResult.isLinked
              ? 'Selamat datang, ${user.name}.'
              : 'Selamat datang, ${user.name}. ${linkResult.message}',
        );
        Navigator.pushReplacementNamed(context, '/home');
      }
    } else {
      setState(() => _error = 'Username atau password salah.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, 16, 24, 16 + MediaQuery.of(context).padding.bottom),
          child: Column(children: [
            const SizedBox(height: 24),
            const YayasanLogo(size: 96),
            const SizedBox(height: 14),
            const Text('DaFin', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.navy)),
            const Text('Sistem Informasi Manajemen Keuangan\nYayasan Darul Fiqhi Abadi', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 28),
            TextField(
              controller: _username,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Username', prefixIcon: Icon(Icons.person_outline)),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _pass,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Password',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              onSubmitted: (_) => _submit(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: AppColors.error.withOpacity(.08), borderRadius: BorderRadius.circular(10)),
                child: Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 14)),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _loading ? null : _submit,
                child: _loading
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                    : const Text('Masuk'),
              ),
            ),
            TextButton(style: TextButton.styleFrom(minimumSize: const Size(0, 48)), onPressed: () => showSnack(context, 'Hubungi admin yayasan untuk reset password.'), child: const Text('Lupa Password?')),
            const SizedBox(height: 24),
            const Text('© 2025 Yayasan. Semua hak dilindungi.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const Text('DaFin v1.3.7 — SQLite lokal + Supabase', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
        ),
      ),
    );
  }
}
