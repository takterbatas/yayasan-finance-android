import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../core/theme.dart';

/// Data yang dibutuhkan laporan PDF (sudah dihitung dari DB oleh pemanggil).
class PdfReportData {
  final String orgName;
  final String periodLabel;
  final int income;
  final int expense;
  final int balance;
  final int budgetAmount;
  final int budgetRealized;
  final int cash;
  final int receivable;
  final int payable;
  final int netAssets;
  final List<({String account, int debit, int credit})> trialRows;
  final int totalDebit;
  final int totalCredit;
  // Laporan Arus Kas formal (v1.0.6) — sudah dihitung dari DB oleh pemanggil.
  final ({
    int opening, int closing, int netChange, int check,
    List<({String label, int amount})> operatingIn,
    List<({String label, int amount})> operatingOut,
    List<({String label, int amount})> investingIn,
    List<({String label, int amount})> investingOut,
    List<({String label, int amount})> financingIn,
    List<({String label, int amount})> financingOut,
  }) cashFlow;
  const PdfReportData({
    required this.orgName,
    required this.periodLabel,
    required this.income,
    required this.expense,
    required this.balance,
    required this.budgetAmount,
    required this.budgetRealized,
    required this.cash,
    required this.receivable,
    required this.payable,
    required this.netAssets,
    required this.trialRows,
    required this.totalDebit,
    required this.totalCredit,
    required this.cashFlow,
  });
}

/// Bangun file PDF laporan keuangan (kop yayasan, ringkasan, neraca,
/// trial balance). Mengembalikan byte PDF — pemanggil yang menyimpan/
/// membagikannya. Murni fungsi pembentuk dokumen (tanpa akses DB).
Future<Uint8List> buildReportPdf(PdfReportData d) async {
  final doc = pw.Document();
  final headerStyle = pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900);
  final sectionStyle = pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900);
  final cellStyle = pw.TextStyle(fontSize: 10);
  final cellBold = pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold);

  pw.Widget moneyTable(List<List<String>> rows) => pw.Table.fromTextArray(
        headers: const ['Uraian', 'Jumlah'],
        data: rows,
        headerStyle: cellBold,
        cellStyle: cellStyle,
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
        cellAlignment: pw.Alignment.centerLeft,
        cellAlignments: {1: pw.Alignment.centerRight},
      );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      header: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(d.orgName, style: headerStyle),
          pw.Text('Laporan Keuangan — ${d.periodLabel}', style: pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
          pw.SizedBox(height: 4),
          pw.Divider(color: PdfColors.blue900, thickness: 1.5),
          pw.SizedBox(height: 8),
        ],
      ),
      footer: (ctx) => pw.Column(children: [
        pw.Divider(),
        pw.Text('Yayasan Finance — dibuat otomatis dari database lokal. Halaman ${ctx.pageNumber} dari ${ctx.pagesCount}.',
            style: pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
      ]),
      build: (ctx) => [
        pw.Text('Ringkasan', style: sectionStyle),
        pw.SizedBox(height: 6),
        moneyTable([
          ['Total Pemasukan', formatRp(d.income)],
          ['Total Pengeluaran', formatRp(d.expense)],
          ['Saldo Akhir (Kas & Bank)', formatRp(d.balance)],
          ['Anggaran', formatRp(d.budgetAmount)],
          ['Realisasi Anggaran', formatRp(d.budgetRealized)],
        ]),
        pw.SizedBox(height: 16),
        pw.Text('Neraca (Posisi Keuangan)', style: sectionStyle),
        pw.SizedBox(height: 6),
        moneyTable([
          ['Aset — Kas & Bank', formatRp(d.cash)],
          ['Aset — Piutang (sisa)', formatRp(d.receivable)],
          ['Total Aset', formatRp(d.cash + d.receivable)],
          ['Kewajiban — Utang (sisa)', formatRp(d.payable)],
          ['Aset Neto (Aset − Kewajiban)', formatRp(d.netAssets)],
        ]),
        pw.SizedBox(height: 16),
        pw.Text('Trial Balance (Neraca Saldo)', style: sectionStyle),
        pw.SizedBox(height: 6),
        pw.Table.fromTextArray(
          headers: const ['Akun', 'Debit', 'Kredit'],
          data: [
            ...d.trialRows.map((r) => [r.account, formatRp(r.debit), formatRp(r.credit)]),
            ['TOTAL', formatRp(d.totalDebit), formatRp(d.totalCredit)],
          ],
          headerStyle: cellBold,
          cellStyle: cellStyle,
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
          cellAlignment: pw.Alignment.centerLeft,
          cellAlignments: {1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight},
        ),
        pw.SizedBox(height: 8),
        pw.Text(
          d.totalDebit == d.totalCredit
              ? 'Total debit = total kredit — jurnal seimbang.'
              : 'PERINGATAN: total debit TIDAK sama dengan total kredit — periksa jurnal.',
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold,
              color: d.totalDebit == d.totalCredit ? PdfColors.green800 : PdfColors.red800),
        ),
        pw.SizedBox(height: 8),
        pw.Text('Catatan: semua angka dihitung dari transaksi berstatus Disetujui di database lokal. Piutang/utang yang belum dibayar tidak dihitung sebagai kas.',
            style: pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
        pw.SizedBox(height: 16),
        pw.Text('Laporan Arus Kas', style: sectionStyle),
        pw.SizedBox(height: 6),
        moneyTable([
          ['Saldo Awal Kas & Bank', formatRp(d.cashFlow.opening)],
          ['A. Arus Kas dari Aktivitas Operasi', ''],
          ...d.cashFlow.operatingIn.map((r) => ['  Arus masuk — ${r.label}', formatRp(r.amount)]),
          ['  Jumlah Arus Masuk Operasi', formatRp(d.cashFlow.operatingIn.fold<int>(0, (a, r) => a + r.amount))],
          ...d.cashFlow.operatingOut.map((r) => ['  Arus keluar — ${r.label}', formatRp(r.amount)]),
          ['  Jumlah Arus Keluar Operasi', formatRp(d.cashFlow.operatingOut.fold<int>(0, (a, r) => a + r.amount))],
          ['  Arus Kas Bersih dari Operasi', formatRp(d.cashFlow.operatingIn.fold<int>(0, (a, r) => a + r.amount) - d.cashFlow.operatingOut.fold<int>(0, (a, r) => a + r.amount))],
          ['B. Arus Kas dari Aktivitas Investasi', ''],
          ...d.cashFlow.investingIn.map((r) => ['  ${r.label}', formatRp(r.amount)]),
          ...d.cashFlow.investingOut.map((r) => ['  ${r.label}', formatRp(r.amount)]),
          ['  Arus Kas Bersih dari Investasi', formatRp(d.cashFlow.investingIn.fold<int>(0, (a, r) => a + r.amount) - d.cashFlow.investingOut.fold<int>(0, (a, r) => a + r.amount))],
          ['C. Arus Kas dari Aktivitas Pendanaan', ''],
          ...d.cashFlow.financingIn.map((r) => ['  ${r.label}', formatRp(r.amount)]),
          ...d.cashFlow.financingOut.map((r) => ['  ${r.label}', formatRp(r.amount)]),
          ['  Arus Kas Bersih dari Pendanaan', formatRp(d.cashFlow.financingIn.fold<int>(0, (a, r) => a + r.amount) - d.cashFlow.financingOut.fold<int>(0, (a, r) => a + r.amount))],
          ['Kenaikan (Penurunan) Kas Bersih', formatRp(d.cashFlow.netChange)],
          ['Saldo Akhir Kas & Bank', formatRp(d.cashFlow.closing)],
        ]),
        pw.SizedBox(height: 8),
        pw.Text(
          d.cashFlow.check == 0
              ? 'Saldo akhir cocok dengan total saldo rekening Kas & Bank (selisih Rp 0).'
              : 'PERINGATAN: saldo akhir TIDAK cocok dengan rekening (selisih ${formatRp(d.cashFlow.check)}) — periksa transaksi/saldo.',
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold,
              color: d.cashFlow.check == 0 ? PdfColors.green800 : PdfColors.red800),
        ),
      ],
    ),
  );
  return doc.save();
}
