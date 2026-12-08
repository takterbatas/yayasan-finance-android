import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/theme.dart';
import '../data/logo_asset.dart';
import '../data/report_excel.dart';
import '../data/report_pdf.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';
import 'dart:io';
import 'dart:typed_data';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  String _period = 'Bulanan';
  int _year = 2025;
  int _month = 6;
  int _semester = 1; // 1 = Jan–Jun, 2 = Jul–Des
  String _pageSize = 'A4'; // A4 (210×297 mm) atau F4 (210×330 mm)
  String _subView = 'Neraca';
  bool _exporting = false;

  static const _bulan = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

  /// Label periode untuk judul laporan & nama file.
  String get periodLabel => switch (_period) {
        'Bulanan' => '${_bulan[_month - 1]} $_year',
        'Semester' => 'Semester $_semester $_year',
        _ => 'Tahun $_year',
      };

  /// Judul laporan di kop PDF.
  String get reportTitle => switch (_period) {
        'Bulanan' => 'LAPORAN KEUANGAN BULANAN',
        'Semester' => 'LAPORAN KEUANGAN SEMESTER $_semester',
        _ => 'LAPORAN KEUANGAN TAHUNAN',
      };

  /// Akhiran nama file export.
  String get fileSuffix => switch (_period) {
        'Bulanan' => '$_year-${_month.toString().padLeft(2, '0')}',
        'Semester' => '$_year-semester-$_semester',
        _ => '$_year-tahun',
      };

  /// Format halaman PDF: A4 (210×297 mm) atau F4/Folio (210×330 mm).
  PdfPageFormat get pageFormat => _pageSize == 'F4'
      ? PdfPageFormat(210 * PdfPageFormat.mm, 330 * PdfPageFormat.mm)
      : PdfPageFormat.a4;

  /// Transaksi DISETUJUI yang masuk periode yang dipilih.
  Iterable<Tx> inPeriod(List<Tx> txs) {
    if (_period == 'Bulanan') {
      return txs.where((t) => t.date.startsWith('$_year-${_month.toString().padLeft(2, '0')}'));
    }
    if (_period == 'Semester') {
      final start = _periodStart();
      final end = _periodEnd();
      return txs.where((t) => t.date.compareTo(start) >= 0 && t.date.compareTo(end) < 0);
    }
    return txs.where((t) => t.date.startsWith('$_year'));
  }

  Future<List<Tx>> _loadTx() async {
    final all = await context.read<AppState>().repo.listTransactions();
    return all.where((t) => t.status == 'disetujui').toList();
  }

  /// Rentang Arus Kas mengikuti periode yang dipilih (sama seperti donat &
  /// ringkasan): Bulanan = bulan itu, Semester = 6 bulan itu,
  /// Tahunan/Kustom = tahun berjalan.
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

  String _csv(String orgName, List<Tx> txs, int income, int expense, ({
    int opening, int closing, int netChange, int check,
    List<({String label, int amount})> operatingIn,
    List<({String label, int amount})> operatingOut,
    List<({String label, int amount})> investingIn,
    List<({String label, int amount})> investingOut,
    List<({String label, int amount})> financingIn,
    List<({String label, int amount})> financingOut,
  }) cf) {
    final buf = StringBuffer();
    buf.writeln('Laporan Keuangan $orgName');
    buf.writeln('Periode;$periodLabel');
    buf.writeln('Total Pemasukan;$income');
    buf.writeln('Total Pengeluaran;$expense');
    buf.writeln('Saldo Akhir;${income - expense}');
    buf.writeln('');
    buf.writeln('Laporan Arus Kas');
    buf.writeln('Saldo Awal Kas & Bank;${cf.opening}');
    buf.writeln('Arus Masuk Operasi;${cf.operatingIn.fold<int>(0, (a, r) => a + r.amount)}');
    for (final r in cf.operatingIn) { buf.writeln('  ${r.label};${r.amount}'); }
    buf.writeln('Arus Keluar Operasi;${cf.operatingOut.fold<int>(0, (a, r) => a + r.amount)}');
    for (final r in cf.operatingOut) { buf.writeln('  ${r.label};${r.amount}'); }
    buf.writeln('Arus Kas Bersih dari Operasi;${cf.operatingIn.fold<int>(0, (a, r) => a + r.amount) - cf.operatingOut.fold<int>(0, (a, r) => a + r.amount)}');
    buf.writeln('Arus Kas Bersih dari Investasi;${cf.investingIn.fold<int>(0, (a, r) => a + r.amount) - cf.investingOut.fold<int>(0, (a, r) => a + r.amount)}');
    buf.writeln('Arus Kas Bersih dari Pendanaan;${cf.financingIn.fold<int>(0, (a, r) => a + r.amount) - cf.financingOut.fold<int>(0, (a, r) => a + r.amount)}');
    buf.writeln('Kenaikan (Penurunan) Kas Bersih;${cf.netChange}');
    buf.writeln('Saldo Akhir Kas & Bank;${cf.closing}');
    buf.writeln('Selisih Rekonsiliasi (harus 0);${cf.check}');
    buf.writeln('');
    buf.writeln('Nomor;Tanggal;Jenis;Kategori;Pihak;Unit;Jumlah;Metode;Rekening;Status');
    for (final t in txs) {
      buf.writeln('${t.number};${t.date};${t.type};${t.category};${t.party ?? ''};${t.unit};${t.amount};${t.paymentMethod};${t.accountName};${t.status}');
    }
    return buf.toString();
  }

  Future<void> _exportCsv() async {
    setState(() => _exporting = true);
    try {
      final all = await _loadTx();
      // Export mengikuti periode yang dipilih (Bulanan/Semester/Tahunan).
      final txs = inPeriod(all).toList();
      final income = txs.where((t) => t.isIncome).fold<int>(0, (a, t) => a + t.amount);
      final expense = txs.where((t) => !t.isIncome).fold<int>(0, (a, t) => a + t.amount);
      final cf = await context.read<AppState>().repo.cashFlow(_periodStart(), _periodEnd());
      final org = await context.read<AppState>().repo.orgProfile();
      final csv = _csv(org.name, txs, income, expense, cf);
      final fileName = 'laporan-keuangan-$fileSuffix.csv';
      // Simpan lewat pemilih file sistem (SAF) — file CSV nyata diunduh/disimpan pengguna.
      final saved = await FilePicker.platform.saveFile(fileName: fileName, type: FileType.custom, allowedExtensions: ['csv'], bytes: Uint8List.fromList(csv.codeUnits));
      if (saved != null) {
        if (mounted) showSnack(context, 'Laporan CSV tersimpan: $saved');
        return;
      }
      // Fallback: bagikan file lewat share sheet.
      final tmp = File('${Directory.systemTemp.path}/$fileName');
      await tmp.writeAsString(csv);
      await Share.shareXFiles([XFile(tmp.path)], text: 'Laporan Keuangan YaFi');
    } catch (e) {
      if (mounted) showSnack(context, 'Export gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _saveBytes(Uint8List bytes, String fileName, String ext, String label) async {
    final saved = await FilePicker.platform.saveFile(fileName: fileName, type: FileType.custom, allowedExtensions: [ext], bytes: bytes);
    if (saved != null) {
      if (mounted) showSnack(context, 'Laporan $label tersimpan: $saved');
      return;
    }
    final tmp = File('${Directory.systemTemp.path}/$fileName');
    await tmp.writeAsBytes(bytes);
    await Share.shareXFiles([XFile(tmp.path)], text: 'Laporan Keuangan YaFi');
  }

  Future<void> _exportPdf(List<({String account, int debit, int credit})> trial, ({int cash, int receivable, int payable, int netAssets}) bs, int income, int expense, int balance, int anggaran, int realized, ({
    int opening, int closing, int netChange, int check,
    List<({String label, int amount})> operatingIn,
    List<({String label, int amount})> operatingOut,
    List<({String label, int amount})> investingIn,
    List<({String label, int amount})> investingOut,
    List<({String label, int amount})> financingIn,
    List<({String label, int amount})> financingOut,
  }) cf, List<Tx> periodTxs, OrgProfile org, String? bendaharaName, String? ketuaName, List<({String label, int income, int expense})> monthlyBars) async {
    setState(() => _exporting = true);
    try {
      final totalDebit = trial.fold<int>(0, (a, r) => a + r.debit);
      final totalCredit = trial.fold<int>(0, (a, r) => a + r.credit);
      // Rincian urut tanggal menaik; saldo berjalan dari saldo awal periode.
      final sorted = [...periodTxs]..sort((a, b) => a.date.compareTo(b.date) == 0 ? a.number.compareTo(b.number) : a.date.compareTo(b.date));
      final summary = summarizeByCategory(sorted);
      final bytes = await buildReportPdf(PdfReportData(
        orgName: org.name,
        orgAddress: org.address,
        orgPhone: org.phone,
        logoBytes: yayasanLogoBytes,
        periodLabel: periodLabel,
        reportTitle: reportTitle,
        pageFormat: pageFormat,
        monthlyBars: monthlyBars,
        reportDate: formatTanggal(DateTime.now()),
        income: income, expense: expense, balance: balance,
        budgetAmount: anggaran, budgetRealized: realized,
        cash: bs.cash, receivable: bs.receivable, payable: bs.payable, netAssets: bs.netAssets,
        trialRows: trial, totalDebit: totalDebit, totalCredit: totalCredit,
        openingBalance: cf.opening,
        detailRows: statementRows(sorted, cf.opening),
        incomeByCategory: summary.income,
        expenseByCategory: summary.expense,
        bendaharaName: bendaharaName,
        ketuaName: ketuaName,
        cashFlow: cf,
      ));
      final fileName = 'laporan-keuangan-$fileSuffix.pdf';
      await _saveBytes(bytes, fileName, 'pdf', 'PDF');
    } catch (e) {
      if (mounted) showSnack(context, 'Export PDF gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportExcel(List<({String account, int debit, int credit})> trial, ({int cash, int receivable, int payable, int netAssets}) bs, int income, int expense, int balance, int anggaran, int realized, List<Tx> txs, ({
    int opening, int closing, int netChange, int check,
    List<({String label, int amount})> operatingIn,
    List<({String label, int amount})> operatingOut,
    List<({String label, int amount})> investingIn,
    List<({String label, int amount})> investingOut,
    List<({String label, int amount})> financingIn,
    List<({String label, int amount})> financingOut,
  }) cf, String orgName) async {
    setState(() => _exporting = true);
    try {
      final totalDebit = trial.fold<int>(0, (a, r) => a + r.debit);
      final totalCredit = trial.fold<int>(0, (a, r) => a + r.credit);
      final bytes = buildReportExcel(
        orgName: orgName,
        periodLabel: periodLabel,
        income: income, expense: expense, balance: balance,
        budgetAmount: anggaran, budgetRealized: realized,
        cash: bs.cash, receivable: bs.receivable, payable: bs.payable, netAssets: bs.netAssets,
        trialRows: trial, totalDebit: totalDebit, totalCredit: totalCredit,
        txs: txs.map((t) => (number: t.number, date: t.date, type: t.type, category: t.category, party: t.party ?? '', amount: t.amount)).toList(),
        cashFlow: cf,
      );
      if (bytes == null) throw StateError('Gagal membuat file Excel (encode mengembalikan null).');
      final fileName = 'laporan-keuangan-$fileSuffix.xlsx';
      await _saveBytes(Uint8List.fromList(bytes), fileName, 'xlsx', 'Excel');
    } catch (e) {
      if (mounted) showSnack(context, 'Export Excel gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.read<AppState>().repo;
    return Scaffold(
      appBar: AppBar(title: const Text('Laporan Keuangan')),
      body: FutureBuilder(
      future: Future.wait([repo.listBudgets(_year), repo.summary(), _loadTx(), repo.balanceSheet(), repo.ledgerLines(), repo.trialBalance(), repo.cashFlow(_periodStart(), _periodEnd()), repo.orgProfile(), repo.nameByRole('bendahara'), repo.nameByRole('ketua'), repo.monthly(_year), repo.monthly(_year - 1)]),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snap.hasError) return Center(child: Text('Gagal memuat laporan: ${snap.error}'));
        final budgets = snap.data![0] as List<Budget>;
        final s = snap.data![1] as ({int income, int expense, int balance, int pending});
        final txs = snap.data![2] as List<Tx>;
        final bs = snap.data![3] as ({int cash, int receivable, int payable, int netAssets});
        final ledger = snap.data![4] as List<({String date, String number, String description, String account, int debit, int credit})>;
        final trial = snap.data![5] as List<({String account, int debit, int credit})>;
        final cf = snap.data![6] as ({
          int opening, int closing, int netChange, int check,
          List<({String label, int amount})> operatingIn,
          List<({String label, int amount})> operatingOut,
          List<({String label, int amount})> investingIn,
          List<({String label, int amount})> investingOut,
          List<({String label, int amount})> financingIn,
          List<({String label, int amount})> financingOut,
        });
        final org = snap.data![7] as OrgProfile;
        final bendaharaName = snap.data![8] as String?;
        final ketuaName = snap.data![9] as String?;
        final monthlyThis = snap.data![10] as List<({String label, int income, int expense})>;
        final monthlyPrev = snap.data![11] as List<({String label, int income, int expense})>;
        final totalDebit = trial.fold<int>(0, (a, r) => a + r.debit);
        final totalCredit = trial.fold<int>(0, (a, r) => a + r.credit);
        final budget = budgets.isEmpty ? null : budgets.first;
        final anggaranTahunan = budget?.amount ?? 0;
        // Donat & ringkasan MENGIKUTI periode yang dipilih:
        // Bulanan: anggaran bulanan = anggaran tahunan / 12, realisasi =
        //   pengeluaran DISETUJUI di bulan itu.
        // Semester: anggaran semester = anggaran tahunan / 2, realisasi =
        //   pengeluaran DISETUJUI di semester itu.
        // Tahunan/Kustom: anggaran tahunan penuh, realisasi = pengeluaran
        //   DISETUJUI di tahun itu. Persen tidak pernah di-hardcode.
        final inPeriodTxs = inPeriod(txs);
        final inMonth = inPeriodTxs.where((t) => t.isIncome).fold<int>(0, (a, t) => a + t.amount);
        final exMonth = inPeriodTxs.where((t) => !t.isIncome).fold<int>(0, (a, t) => a + t.amount);
        final anggaran = _period == 'Bulanan' ? anggaranTahunan ~/ 12 : _period == 'Semester' ? anggaranTahunan ~/ 2 : anggaranTahunan;
        final realized = exMonth;
        final percent = anggaran > 0 ? realized / anggaran * 100 : 0.0;
        // Grafik & kesimpulan dihitung dari transaksi DISETUJUI periode ini.
        final sortedPeriod = [...inPeriodTxs]..sort((a, b) => a.date.compareTo(b.date) == 0 ? a.number.compareTo(b.number) : a.date.compareTo(b.date));
        final summary = summarizeByCategory(sortedPeriod);
        final bars = chartMonths(thisYear: monthlyThis, prevYear: monthlyPrev, year: _year, month: _month, period: _period, semester: _semester);
        final detailRows = statementRows(sortedPeriod, cf.opening);
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final p in ['Bulanan', 'Semester', 'Tahunan', 'Kustom'])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(p),
                      selected: _period == p,
                      selectedColor: AppColors.primary,
                      labelStyle: TextStyle(color: _period == p ? Colors.white : AppColors.ink),
                      onSelected: (_) {
                        setState(() => _period = p);
                        if (p == 'Kustom') showSnack(context, 'Rentang kustom: gunakan filter tanggal di daftar transaksi. Periode laporan mengikuti tahun berjalan.');
                      },
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 12),
            Row(children: [
              const Text('Ukuran kertas PDF:', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              for (final ps in ['A4', 'F4'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(ps == 'A4' ? 'A4 (210×297 mm)' : 'F4 (210×330 mm)'),
                    selected: _pageSize == ps,
                    selectedColor: AppColors.primary,
                    labelStyle: TextStyle(color: _pageSize == ps ? Colors.white : AppColors.ink),
                    onSelected: (_) => setState(() => _pageSize = ps),
                  ),
                ),
            ]),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  if (_period == 'Bulanan')
                    DropdownButtonFormField<int>(
                      value: _month,
                      decoration: const InputDecoration(labelText: 'Periode'),
                      items: List.generate(12, (i) => DropdownMenuItem(value: i + 1, child: Text('${_bulan[i]} $_year'))),
                      onChanged: (v) => setState(() => _month = v ?? 6),
                    )
                  else if (_period == 'Semester')
                    DropdownButtonFormField<int>(
                      value: _semester,
                      decoration: const InputDecoration(labelText: 'Periode'),
                      items: const [
                        DropdownMenuItem(value: 1, child: Text('Semester 1 (Januari–Juni)')),
                        DropdownMenuItem(value: 2, child: Text('Semester 2 (Juli–Desember)')),
                      ],
                      onChanged: (v) => setState(() => _semester = v ?? 1),
                    )
                  else
                    InputDecorator(
                      decoration: const InputDecoration(labelText: 'Periode'),
                      child: Text('Tahun $_year', style: const TextStyle(fontSize: 15)),
                    ),
                  const SizedBox(height: 4),
                  Text('Periode: $periodLabel', style: const TextStyle(color: AppColors.muted)),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            // 1) GRAFIK — cara Pimpinan membaca: grafik dulu.
            const Text('1. Grafik', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Pemasukan vs Pengeluaran — $periodLabel', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  MonthlyBarChartWidget(data: bars),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 8),
                  CategoryDonutWidget(title: 'Pemasukan per Kategori', rows: topCategories(summary.income), total: inMonth),
                  const SizedBox(height: 16),
                  CategoryDonutWidget(title: 'Pengeluaran per Kategori', rows: topCategories(summary.expense), total: exMonth),
                  const SizedBox(height: 6),
                  const Text('Dihitung dari transaksi berstatus Disetujui di database lokal.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            // 2) KESIMPULAN
            const Text('2. Kesimpulan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  _moneyRow('Pemasukan', inMonth, AppColors.teal, icon: Icons.add_circle_outline),
                  _moneyRow('Pengeluaran', exMonth, AppColors.error, icon: Icons.remove_circle_outline),
                  const Divider(),
                  _moneyRow('Saldo Akhir (keseluruhan)', s.balance, AppColors.navy, icon: Icons.account_balance_wallet_outlined),
                  const SizedBox(height: 6),
                  const Text('Dihitung dari transaksi berstatus Disetujui di database lokal.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  Text('Realisasi Anggaran — $periodLabel', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  DonutWidget(percent: percent),
                  const SizedBox(height: 14),
                  _moneyRow('Anggaran', anggaran, AppColors.primary),
                  _moneyRow('Realisasi', realized, AppColors.teal),
                  _moneyRow('Sisa', anggaran - realized, AppColors.green),
                  if (percent >= 90)
                    Container(
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: AppColors.error.withOpacity(.1), borderRadius: BorderRadius.circular(10)),
                      child: const Text('Peringatan: realisasi anggaran sudah ≥ 90%.', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w700)),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Per Kategori', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  ..._categoryRows('Pemasukan', summary.income, inMonth),
                  const SizedBox(height: 8),
                  ..._categoryRows('Pengeluaran', summary.expense, exMonth),
                  const SizedBox(height: 10),
                  Text(_conclusionText(summary, inMonth, exMonth, s.balance), style: const TextStyle(fontSize: 13)),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            // 3) RINCIAN TRANSAKSI
            const Text('3. Rincian Transaksi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Debet / Kredit / Saldo Berjalan — $periodLabel', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  _moneyRow('Saldo Awal', cf.opening, AppColors.primary),
                  const Divider(),
                  if (detailRows.isEmpty)
                    const Text('Belum ada transaksi yang disetujui pada periode ini.', style: TextStyle(color: AppColors.muted))
                  else
                    ...detailRows.map((r) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(children: [
                            Expanded(child: Text('${r.date} • ${r.description}${r.unit.isNotEmpty ? ' • ${r.unit}' : ''}', style: const TextStyle(fontSize: 12))),
                            Text(r.debit > 0 ? 'D ${formatRp(r.debit)}' : 'K ${formatRp(r.credit)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            const SizedBox(width: 8),
                            SizedBox(width: 110, child: Text('Saldo ${formatRp(r.balance)}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, color: AppColors.muted))),
                          ]),
                        )),
                  const Divider(),
                  _moneyRow('Saldo Akhir', s.balance, AppColors.navy),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            const Text('Laporan Lanjutan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final v in ['Neraca', 'Buku Besar', 'Trial Balance', 'Arus Kas'])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(v),
                      selected: _subView == v,
                      selectedColor: AppColors.primary,
                      labelStyle: TextStyle(color: _subView == v ? Colors.white : AppColors.ink),
                      onSelected: (_) => setState(() => _subView = v),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 8),
            if (_subView == 'Arus Kas')
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Laporan Arus Kas — $periodLabel', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    _moneyRow('Saldo Awal Kas & Bank', cf.opening, AppColors.primary),
                    const Divider(),
                    const Text('A. Arus Kas dari Aktivitas Operasi', style: TextStyle(fontWeight: FontWeight.w700)),
                    ...cf.operatingIn.map((r) => _moneyRow('Arus masuk — ${r.label}', r.amount, AppColors.teal)),
                    _moneyRow('Jumlah Arus Masuk Operasi', cf.operatingIn.fold<int>(0, (a, r) => a + r.amount), AppColors.navy),
                    ...cf.operatingOut.map((r) => _moneyRow('Arus keluar — ${r.label}', r.amount, AppColors.error)),
                    _moneyRow('Jumlah Arus Keluar Operasi', cf.operatingOut.fold<int>(0, (a, r) => a + r.amount), AppColors.navy),
                    _moneyRow(
                      'Arus Kas Bersih dari Operasi',
                      cf.operatingIn.fold<int>(0, (a, r) => a + r.amount) - cf.operatingOut.fold<int>(0, (a, r) => a + r.amount),
                      AppColors.navy,
                    ),
                    const Divider(),
                    const Text('B. Arus Kas dari Aktivitas Investasi', style: TextStyle(fontWeight: FontWeight.w700)),
                    ...cf.investingIn.map((r) => _moneyRow(r.label, r.amount, AppColors.teal)),
                    ...cf.investingOut.map((r) => _moneyRow(r.label, r.amount, AppColors.error)),
                    _moneyRow(
                      'Arus Kas Bersih dari Investasi',
                      cf.investingIn.fold<int>(0, (a, r) => a + r.amount) - cf.investingOut.fold<int>(0, (a, r) => a + r.amount),
                      AppColors.navy,
                    ),
                    if (cf.investingIn.fold<int>(0, (a, r) => a + r.amount) == 0 && cf.investingOut.fold<int>(0, (a, r) => a + r.amount) == 0)
                      const Text('Belum ada transaksi investasi pada periode ini (kategori aset/peralatan belum digunakan).', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                    const Divider(),
                    const Text('C. Arus Kas dari Aktivitas Pendanaan', style: TextStyle(fontWeight: FontWeight.w700)),
                    ...cf.financingIn.map((r) => _moneyRow(r.label, r.amount, AppColors.teal)),
                    ...cf.financingOut.map((r) => _moneyRow(r.label, r.amount, AppColors.error)),
                    _moneyRow(
                      'Arus Kas Bersih dari Pendanaan',
                      cf.financingIn.fold<int>(0, (a, r) => a + r.amount) - cf.financingOut.fold<int>(0, (a, r) => a + r.amount),
                      AppColors.navy,
                    ),
                    if (cf.financingIn.fold<int>(0, (a, r) => a + r.amount) == 0 && cf.financingOut.fold<int>(0, (a, r) => a + r.amount) == 0)
                      const Text('Belum ada transaksi pendanaan pada periode ini (kategori pinjaman/hibah modal belum digunakan).', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                    const Divider(),
                    _moneyRow('Kenaikan (Penurunan) Kas Bersih', cf.netChange, AppColors.teal),
                    _moneyRow('Saldo Akhir Kas & Bank', cf.closing, AppColors.navy),
                    const SizedBox(height: 6),
                    Text(
                      cf.check == 0
                          ? 'Saldo akhir cocok dengan total saldo rekening Kas & Bank (selisih Rp 0).'
                          : 'PERINGATAN: saldo akhir TIDAK cocok dengan total saldo rekening (selisih ${formatRp(cf.check)}) — periksa transaksi/saldo.',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
                          color: cf.check == 0 ? AppColors.success : AppColors.error),
                    ),
                    const SizedBox(height: 4),
                    const Text('Dihitung dari transaksi berstatus Disetujui pada periode yang dipilih. Pembayaran piutang/utang masuk lewat transaksinya (tidak dihitung ganda); transfer internal tidak mengubah total kas.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  ]),
                ),
              )
            else if (_subView == 'Neraca')
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    _moneyRow('Aset — Kas & Bank', bs.cash, AppColors.primary),
                    _moneyRow('Aset — Piutang (sisa)', bs.receivable, AppColors.teal),
                    _moneyRow('Total Aset', bs.cash + bs.receivable, AppColors.navy),
                    const Divider(),
                    _moneyRow('Kewajiban — Utang (sisa)', bs.payable, AppColors.error),
                    _moneyRow('Aset Neto (Aset − Kewajiban)', bs.netAssets, AppColors.green),
                    const SizedBox(height: 6),
                    const Text('Neraca dihitung dari saldo rekening saat ini + sisa piutang/utang. Aset = Kewajiban + Aset Neto.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  ]),
                ),
              )
            else if (_subView == 'Trial Balance')
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    ...trial.map((r) => _moneyRow(r.account, r.debit - r.credit, AppColors.navy)),
                    const Divider(),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      const Text('TOTAL Debit', style: TextStyle(fontWeight: FontWeight.w700)),
                      Text(formatRp(totalDebit), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ]),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      const Text('TOTAL Kredit', style: TextStyle(fontWeight: FontWeight.w700)),
                      Text(formatRp(totalCredit), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ]),
                    const SizedBox(height: 6),
                    Text(
                      totalDebit == totalCredit
                          ? 'Total debit = total kredit — jurnal seimbang.'
                          : 'PERINGATAN: total debit TIDAK sama dengan total kredit.',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
                          color: totalDebit == totalCredit ? AppColors.success : AppColors.error),
                    ),
                    const SizedBox(height: 4),
                    const Text('Nilai per akun = debit − kredit (positif = saldo debit).', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  ]),
                ),
              )
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (ledger.isEmpty) const Text('Belum ada jurnal (belum ada transaksi yang disetujui).', style: TextStyle(color: AppColors.muted)),
                    ..._ledgerGroups(ledger),
                    const SizedBox(height: 6),
                    const Text('Saldo berjalan per akun = akumulasi (debit − kredit) dari jurnal yang disetujui.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  ]),
                ),
              ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _exporting ? null : _exportCsv,
                icon: const Icon(Icons.download_outlined),
                label: Text(_exporting ? 'Menyiapkan file...' : 'Export CSV'),
              ),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _exporting ? null : () => _exportPdf(trial, bs, inMonth, exMonth, s.balance, anggaran, realized, cf, inPeriodTxs.toList(), org, bendaharaName, ketuaName, bars),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('Export PDF'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _exporting ? null : () => _exportExcel(trial, bs, inMonth, exMonth, s.balance, anggaran, realized, inPeriodTxs.toList(), cf, org.name),
                  icon: const Icon(Icons.table_chart_outlined),
                  label: const Text('Export Excel'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            Text('Export PDF adalah laporan resmi periode yang dipilih ($reportTitle) — kop berlogo, grafik, kesimpulan per kategori + %, rincian debet/kredit/saldo berjalan, neraca, trial balance, arus kas, tanda tangan Ketua & Bendahara — dengan ukuran kertas $_pageSize. Excel berisi sheet Ringkasan, Neraca, Trial Balance, Arus Kas, dan Transaksi.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 16),
          ]),
        );
      },
    ),
    );
  }

  /// Buku Besar dikelompokkan per akun, masing-masing dengan saldo berjalan.
  List<Widget> _ledgerGroups(List<({String date, String number, String description, String account, int debit, int credit})> ledger) {
    final groups = <String, List<({String date, String number, String description, String account, int debit, int credit})>>{};
    for (final l in ledger) {
      groups.putIfAbsent(l.account, () => []).add(l);
    }
    final out = <Widget>[];
    for (final entry in groups.entries) {
      var running = 0;
      out.add(Text(entry.key, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)));
      out.add(const SizedBox(height: 4));
      for (final l in entry.value) {
        running += l.debit - l.credit;
        out.add(Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            Expanded(child: Text('${formatTanggal(DateTime.parse(l.date))} • ${l.number}', style: const TextStyle(fontSize: 12))),
            Text(l.debit > 0 ? 'D ${formatRp(l.debit)}' : 'K ${formatRp(l.credit)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(width: 8),
            SizedBox(width: 110, child: Text('Saldo ${formatRp(running)}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, color: AppColors.muted))),
          ]),
        ));
      }
      out.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('Saldo akhir akun', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          Text(formatRp(running), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.navy)),
        ]),
      ));
    }
    return out;
  }

  /// Baris tabel kesimpulan per kategori (nominal + %) untuk layar Laporan.
  List<Widget> _categoryRows(String title, List<CategoryRow> rows, int total) {
    return [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      if (rows.isEmpty)
        const Text('Tidak ada data pada periode ini.', style: TextStyle(color: AppColors.muted)),
      ...rows.map((r) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Expanded(child: Text(r.category, style: const TextStyle(fontSize: 13))),
              Text('${r.percent.toStringAsFixed(1)}% • ${formatRp(r.amount)}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            ]),
          )),
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('TOTAL $title', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          Text(formatRp(total), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
        ]),
      ),
    ];
  }

  /// Kalimat kesimpulan otomatis (sama datanya dengan PDF).
  String _conclusionText(
    ({List<CategoryRow> income, List<CategoryRow> expense, int totalIncome, int totalExpense}) summary,
    int income,
    int expense,
    int balance,
  ) {
    if (income == 0 && expense == 0) {
      return 'Belum ada transaksi yang disetujui pada periode ini, sehingga tidak ada pemasukan maupun pengeluaran yang dapat disimpulkan.';
    }
    final parts = <String>[];
    if (summary.income.isNotEmpty) {
      final top = summary.income.first;
      parts.add('Pemasukan terbesar berasal dari ${top.category} sebesar ${formatRp(top.amount)} (${top.percent.toStringAsFixed(1)}% dari total pemasukan).');
    }
    if (summary.expense.isNotEmpty) {
      final top = summary.expense.first;
      parts.add('Pengeluaran terbesar adalah ${top.category} sebesar ${formatRp(top.amount)} (${top.percent.toStringAsFixed(1)}% dari total pengeluaran).');
    }
    final surplus = income - expense;
    if (surplus >= 0) {
      parts.add('Periode ini surplus ${formatRp(surplus)}; saldo akhir kas & bank ${formatRp(balance)}.');
    } else {
      parts.add('Periode ini defisit ${formatRp(-surplus)}; saldo akhir kas & bank ${formatRp(balance)}.');
    }
    return parts.join(' ');
  }

  Widget _moneyRow(String label, int value, Color color, {IconData? icon}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          if (icon != null) ...[Icon(icon, size: 18, color: color), const SizedBox(width: 8)]
          else ...[Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)), const SizedBox(width: 8)],
          Text(label, style: const TextStyle(fontSize: 14)),
          const Spacer(),
          Text(formatRp(value), style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );
}
