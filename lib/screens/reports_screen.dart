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

/// Data laporan yang sudah dihitung — disimpan supaya menu Export di AppBar
/// (yang berada di luar FutureBuilder) bisa memakai data terakhir.
class _ExportData {
  final int income;
  final int expense;
  final int balance;
  final int opening;
  final List<Tx> periodTxs;
  final ({List<CategoryRow> income, List<CategoryRow> expense, int totalIncome, int totalExpense}) summary;
  final ({Map<String, int> income, Map<String, int> expense}) counts;
  final List<DetailRow> detailRows;
  final OrgProfile org;
  final String? bendaharaName;
  final String? ketuaName;
  final List<MonthlyBar> monthlyBars;
  const _ExportData({
    required this.income,
    required this.expense,
    required this.balance,
    required this.opening,
    required this.periodTxs,
    required this.summary,
    required this.counts,
    required this.detailRows,
    required this.org,
    required this.bendaharaName,
    required this.ketuaName,
    required this.monthlyBars,
  });
}

/// Layar Laporan (v1.1.0): TANPA scroll panjang — 3 halaman berganti
/// (Grafik → Kesimpulan → Rincian) lewat tab di atas, swipe, atau tombol
/// Sebelumnya/Berikutnya + indikator titik di bawah. Tiap halaman hanya
/// menampilkan SATU bagian; yang boleh scroll internal hanyalah daftar
/// (Rincian Transaksi, dan daftar kategori/unit bila sangat panjang).
/// Isi laporan hanya 3 hal: Grafik, Kesimpulan per Kategori, Rincian
/// Transaksi. Neraca, Trial Balance, dan Arus Kas sudah dihapus.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  String _period = 'Bulanan';
  // Default = bulan berjalan (bukan Juni 2025 yang ter-hardcode dulu).
  int _year = DateTime.now().year;
  int _month = DateTime.now().month;
  int _semester = 1; // 1 = Jan–Jun, 2 = Jul–Des
  String _pageSize = 'A4'; // A4 (210×297 mm) atau F4 (210×330 mm)
  int _page = 0; // 0 Grafik, 1 Kesimpulan, 2 Rincian
  bool _exporting = false;
  final _pageController = PageController();
  Future<List<Object?>>? _future;
  _ExportData? _exportData;

  static const _pageKeys = ['grafik', 'kesimpulan', 'rincian'];
  static const _pageLabels = ['1. Grafik', '2. Kesimpulan', '3. Rincian'];

  @override
  void initState() {
    super.initState();
    _future = _buildFuture();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// Pilihan tahun untuk dropdown periode (2024 s.d. tahun depan).
  List<int> get _years {
    final now = DateTime.now().year;
    return [for (var y = 2024; y <= now + 1; y++) y];
  }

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

  /// Transaksi TERCATAT yang masuk periode yang dipilih.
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
    return all.where((t) => t.status == 'tercatat').toList();
  }

  /// Rentang saldo awal mengikuti periode yang dipilih (sama seperti donat &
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

  /// Future data laporan — dibuat sekali, dimuat ulang HANYA saat periode
  /// berubah (bukan saat pindah halaman, supaya tidak ada loading ulang).
  /// cashFlow hanya dipakai untuk saldo awal periode di Rincian; bagian
  /// Arus Kas TIDAK lagi ditampilkan.
  Future<List<Object?>> _buildFuture() {
    final repo = context.read<AppState>().repo;
    return Future.wait([
      repo.summary(),
      _loadTx(),
      repo.cashFlow(_periodStart(), _periodEnd()),
      repo.orgProfile(),
      repo.nameByRole('bendahara'),
      repo.nameByRole('ketua'),
      repo.monthly(_year),
      repo.monthly(_year - 1),
      repo.unitBalances(),
    ]);
  }

  void _refresh() {
    setState(() => _future = _buildFuture());
  }

  void _goToPage(int i) {
    if (i < 0 || i > 2 || i == _page) return;
    setState(() => _page = i);
    _pageController.animateToPage(i, duration: const Duration(milliseconds: 250), curve: Curves.easeInOut);
  }

  String _csv(_ExportData d) {
    final buf = StringBuffer();
    buf.writeln('Laporan Keuangan ${d.org.name}');
    buf.writeln('Periode;$periodLabel');
    buf.writeln('Total Pemasukan;${d.income}');
    buf.writeln('Total Pengeluaran;${d.expense}');
    buf.writeln('Surplus / (Defisit);${d.income - d.expense}');
    buf.writeln('Saldo Akhir;${d.balance}');
    buf.writeln('');
    buf.writeln('Kesimpulan per Kategori');
    buf.writeln('Kategori Pemasukan;Jumlah;%');
    for (final c in d.summary.income) {
      buf.writeln('${c.category};${c.amount};${c.percent.toStringAsFixed(1)}%');
    }
    buf.writeln('TOTAL Pemasukan;${d.income};100%');
    buf.writeln('Kategori Pengeluaran;Jumlah;%');
    for (final c in d.summary.expense) {
      buf.writeln('${c.category};${c.amount};${c.percent.toStringAsFixed(1)}%');
    }
    buf.writeln('TOTAL Pengeluaran;${d.expense};100%');
    buf.writeln('');
    buf.writeln('Rincian Transaksi');
    buf.writeln('Tanggal;Nomor;Uraian;Unit;Debet;Kredit;Saldo');
    buf.writeln(';;;Saldo Awal;;;${d.opening}');
    for (final r in d.detailRows) {
      buf.writeln('${r.date};${r.number};${r.description};${r.unit};${r.debit};${r.credit};${r.balance}');
    }
    buf.writeln(';;;Saldo Akhir;;;${d.balance}');
    return buf.toString();
  }

  Future<void> _exportCsv() async {
    final d = _exportData;
    if (d == null) return;
    setState(() => _exporting = true);
    try {
      final csv = _csv(d);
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

  Future<void> _exportPdf() async {
    final d = _exportData;
    if (d == null) return;
    setState(() => _exporting = true);
    try {
      final bytes = await buildReportPdf(PdfReportData(
        orgName: d.org.name,
        orgAddress: d.org.address,
        orgPhone: d.org.phone,
        logoBytes: yayasanLogoBytes,
        periodLabel: periodLabel,
        reportTitle: reportTitle,
        pageFormat: pageFormat,
        monthlyBars: d.monthlyBars,
        reportDate: formatTanggal(DateTime.now()),
        income: d.income, expense: d.expense, balance: d.balance,
        openingBalance: d.opening,
        detailRows: d.detailRows,
        incomeByCategory: d.summary.income,
        expenseByCategory: d.summary.expense,
        bendaharaName: d.bendaharaName,
        ketuaName: d.ketuaName,
      ));
      final fileName = 'laporan-keuangan-$fileSuffix.pdf';
      await _saveBytes(bytes, fileName, 'pdf', 'PDF');
    } catch (e) {
      if (mounted) showSnack(context, 'Export PDF gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportExcel() async {
    final d = _exportData;
    if (d == null) return;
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
      if (bytes == null) throw StateError('Gagal membuat file Excel (encode mengembalikan null).');
      final fileName = 'laporan-keuangan-$fileSuffix.xlsx';
      await _saveBytes(Uint8List.fromList(bytes), fileName, 'xlsx', 'Excel');
    } catch (e) {
      if (mounted) showSnack(context, 'Export Excel gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// Export PDF: tanya dulu ukuran kertas (A4/F4) — pilihan kertas hanya
  /// relevan untuk PDF, jadi tidak lagi memakan tempat di header layar.
  Future<void> _askPaperAndExportPdf() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Ukuran kertas PDF'),
        children: [
          SimpleDialogOption(onPressed: () => Navigator.pop(c, 'A4'), child: const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Text('A4 (210×297 mm)'))),
          SimpleDialogOption(onPressed: () => Navigator.pop(c, 'F4'), child: const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Text('F4 / Folio (210×330 mm)'))),
        ],
      ),
    );
    if (choice == null) return;
    setState(() => _pageSize = choice);
    await _exportPdf();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Laporan Keuangan'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.ios_share_outlined),
            tooltip: 'Export laporan',
            enabled: !_exporting,
            onSelected: (v) {
              if (v == 'pdf') _askPaperAndExportPdf();
              if (v == 'excel') _exportExcel();
              if (v == 'csv') _exportCsv();
            },
            itemBuilder: (c) => const [
              PopupMenuItem(value: 'pdf', child: ListTile(leading: Icon(Icons.picture_as_pdf_outlined), title: Text('Export PDF'))),
              PopupMenuItem(value: 'excel', child: ListTile(leading: Icon(Icons.table_chart_outlined), title: Text('Export Excel'))),
              PopupMenuItem(value: 'csv', child: ListTile(leading: Icon(Icons.download_outlined), title: Text('Export CSV'))),
            ],
          ),
        ],
      ),
      body: FutureBuilder<List<Object?>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.error_outline, size: 48, color: AppColors.error),
                  const SizedBox(height: 12),
                  Text('Gagal memuat laporan: ${snap.error}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 14)),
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
          final ub = snap.data![8] as ({List<UnitBalance> units, int total, int opening, int global});
          // Grafik & kesimpulan dihitung dari transaksi TERCATAT periode ini.
          final inPeriodTxs = inPeriod(txs);
          final inMonth = inPeriodTxs.where((t) => t.isIncome).fold<int>(0, (a, t) => a + t.amount);
          final exMonth = inPeriodTxs.where((t) => !t.isIncome).fold<int>(0, (a, t) => a + t.amount);
          final sortedPeriod = [...inPeriodTxs]..sort((a, b) => a.date.compareTo(b.date) == 0 ? a.number.compareTo(b.number) : a.date.compareTo(b.date));
          final summary = summarizeByCategory(sortedPeriod);
          final counts = countByCategory(sortedPeriod);
          final bars = chartMonths(thisYear: monthlyThis, prevYear: monthlyPrev, year: _year, month: _month, period: _period, semester: _semester);
          final detailRows = statementRows(sortedPeriod, cf.opening);
          // Bila periode yang dipilih kosong tapi ada data di bulan lain,
          // tawarkan lompat ke bulan terakhir berdata (jangan tampilkan
          // laporan kosong tanpa alasan).
          final latest = latestDataMonth(txs);
          final showJump = sortedPeriod.isEmpty && latest != null && (latest.year != _year || latest.month != _month);
          final surplus = inMonth - exMonth;
          _exportData = _ExportData(
            income: inMonth, expense: exMonth, balance: s.balance, opening: cf.opening,
            periodTxs: sortedPeriod, summary: summary, counts: counts,
            detailRows: detailRows, org: org,
            bendaharaName: bendaharaName, ketuaName: ketuaName, monthlyBars: bars,
          );
          return Column(children: [
            // Header ringkas: chip periode (1 baris, bisa geser) + kartu periode.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SingleChildScrollView(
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
                          _refresh();
                        },
                      ),
                    ),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Column(children: [
                    Row(children: [
                      Container(
                        width: 30, height: 30,
                        decoration: BoxDecoration(color: AppColors.primary.withOpacity(.1), shape: BoxShape.circle),
                        child: const Icon(Icons.calendar_month_outlined, size: 16, color: AppColors.primary),
                      ),
                      const SizedBox(width: 10),
                      const Text('Periode Laporan', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted)),
                      const SizedBox(width: 6),
                      Expanded(child: Text(periodLabel, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.navy))),
                    ]),
                    const SizedBox(height: 8),
                    Row(children: [
                      if (_period == 'Bulanan') ...[
                        Expanded(child: _DropdownBox<int>(
                          value: _month,
                          items: List.generate(12, (i) => DropdownMenuItem(value: i + 1, child: Text(_bulan[i]))),
                          onChanged: (v) { setState(() => _month = v ?? _month); _refresh(); },
                        )),
                        const SizedBox(width: 10),
                        Expanded(child: _DropdownBox<int>(
                          value: _year,
                          items: _years.map((y) => DropdownMenuItem(value: y, child: Text('$y'))).toList(),
                          onChanged: (v) { setState(() => _year = v ?? _year); _refresh(); },
                        )),
                      ] else if (_period == 'Semester') ...[
                        Expanded(child: _DropdownBox<int>(
                          value: _semester,
                          items: const [
                            DropdownMenuItem(value: 1, child: Text('Semester 1 (Jan–Jun)')),
                            DropdownMenuItem(value: 2, child: Text('Semester 2 (Jul–Des)')),
                          ],
                          onChanged: (v) { setState(() => _semester = v ?? _semester); _refresh(); },
                        )),
                        const SizedBox(width: 10),
                        Expanded(child: _DropdownBox<int>(
                          value: _year,
                          items: _years.map((y) => DropdownMenuItem(value: y, child: Text('$y'))).toList(),
                          onChanged: (v) { setState(() => _year = v ?? _year); _refresh(); },
                        )),
                      ] else
                        Expanded(child: _DropdownBox<int>(
                          value: _year,
                          items: _years.map((y) => DropdownMenuItem(value: y, child: Text('Tahun $y'))).toList(),
                          onChanged: (v) { setState(() => _year = v ?? _year); _refresh(); },
                        )),
                    ]),
                  ]),
                ),
              ),
            ),
            if (showJump) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppColors.warning.withOpacity(.12), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.warning.withOpacity(.35))),
                  child: Row(children: [
                    const Icon(Icons.info_outline, color: AppColors.warning),
                    const SizedBox(width: 10),
                    Expanded(child: Text('Belum ada transaksi yang tercatat di $periodLabel. Data terakhir: ${_bulan[latest.month - 1]} ${latest.year}.', style: const TextStyle(fontSize: 14))),
                    TextButton(
                      style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                      onPressed: () {
                        setState(() {
                          _period = 'Bulanan';
                          _year = latest.year;
                          _month = latest.month;
                        });
                        _refresh();
                      },
                      child: const Text('Lihat'),
                    ),
                  ]),
                ),
              ),
            ],
            // Tab 3 halaman: Grafik | Kesimpulan | Rincian.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: ChoiceSegment(
                options: _pageKeys,
                labels: _pageLabels,
                selected: _pageKeys[_page],
                onChanged: (v) => _goToPage(_pageKeys.indexOf(v)),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  _grafikPage(bars, summary, counts, inMonth, exMonth, showJump, latest),
                  _kesimpulanPage(inMonth, exMonth, s.balance, surplus, counts, summary, ub),
                  _rincianPage(detailRows, cf.opening, s.balance),
                ],
              ),
            ),
            // Navigasi bawah: Sebelumnya | titik | Berikutnya.
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 10),
              child: Row(children: [
                TextButton.icon(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: _page > 0 ? () => _goToPage(_page - 1) : null,
                  icon: const Icon(Icons.chevron_left),
                  label: const Text('Sebelumnya'),
                ),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < 3; i++)
                        SizedBox(
                          width: 48, height: 48,
                          child: InkWell(
                            onTap: () => _goToPage(i),
                            borderRadius: BorderRadius.circular(24),
                            child: Center(
                              child: Container(
                                width: _page == i ? 22 : 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: _page == i ? AppColors.primary : AppColors.border,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: _page < 2 ? () => _goToPage(_page + 1) : null,
                  label: const Text('Berikutnya'),
                  icon: const Icon(Icons.chevron_right),
                ),
              ]),
            ),
          ]);
        },
      ),
    );
  }

  /// Halaman 1 — GRAFIK: batang pemasukan vs pengeluaran + donat per kategori.
  /// Donat berdampingan (mode ringkas) supaya halaman muat di layar; bila
  /// layar kecil, halaman ini boleh di-scroll sedikit (hanya bagian Grafik).
  Widget _grafikPage(
    List<MonthlyBar> bars,
    ({List<CategoryRow> income, List<CategoryRow> expense, int totalIncome, int totalExpense}) summary,
    ({Map<String, int> income, Map<String, int> expense}) counts,
    int inMonth,
    int exMonth,
    bool showJump,
    ({int year, int month})? latest,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Pemasukan vs Pengeluaran — $periodLabel', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              MonthlyBarChartWidget(
                data: bars,
                emptyActionLabel: showJump ? 'Lihat periode terakhir berdata' : 'Tambah transaksi',
                onEmptyAction: showJump
                    ? () {
                        setState(() {
                          _period = 'Bulanan';
                          _year = latest!.year;
                          _month = latest.month;
                        });
                        _refresh();
                      }
                    : () => Navigator.pushNamed(context, '/transaction-form'),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: CategoryDonutWidget(title: 'Pemasukan per Kategori', rows: topCategories(summary.income, max: 3), total: inMonth, counts: counts.income, compact: true),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: CategoryDonutWidget(title: 'Pengeluaran per Kategori', rows: topCategories(summary.expense, max: 3), total: exMonth, counts: counts.expense, compact: true),
              ),
            ),
          ),
        ]),
      ]),
    );
  }

  /// Halaman 2 — KESIMPULAN: KPI + saldo + per kategori + saldo per unit.
  /// Bagian daftar (kategori/unit) memakai list internal supaya halaman
  /// tidak meluber bila kategorinya banyak.
  Widget _kesimpulanPage(
    int inMonth,
    int exMonth,
    int balance,
    int surplus,
    ({Map<String, int> income, Map<String, int> expense}) counts,
    ({List<CategoryRow> income, List<CategoryRow> expense, int totalIncome, int totalExpense}) summary,
    ({List<UnitBalance> units, int total, int opening, int global}) ub,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(children: [
        Row(children: [
          Expanded(child: KpiCard(label: 'Pemasukan', value: inMonth, color: AppColors.teal, icon: Icons.arrow_downward, caption: '${counts.income.values.fold<int>(0, (a, b) => a + b)} transaksi')),
          const SizedBox(width: 12),
          Expanded(child: KpiCard(label: 'Pengeluaran', value: exMonth, color: AppColors.error, icon: Icons.arrow_upward, caption: '${counts.expense.values.fold<int>(0, (a, b) => a + b)} transaksi')),
        ]),
        const SizedBox(height: 12),
        KpiCard(
          label: 'Saldo Akhir (keseluruhan)',
          value: balance,
          color: AppColors.navy,
          icon: Icons.account_balance_wallet_outlined,
          caption: surplus >= 0 ? 'Surplus ${formatRp(surplus)} pada periode ini' : 'Defisit ${formatRp(-surplus)} pada periode ini',
          solid: true,
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView(children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Per Kategori', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  ..._categoryRows('Pemasukan', summary.income, inMonth, counts.income),
                  const SizedBox(height: 12),
                  ..._categoryRows('Pengeluaran', summary.expense, exMonth, counts.expense),
                  const SizedBox(height: 12),
                  Text(_conclusionText(summary, inMonth, exMonth, balance), style: const TextStyle(fontSize: 14)),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            // Saldo per Unit — rincian saldo tiap lembaga dari transaksi
            // yang tercatat. Totalnya (Saldo Global) sama dengan
            // 'Saldo Akhir (keseluruhan)' di atas.
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Saldo per Unit', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  const Text('Pemasukan − pengeluaran yang sudah tercatat, per lembaga.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  const SizedBox(height: 10),
                  ...ub.units.map((u) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(children: [
                          Expanded(child: Text(u.unit, style: const TextStyle(fontSize: 14))),
                          Text(formatRp(u.balance),
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700,
                                  color: u.balance < 0 ? AppColors.error : AppColors.ink)),
                        ]),
                      )),
                  const Divider(height: 16),
                  Row(children: [
                    const Expanded(child: Text('Saldo Global Yayasan', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14))),
                    Text(formatRp(ub.global), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.primary)),
                  ]),
                ]),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  /// Halaman 3 — RINCIAN TRANSAKSI: debet/kredit/saldo berjalan.
  /// Daftar panjang: scroll internal sebagai list (pengecualian yang
  /// diizinkan) — Saldo Awal di atas & Saldo Akhir di bawah tetap terlihat.
  Widget _rincianPage(List<DetailRow> detailRows, int opening, int balance) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Debet / Kredit / Saldo Berjalan — $periodLabel', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              _moneyRow('Saldo Awal', opening, AppColors.primary),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: detailRows.isEmpty
              ? const Card(
                  child: EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'Belum ada rincian',
                    subtitle: 'Belum ada transaksi yang tercatat pada periode ini.',
                  ),
                )
              : Card(
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: detailRows.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) => _detailTile(detailRows[i]),
                  ),
                ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: _moneyRow('Saldo Akhir', balance, AppColors.navy),
          ),
        ),
      ]),
    );
  }

  /// Baris kesimpulan per kategori ala referensi: nama + jumlah transaksi,
  /// nominal + %, dan progress bar. Warna mengikuti palet donat (urutan sama).
  List<Widget> _categoryRows(String title, List<CategoryRow> rows, int total, Map<String, int> counts) {
    return [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      if (rows.isEmpty)
        const Text('Tidak ada data pada periode ini.', style: TextStyle(color: AppColors.muted)),
      ...rows.asMap().entries.map((e) {
        final r = e.value;
        final color = categoryPalette[e.key % categoryPalette.length];
        final n = counts[r.category];
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(children: [
            Row(children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.category, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  if (n != null) Text('$n transaksi', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(formatRp(r.amount), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                Text('${r.percent.toStringAsFixed(1)}%', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              ]),
            ]),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: (r.percent / 100).clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: AppColors.border,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ]),
        );
      }),
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('TOTAL $title', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          Text(formatRp(total), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
        ]),
      ),
    ];
  }

  /// Satu baris rincian: ikon arah + uraian/tanggal/unit + debet/kredit + saldo.
  Widget _detailTile(DetailRow r) {
    final isIn = r.debit > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: (isIn ? AppColors.teal : AppColors.error).withOpacity(.12),
          child: Icon(isIn ? Icons.arrow_downward : Icons.arrow_upward, size: 17, color: isIn ? AppColors.teal : AppColors.error),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.description, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text('${formatTanggal(DateTime.parse(r.date))}${r.unit.isNotEmpty ? ' • ${r.unit}' : ''}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
        ),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(isIn ? 'D ${formatRp(r.debit)}' : 'K ${formatRp(r.credit)}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: isIn ? AppColors.teal : AppColors.error)),
          const SizedBox(height: 2),
          Text('Saldo ${formatRp(r.balance)}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        ]),
      ]),
    );
  }

  /// Kalimat kesimpulan otomatis (sama datanya dengan PDF).
  String _conclusionText(
    ({List<CategoryRow> income, List<CategoryRow> expense, int totalIncome, int totalExpense}) summary,
    int income,
    int expense,
    int balance,
  ) {
    if (income == 0 && expense == 0) {
      return 'Belum ada transaksi yang tercatat pada periode ini, sehingga tidak ada pemasukan maupun pengeluaran yang dapat disimpulkan.';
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

/// Dropdown dalam kotak ber-border sendiri (tanpa InputDecoration labelText)
/// supaya label tidak pernah menabrak garis border — cacat yang terlihat di
/// screenshot v1.0.7 (label "Periode" terpotong garis).
class _DropdownBox<T> extends StatelessWidget {
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  const _DropdownBox({required this.value, required this.items, required this.onChanged});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(12),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: value,
            isExpanded: true,
            icon: const Icon(Icons.keyboard_arrow_down, color: AppColors.muted),
            style: const TextStyle(fontSize: 14, color: AppColors.ink),
            items: items,
            onChanged: onChanged,
          ),
        ),
      );
}
