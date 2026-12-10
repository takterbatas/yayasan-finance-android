import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yayasan_finance/data/repository.dart';
import 'package:yayasan_finance/models/models.dart';
import 'package:yayasan_finance/providers/app_state.dart';
import 'package:yayasan_finance/screens/category_analysis_screen.dart';
import 'package:yayasan_finance/screens/home_screen.dart';

/// Test v1.3.8 — kartu Pemasukan/Pengeluaran Beranda mengarah ke Analisis
/// Kategori dulu (bukan langsung ke Rincian Transaksi), sesuai permintaan
/// user 2026-12-11: alur konsisten Global → Kesimpulan → Rincian → Detail.
///
/// Temuan saat implementasi (dilaporkan di IMPLEMENTATION_STATUS):
/// kartu Beranda ternyata menampilkan total SEPANJANG WAKTU (summary()
/// tanpa filter tanggal) sementara ketukannya sudah memfilter bulan
/// berjalan — angkanya bisa berbeda begitu ada data bulan lalu. Karena
/// itu kartu kini memakai baris bulan berjalan dari `monthly()` (data
/// yang sama dengan grafik) — totalnya SAMA dengan total default
/// halaman Analisis Kategori (Bulanan, bulan berjalan, semua unit) dan
/// Rincian yang dibuka dari kategori itu. Saldo (kartu biru) tetap
/// sepanjang waktu + saldo awal unit, karena saldo memang bukan total
/// bulanan.
///
/// Test: helper murni (parse argumen rute, jenis awal, argumen kartu,
/// rentang periode Bulanan) + widget test Beranda (angka kartu = bulan
/// berjalan, ketuk kartu → '/category-analysis' dengan tipe benar) +
/// widget test halaman kategori (initialType diteruskan, total bulan
/// berjalan, transaksi bulan lalu dikecualikan).
///
/// Yang HARUS dicek di HP (di luar jangkauan test ini): ketuk kartu Total
/// Pemasukan → Analisis Kategori Pemasukan (total sama dengan kartu) →
/// ketuk satu kategori → Rincian kategori itu → ketuk satu transaksi →
/// Detail; ulangi untuk Total Pengeluaran; alur ketuk unit dari kartu
/// biru Saldo tetap jalan seperti sebelumnya.

const _testUser = AppUser(
  id: 'u-sm',
  name: 'Siti Masruha',
  email: 'siti@yafi.local',
  username: 'siti',
  role: 'bendahara',
);

String _d(int day) {
  final now = DateTime.now();
  return '${now.year}-${now.month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
}

String _prevMonth(int day) {
  final now = DateTime.now();
  final prev = DateTime(now.year, now.month - 1, day);
  return '${prev.year}-${prev.month.toString().padLeft(2, '0')}-${prev.day.toString().padLeft(2, '0')}';
}

Tx _tx({
  required String id,
  required String number,
  required String type,
  required String category,
  required String unit,
  required int amount,
  required String date,
}) =>
    Tx(
      id: id,
      number: number,
      type: type,
      category: category,
      unit: unit,
      amount: amount,
      paymentMethod: 'Tunai',
      accountId: 'kas',
      accountName: 'Kas Tunai',
      date: date,
      status: 'tercatat',
      createdBy: 'u-sm',
      createdByName: 'Siti Masruha',
    );

/// Transaksi fiktif: bulan berjalan pemasukan 10.000.000 (Donasi 6 jt +
/// Syahriyah 4 jt) dan pengeluaran 258.000 (ATK) — angka yang sama dengan
/// data asli user — plus satu pemasukan 5.000.000 BULAN LALU yang harus
/// dikecualikan dari total bulan berjalan.
List<Tx> _testTxs() => [
      _tx(id: 't1', number: 'TRX-0001', type: 'pemasukan', category: 'Donasi', unit: 'Pondok Pesantren Putra', amount: 6000000, date: _d(5)),
      _tx(id: 't2', number: 'TRX-0002', type: 'pemasukan', category: 'Syahriyah', unit: 'Pondok Pesantren Putri', amount: 4000000, date: _d(10)),
      _tx(id: 't3', number: 'TRX-0003', type: 'pengeluaran', category: 'ATK', unit: 'Kesslog', amount: 258000, date: _d(12)),
      _tx(id: 't4', number: 'TRX-0004', type: 'pemasukan', category: 'Donasi', unit: 'Pondok Pesantren Putra', amount: 5000000, date: _prevMonth(20)),
    ];

class _V138TestRepo implements FinanceRepository {
  /// summary() = SEPANJANG WAKTU (sengaja BERBEDA dari total bulan
  /// berjalan) — membuktikan kartu memakai baris bulanan, bukan ini.
  @override
  Future<({int income, int expense, int balance})> summary() async =>
      (income: 16000000, expense: 600000, balance: 15400000);

  /// monthly(): baris bulan berjalan = pemasukan 10.000.000 /
  /// pengeluaran 258.000; bulan lain 1.000.000 / 100.000.
  @override
  Future<List<({String label, int income, int expense})>> monthly(
      int year) async {
    final now = DateTime.now();
    return List.generate(
        12,
        (i) => (
              label: const [
                'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
                'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
              ][i],
              income: i == now.month - 1 ? 10000000 : 1000000,
              expense: i == now.month - 1 ? 258000 : 100000,
            ));
  }

  @override
  Future<List<Tx>> listTransactionsFiltered(TxFilter f) async =>
      _testTxs().where((t) => f.matches(t)).toList();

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
  group('categoryAnalysisArgs v1.3.8 — parse argumen /category-analysis', () {
    test('tanpa argumen = semua unit + jenis default', () {
      final args = categoryAnalysisArgs(null);
      expect(args.unit, isNull);
      expect(args.type, isNull);
    });

    test('String polos (pemanggil lama) tetap berarti nama unit', () {
      final args = categoryAnalysisArgs('MTs Al-Ihsan');
      expect(args.unit, 'MTs Al-Ihsan');
      expect(args.type, isNull);
    });

    test('String kosong/putih = semua unit + jenis default', () {
      expect(categoryAnalysisArgs('').unit, isNull);
      expect(categoryAnalysisArgs('   ').type, isNull);
    });

    test('record unit + tipe diteruskan utuh', () {
      final args =
          categoryAnalysisArgs((unit: 'Kesslog', type: 'pengeluaran'));
      expect(args.unit, 'Kesslog');
      expect(args.type, 'pengeluaran');
    });

    test('record unit null + tipe pemasukan', () {
      final args =
          categoryAnalysisArgs((unit: null, type: 'pemasukan'));
      expect(args.unit, isNull);
      expect(args.type, 'pemasukan');
    });

    test('argumen asing = semua unit + jenis default', () {
      expect(categoryAnalysisArgs(42).unit, isNull);
      expect(categoryAnalysisArgs(const TxFilter()).type, isNull);
    });
  });

  group('categoryAnalysisInitialType v1.3.8 — normalisasi jenis awal', () {
    test('null → pemasukan (default lama)', () {
      expect(categoryAnalysisInitialType(null), 'pemasukan');
    });

    test('pengeluaran lolos', () {
      expect(categoryAnalysisInitialType('pengeluaran'), 'pengeluaran');
    });

    test('pemasukan tetap pemasukan; asing → pemasukan', () {
      expect(categoryAnalysisInitialType('pemasukan'), 'pemasukan');
      expect(categoryAnalysisInitialType('semua'), 'pemasukan');
    });
  });

  group('categoryAnalysisArgsForSumCard v1.3.8 — argumen kartu Beranda', () {
    test('kartu pemasukan → semua unit + pemasukan', () {
      final args = categoryAnalysisArgsForSumCard(true);
      expect(args.unit, isNull);
      expect(args.type, 'pemasukan');
    });

    test('kartu pengeluaran → semua unit + pengeluaran', () {
      final args = categoryAnalysisArgsForSumCard(false);
      expect(args.unit, isNull);
      expect(args.type, 'pengeluaran');
    });
  });

  group('categoryAnalysisFilter v1.3.8 — periode default = bulan berjalan',
      () {
    test('Bulanan Desember 2026 = 2026-12-01 s.d. 2026-12-31', () {
      final f = categoryAnalysisFilter(
        period: 'Bulanan',
        year: 2026,
        month: 12,
        semester: 1,
        type: 'pemasukan',
      );
      expect(f.dateRange, (start: '2026-12-01', end: '2026-12-31'));
      expect(f.type, 'pemasukan');
      expect(f.unit, 'Semua');
      expect(f.dateMode, 'rentang');
    });

    test('Bulanan Februari 2026 berakhir 28 (bukan tahun kabisat)', () {
      final f = categoryAnalysisFilter(
        period: 'Bulanan',
        year: 2026,
        month: 2,
        semester: 1,
        type: 'pengeluaran',
        unit: 'Kesslog',
      );
      expect(f.dateRange, (start: '2026-02-01', end: '2026-02-28'));
      expect(f.type, 'pengeluaran');
      expect(f.unit, 'Kesslog');
    });

    test('Semester 1 2026 = 2026-01-01 s.d. 2026-06-30', () {
      final f = categoryAnalysisFilter(
        period: 'Semester',
        year: 2026,
        month: 12,
        semester: 1,
        type: 'pemasukan',
      );
      expect(f.dateRange, (start: '2026-01-01', end: '2026-06-30'));
    });
  });

  group('Beranda v1.3.8 — kartu bulan berjalan + ketuk ke Analisis Kategori',
      () {
    late AppState app;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      app = AppState(repo: _V138TestRepo());
      await app.loginAs(_testUser);
    });

    Future<Object?> pumpHomeAndTapCard(
        WidgetTester tester, String cardLabel) async {
      Object? pushedArguments;
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            home: const HomeScreen(),
            onGenerateRoute: (settings) {
              if (settings.name == '/category-analysis') {
                pushedArguments = settings.arguments;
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
      await tester.tap(find.text(cardLabel));
      await tester.pumpAndSettle();
      return pushedArguments;
    }

    testWidgets('kartu menampilkan total BULAN BERJALAN, bukan sepanjang waktu',
        (tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Bulan berjalan: pemasukan 10.000.000 / pengeluaran 258.000.
      expect(find.text('Rp 10.000.000'), findsOneWidget);
      expect(find.text('Rp 258.000'), findsOneWidget);
      // Sepanjang waktu (summary()) TIDAK boleh tampil di kartu.
      expect(find.text('Rp 16.000.000'), findsNothing);
      expect(find.text('Rp 600.000'), findsNothing);
      // Saldo (kartu biru) tetap sepanjang waktu + saldo awal unit.
      expect(find.text('Rp 15.400.000'), findsOneWidget);
      expect(find.text('Ketuk untuk rincian per kategori'), findsNWidgets(2));
    });

    testWidgets('ketuk Total Pemasukan → /category-analysis pemasukan',
        (tester) async {
      final args = await pumpHomeAndTapCard(tester, 'Total Pemasukan');
      expect(args, isNotNull);
      final parsed = categoryAnalysisArgs(args);
      expect(parsed.unit, isNull);
      expect(parsed.type, 'pemasukan');
      expect(find.text('ANALISIS KATEGORI'), findsOneWidget);
    });

    testWidgets('ketuk Total Pengeluaran → /category-analysis pengeluaran',
        (tester) async {
      final args = await pumpHomeAndTapCard(tester, 'Total Pengeluaran');
      expect(args, isNotNull);
      final parsed = categoryAnalysisArgs(args);
      expect(parsed.unit, isNull);
      expect(parsed.type, 'pengeluaran');
      expect(find.text('ANALISIS KATEGORI'), findsOneWidget);
    });
  });

  group('Analisis Kategori v1.3.8 — initialType + total bulan berjalan', () {
    late AppState app;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      app = AppState(repo: _V138TestRepo());
      await app.loginAs(_testUser);
    });

    Future<void> pumpCategory(WidgetTester tester, {String? initialType}) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
              home: CategoryAnalysisScreen(initialType: initialType)),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('tanpa initialType → Pemasukan bulan berjalan Rp 10.000.000',
        (tester) async {
      await pumpCategory(tester);
      expect(find.textContaining('Total Pemasukan: Rp 10.000.000'),
          findsOneWidget);
      expect(find.text('Rp 15.000.000'), findsNothing);
      expect(find.text('Donasi'), findsOneWidget);
      expect(find.text('Syahriyah'), findsOneWidget);
      expect(find.text('ATK'), findsNothing);
    });

    testWidgets('initialType pengeluaran → Pengeluaran bulan berjalan Rp 258.000',
        (tester) async {
      await pumpCategory(tester, initialType: 'pengeluaran');
      expect(find.textContaining('Total Pengeluaran: Rp 258.000'),
          findsOneWidget);
      expect(find.text('ATK'), findsOneWidget);
      expect(find.text('Donasi'), findsNothing);
      expect(find.text('Syahriyah'), findsNothing);
    });
  });
}
