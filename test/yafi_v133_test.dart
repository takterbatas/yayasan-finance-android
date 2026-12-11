import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yayasan_finance/data/database.dart';
import 'package:yayasan_finance/data/profile_photo.dart';
import 'package:yayasan_finance/models/models.dart';
import 'package:yayasan_finance/widgets/common.dart';

/// Test v1.3.3 — Foto profil pengguna (diminta user 2026-12-10 17:26 WIB:
/// Siti Masruha / Bendahara ingin fotonya tampil, bukan inisial "SM").
///
/// BATASAN LINGKUNGAN (seperti test sebelumnya): test di repo ini pure
/// Dart — TANPA sqflite (`sqflite_common_ffi` bukan dependensi proyek),
/// jadi database SQLite tidak bisa dibuka di `flutter test`. Yang DIUJI di
/// sini adalah logika MURNI yang dipakai fitur ini:
/// (a) inisial nama, (b) path foto yang masih bisa dipakai (file ada /
///     hilang / null), (c) nama file foto per pengguna + ekstensi,
/// (d) SQL + keputusan migrasi DB v7→v8 (kolom users.photo_path),
/// (e) AppUser membawa photoPath, (f) widget UserAvatar: foto bila ada,
///     inisial bila tidak.
/// Yang TIDAK bisa diuji di sini (perlu perangkat): buka database v7
/// lalu upgrade ke v8 (kolom muncul, data lama utuh), pilih foto dari
/// galeri sistem, simpan file ke dokumen aplikasi, dan tampilan foto di
/// layar kunci/drawer/Profil Saya di HP nyata — itu dicek koordinator
/// lewat `flutter analyze` + pengujian manual di HP (lihat
/// IMPLEMENTATION_STATUS.md).

void main() {
  group('initialsFor — inisial nama (fallback bila tidak ada foto)', () {
    test('dua kata → dua huruf pertama', () {
      expect(initialsFor('Siti Masruha'), 'SM');
    });
    test('satu kata → satu huruf', () {
      expect(initialsFor('Ahmad'), 'A');
    });
    test('nama kosong / spasi saja → Y', () {
      expect(initialsFor(''), 'Y');
      expect(initialsFor('   '), 'Y');
    });
    test('spasi ganda & huruf kecil tetap benar', () {
      expect(initialsFor('  siti   masruha  '), 'SM');
    });
  });

  group('usablePhotoPath — foto dipakai hanya bila filenya masih ada', () {
    test('null / kosong → null (tampil inisial)', () {
      expect(usablePhotoPath(null), isNull);
      expect(usablePhotoPath(''), isNull);
      expect(usablePhotoPath('   '), isNull);
    });

    test('path yang filenya sudah hilang → null (kembali ke inisial)', () {
      expect(usablePhotoPath('/tidak/ada/foto.jpg'), isNull);
    });

    test('path yang filenya ada → path itu sendiri', () {
      final dir = Directory.systemTemp.createTempSync('yafi_v133_');
      try {
        final file = File('${dir.path}/avatar.jpg')..writeAsBytesSync([1, 2, 3]);
        expect(usablePhotoPath(file.path), file.path);
        file.deleteSync();
        expect(usablePhotoPath(file.path), isNull);
      } finally {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      }
    });
  });

  group('profilePhotoFileName — satu file per pengguna', () {
    test('userId + ekstensi diizinkan dipakai apa adanya', () {
      expect(profilePhotoFileName('u-siti', 'png'), 'u-siti.png');
      expect(profilePhotoFileName('u-bendahara', 'webp'), 'u-bendahara.webp');
    });
    test('ekstensi dilowercase; yang tidak diizinkan jadi jpg', () {
      expect(profilePhotoFileName('u-siti', 'PNG'), 'u-siti.png');
      expect(profilePhotoFileName('u-siti', 'gif'), 'u-siti.jpg');
    });
    test('userId dibersihkan ke karakter aman nama file', () {
      expect(profilePhotoFileName('U Siti!', 'jpg'), 'usiti.jpg');
      expect(profilePhotoFileName('', 'jpg'), 'user.jpg');
    });
  });

  group('extensionOf — ekstensi dari path file', () {
    test('jpg/png/webp/jpeg dipertahankan (lowercase)', () {
      expect(extensionOf('foto.PNG'), 'png');
      expect(extensionOf('foto.jpeg'), 'jpeg');
      expect(extensionOf('foto.webp'), 'webp');
    });
    test('tanpa ekstensi / ekstensi lain → jpg', () {
      expect(extensionOf('foto'), 'jpg');
      expect(extensionOf('foto.gif'), 'jpg');
    });
  });

  group('migrasi DB v7→v8 — kolom users.photo_path', () {
    test('SQL migrasi menambah kolom photo_path (nullable, default NULL)', () {
      expect(photoPathMigrationSql,
          'ALTER TABLE users ADD COLUMN photo_path TEXT');
    });
    test('hasColumn membaca hasil PRAGMA table_info(users)', () {
      final cols = [
        {'name': 'id'},
        {'name': 'name'},
        {'name': 'auth_status'},
      ];
      expect(hasColumn(cols, 'photo_path'), isFalse);
      expect(hasColumn([...cols, {'name': 'photo_path'}], 'photo_path'), isTrue);
      expect(hasColumn(cols, 'auth_status'), isTrue);
    });
  });

  group('AppUser.photoPath — model membawa path foto', () {
    test('default null (belum ada foto)', () {
      const u = AppUser(
        id: 'u-siti',
        name: 'Siti Masruha',
        email: 'siti@yayasan.example',
        username: 'siti',
        role: 'bendahara',
      );
      expect(u.photoPath, isNull);
    });
    test('nilai tersimpan & terbaca', () {
      const u = AppUser(
        id: 'u-siti',
        name: 'Siti Masruha',
        email: 'siti@yayasan.example',
        username: 'siti',
        role: 'bendahara',
        photoPath: '/docs/profile_photos/u-siti.jpg',
      );
      expect(u.photoPath, '/docs/profile_photos/u-siti.jpg');
    });
  });

  group('Saldo per Unit — urut menurun + bar/persen (v1.3.3)', () {
    UnitBalance row(String unit, int balance) =>
        (unit: unit, income: 0, expense: 0, balance: balance);

    test('urut terbesar → terkecil, saldo 0 ke bawah', () {
      final sorted = sortUnitsByBalanceDesc([
        row('MADIN', 0),
        row('Pondok Pesantren Putra', 6892000),
        row('MTs Al-Ihsan', 0),
        row('Pondok Pesantren Putri', 2850000),
      ]);
      expect(
        sorted.map((u) => u.unit).toList(),
        ['Pondok Pesantren Putra', 'Pondok Pesantren Putri', 'MADIN', 'MTs Al-Ihsan'],
      );
      expect(sorted.map((u) => u.balance).toList(), [6892000, 2850000, 0, 0]);
    });

    test('daftar asal tidak diubah (salinan baru)', () {
      final units = [row('A', 100), row('B', 500)];
      final sorted = sortUnitsByBalanceDesc(units);
      expect(sorted.first.unit, 'B');
      expect(units.first.unit, 'A');
    });

    test('saldo negatif paling bawah', () {
      final sorted = sortUnitsByBalanceDesc([row('A', -50000), row('B', 0), row('C', 1000)]);
      expect(sorted.map((u) => u.unit).toList(), ['C', 'B', 'A']);
    });

    test('unitShare — pangsa terhadap Saldo Global', () {
      // Data user: Putra 6.892.000 & Putri 2.850.000 dari Global 9.742.000.
      expect(unitShare(6892000, 9742000), closeTo(0.7075, 0.0001));
      expect(unitShare(2850000, 9742000), closeTo(0.2925, 0.0001));
      expect(unitShare(9742000, 9742000), 1.0);
      expect(unitShare(0, 9742000), 0.0);
    });

    test('unitShare — kasus tepi: global 0/negatif & saldo negatif → 0', () {
      expect(unitShare(5000, 0), 0.0);
      expect(unitShare(5000, -1000), 0.0);
      expect(unitShare(-50000, 9742000), 0.0);
      expect(unitShare(0, 0), 0.0);
    });

    test('unitShare — dijepit maks 1.0 bila satu unit melebihi global', () {
      // Putra 10 jt, Putri -2 jt → global 8 jt; pangsa Putra 1,25 → 1,0.
      expect(unitShare(10000000, 8000000), 1.0);
    });

    test('formatSharePercent — koma desimal Indonesia, 1 angka desimal', () {
      expect(formatSharePercent(0.70747), '70,7%');
      expect(formatSharePercent(0.29253), '29,3%');
      expect(formatSharePercent(0.0), '0,0%');
      expect(formatSharePercent(1.0), '100,0%');
    });

    test('bar selaras persen: pangsa Putra + Putri ≈ 100%', () {
      final putra = unitShare(6892000, 9742000);
      final putri = unitShare(2850000, 9742000);
      expect(putra + putri, closeTo(1.0, 0.0001));
      expect(formatSharePercent(putra), '70,7%');
      expect(formatSharePercent(putri), '29,3%');
    });
  });

  group('UserAvatar — foto bila ada, inisial bila tidak', () {
    // PNG 1x1 transparan (valid, bisa di-decode FileImage).
    const png1x1Base64 =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

    testWidgets('tanpa foto → inisial nama', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: UserAvatar(name: 'Siti Masruha', radius: 28)),
        ),
      );
      expect(find.text('SM'), findsOneWidget);
      final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
      expect(avatar.backgroundImage, isNull);
    });

    testWidgets('foto ada → FileImage dipakai', (tester) async {
      final dir = Directory.systemTemp.createTempSync('yafi_v133_avatar_');
      try {
        final file = File('${dir.path}/u-siti.jpg')
          ..writeAsBytesSync(base64Decode(png1x1Base64));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: UserAvatar(name: 'Siti Masruha', photoPath: file.path, radius: 28),
            ),
          ),
        );
        final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
        expect(avatar.backgroundImage, isA<FileImage>());
        expect(find.text('SM'), findsNothing);
      } finally {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      }
    });

    testWidgets('path foto menunjuk file yang sudah hilang → inisial', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: UserAvatar(name: 'Siti Masruha', photoPath: '/tidak/ada/foto.jpg', radius: 28),
          ),
        ),
      );
      expect(find.text('SM'), findsOneWidget);
    });
  });
}
