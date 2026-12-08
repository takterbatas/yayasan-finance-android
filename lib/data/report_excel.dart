import 'package:excel/excel.dart';

/// Bangun file Excel (.xlsx) laporan keuangan: sheet Ringkasan, Neraca,
/// Trial Balance, dan Transaksi. Mengembalikan byte .xlsx (atau null bila
/// encode gagal) — pemanggil yang menyimpan/membagikannya.
List<int>? buildReportExcel({
  required String orgName,
  required String periodLabel,
  required int income,
  required int expense,
  required int balance,
  required int budgetAmount,
  required int budgetRealized,
  required int cash,
  required int receivable,
  required int payable,
  required int netAssets,
  required List<({String account, int debit, int credit})> trialRows,
  required int totalDebit,
  required int totalCredit,
  required List<({String number, String date, String type, String category, String party, int amount})> txs,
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

  // --- Ringkasan ---
  final ringkasan = excel['Ringkasan'];
  put(ringkasan, 0, 0, orgName);
  put(ringkasan, 0, 1, 'Laporan Keuangan — $periodLabel');
  final summaryRows = [
    ['Total Pemasukan', income],
    ['Total Pengeluaran', expense],
    ['Saldo Akhir (Kas & Bank)', balance],
    ['Anggaran', budgetAmount],
    ['Realisasi Anggaran', budgetRealized],
  ];
  for (var i = 0; i < summaryRows.length; i++) {
    put(ringkasan, 0, 3 + i, summaryRows[i][0] as String);
    put(ringkasan, 1, 3 + i, summaryRows[i][1] as int);
  }

  // --- Neraca ---
  final neraca = excel['Neraca'];
  header(neraca, ['Uraian', 'Jumlah (Rp)']);
  final neracaRows = [
    ['Aset — Kas & Bank', cash],
    ['Aset — Piutang (sisa)', receivable],
    ['Total Aset', cash + receivable],
    ['Kewajiban — Utang (sisa)', payable],
    ['Aset Neto (Aset - Kewajiban)', netAssets],
  ];
  for (var i = 0; i < neracaRows.length; i++) {
    put(neraca, 0, 1 + i, neracaRows[i][0] as String);
    put(neraca, 1, 1 + i, neracaRows[i][1] as int);
  }

  // --- Trial Balance ---
  final tb = excel['Trial Balance'];
  header(tb, ['Akun', 'Debit (Rp)', 'Kredit (Rp)']);
  for (var i = 0; i < trialRows.length; i++) {
    put(tb, 0, 1 + i, trialRows[i].account);
    put(tb, 1, 1 + i, trialRows[i].debit);
    put(tb, 2, 1 + i, trialRows[i].credit);
  }
  final totalRow = trialRows.length + 1;
  put(tb, 0, totalRow, 'TOTAL');
  put(tb, 1, totalRow, totalDebit);
  put(tb, 2, totalRow, totalCredit);

  // --- Transaksi (periode yang dipilih, hanya yang Disetujui) ---
  final trx = excel['Transaksi'];
  header(trx, ['Nomor', 'Tanggal', 'Jenis', 'Kategori', 'Pihak', 'Jumlah (Rp)']);
  for (var i = 0; i < txs.length; i++) {
    final t = txs[i];
    put(trx, 0, 1 + i, t.number);
    put(trx, 1, 1 + i, t.date);
    put(trx, 2, 1 + i, t.type);
    put(trx, 3, 1 + i, t.category);
    put(trx, 4, 1 + i, t.party);
    put(trx, 5, 1 + i, t.amount);
  }

  excel.delete('Sheet1');
  return excel.encode();
}
