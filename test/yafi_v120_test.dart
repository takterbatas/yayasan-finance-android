import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:yayasan_finance/data/report_pdf.dart';
import 'package:yayasan_finance/data/search_history.dart';
import 'package:yayasan_finance/models/models.dart';

/// Test v1.2.0 (pure Dart — tanpa sqflite):
/// - TxFilter: kombinasi tanggal/jenis/unit/kategori/pencarian
/// - aggregateSeries: harian/mingguan/bulanan/tahunan/rentang
/// - ChangeRequest: status & label aksi
/// - Validator username & password kuat
/// - PDF A4 terbentuk dari data v1.2.0
Tx _tx({
  required String id,
  required String type,
  required String category,
  required String unit,
  required int amount,
  required String date,
  String status = 'tercatat',
  String description = '',
}) =>
    Tx(
      id: id,
      number: 'TRX-2026-$id',
      type: type,
      category: category,
      unit: unit,
      amount: amount,
      paymentMethod: 'Transfer Bank',
      accountId: 'acc-bri',
      accountName: 'BRI',
      date: date,
      status: status,
      createdBy: 'u1',
      createdByName: 'Ahmad',
      description: description.isEmpty ? null : description,
    );

void main() {
  group('TxFilter v1.2.0 — kombinasi filter', () {
    final txs = [
      _tx(id: '01', type: 'pemasukan', category: 'Syahriyah', unit: 'MTs Al-Ihsan', amount: 10000000, date: '2026-12-01', description: 'Syahriyah Desember'),
      _tx(id: '02', type: 'pengeluaran', category: 'ATK', unit: 'MTs Al-Ihsan', amount: 250000, date: '2026-12-03', description: 'Beli kertas F4'),
      _tx(id: '03', type: 'pengeluaran', category: 'Gaji Guru', unit: 'MA Al-Ihsan', amount: 3200000, date: '2026-12-05', description: 'Gaji Desember'),
      _tx(id: '04', type: 'pemasukan', category: 'Donasi', unit: 'Lazisda', amount: 5000000, date: '2026-11-20', description: 'Donasi'),
      _tx(id: '05', type: 'pengeluaran', category: 'ATK', unit: 'Kesslog', amount: 150000, date: '2026-01-10', description: 'ATK Januari'),
    ];

    test('default: semua transaksi lolos, hasFilter false', () {
      const f = TxFilter();
      expect(f.hasFilter, isFalse);
      expect(txs.where(f.matches).length, 5);
      expect(f.label(), 'Semua transaksi');
    });

    test('satu tanggal: hanya tanggal itu', () {
      const f = TxFilter(dateMode: 'tanggal', date: '2026-12-03');
      final out = txs.where(f.matches).toList();
      expect(out.length, 1);
      expect(out.first.id, '02');
    });

    test('rentang tanggal inklusif (01–07 Des 2026)', () {
      const f = TxFilter(dateMode: 'rentang', start: '2026-12-01', end: '2026-12-07');
      expect(txs.where(f.matches).map((t) => t.id).toList(), ['01', '02', '03']);
    });

    test('bulan tertentu: Desember 2026', () {
      const f = TxFilter(dateMode: 'bulan', year: 2026, month: 12);
      expect(txs.where(f.matches).length, 3);
    });

    test('rentang bulan: Nov–Des 2026', () {
      const f = TxFilter(dateMode: 'rentang-bulan', year: 2026, startMonth: 11, endMonth: 12);
      expect(txs.where(f.matches).length, 4);
    });

    test('tahun tertentu: 2026 saja (semua contoh memang 2026)', () {
      const f = TxFilter(dateMode: 'tahun', year: 2026);
      expect(txs.where(f.matches).length, 5);
      const f2 = TxFilter(dateMode: 'tahun', year: 2025);
      expect(txs.where(f2.matches).length, 0);
    });

    test('kombinasi contoh spec: 1–7 Des 2026 + Unit Pondok/MTs + kategori', () {
      const f = TxFilter(
        dateMode: 'rentang',
        start: '2026-12-01',
        end: '2026-12-07',
        type: 'pengeluaran',
        unit: 'MTs Al-Ihsan',
        category: 'ATK',
      );
      final out = txs.where(f.matches).toList();
      expect(out.length, 1);
      expect(out.first.id, '02');
      expect(f.label(), contains('MTs Al-Ihsan'));
      expect(f.label(), contains('ATK'));
      expect(f.label(), contains('Pengeluaran'));
    });

    test('pencarian teks: nomor, kategori, keterangan', () {
      const f = TxFilter(query: 'kertas');
      expect(txs.where(f.matches).map((t) => t.id).toList(), ['02']);
      const f2 = TxFilter(query: 'syahriyah');
      expect(txs.where(f2.matches).map((t) => t.id).toList(), ['01']);
    });

    test('copyWith mempertahankan nilai lain', () {
      const f = TxFilter(type: 'pemasukan', unit: 'Lazisda');
      final g = f.copyWith(category: 'Donasi');
      expect(g.type, 'pemasukan');
      expect(g.unit, 'Lazisda');
      expect(g.category, 'Donasi');
    });
  });

  group('aggregateSeries v1.2.0 — grafik', () {
    final txs = [
      _tx(id: 'a', type: 'pemasukan', category: 'Syahriyah', unit: 'MTs Al-Ihsan', amount: 10000000, date: '2026-12-01'),
      _tx(id: 'b', type: 'pengeluaran', category: 'ATK', unit: 'MTs Al-Ihsan', amount: 250000, date: '2026-12-03'),
      _tx(id: 'c', type: 'pemasukan', category: 'Donasi', unit: 'Lazisda', amount: 5000000, date: '2026-06-15'),
      // Pindah Saldo & transaksi non-tercatat harus dikecualikan.
      _tx(id: 'd', type: 'pengeluaran', category: 'Pindah Saldo', unit: 'MTs Al-Ihsan', amount: 999999999, date: '2026-12-02'),
      _tx(id: 'e', type: 'pemasukan', category: 'Syahriyah', unit: 'MTs Al-Ihsan', amount: 888888888, date: '2026-12-04', status: 'dibatalkan'),
    ];

    test('bulanan: 12 bucket Jan–Des 2026, jumlah benar', () {
      final s = aggregateSeries(txs, 'bulanan', '2026-01-01', '2026-12-31');
      expect(s.length, 12);
      expect(s[5].label, 'Jun 2026');
      expect(s[5].income, 5000000);
      expect(s[11].income, 10000000);
      expect(s[11].expense, 250000);
    });

    test('harian: 31 bucket Desember 2026', () {
      final s = aggregateSeries(txs, 'harian', '2026-12-01', '2026-12-31');
      expect(s.length, 31);
      expect(s.first.label, '1 Des');
      expect(s[2].expense, 250000);
    });

    test('mingguan: bucket dimulai Senin', () {
      // 1 Des 2026 = Selasa; minggu pertama dimulai Senin 30 Nov.
      final s = aggregateSeries(txs, 'mingguan', '2026-12-01', '2026-12-31');
      expect(s.first.label, '30 Nov');
      expect(s.first.income, 10000000);
      expect(s.first.expense, 250000);
    });

    test('tahunan: 2024–2026 = 3 bucket', () {
      final s = aggregateSeries(txs, 'tahunan', '2024-01-01', '2026-12-31');
      expect(s.length, 3);
      expect(s[2].income, 15000000);
      expect(s[2].expense, 250000);
    });

    test('rentang pendek (7 hari) → bucket harian', () {
      final s = aggregateSeries(txs, 'rentang', '2026-12-01', '2026-12-07');
      expect(s.length, 7);
      expect(s[2].expense, 250000);
    });

    test('rentang 6 bulan → bucket bulanan', () {
      final s = aggregateSeries(txs, 'rentang', '2026-06-01', '2026-12-31');
      expect(s.length, 7);
      expect(s.first.label, 'Jun 2026');
    });

    test('Pindah Saldo & dibatalkan tidak masuk grafik', () {
      final s = aggregateSeries(txs, 'bulanan', '2026-01-01', '2026-12-31');
      final totalIncome = s.fold<int>(0, (a, b) => a + b.income);
      final totalExpense = s.fold<int>(0, (a, b) => a + b.expense);
      expect(totalIncome, 15000000);
      expect(totalExpense, 250000);
    });
  });

  group('ChangeRequest v1.2.0 — permintaan edit/hapus', () {
    const pending = ChangeRequest(
      id: 'cr-1', txId: 't-1', txNumber: 'TRX-2026-0001', action: 'edit',
      requestedBy: 'u2', requestedByName: 'Ahmad Fauzi', reason: 'Jumlah salah ketik',
      status: 'menunggu', newValuesJson: '{"amount": 300000}', createdAt: '2026-12-09',
    );
    const approvedDelete = ChangeRequest(
      id: 'cr-2', txId: 't-2', txNumber: 'TRX-2026-0002', action: 'hapus',
      requestedBy: 'u2', requestedByName: 'Ahmad Fauzi', reason: 'Transaksi ganda',
      status: 'disetujui', decidedBy: 'u1', decidedByName: 'Administrator',
      decidedAt: '2026-12-09', createdAt: '2026-12-09',
    );

    test('menunggu = pending; disetujui = tidak pending', () {
      expect(pending.isPending, isTrue);
      expect(approvedDelete.isPending, isFalse);
    });

    test('label aksi: edit → Ubah, hapus → Hapus', () {
      expect(pending.actionLabel, 'Ubah Transaksi');
      expect(approvedDelete.actionLabel, 'Hapus Transaksi');
    });
  });

  group('RecentSearches v1.2.0 — Pencarian terakhir', () {
    test('terbaru di depan, tanpa duplikat (tanpa peduli huruf)', () {
      var list = <String>[];
      list = RecentSearches.addTo(list, 'syahriyah');
      list = RecentSearches.addTo(list, 'gaji staff');
      list = RecentSearches.addTo(list, 'Syahriyah');
      expect(list, ['Syahriyah', 'gaji staff']);
    });

    test('maks 5 entri — yang terlama terbuang', () {
      var list = <String>[];
      for (final q in ['a', 'b', 'c', 'd', 'e', 'f']) {
        list = RecentSearches.addTo(list, q);
      }
      expect(list, ['f', 'e', 'd', 'c', 'b']);
    });

    test('kueri kosong / spasi saja diabaikan; spasi dirapikan', () {
      var list = <String>['syahriyah'];
      list = RecentSearches.addTo(list, '   ');
      expect(list, ['syahriyah']);
      list = RecentSearches.addTo(list, '  atk  ');
      expect(list.first, 'atk');
    });
  });

  group('Validator v1.2.0 — username & password', () {
    test('username: 3–30 karakter huruf kecil/angka/titik/underscore/dash', () {
      expect(isValidUsername('bendahara'), isTrue);
      expect(isValidUsername('admin'), isTrue);
      expect(isValidUsername('ketua.yayasan_1'), isTrue);
      expect(isValidUsername('Bendahara'), isFalse); // huruf besar tidak boleh
      expect(isValidUsername('ab'), isFalse); // terlalu pendek
      expect(isValidUsername('bendahara yayasan'), isFalse); // spasi tidak boleh
    });

    test('password kuat: min 8 karakter, huruf + angka', () {
      expect(isStrongPassword('bendahara123'), isTrue);
      expect(isStrongPassword('admin123'), isTrue);
      expect(isStrongPassword('12345678'), isFalse); // tanpa huruf
      expect(isStrongPassword('bendahara'), isFalse); // tanpa angka
      expect(isStrongPassword('abc123'), isFalse); // < 8 karakter
    });
  });

  group('PDF v1.2.0 — A4 terbentuk', () {
    test('buildReportPdf (A4) dari data contoh', () async {
      final txs = [
        _tx(id: '01', type: 'pemasukan', category: 'Syahriyah', unit: 'MTs Al-Ihsan', amount: 10000000, date: '2026-12-01'),
        _tx(id: '02', type: 'pengeluaran', category: 'ATK', unit: 'MTs Al-Ihsan', amount: 250000, date: '2026-12-03'),
      ];
      final summary = summarizeByCategory(txs);
      final bytes = await buildReportPdf(PdfReportData(
        orgName: 'Yayasan Darul Fiqhi Abadi',
        orgAddress: 'Dusun Ngepung, Desa Rejosari, Kecamatan Deket, Kabupaten Lamongan, Kode Pos 62991',
        orgPhone: '(0322) 317328',
        periodLabel: 'Desember 2026',
        reportTitle: 'LAPORAN KEUANGAN BULANAN',
        reportDate: '9 Desember 2026',
        income: summary.totalIncome,
        expense: summary.totalExpense,
        balance: 1000000 + summary.totalIncome - summary.totalExpense,
        openingBalance: 1000000,
        detailRows: statementRows(txs, 1000000),
        incomeByCategory: summary.income,
        expenseByCategory: summary.expense,
        monthlyBars: aggregateSeries(txs, 'bulanan', '2026-01-01', '2026-12-31'),
        filterLabel: 'Desember 2026 • Semua Unit',
        bendaharaName: 'Ahmad Fauzi',
        ketuaName: 'H. Mahmud Yunus',
      ));
      expect(bytes.length, greaterThan(10000));
      await File('/tmp/report-v120-a4.pdf').writeAsBytes(bytes);
    });
  });
}
