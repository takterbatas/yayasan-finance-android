import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../data/pin_store.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

/// LAYAR KUNCI (v1.2.0, koreksi user 2026-12-09 — konsep layar 1):
/// bila PIN/biometrik sudah diatur, setiap kali aplikasi dibuka HANYA
/// tampil layar ini: avatar (inisial) + nama pengguna + peran, titik-titik
/// PIN, keypad angka, dan tombol sidik jari (sel kiri bawah keypad).
/// TIDAK ada form username/password di layar ini. Login username + kata
/// sandi hanya muncul saat login pertama kali atau lewat tautan kecil
/// "Masuk dengan kata sandi" sebagai fallback dari layar kunci.
/// Setelah PIN benar atau sidik jari cocok → langsung Dashboard.
/// PIN salah 5x → kunci sementara 5 menit + wajib kata sandi.
/// PIN/sidik jari hanya membuka kunci sesi yang sudah ada — bukan
/// pengganti login/otorisasi.
///
/// v1.2.2: panjang PIN konsisten 4–6 di semua tempat. Layar kunci membaca
/// panjang PIN tersimpan dan memverifikasi HANYA saat digit == panjang itu
/// (PIN 5 digit tidak lagi "salah" di digit ke-4). PIN lama tanpa panjang
/// tersimpan memakai mode kirim manual (tombol ✓). Tampilan diperbesar
/// (avatar, titik PIN, keypad, teks) sesuai permintaan user.
class PinUnlockScreen extends StatefulWidget {
  const PinUnlockScreen({super.key});
  @override
  State<PinUnlockScreen> createState() => _PinUnlockScreenState();
}

class _PinUnlockScreenState extends State<PinUnlockScreen> {
  String _pin = '';
  bool _busy = false;
  String? _error;
  int _failCount = 0;
  bool _bioAvailable = false;
  bool _bioEnabled = false;
  String _userName = '';
  String _userRole = '';
  String? _userId;
  DateTime? _lockedUntil;
  Timer? _lockTimer;
  /// Panjang PIN tersimpan (4–6). null = PIN lama tanpa panjang tersimpan
  /// → mode kirim manual (tombol ✓), bukan verifikasi otomatis.
  int? _pinLength;

  bool get _locked => _lockedUntil != null && _lockedUntil!.isAfter(DateTime.now());

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _lockTimer?.cancel();
    super.dispose();
  }

  Future<void> _init() async {
    final store = PinStore();
    final lastId = await store.lastUserId();
    if (lastId == null) {
      if (mounted) Navigator.pushReplacementNamed(context, '/login');
      return;
    }
    final user = await context.read<AppState>().repo.getUserById(lastId);
    if (user == null) {
      if (mounted) Navigator.pushReplacementNamed(context, '/login');
      return;
    }
    final bioEnabled = await store.biometricEnabled(lastId);
    final bioAvailable = await BiometricAuth().isAvailable;
    final lockedUntil = await store.lockoutUntil(lastId);
    final pinLength = await store.pinLength(lastId);
    if (!mounted) return;
    setState(() {
      _userId = lastId;
      _userName = user.name;
      _userRole = user.roleLabel;
      _bioEnabled = bioEnabled;
      _bioAvailable = bioAvailable;
      _lockedUntil = lockedUntil;
      _pinLength = pinLength;
    });
    if (lockedUntil != null) {
      _startLockTimer();
    } else if (bioEnabled && bioAvailable) {
      // Bila sidik jari aktif & tersedia, langsung tawarkan biometrik.
      _tryBiometric();
    }
  }

  /// Periksa berkala apakah kunci sementara sudah berakhir.
  void _startLockTimer() {
    _lockTimer?.cancel();
    _lockTimer = Timer.periodic(const Duration(seconds: 15), (_) async {
      if (_userId == null) return;
      final until = await PinStore().lockoutUntil(_userId!);
      if (!mounted) return;
      setState(() => _lockedUntil = until);
      if (until == null) {
        _lockTimer?.cancel();
        setState(() {
          _failCount = 0;
          _error = 'Kunci dibuka. Silakan masukkan PIN.';
        });
      }
    });
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (parts.isEmpty) return 'Y';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  Future<void> _tryBiometric() async {
    if (_busy || _userId == null || _locked) return;
    setState(() => _busy = true);
    final outcome = await BiometricAuth().authenticateDetailed();
    if (!mounted) return;
    setState(() => _busy = false);
    switch (outcome.result) {
      case BioAuthResult.success:
        await _unlock();
      case BioAuthResult.notEnrolled:
        setState(() => _error = 'Belum ada sidik jari terdaftar di Pengaturan Android HP ini. Daftarkan dulu, lalu aktifkan di Keamanan.');
      case BioAuthResult.notAvailable:
        setState(() => _error = 'Perangkat ini tidak mendukung sidik jari. Masukkan PIN atau login dengan kata sandi.');
      case BioAuthResult.lockedOut:
        setState(() => _error = 'Sidik jari terkunci sementara karena terlalu banyak percobaan gagal. Masukkan PIN atau login dengan kata sandi.');
      case BioAuthResult.canceled:
        break; // Pengguna membatalkan dialog biometrik — biarkan layar kunci.
      case BioAuthResult.busy:
        setState(() => _error = 'Autentikasi lain sedang berjalan. Tunggu sebentar lalu coba lagi.');
      case BioAuthResult.unavailable:
        setState(() => _error = 'Aplikasi sedang tidak aktif. Buka kembali aplikasi lalu coba lagi.');
      case BioAuthResult.failed:
        setState(() => _error = 'Sidik jari tidak cocok${outcome.code != null ? ' (${outcome.code})' : ''}. Masukkan PIN atau login dengan kata sandi.');
    }
  }

  Future<void> _unlock() async {
    final user = await context.read<AppState>().repo.getUserById(_userId!);
    if (user == null || !mounted) return;
    await PinStore().clearLockout(_userId!);
    await context.read<AppState>().loginAs(user);
    if (mounted) {
      showSnack(context, 'Selamat datang kembali, ${user.name}.');
      Navigator.pushReplacementNamed(context, '/home');
    }
  }

  /// Ketik satu digit. Verifikasi otomatis HANYA saat jumlah digit yang
  /// diketik == panjang PIN tersimpan (v1.2.2 — PIN 5/6 digit tidak lagi
  /// "salah" di digit ke-4). PIN lama tanpa panjang tersimpan tidak
  /// diverifikasi otomatis; pengguna mengirim manual lewat tombol ✓.
  Future<void> _onDigit(String d) async {
    if (_busy || _locked) return;
    if (_pinLength != null && _pin.length >= _pinLength!) return;
    if (_pinLength == null && _pin.length >= 6) return;
    setState(() { _pin += d; _error = null; });
    if (shouldAutoVerifyPin(typedLength: _pin.length, storedLength: _pinLength)) {
      await _verifyPin();
    }
  }

  /// Kirim manual (tombol ✓) — dipakai PIN lama tanpa panjang tersimpan.
  /// Aktif bila 4–6 digit sudah diketik.
  Future<void> _submitPin() async {
    if (_busy || _locked) return;
    if (_pin.length < 4 || _pin.length > 6) return;
    await _verifyPin();
  }

  Future<void> _verifyPin() async {
    if (_userId == null) return;
    setState(() => _busy = true);
    final ok = await PinStore().verifyPin(_userId!, _pin);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      // PIN lama berhasil dibuka lewat kirim manual → simpan panjangnya
      // agar buka berikutnya verifikasi otomatis.
      if (_pinLength == null) {
        await PinStore().setPinLength(_userId!, _pin.length);
      }
      await _unlock();
    } else {
      _failCount++;
      if (_failCount >= 5) {
        // Kunci sementara 5 menit + wajib kata sandi.
        await PinStore().setLockout(_userId!);
        final until = await PinStore().lockoutUntil(_userId!);
        if (!mounted) return;
        setState(() {
          _pin = '';
          _lockedUntil = until;
          _error = 'PIN salah 5 kali. Layar kunci terkunci sementara — silakan masuk dengan kata sandi.';
        });
        _startLockTimer();
      } else {
        setState(() {
          _pin = '';
          _error = 'PIN salah. Sisa percobaan: ${5 - _failCount}.';
        });
      }
    }
  }

  void _backspace() {
    if (_pin.isEmpty || _locked) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final lockedMinutes = _locked
        ? (_lockedUntil!.difference(DateTime.now()).inMinutes + 1)
        : 0;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, 16, 24, 16 + MediaQuery.of(context).padding.bottom),
          child: Column(children: [
            const SizedBox(height: 16),
            const Text('DaFin', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.navy)),
            const Text('Selamat datang kembali', style: TextStyle(fontSize: 16, color: AppColors.muted)),
            const SizedBox(height: 24),
            // Avatar inisial + nama + peran (konsep layar 1). Diperbesar v1.2.2.
            CircleAvatar(
              radius: 48,
              backgroundColor: AppColors.navy,
              child: Text(_initials(_userName), style: const TextStyle(color: Color(0xFFFFD166), fontSize: 32, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 12),
            Text(_userName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.navy)),
            Text(_userRole, style: const TextStyle(fontSize: 16, color: AppColors.muted)),
            const SizedBox(height: 24),
            // Titik-titik PIN sejumlah panjang PIN tersimpan (6 untuk PIN lama).
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(_pinLength ?? 6, (i) => Container(
                    width: 20, height: 20,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < _pin.length ? AppColors.primary : AppColors.border,
                    ),
                  )),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.error, fontSize: 16)),
            ],
            if (_locked) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.warning.withOpacity(.12), borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  const Icon(Icons.lock_clock_outlined, color: AppColors.warning),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'PIN terkunci sementara. Coba lagi dalam $lockedMinutes menit, atau masuk dengan kata sandi.',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ]),
              ),
            ],
            const SizedBox(height: 24),
            _keypad(),
            // PIN lama tanpa panjang tersimpan: tombol kirim manual (v1.2.2).
            // Muncul setelah 4 digit diketik; tidak ada di mode PIN baru
            // (verifikasi otomatis saat digit == panjang PIN).
            if (_pinLength == null && _pin.length >= 4) ...[
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: (_busy || _locked) ? null : _submitPin,
                  icon: const Icon(Icons.check),
                  label: const Text('Buka dengan PIN', style: TextStyle(fontSize: 18)),
                  style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                ),
              ),
            ],
            const SizedBox(height: 20),
            // Fallback kecil: login kata sandi (konsep layar 1).
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () => Navigator.pushReplacementNamed(context, '/login'),
              child: const Text('Masuk dengan kata sandi'),
            ),
            const Text(
              'Username + kata sandi hanya saat login pertama kali.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            const SizedBox(height: 16),
          ]),
        ),
      ),
    );
  }

  Widget _keypad() {
    Widget key(String label, {VoidCallback? onTap, IconData? icon, bool enabled = true}) {
      final active = enabled && !_locked && !_busy;
      return SizedBox(
        width: 88, height: 76,
        child: InkWell(
          onTap: active ? onTap : null,
          borderRadius: BorderRadius.circular(38),
          child: Center(
            child: icon != null
                ? Icon(icon, size: 32, color: active ? AppColors.primary : AppColors.muted)
                : Text(label, style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, color: active ? AppColors.navy : AppColors.muted)),
          ),
        ),
      );
    }
    final showBio = _bioEnabled && _bioAvailable;
    return Opacity(
      opacity: _locked ? .45 : 1,
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [key('1', onTap: () => _onDigit('1')), key('2', onTap: () => _onDigit('2')), key('3', onTap: () => _onDigit('3'))]),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [key('4', onTap: () => _onDigit('4')), key('5', onTap: () => _onDigit('5')), key('6', onTap: () => _onDigit('6'))]),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [key('7', onTap: () => _onDigit('7')), key('8', onTap: () => _onDigit('8')), key('9', onTap: () => _onDigit('9'))]),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          // Sidik jari di sel kiri bawah keypad (konsep layar 1). Bila
          // biometrik tidak aktif dan PIN lama (tanpa panjang tersimpan),
          // sel ini menjadi tombol centang kirim manual (v1.2.2).
          showBio
              ? key('', onTap: _tryBiometric, icon: Icons.fingerprint)
              : _pinLength == null
                  ? key('', onTap: _submitPin, icon: Icons.check, enabled: _pin.length >= 4)
                  : const SizedBox(width: 88, height: 76),
          key('0', onTap: () => _onDigit('0')),
          key('', onTap: _backspace, icon: Icons.backspace_outlined),
        ]),
      ]),
    );
  }
}
