import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/theme.dart';
import '../data/logo_asset.dart';
import '../data/report_pdf.dart';
import '../data/search_history.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';
import 'dart:io';

/// Halaman Analisis Kategori (v1.2.0): grafik & daftar pemasukan/pengeluaran
/// per kategori — nama, total nominal, % terhadap total jenisnya.
/// Urutkan terbesar→terkecil atau sebaliknya (tombol kecil, tetap terlihat).
/// Ketuk kategori → rincian transaksi kategori itu; ketuk transaksi → detail.
/// Export PDF.
///
/// v1.3.1 — LAPORAN PER UNIT (drill-down, diminta user 2026-12-10):
/// halaman Unit/Lembaga → ketuk unit → halaman ini dengan unit itu
/// (`initialUnit`); ketuk kategori → Rincian Transaksi unit + kategori itu.
/// Unit bisa diganti dari panel Filter atau dihapus (chip ✕) ke semua unit.
///
/// Desain filter PROFESIONAL & TERSEMBUNYI (koreksi user 2026-12-09,
/// konsep layar 6): kontrol periode (Bulanan/Semester/Tahunan + pemilih
/// bulan/tahun) masuk ke panel Filter (bottom sheet) — tidak ditampilkan
/// di halaman utama. Halaman utama hanya menampilkan toggle jenis,
/// tombol Filter (badge), tombol Urutkan, dan chip periode aktif (✕).
/// BUKAN bagian dari laporan 3 halaman — layar tersendiri.
class CategoryAnalysisScreen extends StatefulWidget {
  /// Nama unit yang sedang dilihat; null = semua unit.
  final String? initialUnit;
  /// Jenis awal yang ditampilkan ('pemasukan'/'pengeluaran');
  /// null = default 'pemasukan' (perilaku lama).
  final String? initialType;
  const CategoryAnalysisScreen({super.key, this.initialUnit, this.initialType});
  @override
  State<CategoryAnalysisScreen> createState() => _CategoryAnalysisScreenState();
}

/// Parse arguments rute '/category-analysis' (v1.3.1): nama unit (String)
/// atau null bila tidak ada / bukan String (mis. dibuka tanpa argumen).
/// Fungsi murni supaya bisa diuji tanpa widget.
String? categoryAnalysisUnitArg(Object? arguments) {
  if (arguments is String && arguments.trim().isNotEmpty) return arguments;
  return null;
}

/// Argumen rute '/category-analysis' (v1.3.8): unit + jenis.
/// Dipakai pemanggil baru (kartu Beranda) sekaligus pemanggil lama.
typedef CategoryAnalysisArgs = ({String? unit, String? type});

/// Parse arguments rute '/category-analysis' (v1.3.8) — kompatibel mundur:
/// - String polos = nama unit (pemanggil lama v1.3.1/v1.3.5 dari halaman
///   Unit/Lembaga — tetap jalan tanpa perubahan).
/// - Record ({unit, type}) = unit + jenis (pemanggil baru v1.3.8).
/// - Selain itu (null/bukan keduanya) = semua unit + jenis default.
/// Fungsi murni supaya bisa diuji tanpa widget.
CategoryAnalysisArgs categoryAnalysisArgs(Object? arguments) {
  if (arguments is CategoryAnalysisArgs) return arguments;
  return (unit: categoryAnalysisUnitArg(arguments), type: null);
}

/// Normalisasi jenis awal halaman (v1.3.8): hanya 'pengeluaran' yang
/// lolos; null/asing menjadi 'pemasukan' (default lama).
String categoryAnalysisInitialType(String? initialType) =>
    initialType == 'pengeluaran' ? 'pengeluaran' : 'pemasukan';

/// Argumen untuk kartu Pemasukan/Pengeluaran Beranda (v1.3.8): semua unit
/// + jenis sesuai kartu. Fungsi murni supaya bisa diuji tanpa widget.
CategoryAnalysisArgs categoryAnalysisArgsForSumCard(bool income) =>
    (unit: null, type: income ? 'pemasukan' : 'pengeluaran');

/// Bangun TxFilter Analisis Kategori dari state periode + jenis + unit.
/// Fungsi murni (v1.3.1) supaya bisa diuji tanpa widget — dipakai getter
/// `_filter` di bawah dan di test.
TxFilter categoryAnalysisFilter({
  required String period,
  required int year,
  required int month,
  required int semester,
  required String type,
  String unit = 'Semua',
}) {
  String periodStart() {
    if (period == 'Bulanan') return '$year-${month.toString().padLeft(2, '0')}-01';
    if (period == 'Semester') return semester == 1 ? '$year-01-01' : '$year-07-01';
    return '$year-01-01';
  }

  String periodEnd() {
    if (period == 'Bulanan') {
      final y = month == 12 ? year + 1 : year;
      final m = month == 12 ? 1 : month + 1;
      return '$y-${m.toString().padLeft(2, '0')}-01';
    }
    if (period == 'Semester') return semester == 1 ? '$year-07-01' : '${year + 1}-01-01';
    return '${year + 1}-01-01';
  }

  final end = DateTime.parse(periodEnd()).subtract(const Duration(days: 1));
  return TxFilter(
    dateMode: 'rentang',
    start: periodStart(),
    end: '${end.year}-${end.month.toString().padLeft(2, '0')}-${end.day.toString().padLeft(2, '0')}',
    type: type,
    unit: unit,
  );
}

/// Draf filter periode yang dikembalikan panel Filter.
typedef PeriodFilter = ({String period, int year, int month, int semester, String unit});

class _CategoryAnalysisScreenState extends State<CategoryAnalysisScreen> {
  String _period = 'Bulanan';
  int _year = DateTime.now().year;
  int _month = DateTime.now().month;
  int _semester = 1;
  String _type = 'pemasukan';
  /// Unit yang sedang dilihat (v1.3.1): 'Semua' = semua unit; selain itu
  /// nama unit persis — dari `initialUnit` (ketuk unit di halaman
  /// Unit/Lembaga) atau dari panel Filter.
  late String _unit;
  /// Urutan: 'nominal-desc' | 'nominal-asc' | 'nama-az' (koreksi desain
  /// urutkan 2026-12-09: satu tombol ⇅ Urutkan + menu dropdown).
  String _sort = 'nominal-desc';
  bool _exporting = false;
  Future<List<Tx>>? _future;
  // Pencarian (v1.2.0, desain pencarian & filter): memfilter daftar kategori
  // berdasarkan nama — menghormati filter periode & jenis yang aktif.
  final _searchC = TextEditingController();
  final _searchFocus = FocusNode();
  final _historyStore = const RecentSearches('yafi_recent_searches_category');
  List<String> _history = [];
  bool _searchFocused = false;
  String _query = '';

  static const _bulan = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

  @override
  void initState() {
    super.initState();
    _unit = widget.initialUnit ?? 'Semua';
    // v1.3.8: jenis awal dari pemanggil (kartu Beranda) — default
    // 'pemasukan' bila tidak ada / tidak valid.
    _type = categoryAnalysisInitialType(widget.initialType);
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

  String get periodLabel => switch (_period) {
        'Bulanan' => '${_bulan[_month - 1]} $_year',
        'Semester' => 'Semester $_semester $_year',
        _ => 'Tahun $_year',
      };

  /// Teks kecil status urutan (konsep layar 6): "Diurutkan: Nominal ↓".
  String get _sortLabel => switch (_sort) {
        'nominal-asc' => 'Diurutkan: Nominal ↑',
        'nama-az' => 'Diurutkan: Nama A → Z',
        _ => 'Diurutkan: Nominal ↓',
      };

  /// Apakah filter saat ini berbeda dari default (bulan berjalan, semua unit).
  bool get _isDefault {
    final now = DateTime.now();
    return _period == 'Bulanan' && _year == now.year && _month == now.month && _unit == 'Semua';
  }

  void _resetPeriod() {
    final now = DateTime.now();
    setState(() {
      _period = 'Bulanan';
      _year = now.year;
      _month = now.month;
      _semester = 1;
    });
    _reload();
  }

  TxFilter get _filter => categoryAnalysisFilter(
        period: _period,
        year: _year,
        month: _month,
        semester: _semester,
        type: _type,
        unit: _unit,
      );

  void _reload() {
    // v1.3.8: JANGAN `setState(() => _future = repo...)` — closure
    // assignment mengembalikan Future sehingga assert debug
    // "setState() callback argument returned a Future" meledak saat
    // layar dipompa di test (di release tidak terasa, tapi ini bug).
    final future =
        context.read<AppState>().repo.listTransactionsFiltered(_filter);
    setState(() {
      _future = future;
    });
  }

  Future<void> _openFilterSheet() async {
    // Daftar unit untuk pemilih di sheet (v1.3.1); gagal muat → hanya
    // 'Semua' + unit saat ini yang bisa dipilih.
    List<String> units;
    try {
      units = await context.read<AppState>().repo.listUnits();
    } catch (_) {
      units = [];
    }
    if (!mounted) return;
    final result = await showModalBottomSheet<PeriodFilter>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => _PeriodFilterSheet(
        initial: (period: _period, year: _year, month: _month, semester: _semester, unit: _unit),
        units: units,
      ),
    );
    if (result != null) {
      setState(() {
        _period = result.period;
        _year = result.year;
        _month = result.month;
        _semester = result.semester;
        _unit = result.unit;
      });
      _reload();
    }
  }

  Future<void> _exportPdf(List<CategoryRow> rows, int total) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final repo = context.read<AppState>().repo;
      final org = await repo.orgProfile();
      final bendahara = await repo.nameByRole('bendahara');
      final ketua = await repo.nameByRole('ketua');
      final bytes = await buildCategoryPdf(
        orgName: org.name,
        orgAddress: org.address,
        orgPhone: org.phone,
        logoBytes: yayasanLogoBytes,
        periodLabel: periodLabel,
        typeLabel: _type == 'pemasukan' ? 'Pemasukan' : 'Pengeluaran',
        rows: rows,
        total: total,
        filterLabel: 'Periode $periodLabel • ${_type == 'pemasukan' ? 'Pemasukan' : 'Pengeluaran'}${_unit == 'Semua' ? '' : ' • Unit: $_unit'} • Urutan ${_sort == 'nominal-desc' ? 'nominal besar ke kecil' : _sort == 'nominal-asc' ? 'nominal kecil ke besar' : 'nama A–Z'}',
        reportDate: formatTanggal(DateTime.now()),
        bendaharaName: bendahara,
        ketuaName: ketua,
      );
      final fileName = 'analisis-kategori-${_type}-$periodLabel'.replaceAll(' ', '-').toLowerCase();
      final saved = await FilePicker.platform.saveFile(fileName: '$fileName.pdf', type: FileType.custom, allowedExtensions: ['pdf'], bytes: bytes);
      if (saved != null) {
        if (mounted) showSnack(context, 'PDF tersimpan: $saved');
      } else {
        final tmp = File('${Directory.systemTemp.path}/$fileName.pdf');
        await tmp.writeAsBytes(bytes);
        await Share.shareXFiles([XFile(tmp.path)], text: 'Analisis Kategori DaFin');
      }
    } catch (e) {
      if (mounted) showSnack(context, 'Export gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Analisis Kategori')),
      body: FutureBuilder<List<Tx>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return ListView(padding: scrollBottomPadding(context, base: 32), children: const [
              SkeletonBox(width: double.infinity, height: 48, radius: 12),
              SizedBox(height: 12),
              SkeletonBox(width: double.infinity, height: 48, radius: 12),
              SizedBox(height: 12),
              SkeletonList(rows: 4),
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
          final summary = summarizeByCategory(txs);
          final counts = countByCategory(txs);
          var rows = _type == 'pemasukan' ? summary.income : summary.expense;
          final total = _type == 'pemasukan' ? summary.totalIncome : summary.totalExpense;
          final typeCounts = _type == 'pemasukan' ? counts.income : counts.expense;
          rows = [...rows];
          switch (_sort) {
            case 'nominal-asc':
              rows.sort((a, b) => a.amount.compareTo(b.amount));
            case 'nama-az':
              rows.sort((a, b) => a.category.compareTo(b.category));
            default:
              rows.sort((a, b) => b.amount.compareTo(a.amount));
          }
          // Pencarian: saring daftar kategori berdasarkan nama (menghormati
          // filter periode & jenis yang aktif).
          final q = _query.trim().toLowerCase();
          if (q.isNotEmpty) {
            rows = rows.where((r) => r.category.toLowerCase().contains(q)).toList();
          }
          final maxAmount = rows.fold<int>(1, (m, r) => r.amount > m ? r.amount : m);
          return Column(children: [
            // (A) Kolom pencarian — memfilter daftar kategori.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: TextField(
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
            ),
            // (B) Pencarian terakhir — saat kolom fokus dan kosong.
            if (_searchFocused && _searchC.text.isEmpty && _history.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: RecentSearchesView(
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
              ),
            // (B) Jumlah hasil saat mencari.
            if (_query.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('${rows.length} kategori untuk "${_query.trim()}"', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.navy)),
                ),
              ),
            // Toggle jenis — tetap terlihat.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: ChoiceSegment(
                options: const ['pemasukan', 'pengeluaran'],
                labels: const ['Pemasukan', 'Pengeluaran'],
                selected: _type,
                onChanged: (v) => setState(() { _type = v; _reload(); }),
              ),
            ),
            // Tombol Filter (badge) + SATU tombol ikon ⇅ Urutkan + menu
            // dropdown (koreksi desain urutkan 2026-12-09 — bukan dua chip).
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Row(children: [
                Expanded(
                  flex: 3,
                  child: ElevatedButton.icon(
                    onPressed: _openFilterSheet,
                    icon: const Icon(Icons.filter_list_outlined, size: 20),
                    label: Text(_isDefault ? 'Filter' : 'Filter • 1 aktif'),
                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.teal, minimumSize: const Size.fromHeight(48)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: SortMenuButton(
                    value: _sort,
                    options: const [
                      (value: 'nominal-desc', label: 'Nominal: Besar → Kecil'),
                      (value: 'nominal-asc', label: 'Nominal: Kecil → Besar'),
                      (value: 'nama-az', label: 'Nama: A → Z'),
                    ],
                    onSelected: (v) => setState(() => _sort = v),
                  ),
                ),
              ]),
            ),
            // Teks kecil status urutan + chip unit (v1.3.1, ✕ = semua unit)
            // + chip periode aktif (✕).
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(children: [
                Text(_sortLabel, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                const Spacer(),
                if (_unit != 'Semua')
                  Chip(
                    label: Text('Unit: $_unit', style: const TextStyle(fontSize: 13)),
                    deleteIcon: const Icon(Icons.close, size: 16),
                    onDeleted: () => setState(() { _unit = 'Semua'; _reload(); }),
                    backgroundColor: AppColors.teal.withOpacity(.12),
                    side: BorderSide(color: AppColors.teal.withOpacity(.35)),
                  ),
                if (_unit != 'Semua' && !_isDefault) const SizedBox(width: 6),
                if (!_isDefault)
                  Chip(
                    label: Text(periodLabel, style: const TextStyle(fontSize: 13)),
                    deleteIcon: const Icon(Icons.close, size: 16),
                    onDeleted: _resetPeriod,
                    backgroundColor: AppColors.primary.withOpacity(.08),
                    side: BorderSide(color: AppColors.primary.withOpacity(.25)),
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Row(children: [
                Expanded(
                  child: Text(
                    'Total ${_type == 'pemasukan' ? 'Pemasukan' : 'Pengeluaran'}: ${formatRp(total)} • $periodLabel',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.navy),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  tooltip: 'Export PDF',
                  onPressed: _exporting ? null : () => _exportPdf(rows, total),
                ),
              ]),
            ),
            Expanded(
              child: rows.isEmpty
                  ? EmptyState(
                      icon: Icons.pie_chart_outline,
                      title: 'Belum ada data kategori',
                      subtitle: _unit == 'Semua'
                          ? 'Tidak ada transaksi pada jenis dan periode ini.'
                          : 'Tidak ada transaksi ${_type == 'pemasukan' ? 'pemasukan' : 'pengeluaran'} untuk unit $_unit pada periode ini.',
                    )
                  : ListView.builder(
                      padding: scrollBottomPadding(context, top: 4, base: 32),
                      itemCount: rows.length,
                      itemBuilder: (c, i) {
                        final r = rows[i];
                        final color = categoryPalette[i % categoryPalette.length];
                        final n = typeCounts[r.category];
                        return Card(
                          child: InkWell(
                            onTap: () => Navigator.pushNamed(
                              context,
                              '/transactions',
                              arguments: _filter.copyWith(category: r.category),
                            ),
                            borderRadius: BorderRadius.circular(14),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(children: [
                                Row(children: [
                                  Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text(r.category, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                                      if (n != null) Text('$n transaksi • ketuk untuk rincian', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                                    ]),
                                  ),
                                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                    Text(formatRp(r.amount), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                                    Text('${r.percent.toStringAsFixed(1)}%', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                                  ]),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.chevron_right, color: AppColors.muted),
                                ]),
                                const SizedBox(height: 8),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(3),
                                  child: LinearProgressIndicator(
                                    value: (r.amount / maxAmount).clamp(0.0, 1.0),
                                    minHeight: 8,
                                    backgroundColor: AppColors.border,
                                    valueColor: AlwaysStoppedAnimation<Color>(color),
                                  ),
                                ),
                              ]),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ]);
        },
      ),
    );
  }
}

/// Panel Filter periode Analisis Kategori (bottom sheet): Bulanan /
/// Semester / Tahunan + pemilih bulan/tahun + pemilih Unit (v1.3.1).
/// Draf lokal — baru diterapkan saat "Terapkan Filter".
class _PeriodFilterSheet extends StatefulWidget {
  final PeriodFilter initial;
  final List<String> units;
  const _PeriodFilterSheet({required this.initial, required this.units});
  @override
  State<_PeriodFilterSheet> createState() => _PeriodFilterSheetState();
}

class _PeriodFilterSheetState extends State<_PeriodFilterSheet> {
  late String _period;
  late int _year;
  late int _month;
  late int _semester;
  late String _unit;
  static const _bulan = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

  @override
  void initState() {
    super.initState();
    _period = widget.initial.period;
    _year = widget.initial.year;
    _month = widget.initial.month;
    _semester = widget.initial.semester;
    _unit = widget.initial.unit;
  }

  PeriodFilter get _current => (period: _period, year: _year, month: _month, semester: _semester, unit: _unit);

  PeriodFilter get _default {
    final now = DateTime.now();
    return (period: 'Bulanan', year: now.year, month: now.month, semester: 1, unit: 'Semua');
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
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
              const Text('Filter Periode', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              TextButton(onPressed: () => Navigator.pop(context, _default), child: const Text('Reset')),
            ]),
            _label('Periode'),
            ChoiceSegment(
              options: const ['Bulanan', 'Semester', 'Tahunan'],
              labels: const ['Bulanan', 'Semester', 'Tahunan'],
              selected: _period,
              onChanged: (v) => setState(() => _period = v),
            ),
            if (_period == 'Bulanan') ...[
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
            if (_period == 'Semester') ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _semester,
                    decoration: const InputDecoration(labelText: 'Semester'),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('Semester 1 (Jan–Jun)')),
                      DropdownMenuItem(value: 2, child: Text('Semester 2 (Jul–Des)')),
                    ],
                    onChanged: (v) => setState(() => _semester = v ?? _semester),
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
            if (_period == 'Tahunan') ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                value: _year,
                decoration: const InputDecoration(labelText: 'Tahun'),
                items: years.map((y) => DropdownMenuItem(value: y, child: Text('Tahun $y'))).toList(),
                onChanged: (v) => setState(() => _year = v ?? _year),
              ),
            ],
            _label('Unit / Lembaga'),
            DropdownButtonFormField<String>(
              value: ['Semua', ...widget.units].contains(_unit) ? _unit : 'Semua',
              decoration: const InputDecoration(),
              items: ['Semua', ...widget.units].map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
              onChanged: (v) => setState(() => _unit = v ?? 'Semua'),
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
