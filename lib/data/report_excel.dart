import 'package:excel/excel.dart';

/// Bangun file Excel (.xlsx) laporan keuangan: sheet Ringkasan, Neraca,
/// Trial Balance, Arus Kas, dan Transaksi. Mengembalikan byte .xlsx (atau null
/// bila encode gagal) — pemanggil yang menyimpan/membagikannya.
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
  required ({
    int opening, int closing, int netChange, int check,
    List<({String label, int amount})> operatingIn,
    List<({String label, int amount})> operatingOut,
    List<({String label, int amount})> investingIn,
    List<({String label, int amount})> investingOut,
    List<({String label, int amount})> financingIn,
    List<({String label, int amount})> financingOut,
  }) cashFlow,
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

  // --- Arus Kas (v1.0.6) ---
  final cf = excel['Arus Kas'];
  header(cf, ['Uraian', 'Jumlah (Rp)']);
  final cfRows = <List<Object>>[
    ['Saldo Awal Kas & Bank', cashFlow.opening],
    ['A. Arus Kas dari Aktivitas Operasi', ''],
    ...cashFlow.operatingIn.map((r) => [r.label, r.amount]),
    ['Jumlah Arus Masuk Operasi', cashFlow.operatingIn.fold<int>(0, (a, r) => a + r.amount)],
    ...cashFlow.operatingOut.map((r) => [r.label, r.amount]),
    ['Jumlah Arus Keluar Operasi', cashFlow.operatingOut.fold<int>(0, (a, r) => a + r.amount)],
    ['Arus Kas Bersih dari Operasi', cashFlow.operatingIn.fold<int>(0, (a, r) => a + r.amount) - cashFlow.operatingOut.fold<int>(0, (a, r) => a + r.amount)],
    ['B. Arus Kas dari Aktivitas Investasi', ''],
    ...cashFlow.investingIn.map((r) => [r.label, r.amount]),
    ...cashFlow.investingOut.map((r) => [r.label, r.amount]),
    ['Arus Kas Bersih dari Investasi', cashFlow.investingIn.fold<int>(0, (a, r) => a + r.amount) - cashFlow.investingOut.fold<int>(0, (a, r) => a + r.amount)],
    ['C. Arus Kas dari Aktivitas Pendanaan', ''],
    ...cashFlow.financingIn.map((r) => [r.label, r.amount]),
    ...cashFlow.financingOut.map((r) => [r.label, r.amount]),
    ['Arus Kas Bersih dari Pendanaan', cashFlow.financingIn.fold<int>(0, (a, r) => a + r.amount) - cashFlow.financingOut.fold<int>(0, (a, r) => a + r.amount)],
    ['Kenaikan (Penurunan) Kas Bersih', cashFlow.netChange],
    ['Saldo Akhir Kas & Bank', cashFlow.closing],
    ['Selisih Rekonsiliasi (harus 0)', cashFlow.check],
  ];
  for (var i = 0; i < cfRows.length; i++) {
    put(cf, 0, 1 + i, cfRows[i][0]);
    if (cfRows[i][1] is int) put(cf, 1, 1 + i, cfRows[i][1] as int);
  }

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
