import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/logo.dart';
import '../core/theme.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  static const demoAccounts = [
    ('Super Admin', 'admin@yayasan.or.id', 'admin123'),
    ('Bendahara', 'bendahara@yayasan.or.id', 'bendahara123'),
    ('Ketua Yayasan', 'ketua@yayasan.or.id', 'ketua123'),
    ('Auditor (read-only)', 'auditor@yayasan.or.id', 'auditor123'),
  ];

  Future<void> _submit() async {
    if (_email.text.trim().isEmpty || _pass.text.isEmpty) {
      setState(() => _error = 'Email dan password wajib diisi.');
      return;
    }
    setState(() { _loading = true; _error = null; });
    final ok = await context.read<AppState>().login(_email.text.trim(), _pass.text);
    if (!mounted) return;
    setState(() => _loading = false);
    if (ok) {
      Navigator.pushReplacementNamed(context, '/home');
    } else {
      setState(() => _error = 'Email atau password salah. Coba akun demo di bawah.');
    }
  }

  void _fillDemo(String email, String pass) {
    setState(() { _email.text = email; _pass.text = pass; _error = null; });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(children: [
            const SizedBox(height: 24),
            const YayasanLogo(size: 96),
            const SizedBox(height: 14),
            const Text('YaFi', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.navy)),
            const Text('Sistem Keuangan Yayasan', style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 28),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Email atau Username', prefixIcon: Icon(Icons.mail_outline)),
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
            Row(children: const [
              Expanded(child: Divider()),
              Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('atau', style: TextStyle(color: AppColors.muted))),
              Expanded(child: Divider()),
            ]),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => showSnack(context, 'Masuk dengan Google belum terhubung. Gunakan akun demo di bawah untuk pengujian pertama.', error: true),
                icon: const Text('G', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.primary)),
                label: const Text('Masuk dengan Google (belum terhubung)'),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              ),
            ),
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Akun demo — ketuk untuk mengisi', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.navy)),
                const SizedBox(height: 8),
                for (final a in demoAccounts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: InkWell(
                      onTap: () => _fillDemo(a.$2, a.$3),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Text('${a.$1}: ${a.$2} / ${a.$3}', style: const TextStyle(fontSize: 14)),
                      ),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 24),
            const Text('© 2025 Yayasan. Semua hak dilindungi.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const Text('v1.1.0 — Mode offline (SQLite lokal)', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
        ),
      ),
    );
  }
}
