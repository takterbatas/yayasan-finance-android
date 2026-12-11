import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yayasan_finance/data/app_update.dart';

/// Test v1.4.1 — pengunduh update bisa MELANJUTKAN (resume) + rename
/// asset Release ke `DaFin-v<versi>.apk` (diminta user 2026-12-11
/// 08:31 WIB).
///
/// Konteks: tes update ke v1.4.0 gagal berulang — unduhan jalan cepat
/// sampai ~50% lalu koneksi putus sebentar, aplikasi menampilkan
/// "tidak dapat terhubung ke server". Chrome mengunduh file yang sama
/// dalam 15 detik (koneksi HP cepat, ~4 MB/detik) — jadi bukan soal
/// kecepatan, melainkan putus sebentar yang tidak bisa dipulihkan
/// pengunduh lama: tiap "Coba lagi" mengulang dari 0%. v1.4.1 menyimpan
/// file parsial dan melanjutkan dengan header HTTP `Range`.
///
/// Pure Dart + fake HTTP client: tidak ada jaringan nyata.

void main() {
  group('resume unduhan (v1.4.1)', () {
    late Directory tmp;
    // File "APK" palsu 10 byte, diawali PK (lolos pemeriksaan 4 byte).
    const full = <int>[0x50, 0x4B, 0x03, 0x04, 5, 6, 7, 8, 9, 10];
    const firstHalf = <int>[0x50, 0x4B, 0x03, 0x04, 5];
    const secondHalf = <int>[6, 7, 8, 9, 10];

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('yafi_v141_');
    });

    tearDown(() async {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    Stream<List<int>> breakingStream() async* {
      yield firstHalf;
      throw const SocketException('koneksi putus di tengah jalan');
    }

    test('putus di ~50% lalu percobaan kedua mengirim Range + file lengkap',
        () async {
      final target = '${tmp.path}/dafin.apk';
      final dl = AppUpdateDownloader();

      // Percobaan 1: stream putus setelah separuh.
      final breaking = MockClient.streaming((request, _) async =>
          http.StreamedResponse(
            breakingStream(),
            200,
            contentLength: full.length,
            headers: {
              'content-type': 'application/vnd.android.package-archive'
            },
          ));
      await expectLater(
        dl.download(
          url: 'https://example.com/DaFin-v1.4.1.apk',
          targetPath: target,
          onProgress: (_, __) {},
          client: breaking,
        ),
        throwsA(isA<AppUpdateDownloadError>()),
      );
      // Parsial DISIMPAN, bukan dihapus.
      expect(await File(target).readAsBytes(), firstHalf);
      expect(await AppUpdateDownloader.partialBytes(target), firstHalf.length);

      // Percobaan 2: server menjawab 206 dengan sisa byte.
      String? rangeSent;
      final progress = <({int d, int? t})>[];
      final resuming = MockClient.streaming((request, _) async {
        rangeSent = request.headers['Range'] ?? request.headers['range'];
        return http.StreamedResponse(
          Stream.value(secondHalf),
          206,
          contentLength: secondHalf.length,
          headers: {
            'content-type': 'application/vnd.android.package-archive'
          },
        );
      });
      final path = await dl.download(
        url: 'https://example.com/DaFin-v1.4.1.apk',
        targetPath: target,
        onProgress: (d, t) => progress.add((d: d, t: t)),
        client: resuming,
      );
      expect(path, target);
      expect(rangeSent, 'bytes=${firstHalf.length}-');
      expect(await File(target).readAsBytes(), full);
      expect(progress.last.d, full.length);
      expect(progress.last.t, full.length);
    });

    test('server menjawab 200 atas Range → mulai dari 0, tetap lengkap',
        () async {
      final target = '${tmp.path}/dafin.apk';
      await File(target).writeAsBytes(firstHalf);
      String? rangeSent;
      final progress = <({int d, int? t})>[];
      final client = MockClient.streaming((request, _) async {
        rangeSent = request.headers['Range'] ?? request.headers['range'];
        return http.StreamedResponse(
          Stream.value(full),
          200,
          contentLength: full.length,
          headers: {
            'content-type': 'application/vnd.android.package-archive'
          },
        );
      });
      final dl = AppUpdateDownloader();
      final path = await dl.download(
        url: 'https://example.com/DaFin-v1.4.1.apk',
        targetPath: target,
        onProgress: (d, t) => progress.add((d: d, t: t)),
        client: client,
      );
      expect(path, target);
      expect(rangeSent, 'bytes=${firstHalf.length}-');
      // Bukan separuh + penuh (15 byte), melainkan penuh dari 0.
      expect(await File(target).readAsBytes(), full);
      expect(progress.last.d, full.length);
      expect(progress.last.t, full.length);
    });

    test('server menjawab 416 → parsial dibuang, unduh penuh dari 0',
        () async {
      final target = '${tmp.path}/dafin.apk';
      await File(target).writeAsBytes(firstHalf);
      final ranges = <String?>[];
      final client = MockClient.streaming((request, _) async {
        final range =
            request.headers['Range'] ?? request.headers['range'];
        ranges.add(range);
        if (range != null) {
          return http.StreamedResponse(
            Stream.value(<int>[]),
            416,
            contentLength: 0,
          );
        }
        return http.StreamedResponse(
          Stream.value(full),
          200,
          contentLength: full.length,
          headers: {
            'content-type': 'application/vnd.android.package-archive'
          },
        );
      });
      final dl = AppUpdateDownloader();
      final path = await dl.download(
        url: 'https://example.com/DaFin-v1.4.1.apk',
        targetPath: target,
        onProgress: (_, __) {},
        client: client,
      );
      expect(path, target);
      expect(ranges.length, 2);
      expect(ranges[0], 'bytes=${firstHalf.length}-');
      expect(ranges[1], isNull);
      expect(await File(target).readAsBytes(), full);
    });

    test('batal: file parsial tetap tersimpan untuk dilanjutkan', () async {
      final controller = StreamController<List<int>>();
      final client = MockClient.streaming((request, _) async =>
          http.StreamedResponse(
            controller.stream,
            200,
            contentLength: full.length,
            headers: {
              'content-type': 'application/vnd.android.package-archive'
            },
          ));
      final target = '${tmp.path}/dafin.apk';
      final dl = AppUpdateDownloader();
      final fut = dl.download(
        url: 'https://example.com/DaFin-v1.4.1.apk',
        targetPath: target,
        onProgress: (_, __) {},
        client: client,
      );
      controller.add(firstHalf);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      dl.cancel();
      controller.add(secondHalf);
      await expectLater(fut, throwsA(isA<AppUpdateDownloadCancelled>()));
      await controller.close();
      expect(await File(target).readAsBytes(), firstHalf);
    });

    test('partialBytes: 0 bila tidak ada file', () async {
      expect(
          await AppUpdateDownloader.partialBytes(
              '${tmp.path}/tidak-ada.apk'),
          0);
    });
  });

  group('shouldRefreshProgress v1.4.1 — throttle gambar-ulang', () {
    final t0 = DateTime(2026, 12, 11, 8, 38, 0);

    test('di bawah 150ms + belum selesai → jangan gambar ulang', () {
      expect(
          shouldRefreshProgress(
            downloaded: 100,
            total: 1000,
            lastRefresh: t0,
            now: t0.add(const Duration(milliseconds: 149)),
          ),
          isFalse);
    });

    test('tepat 150ms → gambar ulang', () {
      expect(
          shouldRefreshProgress(
            downloaded: 100,
            total: 1000,
            lastRefresh: t0,
            now: t0.add(const Duration(milliseconds: 150)),
          ),
          isTrue);
    });

    test('selesai (d == t) → gambar ulang walau <150ms', () {
      expect(
          shouldRefreshProgress(
            downloaded: 1000,
            total: 1000,
            lastRefresh: t0,
            now: t0.add(const Duration(milliseconds: 1)),
          ),
          isTrue);
    });

    test('total null → hanya aturan waktu', () {
      expect(
          shouldRefreshProgress(
            downloaded: 100,
            total: null,
            lastRefresh: t0,
            now: t0.add(const Duration(milliseconds: 10)),
          ),
          isFalse);
      expect(
          shouldRefreshProgress(
            downloaded: 100,
            total: null,
            lastRefresh: t0,
            now: t0.add(const Duration(milliseconds: 200)),
          ),
          isTrue);
    });
  });

  group('githubReleaseApkUrl v1.4.1 — nama asset DaFin-v', () {
    const base =
        'https://github.com/takterbatas/yayasan-finance-android/releases/download/v1.4.1/DaFin-v1.4.1.apk';

    test('versi polos → DaFin-v1.4.1.apk', () {
      expect(githubReleaseApkUrl('1.4.1'), base);
    });

    test('awalan v + suffix build dibuang', () {
      expect(githubReleaseApkUrl('v1.4.1+30'), base);
      expect(githubReleaseApkUrl('  V1.4.1'), base);
    });

    test('kosong / tidak valid → string kosong', () {
      expect(githubReleaseApkUrl(''), '');
      expect(githubReleaseApkUrl('v1.4.1-beta'), '');
    });
  });
}
