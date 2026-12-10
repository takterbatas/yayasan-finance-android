import 'package:flutter_test/flutter_test.dart';
import 'package:yayasan_finance/models/models.dart';
import 'package:yayasan_finance/screens/category_analysis_screen.dart';

/// Test v1.3.1 — Laporan per Unit (drill-down, diminta user 2026-12-10):
/// Beranda → Saldo per Unit → ketuk unit → Analisis Kategori unit itu →
/// ketuk kategori → Rincian Transaksi unit + kategori itu.
///
/// Test pure Dart (tanpa sqflite, seperti test v1.2.0/v1.2.4): logika MURNI
/// yang dipakai jalur UI/SQL itu — `categoryAnalysisFilter` (filter
/// Analisis Kategori dari periode + jenis + unit), `copyWith` yang
/// membawa unit saat ketuk kategori, dan `categoryAnalysisUnitArg`
/// (parse arguments rute '/category-analysis' di main.dart).
/// Yang HARUS dicek di HP (di luar jangkauan test ini): ketuk baris unit
/// di Saldo per Unit benar-benar membuka Analisis Kategori unit itu
/// (InkWell + navigasi), chip "Unit: …" tampil dan ✕-nya kembali ke
/// semua unit, pemilih unit di panel Filter, dan Rincian Transaksi
/// menampilkan transaksi unit + kategori itu.
Tx _tx({
  required String id,
  required String type,
  required String category,
  required String unit,
  required int amount,
  required String date,
  String status = 'tercatat',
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
    );

void main() {
  group('categoryAnalysisFilter v1.3.1 — filter Analisis Kategori per unit', () {
    final txs = [
      _tx(id: '01', type: 'pemasukan', category: 'Syahriyah', unit: 'MTs Al-Ihsan', amount: 10000000, date: '2026-12-01'),
      _tx(id: '02', type: 'pengeluaran', category: 'ATK', unit: 'MTs Al-Ihsan', amount: 250000, date: '2026-12-03'),
      _tx(id: '03', type: 'pengeluaran', category: 'Gaji Guru', unit: 'MA Al-Ihsan', amount: 3200000, date: '2026-12-05'),
      _tx(id: '04', type: 'pemasukan', category: 'Donasi', unit: 'Lazisda', amount: 5000000, date: '2026-12-20'),
      _tx(id: '05', type: 'pengeluaran', category: 'ATK', unit: 'Kesslog', amount: 150000, date: '2026-12-10'),
    ];

    test('unit MTs Al-Ihsan + pemasukan Desember: hanya Syahriyah MTs', () {
      final f = categoryAnalysisFilter(
        period: 'Bulanan', year: 2026, month: 12, semester: 1,
        type: 'pemasukan', unit: 'MTs Al-Ihsan',
      );
      expect(f.unit, 'MTs Al-Ihsan');
      expect(f.type, 'pemasukan');
      expect(f.hasFilter, isTrue);
      expect(txs.where(f.matches).map((t) => t.id).toList(), ['01']);
    });

    test('unit MTs Al-Ihsan + pengeluaran Desember: hanya ATK MTs', () {
      final f = categoryAnalysisFilter(
        period: 'Bulanan', year: 2026, month: 12, semester: 1,
        type: 'pengeluaran', unit: 'MTs Al-Ihsan',
      );
      expect(txs.where(f.matches).map((t) => t.id).toList(), ['02']);
    });

    test('tanpa unit (Semua): semua unit pada periode & jenis itu', () {
      final f = categoryAnalysisFilter(
        period: 'Bulanan', year: 2026, month: 12, semester: 1,
        type: 'pengeluaran',
      );
      expect(f.unit, 'Semua');
      expect(txs.where(f.matches).map((t) => t.id).toList(), ['02', '03', '05']);
    });

    test('semester 1 + unit Lazisda: Donasi Desember tidak masuk (semester 2)', () {
      // Donasi Lazisda contoh bertanggal 2026-12-20 → semester 2, jadi
      // tidak lolos filter semester 1 (2026-01-01 s.d. 2026-06-30).
      final f = categoryAnalysisFilter(
        period: 'Semester', year: 2026, month: 12, semester: 1,
        type: 'pemasukan', unit: 'Lazisda',
      );
      expect(f.start, '2026-01-01');
      expect(f.end, '2026-06-30');
      expect(txs.where(f.matches).toList(), isEmpty);
    });

    test('tahunan + unit MA Al-Ihsan: hanya Gaji Guru MA', () {
      final f = categoryAnalysisFilter(
        period: 'Tahunan', year: 2026, month: 12, semester: 1,
        type: 'pengeluaran', unit: 'MA Al-Ihsan',
      );
      expect(f.start, '2026-01-01');
      expect(f.end, '2026-12-31');
      expect(txs.where(f.matches).map((t) => t.id).toList(), ['03']);
    });

    test('label filter menyebut unit', () {
      final f = categoryAnalysisFilter(
        period: 'Bulanan', year: 2026, month: 12, semester: 1,
        type: 'pemasukan', unit: 'MTs Al-Ihsan',
      );
      expect(f.label(), contains('MTs Al-Ihsan'));
    });
  });

  group('drill-down v1.3.1 — ketuk kategori membawa unit + kategori', () {
    test('copyWith(category) mempertahankan unit, jenis, dan rentang', () {
      final f = categoryAnalysisFilter(
        period: 'Bulanan', year: 2026, month: 12, semester: 1,
        type: 'pengeluaran', unit: 'MTs Al-Ihsan',
      );
      // Inilah yang dikirim ke '/transactions' saat ketuk kategori.
      final detail = f.copyWith(category: 'ATK');
      expect(detail.unit, 'MTs Al-Ihsan');
      expect(detail.category, 'ATK');
      expect(detail.type, 'pengeluaran');
      expect(detail.start, f.start);
      expect(detail.end, f.end);
    });

    test('rincian unit + kategori hanya berisi ATK MTs Al-Ihsan', () {
      final txs = [
        _tx(id: '02', type: 'pengeluaran', category: 'ATK', unit: 'MTs Al-Ihsan', amount: 250000, date: '2026-12-03'),
        _tx(id: '05', type: 'pengeluaran', category: 'ATK', unit: 'Kesslog', amount: 150000, date: '2026-12-10'),
        _tx(id: '06', type: 'pengeluaran', category: 'Gaji Guru', unit: 'MTs Al-Ihsan', amount: 1000000, date: '2026-12-05'),
      ];
      final f = categoryAnalysisFilter(
        period: 'Bulanan', year: 2026, month: 12, semester: 1,
        type: 'pengeluaran', unit: 'MTs Al-Ihsan',
      ).copyWith(category: 'ATK');
      expect(txs.where(f.matches).map((t) => t.id).toList(), ['02']);
    });
  });

  group('categoryAnalysisUnitArg v1.3.1 — arguments rute /category-analysis', () {
    test('nama unit String diteruskan', () {
      expect(categoryAnalysisUnitArg('MTs Al-Ihsan'), 'MTs Al-Ihsan');
    });

    test('tanpa arguments (null) → semua unit', () {
      expect(categoryAnalysisUnitArg(null), isNull);
    });

    test('String kosong / spasi saja → semua unit', () {
      expect(categoryAnalysisUnitArg(''), isNull);
      expect(categoryAnalysisUnitArg('   '), isNull);
    });

    test('bukan String (mis. TxFilter) → semua unit, tidak crash', () {
      expect(categoryAnalysisUnitArg(const TxFilter()), isNull);
      expect(categoryAnalysisUnitArg(42), isNull);
    });
  });
}
