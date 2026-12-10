import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/logo.dart';
import '../core/theme.dart';
import '../data/pin_store.dart';
import '../data/supabase_sync.dart';
import '../providers/app_state.dart';

/// Keputusan rute awal (v1.2.1, dapat diuji lewat test/yafi_v121_test.dart):
/// - Sesi hidup + PIN aktif → '/pin-unlock' (layar kunci).
/// - Sesi hidup tanpa PIN → '/home'.
/// - TANPA sesi tapi pengguna terakhir sudah mengatur PIN → '/pin-unlock'
///   (layar kunci memulihkan sesi lewat loginAs setelah PIN benar).
///   Ini perbaikan bug v1.2.0: dulu tanpa sesi langsung '/login' dan PIN
///   diabaikan, sehingga layar kunci hanya muncul bila aplikasi ditutup
///   TANPA logout.
/// - Tanpa sesi dan tanpa PIN → '/login' (login pertama kali).
/// - Tanpa sesi, pengguna terakhir ada tapi tanpa PIN → '/login'.
Future<String> resolveStartRoute({
  required bool loggedIn,
  required String? sessionUserId,
  PinStore? store,
}) async {
  final pinStore = store ?? PinStore();
  if (loggedIn && sessionUserId != null) {
    return (await pinStore.hasPin(sessionUserId)) ? '/pin-unlock' : '/home';
  }
  final lastId = await pinStore.lastUserId();
  if (lastId != null && await pinStore.hasPin(lastId)) return '/pin-unlock';
  return '/login';
}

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
    // v1.2.5: sinkronisasi Supabase otomatis saat aplikasi dibuka.
    // Fire-and-forget: tidak di-await (tidak menunda navigasi) dan
    // syncInBackground() tidak pernah throw.
    unawaited(SupabaseSync().syncInBackground());
    await Future.delayed(const Duration(milliseconds: 1400));
    if (!mounted) return;
    final route = await resolveStartRoute(
      loggedIn: app.loggedIn,
      sessionUserId: app.user?.id,
    );
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, route);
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
