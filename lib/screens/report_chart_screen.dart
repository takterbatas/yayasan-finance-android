import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../data/report_pdf.dart';
import '../data/search_history.dart';
import '../data/tx_export.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

/// Halaman Grafik (v1.2.0): perbandingan pemasukan vs pengeluaran.
///
/// Desain filter PROFESIONAL & TERSEMBUNYI (koreksi user 2026-12-09,
/// konsep layar 5): toggle Batang/Garis TETAP terlihat; kontrol periode
/// (Harian/Mingguan/Bulanan/Tahunan/Rentang + pemilih tanggal) masuk ke
/// panel Filter (bottom sheet) — tidak ditampilkan di halaman utama.
/// Baris ringkasan "Filter: ..." membuka panel tersebut.
/// BUKAN bagian dari laporan 3 halaman — layar tersendiri.
class ReportChartScreen extends StatefulWidget {
  const ReportChartScreen({super.key});
  @override
  State<ReportChartScreen> createState() => _ReportChartScreenState();
}

/// Draf filter grafik yang dikembalikan panel Filter.
typedef ChartFilter = ({String granularity, int year, int month, DateTime start, DateTime end});

class _ReportChartScreenState extends State<ReportChartScreen> {
  String _granularity = 'bulanan'; // harian | mingguan | bulanan | tahunan | rentang
  String _chartType = 'batang'; // batang | garis
  int _year = DateTime.now().year;
  int _month = DateTime.now().month;
  DateTime _start = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _end = DateTime.now();
  Future<List<Tx>>? _future;
  // Pencarian (v1.2.0, desain pencarian & filter): memfilter donat kategori
  // berdasarkan nama kategori — grafik batang/garis tetap mengikuti filter
  // periode. Hasil pencarian menghormati filter aktif (periode).
  final _searchC = TextEditingController();
  final _searchFocus = FocusNode();
  final _historyStore = const RecentSearches('yafi_recent_searches_chart');
  List<String> _history = [];
  bool _searchFocused = false;
  String _query = '';

  static const _bulan = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

  @override
  void initState() {
    super.initState();
    _reload();
    _loadHistory();
    _searchFocus.addListener(() {
      if (mounted) setState(() => _searchFocused = _searchFocus.hasFocus);
      if (!_searchFocus.hasFocus && _searchC.text.trim().isNotEmpty) {
        _saveHistory(_searchC.text);
      }
    });
  }

  @override
  void dispose() {
    _searchC.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final h = await _historyStore.load();
    if (mounted) setState(() => _history = h);
  }

  Future<void> _saveHistory(String query) async {
    await _historyStore.add(query);
    final h = await _historyStore.load();
    if (mounted) setState(() => _history = h);
  }

  String _ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Rentang tanggal efektif sesuai filter yang dipilih.
  ({DateTime start, DateTime end}) get _range {
    switch (_granularity) {
      case 'harian':
      case 'mingguan':
        final s = DateTime(_year, _month, 1);
        final e = DateTime(_year, _month + 1, 0);
        return (start: s, end: e);
      case 'bulanan':
        return (start: DateTime(_year, 1, 1), end: DateTime(_year, 12, 31));
      case 'tahunan':
        return (start: DateTime(2024, 1, 1), end: DateTime(DateTime.now().year, 12, 31));
      default:
        return (start: _start, end: _end);
    }
  }

  String get _rangeLabel {
    final r = _range;
    switch (_granularity) {
      case 'harian':
      case 'mingguan':
        return '${_bulan[_month - 1]} $_year';
      case 'bulanan':
        return 'Tahun $_year';
      case 'tahunan':
        return '2024–${DateTime.now().year}';
      default:
        return '${formatTanggal(r.start)} s.d. ${formatTanggal(r.end)}';
    }
  }

  /// Label jenis periode untuk baris ringkasan Filter.
  String get _granularityLabel => switch (_granularity) {
        'harian' => 'Harian',
        'mingguan' => 'Mingguan',
        'bulanan' => 'Bulanan',
        'tahunan' => 'Tahunan',
        _ => 'Rentang',
      };

  /// Apakah filter saat ini berbeda dari default (Bulanan, tahun berjalan).
  bool get _isDefault {
    final now = DateTime.now();
    if (_granularity != 'bulanan') return false;
    if (_year != now.year) return false;
    return true;
  }

  TxFilter get _filter {
    final r = _range;
    return TxFilter(dateMode: 'rentang', start: _ymd(r.start), end: _ymd(r.end));
  }

  void _reload() {
    final r = _range;
    setState(() {
      _future = context.read<AppState>().repo.listTransactionsFiltered(
            TxFilter(dateMode: 'rentang', start: _ymd(r.start), end: _ymd(r.end)),
          );
    });
  }

  Future<void> _openFilterSheet() async {
    final result = await showModalBottomSheet<ChartFilter>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => _ChartFilterSheet(
        initial: (granularity: _granularity, year: _year, month: _month, start: _start, end: _end),
      ),
    );
    if (result != null) {
      setState(() {
        _granularity = result.granularity;
        _year = result.year;
        _month = result.month;
        _start = result.start;
        _end = result.end;
      });
      _reload();
    }
  }

  void _resetFilter() {
    setState(() {
      _granularity = 'bulanan';
      _year = DateTime.now().year;
      _month = DateTime.now().month;
      _start = DateTime(DateTime.now().year, DateTime.now().month, 1);
      _end = DateTime.now();
    });
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Grafik Keuangan'),
        actions: [
          IconButton(
            icon: const Icon(Icons.ios_share_outlined),
            tooltip: 'Export hasil filter',
            onPressed: () => exportFilteredTransactions(context, filter: _filter, fileBase: 'grafik-keuangan'),
          ),
        ],
      ),
      body: FutureBuilder<List<Tx>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: const [
              SkeletonBox(width: double.infinity, height: 48, radius: 12),
              SizedBox(height: 12),
              SkeletonBox(width: double.infinity, height: 48, radius: 12),
              SizedBox(height: 12),
              SkeletonBox(width: double.infinity, height: 220, radius: 14),
              SizedBox(height: 12),
              SkeletonBox(width: double.infinity, height: 180, radius: 14),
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
                  ElevatedButton.icon(onPressed: _reload, icon: const Icon(Icons.refresh), label: const Text('Coba lagi')),
                ]),
              ),
            );
          }
          final txs = snap.data!.where((t) => t.status == 'tercatat').toList();
          final r = _range;
          final series = aggregateSeries(txs, _granularity, _ymd(r.start), _ymd(r.end));
          final summary = summarizeByCategory(txs);
          final counts = countByCategory(txs);
          // Pencarian kategori: donat dihitung ulang dari transaksi yang
          // kategorinya cocok — persen konsisten dalam hasil pencarian.
          final q = _query.trim().toLowerCase();
          final donutTxs = q.isEmpty ? txs : txs.where((t) => t.category.toLowerCase().contains(q)).toList();
          final donutSummary = q.isEmpty ? summary : summarizeByCategory(donutTxs);
          final donutCounts = q.isEmpty ? counts : countByCategory(donutTxs);
          final matchCount = donutSummary.income.length + donutSummary.expense.length;
          final labelStep = series.length > 12 ? (series.length / 12).ceil() : 1;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
            // (A) Kolom pencarian — memfilter donat kategori.
            TextField(
              controller: _searchC,
              focusNode: _searchFocus,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Cari kategori...',
                suffixIcon: _query.isNotEmpty
                    ? IconButton(icon: const Icon(Icons.clear, size: 20), onPressed: () {
                        _searchC.clear();
                        setState(() => _query = '');
                      })
                    : null,
              ),
              onChanged: (v) => setState(() => _query = v),
              onSubmitted: (v) => _saveHistory(v),
            ),
            // (B) Pencarian terakhir — saat kolom fokus dan kosong.
            if (_searchFocused && _searchC.text.isEmpty && _history.isNotEmpty)
              RecentSearchesView(
                items: _history,
                onSelect: (s) {
                  _searchC.text = s;
                  _searchFocus.unfocus();
                  setState(() => _query = s);
                },
                onClear: () async {
                  await _historyStore.clear();
                  if (mounted) setState(() => _history = []);
                },
              ),
            // (B) Jumlah hasil saat mencari.
            if (_query.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text('$matchCount kategori untuk "${_query.trim()}"', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.navy)),
              ),
            const SizedBox(height: 12),
            // Toggle jenis grafik — tetap terlihat (koreksi filter).
            ChoiceSegment(
              options: const ['batang', 'garis'],
              labels: const ['Diagram Batang', 'Diagram Garis'],
              selected: _chartType,
              onChanged: (v) => setState(() => _chartType = v),
            ),
            const SizedBox(height: 12),
            // Baris ringkasan Filter — ketuk untuk membuka panel Filter.
            InkWell(
              onTap: _openFilterSheet,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  border: Border.all(color: _isDefault ? AppColors.border : AppColors.teal),
                  borderRadius: BorderRadius.circular(12),
                  color: _isDefault ? Colors.white : AppColors.teal.withOpacity(.08),
                ),
                child: Row(children: [
                  const Icon(Icons.filter_list_outlined, size: 20, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Filter: $_granularityLabel • $_rangeLabel${_isDefault ? '' : ' • 1 aktif'}',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (!_isDefault)
                    InkWell(
                      onTap: _resetFilter,
                      borderRadius: BorderRadius.circular(12),
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(Icons.close, size: 18, color: AppColors.muted),
                      ),
                    )
                  else
                    const Icon(Icons.chevron_right, color: AppColors.muted),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Pemasukan vs Pengeluaran — $_rangeLabel', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text('Masuk ${formatRp(summary.totalIncome)} • Keluar ${formatRp(summary.totalExpense)}', style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                  const SizedBox(height: 12),
                  if (_chartType == 'batang')
                    MonthlyBarChartWidget(data: series, labelStep: labelStep)
                  else
                    LineChartWidget(data: series, labelStep: labelStep),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: CategoryDonutWidget(title: 'Pemasukan per Kategori', rows: topCategories(donutSummary.income, max: 5), total: donutSummary.totalIncome, counts: donutCounts.income),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: CategoryDonutWidget(title: 'Pengeluaran per Kategori', rows: topCategories(donutSummary.expense, max: 5), total: donutSummary.totalExpense, counts: donutCounts.expense),
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => Navigator.pushNamed(context, '/category-analysis'),
              icon: const Icon(Icons.pie_chart_outline),
              label: const Text('Lihat Analisis Kategori'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            ),
          ]);
        },
      ),
    );
  }
}

/// Panel Filter grafik (bottom sheet): jenis periode + pemilih tanggal.
/// Bekerja pada draf lokal — baru diterapkan saat "Terapkan Filter".
class _ChartFilterSheet extends StatefulWidget {
  final ChartFilter initial;
  const _ChartFilterSheet({required this.initial});
  @override
  State<_ChartFilterSheet> createState() => _ChartFilterSheetState();
}

class _ChartFilterSheetState extends State<_ChartFilterSheet> {
  late String _granularity;
  late int _year;
  late int _month;
  late DateTime _start;
  late DateTime _end;
  static const _bulan = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

  @override
  void initState() {
    super.initState();
    _granularity = widget.initial.granularity;
    _year = widget.initial.year;
    _month = widget.initial.month;
    _start = widget.initial.start;
    _end = widget.initial.end;
  }

  ChartFilter get _current => (granularity: _granularity, year: _year, month: _month, start: _start, end: _end);

  ChartFilter get _default {
    final now = DateTime.now();
    return (granularity: 'bulanan', year: now.year, month: now.month, start: DateTime(now.year, now.month, 1), end: now);
  }

  Future<void> _pickDate(bool isStart) async {
    final d = await showDatePicker(
      context: context,
      initialDate: isStart ? _start : _end,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (d == null) return;
    setState(() {
      if (isStart) {
        _start = d;
        if (_end.isBefore(_start)) _end = _start;
      } else {
        _end = d;
        if (_start.isAfter(_end)) _start = _end;
      }
    });
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
      );

  Widget _dateButton(String text, VoidCallback onTap) => InkWell(
        onTap: onTap,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(12), color: Colors.white),
          child: Row(children: [
            const Icon(Icons.calendar_today_outlined, size: 18, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 14))),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final years = [for (var y = 2024; y <= now.year + 1; y++) y];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text('Filter Grafik', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              TextButton(onPressed: () => Navigator.pop(context, _default), child: const Text('Reset')),
            ]),
            _label('Periode'),
            ChoiceSegment(
              options: const ['harian', 'mingguan', 'bulanan', 'tahunan', 'rentang'],
              labels: const ['Harian', 'Mingguan', 'Bulanan', 'Tahunan', 'Rentang'],
              selected: _granularity,
              onChanged: (v) => setState(() => _granularity = v),
            ),
            if (_granularity == 'harian' || _granularity == 'mingguan') ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _month,
                    decoration: const InputDecoration(labelText: 'Bulan'),
                    items: List.generate(12, (i) => DropdownMenuItem(value: i + 1, child: Text(_bulan[i]))),
                    onChanged: (v) => setState(() => _month = v ?? _month),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _year,
                    decoration: const InputDecoration(labelText: 'Tahun'),
                    items: years.map((y) => DropdownMenuItem(value: y, child: Text('$y'))).toList(),
                    onChanged: (v) => setState(() => _year = v ?? _year),
                  ),
                ),
              ]),
            ],
            if (_granularity == 'bulanan') ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                value: _year,
                decoration: const InputDecoration(labelText: 'Tahun'),
                items: years.map((y) => DropdownMenuItem(value: y, child: Text('Tahun $y'))).toList(),
                onChanged: (v) => setState(() => _year = v ?? _year),
              ),
            ],
            if (_granularity == 'rentang') ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _dateButton('Dari: ${formatTanggal(_start)}', () => _pickDate(true))),
                const SizedBox(width: 10),
                Expanded(child: _dateButton('S.d.: ${formatTanggal(_end)}', () => _pickDate(false))),
              ]),
            ],
            if (_granularity == 'tahunan')
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text('Menampilkan semua tahun 2024 sampai tahun berjalan.', style: TextStyle(fontSize: 13, color: AppColors.muted)),
              ),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context, _default),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  child: const Text('Reset'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context, _current),
                  child: const Text('Terapkan Filter'),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
