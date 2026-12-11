import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yayasan_finance/data/app_update.dart';
import 'package:yayasan_finance/data/repository.dart';
import 'package:yayasan_finance/models/models.dart';
import 'package:yayasan_finance/providers/app_state.dart';
import 'package:yayasan_finance/screens/app_version_screen.dart';

/// Test v1.3.9 — tautan GitHub Release isi-otomatis di layar Versi
/// Aplikasi (diminta user 2026-12-11 06:43 WIB): unduhan update pindah
/// dari Google Drive ke GitHub Release supaya tidak perlu upload manual
/// ke Drive lagi. Workflow Build APK menerbitkan setiap build hijau ke
/// GitHub Release (tag `v<versi>`, asset `DaFin-v<versi>.apk`); tombol
/// 'Pakai tautan GitHub Release' mengisi kolom tautan dari Versi terbaru.
///
/// Test: helper murni githubReleaseApkUrl (versi polos, awalan 'v',
/// suffix build, spasi, kosong/tidak valid) + tautan GitHub tidak diubah
/// normalizeDownloadUrl + widget test tombol (mengisi kolom, versi
/// kosong → pesan).
///
/// Yang HARUS dicek di HP (di luar jangkauan test ini): Pengaturan →
/// Versi Aplikasi → ketik Versi terbaru → ketuk 'Pakai tautan GitHub
/// Release' → kolom tautan terisi otomatis → Simpan; lalu di HP lain
/// spanduk muncul → ketuk Update → unduhan dari Release berjalan →
/// installer → Install. Tautan Release baru ada setelah satu build
/// berjalan dengan YAML baru (workflow ditempel user 2026-12-11).

const _githubUrl139 =
    'https://github.com/takterbatas/yayasan-finance-android/releases/download/v1.3.9/DaFin-v1.3.9.apk';

void main() {
  group('githubReleaseApkUrl v1.3.9 — helper murni', () {
    test('versi polos → tautan Release asset DaFin-v<versi>.apk', () {
      expect(githubReleaseApkUrl('1.3.9'), _githubUrl139);
    });

    test("awalan 'v'/'V' dibuang", () {
      expect(githubReleaseApkUrl('v1.3.9'), _githubUrl139);
      expect(githubReleaseApkUrl('V1.3.9'), _githubUrl139);
    });

    test("suffix build '+28' dibuang", () {
      expect(githubReleaseApkUrl('1.3.9+28'), _githubUrl139);
      expect(githubReleaseApkUrl('v1.3.9+28'), _githubUrl139);
    });

    test('spasi di sekitar dipangkas', () {
      expect(githubReleaseApkUrl('  1.3.9  '), _githubUrl139);
      expect(githubReleaseApkUrl('  v1.3.9'), _githubUrl139);
    });

    test('versi dua bagian tetap valid', () {
      expect(githubReleaseApkUrl('1.3'),
          'https://github.com/takterbatas/yayasan-finance-android/releases/download/v1.3/DaFin-v1.3.apk');
    });

    test('kosong → string kosong', () {
      expect(githubReleaseApkUrl(''), '');
      expect(githubReleaseApkUrl('   '), '');
      expect(githubReleaseApkUrl('v'), '');
    });

    test('tidak valid → string kosong', () {
      expect(githubReleaseApkUrl('abc'), '');
      expect(githubReleaseApkUrl('1.3.x'), '');
      expect(githubReleaseApkUrl('1.3.9.1'), '');
      expect(githubReleaseApkUrl('1..9'), '');
      expect(githubReleaseApkUrl('v1.3.9-beta'), '');
    });

    test('hasilnya tautan unduh langsung (diterima isDirectDownloadUrl)',
        () {
      expect(isDirectDownloadUrl(githubReleaseApkUrl('1.3.9')), isTrue);
      expect(isDirectDownloadUrl(githubReleaseApkUrl('')), isFalse);
    });

    test('normalizeDownloadUrl membiarkan tautan GitHub Release', () {
      expect(normalizeDownloadUrl(_githubUrl139), _githubUrl139);
    });
  });

  group('Layar Versi Aplikasi v1.3.9 — tombol GitHub Release', () {
    late AppState app;

    setUp(() async {
      // Mock FlutterSecureStorage: tanpa ini _load() layar menggantung
      // (MethodChannel secure storage tidak pernah selesai di test) dan
      // spinner loading tidak pernah hilang — pumpAndSettle timeout.
      // Ini keterbatasan lingkungan test, bukan bug aplikasi: di HP
      // asli secure storage bekerja normal.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (call) async => null,
      );
      SharedPreferences.setMockInitialValues({});
      app = AppState(repo: _V139TestRepo());
      await app.loginAs(_adminUser);
    });

    Future<void> pumpVersionScreen(WidgetTester tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: const MaterialApp(home: AppVersionScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    String urlFieldText(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField).at(2)).controller?.text ?? '';

    testWidgets('ketuk tombol mengisi tautan dari Versi terbaru',
        (tester) async {
      await pumpVersionScreen(tester);
      // Form tampil (bukan layar "Hanya Super Admin").
      expect(find.text('Versi terbaru'), findsOneWidget);
      expect(find.text('Pakai tautan GitHub Release'), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(0), '1.3.9');
      // Tombol ada di bawah lipatan form (SingleChildScrollView) —
      // tanpa ensureVisible ketukan meleset.
      await tester.ensureVisible(find.text('Pakai tautan GitHub Release'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pakai tautan GitHub Release'));
      await tester.pump();

      expect(urlFieldText(tester), _githubUrl139);
    });

    testWidgets('Versi terbaru kosong → pesan isi dulu, tautan tetap kosong',
        (tester) async {
      await pumpVersionScreen(tester);

      await tester.ensureVisible(find.text('Pakai tautan GitHub Release'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pakai tautan GitHub Release'));
      await tester.pump();

      expect(find.text('Isi Versi terbaru dulu (contoh: 1.3.9).'),
          findsOneWidget);
      expect(urlFieldText(tester), '');
    });
  });
}

const _adminUser = AppUser(
  id: 'u-admin',
  name: 'Administrator',
  email: 'admin@yafi.local',
  username: 'admin',
  role: 'super_admin',
);

/// Repo palsu minimal: hanya loginAudit yang dipakai loginAs().
class _V139TestRepo implements FinanceRepository {
  @override
  Future<void> loginAudit(AppUser u) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
