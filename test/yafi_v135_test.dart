import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yayasan_finance/data/repository.dart';
import 'package:yayasan_finance/models/models.dart';
import 'package:yayasan_finance/providers/app_state.dart';
import 'package:yayasan_finance/screens/home_screen.dart';
import 'package:yayasan_finance/screens/units_screen.dart';

/// Test v1.3.5 — Beranda ringkas (ide user 2026-12-10 agar lebih efektif
/// dan efisien): section "Saldo per Unit" dihapus dari Beranda; kartu biru
/// "Saldo Saat Ini" (Saldo Global) bisa diketuk → halaman baru
/// "Unit / Lembaga" (daftar unit + bar + % pangsa Global, urut terbesar →
/// terkecil); ketuk unit → Analisis Kategori unit itu (drill-down v1.3.1).
///
/// Test fungsi murni `unitsPageRows` + widget test dengan repo palsu
/// (pola v122/v133). Yang HARUS dicek di HP (di luar jangkauan test ini):
/// Beranda tampil tanpa section Saldo per Unit; ketuk kartu biru membuka
/// halaman Unit/Lembaga; bar + persen tampil rapi; ketuk unit membuka
/// Analisis Kategori unit itu lalu ketuk kategori → Rincian Transaksi.

const _testUser = AppUser(
  id: 'u-sm',
  name: 'Siti Masruha',
  email: 'siti@yafi.local',
  username: 'siti',
  role: 'bendahara',
);

/// Saldo unit dari angka asli user (screenshot Beranda 2026-12-10):
/// Putra Rp 6.892.000, Putri Rp 2.850.000, sisanya Rp 0,
/// Global Rp 9.742.000.
({List<UnitBalance> units, int total, int opening, int global})
    _testBalances() => (
          units: [
            (unit: 'Pondok Pesantren Putra', income: 6892000, expense: 0, balance: 6892000),
            (unit: 'Pondok Pesantren Putri', income: 2850000, expense: 0, balance: 2850000),
            (unit: 'Kesslog', income: 0, expense: 0, balance: 0),
            (unit: 'Litbang', income: 0, expense: 0, balance: 0),
            (unit: 'Kesehatan', income: 0, expense: 0, balance: 0),
            (unit: 'Pembangunan', income: 0, expense: 0, balance: 0),
            (unit: 'Lazisda', income: 0, expense: 0, balance: 0),
            (unit: 'MTs Al-Ihsan', income: 0, expense: 0, balance: 0),
            (unit: 'MA Al-Ihsan', income: 0, expense: 0, balance: 0),
            (unit: 'MADIN', income: 0, expense: 0, balance: 0),
          ],
          total: 9742000,
          opening: 0,
          global: 9742000,
        );

class _UnitsTestRepo implements FinanceRepository {
  @override
  Future<({List<UnitBalance> units, int total, int opening, int global})>
      unitBalances() async =>
          _testBalances();

  @override
  Future<({int income, int expense, int balance})> summary() async =>
      (income: 10000000, expense: 258000, balance: 9742000);

  @override
  Future<List<({String label, int income, int expense})>> monthly(
          int year) async =>
      List.generate(
          12,
          (i) => (
                label: const [
                  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
                  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
                ][i],
                income: 0,
                expense: 0,
              ));

  @override
  Future<List<Tx>> listTransactions(
          {String? filter, String? query, String? unit}) async =>
      [];

  @override
  Future<String> orgName() async => 'Yayasan Darul Fiqhi Abadi';

  @override
  Future<({int receivable, int payable, int dueSoon})> summaryExtra() async =>
      (receivable: 0, payable: 0, dueSoon: 0);

  @override
  Future<void> loginAudit(AppUser u) async {}

  @override
  Future<AppUser?> getUserById(String id) async =>
      id == _testUser.id ? _testUser : null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('unitsPageRows v1.3.5 — baris halaman Unit/Lembaga', () {
    final balances = _testBalances();

    test('urut terbesar → terkecil: Putra, Putri, lalu yang Rp 0', () {
      final rows = unitsPageRows(balances.units, balances.global);
      expect(rows.length, 10);
      expect(rows[0].unit, 'Pondok Pesantren Putra');
      expect(rows[0].balance, 6892000);
      expect(rows[1].unit, 'Pondok Pesantren Putri');
      expect(rows[1].balance, 2850000);
      expect(rows.sublist(2).every((r) => r.balance == 0), isTrue);
    });

    test('pangsa selaras dengan persen v1.3.3: Putra 70,7% / Putri 29,3%', () {
      final rows = unitsPageRows(balances.units, balances.global);
      expect(rows[0].share, closeTo(0.7075, 0.0001));
      expect(formatSharePercent(rows[0].share), '70,7%');
      expect(rows[1].share, closeTo(0.2925, 0.0001));
      expect(formatSharePercent(rows[1].share), '29,3%');
      expect(rows[2].share, 0.0);
    });

    test('kasus tepi: global 0 → semua pangsa 0; saldo negatif → pangsa 0',
        () {
      final rows = unitsPageRows(balances.units, 0);
      expect(rows.every((r) => r.share == 0.0), isTrue);
      final negative = unitsPageRows(
          [(unit: 'X', income: 0, expense: 50000, balance: -50000)], 9742000);
      expect(negative.single.share, 0.0);
    });

    test('daftar kosong → baris kosong', () {
      expect(unitsPageRows([], 9742000), isEmpty);
    });
  });

  group('halaman Unit/Lembaga — widget', () {
    testWidgets('tampil terurut menurun + persen; ketuk unit → Analisis Kategori',
        (tester) async {
      String? pushedArguments;
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: AppState(repo: _UnitsTestRepo()),
          child: MaterialApp(
            home: const UnitsScreen(),
            onGenerateRoute: (settings) {
              if (settings.name == '/category-analysis') {
                pushedArguments = settings.arguments as String?;
                return MaterialPageRoute(
                    builder: (_) => const Scaffold(
                        body: Center(child: Text('ANALISIS KATEGORI'))));
              }
              return null;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unit / Lembaga'), findsOneWidget);
      expect(find.text('Saldo Global Yayasan'), findsOneWidget);
      expect(find.text('Rp 9.742.000'), findsWidgets);
      expect(find.text('70,7%'), findsOneWidget);
      expect(find.text('29,3%'), findsOneWidget);
      // Urutan tampil: Putra di atas Putri.
      final putraY =
          tester.getTopLeft(find.text('Pondok Pesantren Putra')).dy;
      final putriY =
          tester.getTopLeft(find.text('Pondok Pesantren Putri')).dy;
      expect(putraY, lessThan(putriY));

      await tester.tap(find.text('Pondok Pesantren Putra'));
      await tester.pumpAndSettle();
      expect(pushedArguments, 'Pondok Pesantren Putra');
      expect(find.text('ANALISIS KATEGORI'), findsOneWidget);
    });
  });

  group('Beranda v1.3.5 — tanpa section Saldo per Unit', () {
    late AppState app;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      app = AppState(repo: _UnitsTestRepo());
      await app.loginAs(_testUser);
    });

    testWidgets(
        'tidak ada lagi "Saldo per Unit"; ketuk kartu biru → halaman Unit',
        (tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            home: const HomeScreen(),
            routes: {
              '/units': (_) => const Scaffold(
                  body: Center(child: Text('HALAMAN UNIT'))),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Saldo Saat Ini'), findsOneWidget);
      expect(find.text('Ketuk untuk rincian per unit'), findsOneWidget);
      expect(find.text('Saldo per Unit'), findsNothing);

      await tester.tap(find.text('Saldo Saat Ini'));
      await tester.pumpAndSettle();
      expect(find.text('HALAMAN UNIT'), findsOneWidget);
    });
  });
}
