import 'dart:typed_data';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/logo.dart';
import '../core/theme.dart';
import '../data/logo_asset.dart';
import '../data/report_excel.dart';
import '../data/report_pdf.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

/// Layar Cetak Laporan (v1.2.0): pratinjau laporan resmi tersendiri —
/// kop berlogo, ringkasan, kesimpulan per kategori, rincian transaksi,
/// tanda tangan — lalu unduh PDF (A4) atau Excel.
/// BUKAN halaman ke-3 dari laporan berganti (koreksi user 2026-12-09:
/// TIDAK ADA laporan 3 halaman). PDF selalu A4 — pilihan F4 dihapus.
class PrintReportScreen extends StatefulWidget {
  const PrintReportScreen({super.key});
  @override
  State<PrintReportScreen> createState() => _PrintReportScreenState();
}

class _PrintReportScreenState extends State<PrintReportScreen> {
  String _period = 'Bulanan';
  int _year = DateTime.now().year;
  int _month = DateTime.now().month;
  int _semester = 1;
  bool _exporting = false;
  Future<List<Object?>>? _future;

  static const _bulan = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

  @override
  void initState() {
    super.initState();
    _future = _buildFuture();
  }

  String get periodLabel => switch (_period) {
        'Bulanan' => '${_bulan[_month - 1]} $_year',
        'Semester' => 'Semester $_semester $_year',
        _ => 'Tahun $_year',
      };

  String get reportTitle => switch (_period) {
        'Bulanan' => 'LAPORAN KEUANGAN BULANAN',
        'Semester' => 'LAPORAN KEUANGAN SEMESTER $_semester',
        _ => 'LAPORAN KEUANGAN TAHUNAN',
      };

  String _periodStart() {
    if (_period == 'Bulanan') return '$_year-${_month.toString().padLeft(2, '0')}-01';
    if (_period == 'Semester') return _semester == 1 ? '$_year-01-01' : '$_year-07-01';
    return '$_year-01-01';
  }

  String _periodEnd() {
    if (_period == 'Bulanan') {
      final y = _month == 12 ? _year + 1 : _year;
      final m = _month == 12 ? 1 : _month + 1;
      return '$y-${m.toString().padLeft(2, '0')}-01';
    }
    if (_period == 'Semester') return _semester == 1 ? '$_year-07-01' : '${_year + 1}-01-01';
    return '${_year + 1}-01-01';
  }

  String get fileSuffix => switch (_period) {
        'Bulanan' => '$_year-${_month.toString().padLeft(2, '0')}',
        'Semester' => '$_year-semester-$_semester',
        _ => '$_year-tahun',
      };

  Future<List<Object?>> _buildFuture() {
    final repo = context.read<AppState>().repo;
    return Future.wait([
      repo.summary(),
      repo.listTransactions(),
      repo.cashFlow(_periodStart(), _periodEnd()),
      repo.orgProfile(),
      repo.nameByRole('bendahara'),
      repo.nameByRole('ketua'),
      repo.monthly(_year),
      repo.monthly(_year - 1),
    ]);
  }

  void _refresh() => setState(() => _future = _buildFuture());

  Iterable<Tx> _inPeriod(List<Tx> txs) {
    final start = _periodStart();
    final end = _periodEnd();
    return txs.where((t) => t.status == 'tercatat' && t.date.compareTo(start) >= 0 && t.date.compareTo(end) < 0);
  }

  Future<void> _saveBytes(Uint8List bytes, String fileName, String ext, String label) async {
    final saved = await FilePicker.platform.saveFile(fileName: fileName, type: FileType.custom, allowedExtensions: [ext], bytes: bytes);
    if (saved != null) {
      if (mounted) showSnack(context, 'Laporan $label tersimpan: $saved');
      return;
    }
    final tmp = File('${Directory.systemTemp.path}/$fileName');
    await tmp.writeAsBytes(bytes);
    await Share.shareXFiles([XFile(tmp.path)], text: 'Laporan Keuangan DaFin');
  }

  Future<void> _exportPdf(_PrintData d) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final bytes = await buildReportPdf(PdfReportData(
        orgName: d.org.name,
        orgAddress: d.org.address,
        orgPhone: d.org.phone,
        logoBytes: yayasanLogoBytes,
        periodLabel: periodLabel,
        reportTitle: reportTitle,
        reportDate: formatTanggal(DateTime.now()),
        income: d.income, expense: d.expense, balance: d.balance,
        openingBalance: d.opening,
        detailRows: d.detailRows,
        incomeByCategory: d.summary.income,
        expenseByCategory: d.summary.expense,
        monthlyBars: d.monthlyBars,
        bendaharaName: d.bendaharaName,
        ketuaName: d.ketuaName,
      ));
      await _saveBytes(bytes, 'laporan-keuangan-$fileSuffix.pdf', 'pdf', 'PDF');
    } catch (e) {
      if (mounted) showSnack(context, 'Export PDF gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportExcel(_PrintData d) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final bytes = buildReportExcel(
        orgName: d.org.name,
        periodLabel: periodLabel,
        income: d.income, expense: d.expense, balance: d.balance,
        incomeByCategory: d.summary.income,
        expenseByCategory: d.summary.expense,
        openingBalance: d.opening,
        detailRows: d.detailRows,
      );
      if (bytes == null) throw StateError('Gagal membuat file Excel.');
      await _saveBytes(Uint8List.fromList(bytes), 'laporan-keuangan-$fileSuffix.xlsx', 'xlsx', 'Excel');
    } catch (e) {
      if (mounted) showSnack(context, 'Export Excel gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final years = [for (var y = 2024; y <= now.year + 1; y++) y];
    return Scaffold(
      appBar: AppBar(title: const Text('Cetak Laporan')),
      body: FutureBuilder<List<Object?>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return ListView(padding: scrollBottomPadding(context, base: 32), children: const [
              SkeletonBox(width: double.infinity, height: 48, radius: 12),
              SizedBox(height: 12),
              SkeletonBox(width: double.infinity, height: 300, radius: 14),
              SizedBox(height: 12),
              SkeletonBox(width: double.infinity, height: 48, radius: 12),
            ]);
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.error_outline, size: 48, color: AppColors.error),
                  const SizedBox(height: 12),
                  Text('Gagal memuat: ${snap.error}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 14)),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh), label: const Text('Coba lagi')),
                ]),
              ),
            );
          }
          final s = snap.data![0] as ({int income, int expense, int balance});
          final txs = snap.data![1] as List<Tx>;
          final cf = snap.data![2] as ({
            int opening, int closing, int netChange, int check,
            List<({String label, int amount})> operatingIn,
            List<({String label, int amount})> operatingOut,
            List<({String label, int amount})> investingIn,
            List<({String label, int amount})> investingOut,
            List<({String label, int amount})> financingIn,
            List<({String label, int amount})> financingOut,
          });
          final org = snap.data![3] as OrgProfile;
          final bendaharaName = snap.data![4] as String?;
          final ketuaName = snap.data![5] as String?;
          final monthlyThis = snap.data![6] as List<({String label, int income, int expense})>;
          final monthlyPrev = snap.data![7] as List<({String label, int income, int expense})>;
          final inPeriodTxs = _inPeriod(txs).toList()
            ..sort((a, b) => a.date.compareTo(b.date) == 0 ? a.number.compareTo(b.number) : a.date.compareTo(b.date));
          final income = inPeriodTxs.where((t) => t.isIncome).fold<int>(0, (a, t) => a + t.amount);
          final expense = inPeriodTxs.where((t) => !t.isIncome).fold<int>(0, (a, t) => a + t.amount);
          final summary = summarizeByCategory(inPeriodTxs);
          final bars = chartMonths(thisYear: monthlyThis, prevYear: monthlyPrev, year: _year, month: _month, period: _period, semester: _semester);
          final detailRows = statementRows(inPeriodTxs, cf.opening);
          final d = _PrintData(
            income: income, expense: expense, balance: s.balance, opening: cf.opening,
            summary: summary, detailRows: detailRows, org: org,
            bendaharaName: bendaharaName, ketuaName: ketuaName, monthlyBars: bars,
          );
          final surplus = income - expense;
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final p in ['Bulanan', 'Semester', 'Tahunan'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(p),
                        selected: _period == p,
                        selectedColor: AppColors.primary,
                        labelStyle: TextStyle(color: _period == p ? Colors.white : AppColors.ink),
                        onSelected: (_) => setState(() { _period = p; _refresh(); }),
                      ),
                    ),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Row(children: [
                if (_period == 'Bulanan') ...[
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: _month,
                      decoration: const InputDecoration(),
                      items: List.generate(12, (i) => DropdownMenuItem(value: i + 1, child: Text(_bulan[i]))),
                      onChanged: (v) { setState(() => _month = v ?? _month); _refresh(); },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: _year,
                      decoration: const InputDecoration(),
                      items: years.map((y) => DropdownMenuItem(value: y, child: Text('$y'))).toList(),
                      onChanged: (v) { setState(() => _year = v ?? _year); _refresh(); },
                    ),
                  ),
                ] else if (_period == 'Semester') ...[
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: _semester,
                      decoration: const InputDecoration(),
                      items: const [
                        DropdownMenuItem(value: 1, child: Text('Semester 1 (Jan–Jun)')),
                        DropdownMenuItem(value: 2, child: Text('Semester 2 (Jul–Des)')),
                      ],
                      onChanged: (v) { setState(() => _semester = v ?? _semester); _refresh(); },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: _year,
                      decoration: const InputDecoration(),
                      items: years.map((y) => DropdownMenuItem(value: y, child: Text('$y'))).toList(),
                      onChanged: (v) { setState(() => _year = v ?? _year); _refresh(); },
                    ),
                  ),
                ] else
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: _year,
                      decoration: const InputDecoration(),
                      items: years.map((y) => DropdownMenuItem(value: y, child: Text('Tahun $y'))).toList(),
                      onChanged: (v) { setState(() => _year = v ?? _year); _refresh(); },
                    ),
                  ),
              ]),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      // Kop.
                      Row(children: [
                        const YayasanLogo(size: 52),
                        const SizedBox(width: 10),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(org.name.toUpperCase(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.navy)),
                          if (org.address.isNotEmpty) Text(org.address, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                          if (org.phone.isNotEmpty) Text('Telp ${org.phone}', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                        ])),
                      ]),
                      const Divider(height: 20, thickness: 2, color: AppColors.navy),
                      Center(child: Text(reportTitle, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.navy))),
                      Center(child: Text('Periode $periodLabel', style: const TextStyle(fontSize: 13))),
                      const SizedBox(height: 14),
                      // Ringkasan.
                      _previewRow('Total Pemasukan', formatRp(income)),
                      _previewRow('Total Pengeluaran', formatRp(expense)),
                      _previewRow(surplus >= 0 ? 'Surplus' : 'Defisit', formatRp(surplus.abs()), bold: true),
                      _previewRow('Saldo Akhir (Kas & Bank)', formatRp(s.balance), bold: true),
                      const Divider(height: 24),
                      const Text('Kesimpulan per Kategori', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      if (summary.income.isEmpty && summary.expense.isEmpty)
                        const Text('Belum ada transaksi pada periode ini.', style: TextStyle(color: AppColors.muted))
                      else ...[
                        ...summary.income.map((c) => _previewRow('${c.category} (masuk)', '${formatRp(c.amount)} • ${c.percent.toStringAsFixed(1)}%')),
                        ...summary.expense.map((c) => _previewRow('${c.category} (keluar)', '${formatRp(c.amount)} • ${c.percent.toStringAsFixed(1)}%')),
                      ],
                      const Divider(height: 24),
                      Text('Rincian Transaksi (${detailRows.length})', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text('Saldo Awal: ${formatRp(cf.opening)}', style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                      const SizedBox(height: 8),
                      if (detailRows.isEmpty)
                        const Text('Belum ada transaksi pada periode ini.', style: TextStyle(color: AppColors.muted))
                      else
                        ...detailRows.take(10).map((r) => Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(children: [
                                Expanded(child: Text('${r.date} • ${r.description}', style: const TextStyle(fontSize: 13))),
                                Text(r.debit > 0 ? '+ ${formatRp(r.debit)}' : '− ${formatRp(r.credit)}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: r.debit > 0 ? AppColors.teal : AppColors.error)),
                              ]),
                            )),
                      if (detailRows.length > 10)
                        Text('... dan ${detailRows.length - 10} transaksi lainnya (lengkap di PDF).', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                      const Divider(height: 24),
                      Text('Tanggal laporan: ${formatTanggal(DateTime.now())}', style: const TextStyle(fontSize: 13)),
                      const SizedBox(height: 16),
                      Row(children: [
                        Expanded(child: _ttd('Dibuat oleh,', 'Bendahara Umum', bendaharaName)),
                        Expanded(child: _ttd('Mengetahui,', 'Ketua Yayasan', ketuaName)),
                      ]),
                    ]),
                  ),
                ),
              ),
            ),
            SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _exporting ? null : () => _exportPdf(d),
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: Text(_exporting ? 'Memproses...' : 'Unduh PDF (A4)'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _exporting ? null : () => _exportExcel(d),
                    icon: const Icon(Icons.table_chart_outlined),
                    label: const Text('Export Excel'),
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  ),
                ),
              ]),
            ),
          ]);
        },
      ),
    );
  }

  Widget _previewRow(String label, String value, {bool bold = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 14, fontWeight: bold ? FontWeight.w700 : FontWeight.w400))),
          Text(value, style: TextStyle(fontSize: 14, fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
        ]),
      );

  Widget _ttd(String role, String title, String? name) => Column(children: [
        Text(role, style: const TextStyle(fontSize: 12)),
        Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        const SizedBox(height: 44),
        Text(name ?? '(............................)', style: const TextStyle(fontSize: 12)),
      ]);
}

class _PrintData {
  final int income;
  final int expense;
  final int balance;
  final int opening;
  final ({List<CategoryRow> income, List<CategoryRow> expense, int totalIncome, int totalExpense}) summary;
  final List<DetailRow> detailRows;
  final OrgProfile org;
  final String? bendaharaName;
  final String? ketuaName;
  final List<MonthlyBar> monthlyBars;
  const _PrintData({
    required this.income,
    required this.expense,
    required this.balance,
    required this.opening,
    required this.summary,
    required this.detailRows,
    required this.org,
    this.bendaharaName,
    this.ketuaName,
    required this.monthlyBars,
  });
}
