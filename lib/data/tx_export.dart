import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/theme.dart';
import '../data/logo_asset.dart';
import '../data/report_excel.dart';
import '../data/report_pdf.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

/// Export transaksi hasil filter aktif (v1.2.0): PDF / Excel / CSV.
/// Data yang diekspor HANYA transaksi yang lolos filter — bukan seluruh data.
/// Judul file & isi laporan mencantumkan filter yang dipakai.
///
/// Dipakai layar Transaksi dan Analisis Kategori. Menampilkan dialog pilih
/// format + indikator proses selama file dibuat.
Future<void> exportFilteredTransactions(
  BuildContext context, {
  required TxFilter filter,
  String fileBase = 'transaksi',
}) async {
  final choice = await showDialog<String>(
    context: context,
    builder: (c) => SimpleDialog(
      title: const Text('Export hasil filter'),
      children: [
        SimpleDialogOption(
          onPressed: () => Navigator.pop(c, 'pdf'),
          child: const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Text('PDF (A4)')),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(c, 'excel'),
          child: const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Text('Excel (.xlsx)')),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(c, 'csv'),
          child: const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Text('CSV')),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;

  // Indikator proses selama file dibuat.
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (c) => const AlertDialog(
      content: Row(children: [
        CircularProgressIndicator(),
        SizedBox(width: 16),
        Expanded(child: Text('Membuat file export...')),
      ]),
    ),
  );
  try {
    final repo = context.read<AppState>().repo;
    final txs = await repo.listTransactionsFiltered(filter);
    final recorded = txs.where((t) => t.status == 'tercatat').toList()
      ..sort((a, b) => a.date.compareTo(b.date) == 0 ? a.number.compareTo(b.number) : a.date.compareTo(b.date));
    final range = filter.dateRange;
    final start = range?.start ?? '0000-01-01';
    final endExclusive = range == null ? '9999-12-31' : _dayAfter(range.end);
    final cf = await repo.cashFlow(start, endExclusive);
    final org = await repo.orgProfile();
    final bendahara = await repo.nameByRole('bendahara');
    final ketua = await repo.nameByRole('ketua');
    final summary = summarizeByCategory(recorded);
    final detailRows = statementRows(recorded, cf.opening);
    final income = summary.totalIncome;
    final expense = summary.totalExpense;
    final label = filter.label();
    final suffix = range == null
        ? 'semua'
        : '${range.start}_sd_${range.end}';
    final fileName = '$fileBase-$suffix';
    final filterLabel = filter.hasFilter ? label : '';

    if (choice == 'pdf') {
      final bytes = await buildReportPdf(PdfReportData(
        orgName: org.name,
        orgAddress: org.address,
        orgPhone: org.phone,
        logoBytes: yayasanLogoBytes,
        periodLabel: label,
        reportTitle: 'LAPORAN TRANSAKSI',
        reportDate: formatTanggal(DateTime.now()),
        income: income, expense: expense, balance: cf.opening + income - expense,
        openingBalance: cf.opening,
        detailRows: detailRows,
        incomeByCategory: summary.income,
        expenseByCategory: summary.expense,
        bendaharaName: bendahara,
        ketuaName: ketua,
        filterLabel: filterLabel,
      ));
      await _saveBytes(context, bytes, '$fileName.pdf', 'pdf', 'PDF');
    } else if (choice == 'excel') {
      final bytes = buildReportExcel(
        orgName: org.name,
        periodLabel: label,
        income: income, expense: expense, balance: cf.opening + income - expense,
        incomeByCategory: summary.income,
        expenseByCategory: summary.expense,
        openingBalance: cf.opening,
        detailRows: detailRows,
        filterLabel: filterLabel,
      );
      if (bytes == null) throw StateError('Gagal membuat file Excel (encode mengembalikan null).');
      await _saveBytes(context, Uint8List.fromList(bytes), '$fileName.xlsx', 'xlsx', 'Excel');
    } else {
      final buf = StringBuffer();
      buf.writeln('Daftar Transaksi ${org.name}');
      buf.writeln('Filter;$label');
      buf.writeln('Total Pemasukan;$income');
      buf.writeln('Total Pengeluaran;$expense');
      buf.writeln('Saldo Akhir;${cf.opening + income - expense}');
      buf.writeln('');
      buf.writeln('Tanggal;Nomor;Uraian;Unit;Debet;Kredit;Saldo');
      buf.writeln(';;;Saldo Awal;;;${cf.opening}');
      for (final r in detailRows) {
        buf.writeln('${r.date};${r.number};${r.description};${r.unit};${r.debit};${r.credit};${r.balance}');
      }
      buf.writeln(';;;Saldo Akhir;;;${cf.opening + income - expense}');
      await _saveBytes(context, Uint8List.fromList(buf.toString().codeUnits), '$fileName.csv', 'csv', 'CSV');
    }
  } catch (e) {
    if (context.mounted) showSnack(context, 'Export gagal: $e', error: true);
  } finally {
    if (context.mounted) Navigator.pop(context); // tutup dialog proses
  }
}

String _dayAfter(String ymd) {
  final d = DateTime.parse(ymd).add(const Duration(days: 1));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

Future<void> _saveBytes(BuildContext context, Uint8List bytes, String fileName, String ext, String label) async {
  final saved = await FilePicker.platform.saveFile(fileName: fileName, type: FileType.custom, allowedExtensions: [ext], bytes: bytes);
  if (saved != null) {
    if (context.mounted) showSnack(context, 'File $label tersimpan: $saved');
    return;
  }
  final tmp = File('${Directory.systemTemp.path}/$fileName');
  await tmp.writeAsBytes(bytes);
  await Share.shareXFiles([XFile(tmp.path)], text: 'DaFin — $label');
}
