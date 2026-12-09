import 'package:excel/excel.dart';
import 'report_pdf.dart';

/// Bangun file Excel (.xlsx) laporan keuangan (v1.1.0): hanya 2 sheet —
/// 'Kesimpulan' (total + % per kategori, surplus/defisit) dan 'Rincian'
/// (debet/kredit/saldo berjalan). Neraca, Trial Balance, dan Arus Kas
/// dihapus dari Laporan (sama seperti layar & PDF).
/// Mengembalikan byte .xlsx (atau null bila encode gagal) — pemanggil yang
/// menyimpan/membagikannya.
List<int>? buildReportExcel({
  required String orgName,
  required String periodLabel,
  required int income,
  required int expense,
  required int balance,
  required List<CategoryRow> incomeByCategory,
  required List<CategoryRow> expenseByCategory,
  required int openingBalance,
  required List<DetailRow> detailRows,
  String filterLabel = '',
}) {
  final excel = Excel.createExcel();

  void put(Sheet s, int col, int row, Object value) {
    final cell = s.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row));
    cell.value = value is int ? IntCellValue(value) : TextCellValue(value.toString());
  }

  void header(Sheet s, List<String> titles) {
    for (var i = 0; i < titles.length; i++) {
      put(s, i, 0, titles[i]);
    }
  }

  // --- Kesimpulan ---
  final kesimpulan = excel['Kesimpulan'];
  put(kesimpulan, 0, 0, orgName);
  put(kesimpulan, 0, 1, 'Laporan Keuangan — $periodLabel');
  if (filterLabel.isNotEmpty) put(kesimpulan, 0, 2, 'Filter: $filterLabel');
  final summaryRows = [
    ['Total Pemasukan', income],
    ['Total Pengeluaran', expense],
    ['Surplus / (Defisit)', income - expense],
    ['Saldo Akhir (Kas & Bank)', balance],
  ];
  for (var i = 0; i < summaryRows.length; i++) {
    put(kesimpulan, 0, 3 + i, summaryRows[i][0] as String);
    put(kesimpulan, 1, 3 + i, summaryRows[i][1] as int);
  }
  var r = 3 + summaryRows.length + 1;
  put(kesimpulan, 0, r, 'Pemasukan per Kategori');
  r++;
  // Header tabel kategori (ditulis di baris berjalan, bukan baris 0).
  put(kesimpulan, 0, r, 'Kategori');
  put(kesimpulan, 1, r, 'Jumlah (Rp)');
  put(kesimpulan, 2, r, '%');
  r++;
  for (final c in incomeByCategory) {
    put(kesimpulan, 0, r, c.category);
    put(kesimpulan, 1, r, c.amount);
    put(kesimpulan, 2, r, '${c.percent.toStringAsFixed(1)}%');
    r++;
  }
  put(kesimpulan, 0, r, 'TOTAL Pemasukan');
  put(kesimpulan, 1, r, income);
  put(kesimpulan, 2, r, '100%');
  r += 2;
  put(kesimpulan, 0, r, 'Pengeluaran per Kategori');
  r++;
  put(kesimpulan, 0, r, 'Kategori');
  put(kesimpulan, 1, r, 'Jumlah (Rp)');
  put(kesimpulan, 2, r, '%');
  r++;
  for (final c in expenseByCategory) {
    put(kesimpulan, 0, r, c.category);
    put(kesimpulan, 1, r, c.amount);
    put(kesimpulan, 2, r, '${c.percent.toStringAsFixed(1)}%');
    r++;
  }
  put(kesimpulan, 0, r, 'TOTAL Pengeluaran');
  put(kesimpulan, 1, r, expense);
  put(kesimpulan, 2, r, '100%');

  // --- Rincian (debet/kredit/saldo berjalan) ---
  final rincian = excel['Rincian'];
  header(rincian, ['Tanggal', 'Nomor', 'Uraian', 'Unit', 'Debet (Rp)', 'Kredit (Rp)', 'Saldo (Rp)']);
  put(rincian, 0, 1, '');
  put(rincian, 1, 1, '');
  put(rincian, 2, 1, 'Saldo Awal');
  put(rincian, 3, 1, '');
  put(rincian, 4, 1, 0);
  put(rincian, 5, 1, 0);
  put(rincian, 6, 1, openingBalance);
  for (var i = 0; i < detailRows.length; i++) {
    final d = detailRows[i];
    final row = 2 + i;
    put(rincian, 0, row, d.date);
    put(rincian, 1, row, d.number);
    put(rincian, 2, row, d.description);
    put(rincian, 3, row, d.unit);
    put(rincian, 4, row, d.debit);
    put(rincian, 5, row, d.credit);
    put(rincian, 6, row, d.balance);
  }
  final last = 2 + detailRows.length;
  put(rincian, 0, last, '');
  put(rincian, 1, last, '');
  put(rincian, 2, last, 'Saldo Akhir');
  put(rincian, 3, last, '');
  put(rincian, 4, last, detailRows.fold<int>(0, (a, d) => a + d.debit));
  put(rincian, 5, last, detailRows.fold<int>(0, (a, d) => a + d.credit));
  put(rincian, 6, last, balance);

  excel.delete('Sheet1');
  return excel.encode();
}
