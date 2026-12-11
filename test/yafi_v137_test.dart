import 'package:flutter_test/flutter_test.dart';

import 'package:yayasan_finance/data/app_update.dart';

/// v1.3.7 — perbaikan tautan unduh Drive.
///
/// Latar: bentuk lama `uc?export=download` TERBUKTI dibalas Google Drive
/// dengan halaman HTML peringatan virus-scan untuk file APK (dicek langsung
/// dengan curl 2026-12-11: `uc?export=download` maupun
/// `uc?export=download&confirm=t` sama-sama mengembalikan `text/html`;
/// hanya `drive.usercontent.google.com/download?id=...&export=download&confirm=t`
/// yang mengembalikan biner APK `application/octet-stream`). Karena itu
/// normalisasi sekarang menghasilkan bentuk usercontent.
void main() {
  group('v1.3.7 — normalisasi tautan Drive ke usercontent', () {
    const usercontentAbc =
        'https://drive.usercontent.google.com/download?id=abc123&export=download&confirm=t';
    const usercontentXyz =
        'https://drive.usercontent.google.com/download?id=xyz789&export=download&confirm=t';

    test('tautan berbagi /view?usp=drivesdk (dari aplikasi Drive) → usercontent',
        () {
      expect(
          normalizeDownloadUrl(
              'https://drive.google.com/file/d/abc123/view?usp=drivesdk'),
          usercontentAbc);
    });

    test('tautan berbagi /view?usp=sharing → usercontent', () {
      expect(
          normalizeDownloadUrl(
              'https://drive.google.com/file/d/abc123/view?usp=sharing'),
          usercontentAbc);
    });

    test('tautan berbagi /view tanpa query → usercontent', () {
      expect(
          normalizeDownloadUrl(
              'https://drive.google.com/file/d/abc123/view'),
          usercontentAbc);
    });

    test('tautan open?id= → usercontent', () {
      expect(
          normalizeDownloadUrl('https://drive.google.com/open?id=xyz789'),
          usercontentXyz);
    });

    test('tautan uc lama → usercontent (tautan tersimpan v1.3.6 ikut diperbaiki)',
        () {
      expect(
          normalizeDownloadUrl(
              'https://drive.google.com/uc?export=download&id=abc123'),
          usercontentAbc);
    });

    test('tautan usercontent sudah benar → tidak berubah (idempotent)', () {
      expect(normalizeDownloadUrl(usercontentAbc), usercontentAbc);
    });

    test('tautan usercontent tanpa confirm=t → ditambah confirm=t', () {
      expect(
          normalizeDownloadUrl(
              'https://drive.usercontent.google.com/download?id=abc123&export=download'),
          usercontentAbc);
    });

    test('tautan .apk / GitHub Release tidak berubah', () {
      expect(normalizeDownloadUrl('https://example.com/app.apk'),
          'https://example.com/app.apk');
      expect(
          normalizeDownloadUrl(
              'https://github.com/takterbatas/repo/releases/download/v1.3.7/app.apk'),
          'https://github.com/takterbatas/repo/releases/download/v1.3.7/app.apk');
    });
  });

  group('v1.3.7 — deteksi tautan unduh langsung', () {
    test('usercontent diterima sebagai tautan langsung', () {
      expect(
          isDirectDownloadUrl(
              'https://drive.usercontent.google.com/download?id=abc123&export=download&confirm=t'),
          isTrue);
    });

    test('tautan uc lama tetap diterima (normalisasi mengubahnya sebelum unduh)',
        () {
      expect(
          isDirectDownloadUrl(
              'https://drive.google.com/uc?export=download&id=abc123'),
          isTrue);
    });

    test('halaman view Drive mentah ditolak', () {
      expect(
          isDirectDownloadUrl(
              'https://drive.google.com/file/d/abc123/view?usp=drivesdk'),
          isFalse);
      expect(
          isDirectDownloadUrl('https://drive.google.com/file/d/abc123/view'),
          isFalse);
    });
  });
}
