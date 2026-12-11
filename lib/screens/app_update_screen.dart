import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../data/app_update.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

/// Spanduk update aplikasi (v1.3.6, widget mandiri supaya bisa di-test
/// tanpa AppState): kartu oranye di atas Beranda bila ada versi baru.
/// Ketuk "Update" → layar unduh/install di dalam aplikasi.
class AppUpdateBanner extends StatelessWidget {
  final AppUpdateInfo info;
  final VoidCallback onUpdate;
  const AppUpdateBanner(
      {super.key, required this.info, required this.onUpdate});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFFFFF3E0),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          const CircleAvatar(
            backgroundColor: Color(0xFFEF6C00),
            child: Icon(Icons.system_update_outlined,
                color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('Versi baru DaFin v${info.latestVersion} tersedia',
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 15)),
                if (info.message.isNotEmpty)
                  Text(info.message,
                      style: const TextStyle(
                          fontSize: 13, color: AppColors.muted)),
                const Text('Ketuk Update untuk mengunduh & memasang.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ])),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: onUpdate,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF6C00),
              minimumSize: const Size(0, 48),
            ),
            child: const Text('Update'),
          ),
        ]),
      ),
    );
  }
}

/// Layar unduh + install update aplikasi (v1.3.6).
///
/// Alur (koreksi user 2026-12-11 04:32 WIB — TANPA buka browser):
/// ketuk "Update" → unduh APK di dalam aplikasi (progress %) →
/// verifikasi sidik jari sertifikat = keystore tetap → jalankan installer
/// sistem → pengguna ketuk "Install" sekali di layar sistem.
///
/// BATASAN ANDROID (ditulis jujur di layar): instalasi dari luar Play
/// Store tidak bisa sepenuhnya tanpa interaksi — sistem selalu menampilkan
/// layar installer + tombol "Install". Pertama kali, Android meminta izin
/// "Install aplikasi tidak dikenal" (REQUEST_INSTALL_PACKAGES) — bila
/// belum ada, layar ini mengarahkan ke pengaturan sistem sekali saja.
///
/// Dipakai dua mode:
/// - Opsional (`forced: false`): dibuka dari spanduk Beranda / Pengaturan.
/// - Wajib (`forced: true`): versi terinstall < min_version — halaman
///   penuh tanpa tombol kembali sampai update.
class AppUpdateScreen extends StatefulWidget {
  final bool forced;
  const AppUpdateScreen({super.key, this.forced = false});
  @override
  State<AppUpdateScreen> createState() => _AppUpdateScreenState();
}

enum _Phase {
  idle,
  needPermission,
  downloading,
  verifying,
  opened,
  error,
}

class _AppUpdateScreenState extends State<AppUpdateScreen> {
  _Phase _phase = _Phase.idle;
  int _downloaded = 0;
  int? _total;
  String? _error;
  String? _apkPath;
  // Byte unduhan parsial yang tersimpan (v1.4.1) — bila > 0, "Coba lagi"
  // melanjutkan dari sana, bukan dari 0.
  int _partialBytes = 0;
  // Waktu gambar-ulang progress terakhir (v1.4.1): `onProgress`
  // dipanggil tiap chunk, tapi `setState` dibatasi (throttle 150ms)
  // supaya layar tidak digambar ulang ribuan kali selama unduhan.
  DateTime _lastProgressRefresh =
      DateTime.fromMillisecondsSinceEpoch(0);
  final _downloader = AppUpdateDownloader();

  @override
  void dispose() {
    _downloader.cancel();
    super.dispose();
  }

  AppUpdateInfo? get _info => context.read<AppState>().updateInfo;

  Future<void> _start() async {
    if (_phase == _Phase.downloading || _phase == _Phase.verifying) return;
    final info = _info;
    if (info == null) {
      setState(() {
        _phase = _Phase.error;
        _error = 'Belum ada info pembaruan. Periksa koneksi, lalu coba lagi.';
      });
      return;
    }
    if (info.apkUrl.isEmpty) {
      setState(() {
        _phase = _Phase.error;
        _error =
            'Tautan unduh belum diatur. Minta Super Admin mengisi tautan APK di Pengaturan → Versi Aplikasi.';
      });
      return;
    }
    final allowed = await AppUpdateInstaller.canInstallUnknownApps();
    if (!mounted) return;
    if (!allowed) {
      setState(() => _phase = _Phase.needPermission);
      return;
    }
    await _download(info);
  }

  Future<void> _download(AppUpdateInfo info) async {
    final dir = await getTemporaryDirectory();
    final target = '${dir.path}/dafin-update-${info.latestVersion}.apk';
    // Bila ada unduhan parsial tersimpan (v1.4.1), lanjutkan dari sana:
    // progress awal menunjukkan byte yang sudah ada.
    final partial = await AppUpdateDownloader.partialBytes(target);
    setState(() {
      _phase = _Phase.downloading;
      _downloaded = partial;
      _total = null;
      _error = null;
      _partialBytes = partial;
      _lastProgressRefresh = DateTime.fromMillisecondsSinceEpoch(0);
    });
    try {
      final path = await _downloader.download(
        url: normalizeDownloadUrl(info.apkUrl),
        targetPath: target,
        onProgress: (d, t) {
          if (!mounted) return;
          // Nilai selalu diperbarui; layar digambar ulang hanya bila
          // throttle mengizinkan (v1.4.1) — hemat gambar-ulang.
          _downloaded = d;
          _total = t;
          final now = DateTime.now();
          if (shouldRefreshProgress(
            downloaded: d,
            total: t,
            lastRefresh: _lastProgressRefresh,
            now: now,
          )) {
            _lastProgressRefresh = now;
            setState(() {});
          }
        },
      );
      if (!mounted) return;
      _apkPath = path;
      await _verifyAndInstall(path);
    } on AppUpdateDownloadCancelled {
      final kept = await AppUpdateDownloader.partialBytes(target);
      if (mounted) {
        setState(() {
          _phase = _Phase.idle;
          _partialBytes = kept;
          _downloaded = kept;
        });
      }
    } on AppUpdateDownloadError catch (e) {
      final kept = await AppUpdateDownloader.partialBytes(target);
      if (mounted) {
        setState(() {
          _phase = _Phase.error;
          _error = e.message;
          _partialBytes = kept;
        });
      }
    } catch (e) {
      final kept = await AppUpdateDownloader.partialBytes(target);
      if (mounted) {
        setState(() {
          _phase = _Phase.error;
          _error = 'Unduhan gagal: $e';
          _partialBytes = kept;
        });
      }
    }
  }

  Future<void> _verifyAndInstall(String path) async {
    setState(() => _phase = _Phase.verifying);
    final outcome = await AppUpdateInstaller.verifyAndInstall(path);
    if (!mounted) return;
    switch (outcome.result) {
      case InstallLaunchResult.ok:
        setState(() => _phase = _Phase.opened);
      case InstallLaunchResult.fingerprintMismatch:
        setState(() {
          _phase = _Phase.error;
          _error =
              'APK tidak dikenali — sidik jari sertifikatnya tidak cocok dengan aplikasi resmi DaFin. Update DIBATALKAN demi keamanan.${outcome.detail != null ? '\nSidik jari APK: ${outcome.detail}' : ''}';
        });
      case InstallLaunchResult.error:
        setState(() {
          _phase = _Phase.error;
          _error =
              'Tidak bisa membuka installer: ${outcome.detail ?? 'kesalahan tidak dikenal'}';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = context.watch<AppState>().updateInfo;
    final forced = widget.forced;
    return PopScope(
      canPop: !forced,
      child: Scaffold(
        appBar: AppBar(
          title: Text(forced ? 'Wajib Update' : 'Update Aplikasi'),
          automaticallyImplyLeading: !forced,
        ),
        body: SingleChildScrollView(
          padding: scrollBottomPadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const CircleAvatar(
                          backgroundColor: Color(0xFFEF6C00),
                          child: Icon(Icons.system_update_outlined,
                              color: Colors.white, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                              Text(
                                info == null
                                    ? 'Pembaruan DaFin'
                                    : 'DaFin v${info.latestVersion} tersedia',
                                style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800),
                              ),
                              Text(
                                'Versi terpasang: v$kAppVersion',
                                style: const TextStyle(
                                    color: AppColors.muted),
                              ),
                            ])),
                      ]),
                      if (info != null && info.message.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(info.message,
                            style: const TextStyle(fontSize: 14)),
                      ],
                      if (forced) ...[
                        const SizedBox(height: 10),
                        const Text(
                          'Versi aplikasi ini sudah di bawah versi minimum yang didukung. Anda harus memperbarui untuk bisa memakai DaFin lagi.',
                          style: TextStyle(
                              fontSize: 14, color: AppColors.error),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _phaseBody(info),
              const SizedBox(height: 12),
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Catatan: update dipasang dari luar Play Store, jadi Android selalu menampilkan layar installer dan Anda mengetuk "Install" sekali di sana. Pertama kali, Android meminta izin "Install aplikasi tidak dikenal" (sekali saja). File APK diperiksa dulu — bila sidik jarinya tidak cocok dengan aplikasi resmi, update dibatalkan.',
                    style: TextStyle(fontSize: 13, color: AppColors.muted),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _phaseBody(AppUpdateInfo? info) {
    switch (_phase) {
      case _Phase.idle:
        return SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _start,
            icon: const Icon(Icons.download_outlined),
            label: Text(widget.forced ? 'Setuju & Update' : 'Unduh & Install'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF6C00),
              minimumSize: const Size.fromHeight(52),
            ),
          ),
        );
      case _Phase.needPermission:
        return Card(
          color: const Color(0xFFFFF3E0),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Izin install belum aktif',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 6),
                const Text(
                  'Android meminta izin "Install aplikasi tidak dikenal" untuk DaFin (sekali saja). Buka Pengaturan, aktifkan izinnya, lalu kembali ke sini dan lanjutkan.',
                  style: TextStyle(fontSize: 14),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      await AppUpdateInstaller.openInstallSettings();
                    },
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('Buka Pengaturan'),
                    style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48)),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _start,
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48)),
                    child: const Text('Saya sudah mengaktifkan, lanjutkan'),
                  ),
                ),
              ],
            ),
          ),
        );
      case _Phase.downloading:
        final pct = _total != null && _total! > 0
            ? (_downloaded / _total! * 100).round()
            : null;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Mengunduh...',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: pct == null ? null : pct / 100,
                  minHeight: 8,
                ),
                const SizedBox(height: 8),
                Text(
                  _total != null
                      ? '${formatBytes(_downloaded)} / ${formatBytes(_total!)}${pct != null ? ' ($pct%)' : ''}'
                      : '${formatBytes(_downloaded)} terunduh...',
                  style: const TextStyle(fontSize: 14),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => _downloader.cancel(),
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48)),
                    child: const Text('Batal'),
                  ),
                ),
              ],
            ),
          ),
        );
      case _Phase.verifying:
        return const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Row(children: [
              SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 3)),
              SizedBox(width: 12),
              Expanded(
                  child: Text('Memverifikasi APK...',
                      style: TextStyle(fontWeight: FontWeight.w700))),
            ]),
          ),
        );
      case _Phase.opened:
        return Card(
          color: const Color(0xFFE8F5E9),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(children: [
                  Icon(Icons.check_circle_outline,
                      color: AppColors.success),
                  SizedBox(width: 8),
                  Expanded(
                      child: Text('Installer dibuka',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15))),
                ]),
                const SizedBox(height: 6),
                const Text(
                  'Ketuk "Install" di layar sistem untuk memasang versi baru. Bila layar installer tertutup tanpa memasang, ketuk tombol di bawah untuk membukanya lagi.',
                  style: TextStyle(fontSize: 14),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _apkPath == null
                        ? null
                        : () => _verifyAndInstall(_apkPath!),
                    icon: const Icon(Icons.install_mobile_outlined),
                    label: const Text('Buka Installer Lagi'),
                    style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48)),
                  ),
                ),
                if (!widget.forced) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48)),
                      child: const Text('Tutup'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      case _Phase.error:
        return Card(
          color: const Color(0xFFFDECEA),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(children: [
                  Icon(Icons.error_outline, color: AppColors.error),
                  SizedBox(width: 8),
                  Expanded(
                      child: Text('Update gagal',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15))),
                ]),
                const SizedBox(height: 6),
                Text(_error ?? 'Terjadi kesalahan.',
                    style: const TextStyle(fontSize: 14)),
                if (_partialBytes > 0) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Unduhan tersimpan sebagian (${formatBytes(_partialBytes)}) — ketuk Coba lagi untuk melanjutkan.',
                    style: const TextStyle(
                        fontSize: 13, color: AppColors.muted),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _start,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Coba lagi'),
                    style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48)),
                  ),
                ),
              ],
            ),
          ),
        );
    }
  }
}
