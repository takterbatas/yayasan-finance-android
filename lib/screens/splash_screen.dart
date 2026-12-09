import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/logo.dart';
import '../core/theme.dart';
import '../data/pin_store.dart';
import '../providers/app_state.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _go();
  }

  Future<void> _go() async {
    final app = context.read<AppState>();
    await app.restoreSession();
    await Future.delayed(const Duration(milliseconds: 1400));
    if (!mounted) return;
    if (!app.loggedIn) {
      Navigator.pushReplacementNamed(context, '/login');
      return;
    }
    // LAYAR KUNCI (v1.2.0, koreksi user 2026-12-09): bila PIN sudah diatur
    // pengguna, setiap buka aplikasi HANYA tampil layar kunci — bukan
    // langsung Dashboard. Tanpa PIN → langsung Dashboard.
    final hasPin = await PinStore().hasPin(app.user!.id);
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, hasPin ? '/pin-unlock' : '/home');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [Color(0xFFEAF2FB), Colors.white, Color(0xFFDCE8F8)],
          ),
        ),
        child: Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const YayasanLogo(size: 120),
            const SizedBox(height: 18),
            const Text('YaFi', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: AppColors.navy)),
            const SizedBox(height: 6),
            const Text('Transparan • Akuntabel • Profesional', style: TextStyle(fontSize: 14, color: AppColors.muted)),
            const SizedBox(height: 60),
            const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.primary)),
            const SizedBox(height: 12),
            const Text('Memuat aplikasi...', style: TextStyle(color: AppColors.muted)),
          ]),
        ),
      ),
    );
  }
}
