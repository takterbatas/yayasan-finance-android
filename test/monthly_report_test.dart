import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:yayasan_finance/data/report_pdf.dart';
import 'package:yayasan_finance/models/models.dart';

Tx _tx({required String type, required String category, required int amount, String date = '2026-12-05'}) => Tx(
      id: 't-$category-$amount', number: 'TRX-2026-0001', type: type, category: category,
      unit: 'Kesslog', amount: amount, paymentMethod: 'Transfer Bank',
      accountId: 'acc-bri', accountName: 'BRI', date: date,
      status: 'disetujui', createdBy: 'u1', createdByName: 'Ahmad',
    );

void main() {
  group('Kesimpulan per kategori (Laporan Bulanan resmi)', () {
    test('total & persen pemasukan dihitung benar, urut terbesar dulu', () {
      final r = summarizeByCategory([
        _tx(type: 'pemasukan', category: 'Syahriyah', amount: 5000000),
        _tx(type: 'pemasukan', category: 'Donasi', amount: 3000000),
        _tx(type: 'pemasukan', category: 'Syahriyah', amount: 2000000),
        _tx(type: 'pengeluaran', category: 'Gaji Guru', amount: 4000000),
      ]);
      expect(r.totalIncome, 10000000);
      expect(r.totalExpense, 4000000);
      expect(r.income.length, 2);
      expect(r.income.first.category, 'Syahriyah');
      expect(r.income.first.amount, 7000000);
      expect(r.income.first.percent, closeTo(70.0, 0.01));
      expect(r.income.last.percent, closeTo(30.0, 0.01));
      expect(r.expense.first.percent, closeTo(100.0, 0.01));
    });

    test('tanpa transaksi: total 0 dan persen 0 (tidak bagi nol)', () {
      final r = summarizeByCategory([]);
      expect(r.totalIncome, 0);
      expect(r.totalExpense, 0);
      expect(r.income, isEmpty);
      expect(r.expense, isEmpty);
    });

    test('kategori yang sama dijumlahkan, bukan diduplikasi', () {
      final r = summarizeByCategory([
        _tx(type: 'pengeluaran', category: 'Operasional', amount: 100000),
        _tx(type: 'pengeluaran', category: 'Operasional', amount: 200000),
        _tx(type: 'pengeluaran', category: 'Listrik & Air', amount: 150000),
      ]);
      expect(r.expense.length, 2);
      expect(r.expense.first.category, 'Operasional');
      expect(r.expense.first.amount, 300000);
      expect(r.expense.first.percent, closeTo(66.67, 0.01));
      expect(r.expense.last.percent, closeTo(33.33, 0.01));
    });
  });

  group('Rincian transaksi: debet/kredit/saldo berjalan', () {
    test('saldo berjalan = saldo awal + pemasukan − pengeluaran, urut tanggal', () {
      final rows = statementRows([
        _tx(type: 'pemasukan', category: 'Syahriyah', amount: 5000000, date: '2026-12-03'),
        _tx(type: 'pengeluaran', category: 'Gaji Guru', amount: 1000000, date: '2026-12-05'),
        _tx(type: 'pemasukan', category: 'Donasi', amount: 2000000, date: '2026-12-10'),
      ], 1000000);
      expect(rows.length, 3);
      expect(rows[0].debit, 5000000);
      expect(rows[0].credit, 0);
      expect(rows[0].balance, 6000000);
      expect(rows[1].debit, 0);
      expect(rows[1].credit, 1000000);
      expect(rows[1].balance, 5000000);
      expect(rows[2].balance, 7000000);
    });

    test('tanpa transaksi: tidak ada baris', () {
      expect(statementRows([], 500000), isEmpty);
    });
  });

  group('Grafik batang: pilihan bulan per periode (chartMonths)', () {
    final thisYear = List.generate(12, (i) => (label: const ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'][i], income: (i + 1) * 1000000, expense: (i + 1) * 500000));
    final prevYear = List.generate(12, (i) => (label: const ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'][i], income: 9000000, expense: 8000000));

    test('Bulanan Juni 2026 = 6 bulan terakhir Jan–Jun 2026', () {
      final bars = chartMonths(thisYear: thisYear, prevYear: prevYear, year: 2026, month: 6, period: 'Bulanan', semester: 1);
      expect(bars.length, 6);
      expect(bars.map((b) => b.label).toList(), ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun']);
      expect(bars.first.income, 1000000);
      expect(bars.last.income, 6000000);
    });

    test('Bulanan Februari 2026 menyeberang tahun: Sep 2025–Feb 2026', () {
      final bars = chartMonths(thisYear: thisYear, prevYear: prevYear, year: 2026, month: 2, period: 'Bulanan', semester: 1);
      expect(bars.length, 6);
      expect(bars.map((b) => b.label).toList(), ["Sep '25", "Okt '25", "Nov '25", "Des '25", 'Jan', 'Feb']);
      expect(bars.first.income, 9000000); // dari tahun lalu
      expect(bars.last.income, 2000000);
    });

    test('Semester 1 = Jan–Jun, Semester 2 = Jul–Des', () {
      final s1 = chartMonths(thisYear: thisYear, prevYear: prevYear, year: 2026, month: 6, period: 'Semester', semester: 1);
      final s2 = chartMonths(thisYear: thisYear, prevYear: prevYear, year: 2026, month: 6, period: 'Semester', semester: 2);
      expect(s1.map((b) => b.label).toList(), ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun']);
      expect(s2.map((b) => b.label).toList(), ['Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des']);
    });

    test('Tahunan = 12 bulan tahun itu', () {
      final bars = chartMonths(thisYear: thisYear, prevYear: prevYear, year: 2026, month: 6, period: 'Tahunan', semester: 1);
      expect(bars.length, 12);
      expect(bars.first.label, 'Jan');
      expect(bars.last.label, 'Des');
    });
  });

  group('Donat kategori: top 5 + Lainnya', () {
    test('lebih dari 5 kategori digabung jadi Lainnya', () {
      final rows = List.generate(7, (i) => (category: 'Kat${i + 1}', amount: (7 - i) * 100000, percent: 0.0));
      final top = topCategories(rows);
      expect(top.length, 6);
      expect(top.last.category, 'Lainnya');
      expect(top.last.amount, 300000); // Kat6 200rb + Kat7 100rb
    });

    test('5 kategori atau kurang tidak berubah', () {
      final rows = List.generate(3, (i) => (category: 'Kat${i + 1}', amount: 100000, percent: 0.0));
      expect(topCategories(rows).length, 3);
    });
  });

  group('Format ringkas label grafik', () {
    test('jutaan, ribuan, miliaran', () {
      expect(formatCompact(47500000), 'Rp 47,5 jt');
      expect(formatCompact(850000), 'Rp 850 rb');
      expect(formatCompact(1500000000), 'Rp 1,5 M');
      expect(formatCompact(500), 'Rp 500');
    });
  });

  group('Hitung transaksi per kategori (legenda donat)', () {
    test('jumlah transaksi per kategori dihitung benar', () {
      final c = countByCategory([
        _tx(type: 'pemasukan', category: 'Syahriyah', amount: 5000000),
        _tx(type: 'pemasukan', category: 'Syahriyah', amount: 2000000),
        _tx(type: 'pemasukan', category: 'Donasi', amount: 3000000),
        _tx(type: 'pengeluaran', category: 'Gaji Guru', amount: 4000000),
      ]);
      expect(c.income['Syahriyah'], 2);
      expect(c.income['Donasi'], 1);
      expect(c.expense['Gaji Guru'], 1);
      expect(c.expense.containsKey('Donasi'), false);
    });

    test('tanpa transaksi: peta kosong', () {
      final c = countByCategory([]);
      expect(c.income, isEmpty);
      expect(c.expense, isEmpty);
    });
  });

  group('Bulan terakhir berdata (saran periode laporan)', () {
    test('mengambil bulan dari tanggal transaksi terbaru', () {
      final latest = latestDataMonth([
        _tx(type: 'pemasukan', category: 'Donasi', amount: 100000, date: '2026-05-10'),
        _tx(type: 'pemasukan', category: 'Donasi', amount: 100000, date: '2026-12-03'),
        _tx(type: 'pengeluaran', category: 'Gaji Guru', amount: 100000, date: '2026-08-20'),
      ]);
      expect(latest, (year: 2026, month: 12));
    });

    test('tanpa transaksi: null', () {
      expect(latestDataMonth([]), isNull);
    });
  });

  group('PDF laporan resmi: 40 transaksi, A4 & F4', () {
    const units = ['Kesslog', 'MTs Al-Ihsan', 'MA Al-Ihsan', 'MADIN', 'Pondok Pesantren Putra', 'Pondok Pesantren Putri', 'Litbang', 'Kesehatan', 'Pembangunan', 'Lazisda'];
    final txs = List.generate(40, (i) {
      final isIn = i % 3 != 2;
      return Tx(
        id: 't-$i', number: 'TRX-2026-${(i + 1).toString().padLeft(4, '0')}',
        type: isIn ? 'pemasukan' : 'pengeluaran',
        category: isIn ? (i % 2 == 0 ? 'Syahriyah' : 'Donasi') : (i % 2 == 0 ? 'Gaji Guru' : 'Operasional'),
        unit: units[i % units.length],
        amount: 250000 + (i % 7) * 150000,
        paymentMethod: 'Transfer Bank', accountId: 'acc-bri', accountName: 'BRI',
        date: '2026-06-${(i % 28 + 1).toString().padLeft(2, '0')}',
        status: 'disetujui', createdBy: 'u1', createdByName: 'Ahmad',
      );
    });

    Future<PdfReportData> data(PdfPageFormat fmt) async {
      final sorted = [...txs]..sort((a, b) => a.date.compareTo(b.date));
      final summary = summarizeByCategory(sorted);
      final income = summary.totalIncome;
      final expense = summary.totalExpense;
      return PdfReportData(
        orgName: 'Yayasan Darul Fiqhi Abadi',
        orgAddress: 'Dusun Ngepung, Desa Rejosari, Kecamatan Deket, Kabupaten Lamongan, Kode Pos 62991',
        orgPhone: '(0322) 317328',
        periodLabel: 'Juni 2026',
        reportTitle: 'LAPORAN KEUANGAN BULANAN',
        pageFormat: fmt,
        reportDate: '8 Desember 2026',
        income: income, expense: expense, balance: 1000000 + income - expense,
        budgetAmount: 300000000, budgetRealized: expense,
        cash: 1000000 + income - expense, receivable: 0, payable: 0,
        netAssets: 1000000 + income - expense,
        trialRows: const [(account: 'Kas & Bank', debit: 5000000, credit: 0), (account: 'Pendapatan', debit: 0, credit: 5000000)],
        totalDebit: 5000000, totalCredit: 5000000,
        monthlyBars: const [
          (label: 'Jan', income: 47050000, expense: 37494000),
          (label: 'Feb', income: 42000000, expense: 35000000),
          (label: 'Mar', income: 45000000, expense: 38000000),
          (label: 'Apr', income: 48000000, expense: 36000000),
          (label: 'Mei', income: 44000000, expense: 39000000),
          (label: 'Jun', income: 50000000, expense: 40000000),
        ],
        openingBalance: 1000000,
        detailRows: statementRows(sorted, 1000000),
        incomeByCategory: summary.income,
        expenseByCategory: summary.expense,
        bendaharaName: 'Ahmad Fauzi',
        ketuaName: 'H. Mahmud Yunus',
        cashFlow: const (
          opening: 1000000, closing: 5000000, netChange: 4000000, check: 0,
          operatingIn: [(label: 'Syahriyah', amount: 5000000)],
          operatingOut: [(label: 'Gaji', amount: 1000000)],
          investingIn: <({String label, int amount})>[],
          investingOut: <({String label, int amount})>[],
          financingIn: <({String label, int amount})>[],
          financingOut: <({String label, int amount})>[],
        ),
      );
    }

    test('PDF A4 & F4 terbentuk (40 transaksi) dan disimpan ke /tmp untuk pemeriksaan halaman', () async {
      final a4 = await buildReportPdf(await data(PdfPageFormat.a4));
      final f4 = await buildReportPdf(await data(PdfPageFormat(210 * PdfPageFormat.mm, 330 * PdfPageFormat.mm)));
      expect(a4.length, greaterThan(10000));
      expect(f4.length, greaterThan(10000));
      await File('/tmp/report-40tx-a4.pdf').writeAsBytes(a4);
      await File('/tmp/report-40tx-f4.pdf').writeAsBytes(f4);
    });
  });
}
