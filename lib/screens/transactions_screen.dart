import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../data/search_history.dart';
import '../data/tx_export.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

/// Layar Transaksi (v1.2.0): filter lengkap + export mengikuti filter.
///
/// Desain filter PROFESIONAL & TERSEMBUNYI (koreksi user 2026-12-09,
/// konsep layar 4): halaman utama HANYA menampilkan kolom pencarian +
/// tombol "Filter" (badge jumlah filter aktif) + tombol "Urutkan".
/// Semua opsi filter (jenis, periode, unit, kategori) ada di bottom
/// sheet — tidak pernah ditampilkan sekaligus di halaman utama.
/// Filter aktif tampil sebagai chip kecil yang bisa dihapus (✕).
/// Total nominal hasil filter ditampilkan di atas daftar.
/// Kartu Pemasukan/Pengeluaran di Dashboard membuka layar ini dengan
/// filter jenis + bulan berjalan (lewat [initialFilter]).
class TransactionsScreen extends StatefulWidget {
  final bool standalone;
  final TxFilter? initialFilter;
  const TransactionsScreen({super.key, this.standalone = false, this.initialFilter});
  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  late TxFilter _filter;
  late TextEditingController _searchC;
  final _searchFocus = FocusNode();
  final _historyStore = const RecentSearches('yafi_recent_searches_tx');
  List<String> _history = [];
  bool _searchFocused = false;
  List<String> _units = ['Semua'];
  List<String> _incomeCats = [];
  List<String> _expenseCats = [];
  Future<List<Tx>>? _future;
  Future<({int income, int expense, int count})>? _totalsFuture;
  /// Urutan tampil: terbaru | terlama | terbesar | terkecil.
  String _sort = 'terbaru';

  List<String> get _allCats => [..._incomeCats, ..._expenseCats];

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter ?? const TxFilter();
    _searchC = TextEditingController(text: _filter.query);
    _loadMeta();
    _reload();
    _loadHistory();
    _searchFocus.addListener(() {
      if (mounted) setState(() => _searchFocused = _searchFocus.hasFocus);
      // Simpan kueri ke riwayat saat kolom kehilangan fokus.
      if (!_searchFocus.hasFocus && _searchC.text.trim().isNotEmpty) {
        _saveHistory(_searchC.text);
      }
    });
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

  @override
  void dispose() {
    _searchC.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// Filter aktif selain pencarian (untuk catatan "hasil mengikuti filter").
  bool get _hasOtherFilter =>
      _filter.hasDate || _filter.type != 'semua' || _filter.unit != 'Semua' || _filter.category != 'Semua';

  Future<void> _loadMeta() async {
    final repo = context.read<AppState>().repo;
    final results = await Future.wait([
      repo.listUnits(),
      repo.listActiveCategoryNames('pemasukan'),
      repo.listActiveCategoryNames('pengeluaran'),
    ]);
    if (mounted) {
      setState(() {
        _units = ['Semua', ...results[0]];
        _incomeCats = results[1];
        _expenseCats = results[2];
      });
    }
  }

  void _reload() {
    final repo = context.read<AppState>().repo;
    setState(() {
      _future = repo.listTransactionsFiltered(_filter);
      _totalsFuture = repo.filteredTotals(_filter);
    });
  }

  Future<void> _openFilterSheet() async {
    final result = await showModalBottomSheet<TxFilter>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => _FilterSheet(initial: _filter, units: _units, incomeCats: _incomeCats, expenseCats: _expenseCats),
    );
    if (result != null) {
      setState(() => _filter = result);
      _reload();
    }
  }

  int get _activeCount => [
        _filter.hasDate,
        _filter.type != 'semua',
        _filter.unit != 'Semua',
        _filter.category != 'Semua',
        _filter.query.trim().isNotEmpty,
      ].where((b) => b).length;

  /// Chip filter aktif — masing-masing bisa dihapus (✕) satu per satu.
  List<({String label, VoidCallback onRemove})> get _activeChips {
    const bulan = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
    final chips = <({String label, VoidCallback onRemove})>[];
    final r = _filter.dateRange;
    if (r != null) {
      final label = switch (_filter.dateMode) {
        'tanggal' => formatTanggal(DateTime.parse(r.start)),
        'rentang' => '${formatTanggal(DateTime.parse(r.start))} s.d. ${formatTanggal(DateTime.parse(r.end))}',
        'bulan' => '${bulan[_filter.month! - 1]} ${_filter.year}',
        'rentang-bulan' => '${bulan[_filter.startMonth! - 1]}–${bulan[_filter.endMonth! - 1]} ${_filter.year}',
        'tahun' => 'Tahun ${_filter.year}',
        _ => '${r.start} s.d. ${r.end}',
      };
      chips.add((label: label, onRemove: () {
        setState(() => _filter = _filter.copyWith(dateMode: 'semua'));
        _reload();
      }));
    }
    if (_filter.type != 'semua') {
      chips.add((label: _filter.type == 'pemasukan' ? 'Pemasukan' : 'Pengeluaran', onRemove: () {
        setState(() => _filter = _filter.copyWith(type: 'semua'));
        _reload();
      }));
    }
    if (_filter.unit != 'Semua') {
      chips.add((label: _filter.unit, onRemove: () {
        setState(() => _filter = _filter.copyWith(unit: 'Semua'));
        _reload();
      }));
    }
    if (_filter.category != 'Semua') {
      chips.add((label: _filter.category, onRemove: () {
        setState(() => _filter = _filter.copyWith(category: 'Semua'));
        _reload();
      }));
    }
    if (_filter.query.trim().isNotEmpty) {
      chips.add((label: 'Cari: "${_filter.query.trim()}"', onRemove: () {
        _searchC.clear();
        setState(() => _filter = _filter.copyWith(query: ''));
        _reload();
      }));
    }
    return chips;
  }

  /// Teks kecil status urutan (pola yang sama seperti Analisis Kategori).
  String get _sortStatusLabel => switch (_sort) {
        'terlama' => 'Diurutkan: Tanggal terlama',
        'terbesar' => 'Diurutkan: Jumlah terbesar',
        'terkecil' => 'Diurutkan: Jumlah terkecil',
        _ => 'Diurutkan: Tanggal terbaru',
      };

  List<Tx> _sorted(List<Tx> list) {
    final sorted = [...list];
    switch (_sort) {
      case 'terlama':
        sorted.sort((a, b) => a.date.compareTo(b.date) == 0 ? a.number.compareTo(b.number) : a.date.compareTo(b.date));
      case 'terbesar':
        sorted.sort((a, b) => b.amount.compareTo(a.amount));
      case 'terkecil':
        sorted.sort((a, b) => a.amount.compareTo(b.amount));
      default: // terbaru
        sorted.sort((a, b) => b.date.compareTo(a.date) == 0 ? b.number.compareTo(a.number) : b.date.compareTo(a.date));
    }
    return sorted;
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user!;
    final chips = _activeChips;
    final body = Column(children: [
      // (1) Kolom pencarian.
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: TextField(
          controller: _searchC,
          focusNode: _searchFocus,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Cari transaksi...',
            suffixIcon: _filter.query.isNotEmpty
                ? IconButton(icon: const Icon(Icons.clear, size: 20), onPressed: () {
                    _searchC.clear();
                    setState(() => _filter = _filter.copyWith(query: ''));
                    _reload();
                  })
                : null,
          ),
          onChanged: (v) {
            setState(() => _filter = _filter.copyWith(query: v));
            _reload();
          },
          onSubmitted: (v) => _saveHistory(v),
        ),
      ),
      // (B) Pencarian terakhir — saat kolom fokus dan kosong.
      if (_searchFocused && _searchC.text.isEmpty && _history.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: RecentSearchesView(
            items: _history,
            onSelect: (q) {
              _searchC.text = q;
              _searchFocus.unfocus();
              setState(() => _filter = _filter.copyWith(query: q));
              _reload();
            },
            onClear: () async {
              await _historyStore.clear();
              if (mounted) setState(() => _history = []);
            },
          ),
        ),
      // (2) Tombol Filter (badge jumlah aktif) + tombol Urutkan.
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: Row(children: [
          Expanded(
            flex: 3,
            child: ElevatedButton.icon(
              onPressed: _openFilterSheet,
              icon: const Icon(Icons.filter_list_outlined, size: 20),
              label: Text(_activeCount > 0 ? 'Filter • $_activeCount aktif' : 'Filter'),
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.teal, minimumSize: const Size.fromHeight(48)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: SortMenuButton(
              value: _sort,
              options: const [
                (value: 'terbaru', label: 'Tanggal terbaru'),
                (value: 'terlama', label: 'Tanggal terlama'),
                (value: 'terbesar', label: 'Jumlah terbesar'),
                (value: 'terkecil', label: 'Jumlah terkecil'),
              ],
              onSelected: (v) => setState(() => _sort = v),
            ),
          ),
        ]),
      ),
      // (3) Chip filter aktif — bisa dihapus satu per satu (✕).
      if (chips.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: chips
                  .map((c) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Chip(
                          label: Text(c.label, style: const TextStyle(fontSize: 13)),
                          deleteIcon: const Icon(Icons.close, size: 16),
                          onDeleted: c.onRemove,
                          backgroundColor: AppColors.primary.withOpacity(.08),
                          side: BorderSide(color: AppColors.primary.withOpacity(.25)),
                        ),
                      ))
                  .toList(),
            ),
          ),
        ),
      const SizedBox(height: 10),
      // Total hasil filter — selalu terlihat supaya Bendahara tahu totalnya.
      FutureBuilder<({int income, int expense, int count})>(
        future: _totalsFuture,
        builder: (context, snap) {
          if (!snap.hasData) return const SizedBox(height: 4);
          final t = snap.data!;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: AppColors.primary.withOpacity(.06), borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // (B) Jumlah hasil saat mencari — hasil menghormati filter aktif.
                if (_filter.query.trim().isNotEmpty) ...[
                  Text('${t.count} hasil untuk "${_filter.query.trim()}"', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.navy)),
                  const SizedBox(height: 2),
                ],
                Text(_filter.label(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.navy)),
                const SizedBox(height: 2),
                Text(
                  '${t.count} transaksi • Masuk ${formatRp(t.income)} • Keluar ${formatRp(t.expense)}',
                  style: const TextStyle(fontSize: 13, color: AppColors.muted),
                ),
                const SizedBox(height: 2),
                Text(_sortStatusLabel, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                if (_filter.query.trim().isNotEmpty && _hasOtherFilter) ...[
                  const SizedBox(height: 2),
                  const Text('Hasil mengikuti filter yang aktif.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ],
              ]),
            ),
          );
        },
      ),
      Expanded(
        child: FutureBuilder<List<Tx>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const SkeletonList();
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
            final list = _sorted(snap.data!);
            if (list.isEmpty) {
              return const EmptyState(icon: Icons.receipt_long_outlined, title: 'Tidak ada transaksi', subtitle: 'Ubah filter/pencarian atau tambah transaksi baru.');
            }
            return RefreshIndicator(
              onRefresh: () async => _reload(),
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
                itemCount: list.length,
                itemBuilder: (c, i) => TxTile(list[i]),
              ),
            );
          },
        ),
      ),
    ]);

    final appBar = AppBar(
      title: const Text('Rincian Transaksi'),
      actions: [
        IconButton(
          icon: const Icon(Icons.ios_share_outlined),
          tooltip: 'Export hasil filter',
          onPressed: () => exportFilteredTransactions(context, filter: _filter),
        ),
      ],
    );

    if (widget.standalone) {
      return Scaffold(
        appBar: appBar,
        body: body,
        floatingActionButton: user.canInput
            ? FloatingActionButton(
                onPressed: () => Navigator.pushNamed(context, '/transaction-form').then((_) => _reload()),
                backgroundColor: AppColors.navy,
                shape: const CircleBorder(),
                child: const Icon(Icons.add, color: Colors.white, size: 30),
              )
            : null,
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      );
    }
    return Scaffold(appBar: appBar, body: body);
  }
}

/// Lembar filter lengkap (bottom sheet): jenis, tanggal (satu/rentang/
/// bulan/rentang bulan/tahun), unit, kategori. Semua bisa dikombinasikan.
/// Bekerja pada draf lokal — baru diterapkan saat "Terapkan Filter".
class _FilterSheet extends StatefulWidget {
  final TxFilter initial;
  final List<String> units;
  final List<String> incomeCats;
  final List<String> expenseCats;
  const _FilterSheet({required this.initial, required this.units, required this.incomeCats, required this.expenseCats});
  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late TxFilter _f;
  static const _bulan = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

  @override
  void initState() {
    super.initState();
    _f = widget.initial;
    // Nilai default yang masuk akal bila mode tanggal baru dipilih.
    final now = DateTime.now();
    _f = _f.copyWith(
      date: _f.date ?? _ymd(now),
      start: _f.start ?? _ymd(DateTime(now.year, now.month, 1)),
      end: _f.end ?? _ymd(now),
      year: _f.year ?? now.year,
      month: _f.month ?? now.month,
      startMonth: _f.startMonth ?? 1,
      endMonth: _f.endMonth ?? now.month,
    );
  }

  String _ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  List<String> get _cats {
    if (_f.type == 'pemasukan') return widget.incomeCats;
    if (_f.type == 'pengeluaran') return widget.expenseCats;
    return [...widget.incomeCats, ...widget.expenseCats];
  }

  Future<void> _pickDate(String which) async {
    final initial = DateTime.tryParse(which == 'date' ? (_f.date ?? _ymd(DateTime.now())) : which == 'start' ? (_f.start ?? _ymd(DateTime.now())) : (_f.end ?? _ymd(DateTime.now())));
    final d = await showDatePicker(context: context, initialDate: initial ?? DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime(2035));
    if (d == null) return;
    setState(() {
      if (which == 'date') _f = _f.copyWith(date: _ymd(d));
      if (which == 'start') _f = _f.copyWith(start: _ymd(d));
      if (which == 'end') _f = _f.copyWith(end: _ymd(d));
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
              const Text('Filter Transaksi', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              TextButton(onPressed: () => Navigator.pop(context, const TxFilter()), child: const Text('Reset')),
            ]),
            _label('Jenis'),
            ChoiceSegment(
              options: const ['semua', 'pemasukan', 'pengeluaran'],
              labels: const ['Semua', 'Pemasukan', 'Pengeluaran'],
              selected: _f.type,
              onChanged: (v) {
                var category = _f.category;
                if (category != 'Semua') {
                  final allowed = v == 'pemasukan' ? widget.incomeCats : v == 'pengeluaran' ? widget.expenseCats : [...widget.incomeCats, ...widget.expenseCats];
                  if (!allowed.contains(category)) category = 'Semua';
                }
                setState(() => _f = _f.copyWith(type: v, category: category));
              },
            ),
            _label('Periode'),
            DropdownButtonFormField<String>(
              value: _f.dateMode,
              decoration: const InputDecoration(),
              items: const [
                DropdownMenuItem(value: 'semua', child: Text('Semua tanggal')),
                DropdownMenuItem(value: 'tanggal', child: Text('Satu tanggal')),
                DropdownMenuItem(value: 'rentang', child: Text('Rentang tanggal')),
                DropdownMenuItem(value: 'bulan', child: Text('Bulan tertentu')),
                DropdownMenuItem(value: 'rentang-bulan', child: Text('Rentang bulan')),
                DropdownMenuItem(value: 'tahun', child: Text('Tahun tertentu')),
              ],
              onChanged: (v) => setState(() => _f = _f.copyWith(dateMode: v ?? 'semua')),
            ),
            if (_f.dateMode == 'tanggal') ...[
              const SizedBox(height: 10),
              _dateButton(_f.date ?? '-', () => _pickDate('date')),
            ],
            if (_f.dateMode == 'rentang') ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _dateButton('Dari: ${_f.start ?? '-'}', () => _pickDate('start'))),
                const SizedBox(width: 8),
                Expanded(child: _dateButton('S.d.: ${_f.end ?? '-'}', () => _pickDate('end'))),
              ]),
            ],
            if (_f.dateMode == 'bulan') ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _f.month,
                    decoration: const InputDecoration(labelText: 'Bulan'),
                    items: List.generate(12, (i) => DropdownMenuItem(value: i + 1, child: Text(_bulan[i]))),
                    onChanged: (v) => setState(() => _f = _f.copyWith(month: v)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _f.year,
                    decoration: const InputDecoration(labelText: 'Tahun'),
                    items: years.map((y) => DropdownMenuItem(value: y, child: Text('$y'))).toList(),
                    onChanged: (v) => setState(() => _f = _f.copyWith(year: v)),
                  ),
                ),
              ]),
            ],
            if (_f.dateMode == 'rentang-bulan') ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _f.startMonth,
                    decoration: const InputDecoration(labelText: 'Dari bulan'),
                    items: List.generate(12, (i) => DropdownMenuItem(value: i + 1, child: Text(_bulan[i]))),
                    onChanged: (v) => setState(() => _f = _f.copyWith(startMonth: v)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _f.endMonth,
                    decoration: const InputDecoration(labelText: 'S.d. bulan'),
                    items: List.generate(12, (i) => DropdownMenuItem(value: i + 1, child: Text(_bulan[i]))),
                    onChanged: (v) => setState(() => _f = _f.copyWith(endMonth: v)),
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                value: _f.year,
                decoration: const InputDecoration(labelText: 'Tahun'),
                items: years.map((y) => DropdownMenuItem(value: y, child: Text('$y'))).toList(),
                onChanged: (v) => setState(() => _f = _f.copyWith(year: v)),
              ),
            ],
            if (_f.dateMode == 'tahun') ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                value: _f.year,
                decoration: const InputDecoration(labelText: 'Tahun'),
                items: years.map((y) => DropdownMenuItem(value: y, child: Text('$y'))).toList(),
                onChanged: (v) => setState(() => _f = _f.copyWith(year: v)),
              ),
            ],
            _label('Unit / Lembaga'),
            DropdownButtonFormField<String>(
              value: _f.unit,
              decoration: const InputDecoration(),
              items: widget.units.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
              onChanged: (v) => setState(() => _f = _f.copyWith(unit: v ?? 'Semua')),
            ),
            _label('Kategori'),
            DropdownButtonFormField<String>(
              value: _f.category,
              decoration: const InputDecoration(),
              items: ['Semua', ..._cats].map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
              onChanged: (v) => setState(() => _f = _f.copyWith(category: v ?? 'Semua')),
            ),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context, const TxFilter()),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  child: const Text('Reset'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context, _f),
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
