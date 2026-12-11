import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yayasan_finance/data/app_update.dart';
import 'package:yayasan_finance/data/local_notifications.dart';
import 'package:yayasan_finance/data/supabase_config.dart';
import 'package:yayasan_finance/screens/app_update_screen.dart';

/// Test v1.3.6 — notifikasi update aplikasi (diminta user 2026-12-11
/// 04:31 WIB + koreksi 04:32 WIB: update DI DALAM aplikasi, tanpa buka
/// browser; unduh APK → verifikasi sidik jari → installer sistem).
///
/// Pure Dart + fake HTTP client + fake MethodChannel: tidak ada jaringan
/// nyata, tidak ada instalasi nyata. Instalasi nyata TIDAK BISA diuji di
/// sandbox/emulator — menunggu HP user.

/// Konfigurasi PALSU untuk test — URL + key harus LOLOS validasi
/// [SupabaseConfig] (https + host .supabase.co + tanpa fragmen
/// placeholder seperti "example"/"xxx"/"your-"), tapi TIDAK PERNAH
/// menyentuh proyek nyata (semua request ditangkap MockClient).
const _fakeConfig = SupabaseConfig(
  url: 'https://abcdefghijklmnopqrst.supabase.co',
  anonKey: 'abcdefghij1234567890abcdefghij',
);

Map<String, Object?> _row({
  String latest = '1.3.6',
  String min = '1.3.5',
  String url = 'https://drive.google.com/uc?export=download&id=abc123',
  String message = 'Ada perbaikan.',
}) =>
    {
      'id': 'dafin',
      'latest_version': latest,
      'min_version': min,
      'apk_url': url,
      'message': message,
      'updated_at': '2026-12-11T00:00:00Z',
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocalNotifications.resetForTest();
    AppUpdateInstaller.resetForTest();
  });

  group('perbandingan versi', () {
    test('sama persis dan +build diabaikan', () {
      expect(compareVersion('1.3.6', '1.3.6'), 0);
      expect(compareVersion('1.3.6+25', '1.3.6'), 0);
      expect(compareVersion('1.3.6', '1.3.6+25'), 0);
      expect(compareVersion('1.3.6+24', '1.3.6+25'), 0);
    });

    test('lebih baru / lebih lama (numerik, bukan leksikal)', () {
      expect(compareVersion('1.3.6', '1.3.5'), 1);
      expect(compareVersion('1.3.5', '1.3.6'), -1);
      expect(compareVersion('1.3.10', '1.3.9'), 1);
      expect(compareVersion('1.10.0', '1.9.0'), 1);
      expect(compareVersion('2.0.0', '1.9.9'), 1);
    });

    test('bagian yang hilang dianggap 0; bukan angka jadi 0', () {
      expect(compareVersion('1.3', '1.3.0'), 0);
      expect(compareVersion('1', '1.0.0'), 0);
      expect(compareVersion('x.y.z', '0.0.0'), 0);
      expect(compareVersion('', '0.0.0'), 0);
    });

    test('teks versi valid untuk form admin', () {
      expect(isValidVersionText('1.3.6'), isTrue);
      expect(isValidVersionText('1.3'), isTrue);
      expect(isValidVersionText('1'), isFalse);
      expect(isValidVersionText('1.3.6.1'), isFalse);
      expect(isValidVersionText('a.b.c'), isFalse);
      expect(isValidVersionText(''), isFalse);
      expect(isValidVersionText('1.3.6+25'), isTrue);
    });
  });

  group('status pembaruan', () {
    test('tidak ada info → none', () {
      expect(
          updateStatusFor(installedVersion: '1.3.5', info: null),
          AppUpdateStatus.none);
    });

    test('sama / lebih baru → none', () {
      expect(
          updateStatusFor(
              installedVersion: '1.3.6',
              info: AppUpdateInfo.fromJson(_row())),
          AppUpdateStatus.none);
      expect(
          updateStatusFor(
              installedVersion: '1.3.7',
              info: AppUpdateInfo.fromJson(_row())),
          AppUpdateStatus.none);
    });

    test('di bawah latest tapi di atas min → available (opsional)', () {
      expect(
          updateStatusFor(
              installedVersion: '1.3.5',
              info: AppUpdateInfo.fromJson(_row())),
          AppUpdateStatus.available);
    });

    test('di bawah min → mandatory (blokir wajib)', () {
      expect(
          updateStatusFor(
              installedVersion: '1.3.5',
              info: AppUpdateInfo.fromJson(
                  _row(latest: '1.3.7', min: '1.3.6'))),
          AppUpdateStatus.mandatory);
      expect(
          updateStatusFor(
              installedVersion: '1.3.4',
              info: AppUpdateInfo.fromJson(_row())),
          AppUpdateStatus.mandatory);
    });

    test('versi tidak valid di info → none', () {
      expect(
          updateStatusFor(
              installedVersion: '1.3.5',
              info: AppUpdateInfo.fromJson(
                  _row(latest: '', min: ''))),
          AppUpdateStatus.none);
    });
  });

  group('notifikasi sekali per versi + peran admin', () {
    test('belum pernah dinotifikasi → kirim; sudah → diam', () {
      expect(
          shouldNotifyForVersion(
              latestVersion: '1.3.6', lastNotifiedVersion: null),
          isTrue);
      expect(
          shouldNotifyForVersion(
              latestVersion: '1.3.6', lastNotifiedVersion: '1.3.5'),
          isTrue);
      expect(
          shouldNotifyForVersion(
              latestVersion: '1.3.6', lastNotifiedVersion: '1.3.6'),
          isFalse);
    });

    test('hanya Super Admin yang mengatur versi aplikasi', () {
      expect(canManageAppVersion('super_admin'), isTrue);
      expect(canManageAppVersion('bendahara'), isFalse);
      expect(canManageAppVersion('ketua'), isFalse);
      expect(canManageAppVersion('auditor'), isFalse);
      expect(canManageAppVersion('unit_admin'), isFalse);
    });

    test('isi notifikasi update: judul versi + rute Beranda', () {
      final c = appUpdateNotificationContent(
          latestVersion: '1.3.6', message: 'Ada perbaikan laporan.');
      expect(c.title, 'Versi baru DaFin 1.3.6 tersedia');
      expect(c.body, 'Ada perbaikan laporan.');
      expect(c.payload, '/home');
      final noMsg =
          appUpdateNotificationContent(latestVersion: '1.3.7');
      expect(noMsg.body, contains('1.3.7'));
    });
  });

  group('tautan unduh', () {
    test('tautan berbagi Drive diubah jadi unduh langsung', () {
      expect(
          normalizeDownloadUrl(
              'https://drive.google.com/file/d/abc123/view?usp=sharing'),
          'https://drive.usercontent.google.com/download?id=abc123&export=download&confirm=t');
      expect(
          normalizeDownloadUrl(
              'https://drive.google.com/open?id=xyz789'),
          'https://drive.usercontent.google.com/download?id=xyz789&export=download&confirm=t');
      expect(
          normalizeDownloadUrl(
              'https://drive.google.com/uc?export=download&id=abc123'),
          'https://drive.usercontent.google.com/download?id=abc123&export=download&confirm=t');
      expect(
          normalizeDownloadUrl('https://example.com/app.apk'),
          'https://example.com/app.apk');
    });

    test('deteksi tautan unduh langsung vs halaman web', () {
      expect(
          isDirectDownloadUrl(
              'https://drive.google.com/uc?export=download&id=abc'),
          isTrue);
      expect(isDirectDownloadUrl('https://example.com/dafin.apk'),
          isTrue);
      expect(
          isDirectDownloadUrl(
              'https://github.com/takterbatas/repo/releases/download/v1.3.6/app.apk'),
          isTrue);
      expect(
          isDirectDownloadUrl(
              'https://objects.githubusercontent.com/abc/app.apk'),
          isTrue);
      expect(
          isDirectDownloadUrl(
              'https://drive.google.com/file/d/abc/view'),
          isFalse);
      expect(
          isDirectDownloadUrl(
              'https://github.com/takterbatas/repo/releases'),
          isFalse);
      expect(isDirectDownloadUrl('https://example.com/halaman'), isFalse);
      expect(isDirectDownloadUrl(''), isFalse);
    });

    test('format ukuran unduhan', () {
      expect(formatBytes(512), '1 KB');
      expect(formatBytes(1536), '2 KB');
      expect(formatBytes(29 * 1024 * 1024), '29.0 MB');
    });
  });

  group('cek versi Supabase (gagal lunak)', () {
    test('200 + baris → info terurai', () async {
      final seen = <http.BaseRequest>[];
      final client = MockClient((request) async {
        seen.add(request);
        return http.Response(jsonEncode([_row()]), 200);
      });
      final svc = AppUpdateService(
        client: client,
        config: _fakeConfig,
        jwtProvider: () async => 'fake-jwt',
      );
      final info = await svc.fetchLatest();
      expect(info, isNotNull);
      expect(info!.latestVersion, '1.3.6');
      expect(info.minVersion, '1.3.5');
      expect(info.apkUrl, contains('uc?export=download'));
      expect(info.message, 'Ada perbaikan.');
      expect(seen, hasLength(1));
      expect(seen.first.url.path, '/rest/v1/app_info');
      expect(seen.first.url.queryParameters['id'], 'eq.dafin');
      expect(seen.first.headers['Authorization'], 'Bearer fake-jwt');
    });

    test('404 (tabel belum ada) → null, tanpa throw', () async {
      final client = MockClient(
          (request) async => http.Response('not found', 404));
      final svc = AppUpdateService(
        client: client,
        config: _fakeConfig,
        jwtProvider: () async => 'fake-jwt',
      );
      expect(await svc.fetchLatest(), isNull);
    });

    test('401 (RLS / sesi tidak berlaku) → null', () async {
      final client = MockClient(
          (request) async => http.Response('unauthorized', 401));
      final svc = AppUpdateService(
        client: client,
        config: _fakeConfig,
        jwtProvider: () async => 'fake-jwt',
      );
      expect(await svc.fetchLatest(), isNull);
    });

    test('jawaban kosong / bukan daftar → null', () async {
      final empty = MockClient(
          (request) async => http.Response('[]', 200));
      expect(
          await AppUpdateService(
            client: empty,
            config: _fakeConfig,
            jwtProvider: () async => 'fake-jwt',
          ).fetchLatest(),
          isNull);
      final notList = MockClient(
          (request) async => http.Response('{"a":1}', 200));
      expect(
          await AppUpdateService(
            client: notList,
            config: _fakeConfig,
            jwtProvider: () async => 'fake-jwt',
          ).fetchLatest(),
          isNull);
    });

    test('tanpa JWT → null TANPA request jaringan', () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        return http.Response('[]', 200);
      });
      final svc = AppUpdateService(
        client: client,
        config: _fakeConfig,
        jwtProvider: () async => null,
      );
      expect(await svc.fetchLatest(), isNull);
      expect(calls, 0);
    });

    test('network error → null, tanpa throw', () async {
      final client = MockClient(
          (request) async => throw const SocketException('offline'));
      final svc = AppUpdateService(
        client: client,
        config: _fakeConfig,
        jwtProvider: () async => 'fake-jwt',
      );
      expect(await svc.fetchLatest(), isNull);
    });
  });

  group('simpan info versi (admin)', () {
    test('200 → ok; upsert ke app_info dengan Prefer merge-duplicates',
        () async {
      http.BaseRequest? seen;
      String? body;
      final client = MockClient((request) async {
        seen = request;
        // MockClient sudah memfinalisasi request-nya sendiri (bodyBytes
        // sudah terisi) — JANGAN panggil request.finalize() lagi.
        body = request.body;
        return http.Response('', 200);
      });
      final svc = AppUpdateService(
        client: client,
        config: _fakeConfig,
        jwtProvider: () async => 'fake-jwt',
      );
      final result = await svc.saveAppInfo(AppUpdateInfo.fromJson(_row()));
      expect(result.ok, isTrue);
      expect(seen!.method, 'POST');
      expect(seen!.url.path, '/rest/v1/app_info');
      expect(seen!.url.queryParameters['on_conflict'], 'id');
      expect(seen!.headers['Prefer'], contains('merge-duplicates'));
      final decoded = jsonDecode(body!) as List;
      expect(decoded.first['id'], 'dafin');
      expect(decoded.first['latest_version'], '1.3.6');
    });

    test('404 → gagal dengan pesan migrasi section 24', () async {
      final client = MockClient(
          (request) async => http.Response('not found', 404));
      final svc = AppUpdateService(
        client: client,
        config: _fakeConfig,
        jwtProvider: () async => 'fake-jwt',
      );
      final result = await svc.saveAppInfo(AppUpdateInfo.fromJson(_row()));
      expect(result.ok, isFalse);
      expect(result.message, contains('section 24'));
    });

    test('tanpa JWT → gagal tanpa request', () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        return http.Response('', 200);
      });
      final svc = AppUpdateService(
        client: client,
        config: _fakeConfig,
        jwtProvider: () async => null,
      );
      final result = await svc.saveAppInfo(AppUpdateInfo.fromJson(_row()));
      expect(result.ok, isFalse);
      expect(calls, 0);
    });
  });

  group('pengunduh APK', () {
    late Directory tmp;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('yafi_v136_');
    });

    tearDown(() async {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    test('sukses: file tersimpan + progress dilaporkan', () async {
      final bytes = <int>[0x50, 0x4B, 0x03, 0x04, 1, 2, 3, 4, 5, 6];
      final client = MockClient.streaming((request, _) async => http.StreamedResponse(
            Stream.value(bytes),
            200,
            contentLength: bytes.length,
            headers: {
              'content-type': 'application/vnd.android.package-archive'
            },
          ));
      final target = '${tmp.path}/dafin.apk';
      final progress = <({int d, int? t})>[];
      final dl = AppUpdateDownloader();
      final path = await dl.download(
        url: 'https://example.com/dafin.apk',
        targetPath: target,
        onProgress: (d, t) => progress.add((d: d, t: t)),
        client: client,
      );
      expect(path, target);
      expect(await File(target).exists(), isTrue);
      expect(progress, isNotEmpty);
      expect(progress.last.d, bytes.length);
      expect(progress.last.t, bytes.length);
    });

    test('HTTP 500 → AppUpdateDownloadError', () async {
      final client = MockClient(
          (request) async => http.Response('error', 500));
      final dl = AppUpdateDownloader();
      await expectLater(
        dl.download(
          url: 'https://example.com/dafin.apk',
          targetPath: '${tmp.path}/dafin.apk',
          onProgress: (_, __) {},
          client: client,
        ),
        throwsA(isA<AppUpdateDownloadError>()),
      );
    });

    test('Content-Type HTML → ditolak sebagai halaman web', () async {
      final client = MockClient.streaming((request, _) async => http.StreamedResponse(
            Stream.value(utf8.encode('<html></html>')),
            200,
            contentLength: 13,
            headers: {'content-type': 'text/html; charset=utf-8'},
          ));
      final dl = AppUpdateDownloader();
      await expectLater(
        dl.download(
          url: 'https://example.com/halaman',
          targetPath: '${tmp.path}/dafin.apk',
          onProgress: (_, __) {},
          client: client,
        ),
        throwsA(isA<AppUpdateDownloadError>()),
      );
    });

    test('isi bukan APK (bukan PK) → ditolak + file dihapus', () async {
      final client = MockClient.streaming((request, _) async => http.StreamedResponse(
            Stream.value([1, 2, 3, 4, 5, 6, 7, 8]),
            200,
            contentLength: 8,
            headers: {'content-type': 'application/octet-stream'},
          ));
      final target = '${tmp.path}/dafin.apk';
      final dl = AppUpdateDownloader();
      await expectLater(
        dl.download(
          url: 'https://example.com/dafin.apk',
          targetPath: target,
          onProgress: (_, __) {},
          client: client,
        ),
        throwsA(isA<AppUpdateDownloadError>()),
      );
      expect(await File(target).exists(), isFalse);
    });

    test('batal: unduhan yang dibatalkan melempar Cancelled', () async {
      final controller = StreamController<List<int>>();
      final client = MockClient.streaming((request, _) async => http.StreamedResponse(
            controller.stream,
            200,
            contentLength: 100,
            headers: {
              'content-type': 'application/vnd.android.package-archive'
            },
          ));
      final target = '${tmp.path}/dafin.apk';
      final dl = AppUpdateDownloader();
      final fut = dl.download(
        url: 'https://example.com/dafin.apk',
        targetPath: target,
        onProgress: (_, __) {},
        client: client,
      );
      controller.add([0x50, 0x4B, 0x03, 0x04, 1, 2, 3]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      dl.cancel();
      controller.add([9, 9, 9]);
      await expectLater(fut, throwsA(isA<AppUpdateDownloadCancelled>()));
      await controller.close();
    });
  });

  group('installer native (fake channel)', () {
    test('canInstallUnknownApps mengikuti jawaban channel', () async {
      AppUpdateInstaller.testHandler = (method, args) async {
        if (method == 'canInstallUnknownApps') return true;
        return 'error:unknown';
      };
      expect(await AppUpdateInstaller.canInstallUnknownApps(), isTrue);
      AppUpdateInstaller.testHandler = (method, args) async => false;
      expect(await AppUpdateInstaller.canInstallUnknownApps(), isFalse);
    });

    test('verifyAndInstall: ok / mismatch / error dipetakan', () async {
      AppUpdateInstaller.testHandler = (method, args) async => 'ok';
      var out = await AppUpdateInstaller.verifyAndInstall('/tmp/x.apk');
      expect(out.result, InstallLaunchResult.ok);

      AppUpdateInstaller.testHandler =
          (method, args) async => 'mismatch:AA:BB:CC';
      out = await AppUpdateInstaller.verifyAndInstall('/tmp/x.apk');
      expect(out.result, InstallLaunchResult.fingerprintMismatch);
      expect(out.detail, 'AA:BB:CC');

      AppUpdateInstaller.testHandler =
          (method, args) async => 'error:File bukan APK yang valid';
      out = await AppUpdateInstaller.verifyAndInstall('/tmp/x.apk');
      expect(out.result, InstallLaunchResult.error);
      expect(out.detail, contains('bukan APK'));
    });

    test('channel melempar → hasil error, tanpa throw', () async {
      AppUpdateInstaller.testHandler =
          (method, args) async => throw StateError('rusak');
      final out = await AppUpdateInstaller.verifyAndInstall('/tmp/x.apk');
      expect(out.result, InstallLaunchResult.error);
    });
  });

  group('widget spanduk update', () {
    testWidgets('menampilkan versi + tombol Update memanggil callback',
        (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppUpdateBanner(
              info: AppUpdateInfo.fromJson(_row()),
              onUpdate: () => tapped = true,
            ),
          ),
        ),
      );
      expect(find.text('Versi baru DaFin v1.3.6 tersedia'), findsOneWidget);
      expect(find.text('Ada perbaikan.'), findsOneWidget);
      await tester.tap(find.text('Update'));
      expect(tapped, isTrue);
    });
  });
}
