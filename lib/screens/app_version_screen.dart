import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../data/app_update.dart';
import '../data/database.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

/// Layar admin "Versi Aplikasi" (v1.3.6, hanya Super Admin).
///
/// Super Admin mengisi versi terbaru + versi minimum + tautan unduh APK +
/// pesan — disimpan ke tabel Supabase `app_info` (id='dafin'). Semua HP
/// anggota yang membuka aplikasi / sinkron akan membandingkan versinya
/// dan menampilkan spanduk + lencana + notifikasi bila ada yang baru.
///
/// TAUTAN UNDUH HARUS LANGSUNG (ditulis di layar): tautan unduh langsung
/// Google Drive (`drive.usercontent.google.com/download?id=...&export=download&confirm=t`)
/// atau asset GitHub Release — BUKAN halaman web (tautan berbagi Drive
/// bentuk `/file/d/.../view` diubah otomatis menjadi tautan unduh saat
/// disimpan). Bentuk lama `uc?export=download` JANGAN dipakai: Drive
/// membalasnya dengan halaman peringatan virus-scan untuk APK (v1.3.7).
/// v1.3.9: GitHub Release DISARANKAN — tombol 'Pakai tautan GitHub
/// Release' mengisi tautan otomatis dari Versi terbaru (workflow
/// menerbitkan APK ke Release tiap build hijau, jadi tanpa upload
/// manual ke Drive).
class AppVersionScreen extends StatefulWidget {
  const AppVersionScreen({super.key});
  @override
  State<AppVersionScreen> createState() => _AppVersionScreenState();
}

class _AppVersionScreenState extends State<AppVersionScreen> {
  final _latest = TextEditingController();
  final _min = TextEditingController();
  final _url = TextEditingController();
  final _message = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _hasServerInfo = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _latest.dispose();
    _min.dispose();
    _url.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final me = context.read<AppState>().user;
    final info =
        await AppUpdateService(userId: me?.id).fetchLatest();
    if (!mounted) return;
    setState(() {
      if (info != null) {
        _hasServerInfo = true;
        _latest.text = info.latestVersion;
        _min.text = info.minVersion;
        _url.text = info.apkUrl;
        _message.text = info.message;
      }
      _loading = false;
    });
  }

  /// Isi kolom tautan dengan tautan GitHub Release dari Versi terbaru
  /// (v1.3.9). TIDAK menyimpan otomatis — pengguna tetap menekan Simpan.
  void _fillGithubReleaseUrl() {
    final url = githubReleaseApkUrl(_latest.text);
    if (url.isEmpty) {
      showSnack(context, 'Isi Versi terbaru dulu (contoh: 1.3.9).',
          error: true);
      return;
    }
    setState(() => _url.text = url);
  }

  Future<void> _save() async {
    final me = context.read<AppState>().user;
    if (me == null) return;
    final latest = _latest.text.trim();
    final min = _min.text.trim();
    final url = normalizeDownloadUrl(_url.text.trim());
    final message = _message.text.trim();
    if (!isValidVersionText(latest)) {
      showSnack(context, 'Versi terbaru tidak valid (contoh: 1.3.6).',
          error: true);
      return;
    }
    if (!isValidVersionText(min)) {
      showSnack(context, 'Versi minimum tidak valid (contoh: 1.3.5).',
          error: true);
      return;
    }
    if (compareVersion(min, latest) > 0) {
      showSnack(context,
          'Versi minimum tidak boleh lebih baru dari versi terbaru.',
          error: true);
      return;
    }
    if (url.isEmpty || !url.startsWith('https://')) {
      showSnack(context, 'Tautan unduh harus diawali https://.',
          error: true);
      return;
    }
    // Tautan tampaknya halaman web, bukan file langsung — peringatkan
    // dulu (bukan blokir keras: bisa saja host baru yang tidak dikenal).
    if (!isDirectDownloadUrl(url)) {
      final ok = await confirmDialog(
        context,
        'Tautan tampaknya bukan unduh langsung',
        'Tautan ini tampaknya mengarah ke halaman web, bukan file APK langsung. HP pengguna akan gagal mengunduh. Tetap simpan?',
      );
      if (ok != true) return;
    }
    setState(() => _saving = true);
    try {
      final info = AppUpdateInfo(
        latestVersion: latest,
        minVersion: min,
        apkUrl: url,
        message: message,
      );
      final result = await AppUpdateService(userId: me.id).saveAppInfo(info);
      if (!mounted) return;
      if (!result.ok) {
        showSnack(context, result.message, error: true);
        return;
      }
      try {
        await AppDb.instance.audit(
          me.id,
          me.name,
          'update_app_info',
          'app_info',
          detail: 'latest=$latest min=$min',
        );
      } catch (_) {
        // Audit lokal gagal — penyimpanan versi sudah berhasil.
      }
      // Perbarui info di HP ini juga supaya spanduk langsung tampil.
      await context.read<AppState>().checkForUpdate();
      if (mounted) {
        showSnack(context, result.message);
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user;
    if (user == null || !user.isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Versi Aplikasi')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Hanya Super Admin yang bisa mengatur versi aplikasi.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Versi Aplikasi')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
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
                          const Text('Versi di server',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          Text(
                            _hasServerInfo
                                ? 'Info versi saat ini sudah dimuat dari Supabase. Ubah lalu Simpan — semua HP anggota akan diberitahu saat membuka aplikasi / sinkron.'
                                : 'Belum ada info versi di server (tabel app_info belum ada atau belum diisi). Jalankan migrasi section 24 di SQL Editor Supabase dulu, lalu isi form ini.',
                            style: const TextStyle(
                                fontSize: 14, color: AppColors.muted),
                          ),
                          const SizedBox(height: 6),
                          Text('Versi terpasang di HP ini: v$kAppVersion',
                              style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text('Versi terbaru',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _latest,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                        hintText: 'Contoh: 1.3.6'),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                      'HP dengan versi di bawah ini akan melihat spanduk + notifikasi update.',
                      style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  const SizedBox(height: 12),
                  const Text('Versi minimum (wajib update)',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _min,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                        hintText: 'Contoh: 1.3.5'),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                      'HP dengan versi di bawah ini TIDAK BISA memakai aplikasi sampai update (untuk perubahan yang merusak kompatibilitas sinkron). Samakan dengan versi terbaru bila update tidak wajib.',
                      style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  const SizedBox(height: 12),
                  const Text('Tautan unduh APK',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _url,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                        hintText:
                            'https://github.com/takterbatas/yayasan-finance-android/releases/download/v1.3.9/DaFin-v1.3.9.apk'),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: _fillGithubReleaseUrl,
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48)),
                      icon: const Icon(Icons.link, size: 18),
                      label: const Text('Pakai tautan GitHub Release'),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                      'Disarankan GitHub Release: ketuk tombol di atas, tautan terisi otomatis dari Versi terbaru (workflow menerbitkan APK ke Release tiap build hijau). Google Drive tetap didukung — tautan berbagi bentuk /file/d/.../view diubah otomatis menjadi tautan unduh langsung saat disimpan.',
                      style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  const SizedBox(height: 12),
                  const Text('Pesan (opsional)',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _message,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                        hintText:
                            'Contoh: Ada perbaikan laporan dan pengingat.'),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _saving ? null : _save,
                      style: ElevatedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52)),
                      child: Text(
                          _saving ? 'Menyimpan...' : 'Simpan Versi'),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
