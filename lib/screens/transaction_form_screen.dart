import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

/// Daftar fallback bila Master Data kosong (seharusnya tidak pernah terjadi —
/// Master Data di-seed saat instalasi). Sumber utama: Master Data (v1.0.7).
/// 'Syahriyah' / 'Pembayaran Santri' = setoran AGREGAT lump-sum dari aplikasi
/// Syahriyah lain (mis. terima Rp 5.000.000 ditulis 5 juta dalam satu
/// transaksi) — tanpa rincian per santri di aplikasi ini.
const incomeCategories = ['Donasi', 'Donasi Pendidikan', 'Donasi Sosial', 'Infaq', 'Shadaqah', 'Zakat', 'SPP Santri', 'Syahriyah', 'Pembayaran Santri', 'Biaya Pendidikan', 'Pendapatan Usaha', 'Bantuan Lembaga', 'Pendapatan Lainnya'];
const expenseCategories = ['Gaji Guru', 'Honorarium', 'Operasional', 'Pembelian ATK', 'Pembelian Buku', 'Listrik & Air', 'Pemeliharaan', 'Kegiatan Pendidikan', 'Transportasi', 'Kegiatan Sosial', 'Pengadaan', 'Beban Lainnya'];

/// Alur input Bendahara (v1.0.9), persis urutan yang diminta user:
/// Jenis (Pemasukan / Pengeluaran / Pindah Saldo) → Tanggal → Unit →
/// Kategori → Keterangan (opsional) → Jumlah → Bukti (opsional) → Simpan.
/// TIDAK ada pilihan Kas/Bank di form ini: Bendahara tidak ditanya rekening.
/// Semua transaksi baru memakai rekening default di belakang layar
/// (diutamakan 'Kas Tunai' — lihat AppDb.defaultAccount); saldo yang
/// penting adalah saldo per Unit dan saldo Global Yayasan.
/// Nama donatur/penerima & metode pembayaran juga tidak ditanyakan lagi —
/// yang dicatat hanya keterangan bebas (mis. 'beli Kertas F4').
class TransactionFormScreen extends StatefulWidget {
  /// Jika [existingId] diisi -> mode edit draft.
  final String? existingId;
  const TransactionFormScreen({super.key, this.existingId});
  @override
  State<TransactionFormScreen> createState() => _TransactionFormScreenState();
}

class _TransactionFormScreenState extends State<TransactionFormScreen> {
  String _type = 'pemasukan'; // pemasukan | pengeluaran | transfer
  String _category = incomeCategories.first;
  String _unit = '';
  String _toUnit = '';
  String? _pairCode; // terisi bila mengedit draft Pindah Saldo
  DateTime _date = DateTime.now();
  final _amount = TextEditingController();
  final _desc = TextEditingController();
  String? _attachPath;
  String? _attachName;
  List<String> _units = [];
  List<String> _incomeCats = incomeCategories;
  List<String> _expenseCats = expenseCategories;
  bool _loading = true;
  bool _saving = false;
  Tx? _existing;
  // Sisa saldo unit (dari transaksi yang sudah disetujui) — ditampilkan
  // saat input supaya Bendahara tahu batasnya sebelum menyimpan.
  int? _unitBalance;
  bool _loadingBalance = false;

  bool get _isTransfer => _type == 'transfer';

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final repo = context.read<AppState>().repo;
    // Kategori & unit dari Master Data (diatur admin); fallback ke daftar
    // lama bila Master Data kosong supaya form tidak pernah kosong.
    final results = await Future.wait([
      repo.listUnits(),
      repo.listActiveCategoryNames('pemasukan'),
      repo.listActiveCategoryNames('pengeluaran'),
    ]);
    _units = results[0] as List<String>;
    final inc = results[1] as List<String>;
    final exp = results[2] as List<String>;
    if (inc.isNotEmpty) _incomeCats = inc;
    if (exp.isNotEmpty) _expenseCats = exp;
    if (widget.existingId != null) {
      _existing = await repo.getTx(widget.existingId!);
      final t = _existing!;
      _date = DateTime.parse(t.date);
      _amount.text = formatRp(t.amount).replaceFirst('Rp ', '');
      _desc.text = _noteFromDescription(t);
      _attachPath = t.attachmentPath;
      _attachName = t.attachmentName;
      if (t.category == 'Pindah Saldo') {
        // Edit draft Pindah Saldo: buka sebagai form transfer (kedua kaki
        // diubah bersamaan lewat updateTransfer).
        final units = transferPairUnitsOf(t.description);
        _type = 'transfer';
        _pairCode = transferPairCodeOf(t.description);
        _unit = units?.from ?? t.unit;
        _toUnit = units?.to ?? '';
        if (!_units.contains(_toUnit)) _units = [..._units, _toUnit];
      } else {
        _type = t.type;
        _category = t.category;
        _unit = t.unit;
        // Draft lama boleh memakai kategori/unit yang sudah dinonaktifkan —
        // tetap tampilkan supaya bisa disimpan kembali.
        if (!_cats.contains(_category)) _cats.add(_category);
        if (!_units.contains(_unit)) _units = [..._units, _unit];
      }
    } else {
      _unit = _units.isNotEmpty ? _units.first : '';
      _toUnit = _units.length > 1 ? _units[1] : _unit;
    }
    if (!_isTransfer && !_cats.contains(_category)) _category = _cats.first;
    if (mounted) {
      setState(() => _loading = false);
      _refreshUnitBalance();
    }
  }

  /// Keterangan bebas dari deskripsi transaksi. Untuk kaki transfer,
  /// deskripsi diawali '[PS-...] Pindah saldo: A → B' — ambil sisanya
  /// setelah ' — ' sebagai keterangan.
  String _noteFromDescription(Tx t) {
    final d = t.description;
    if (d == null || d.isEmpty) return '';
    if (t.category == 'Pindah Saldo') {
      final idx = d.indexOf(' — ');
      return idx >= 0 ? d.substring(idx + 3) : '';
    }
    return d;
  }

  List<String> get _cats => _type == 'pemasukan' ? _incomeCats : _expenseCats;

  /// Muat ulang sisa saldo unit yang dipilih (dipanggil saat unit/jenis berubah).
  Future<void> _refreshUnitBalance() async {
    final unit = _unit;
    if (unit.isEmpty) return;
    setState(() => _loadingBalance = true);
    try {
      final bal = await context.read<AppState>().repo.unitBalance(unit);
      if (mounted && unit == _unit) setState(() => _unitBalance = bal);
    } catch (_) {
      // Saldo gagal dimuat bukan alasan memblokir form — validasi akhir
      // tetap berjalan di database saat menyimpan.
    } finally {
      if (mounted) setState(() => _loadingBalance = false);
    }
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime(2035));
    if (d != null) setState(() => _date = d);
  }

  Future<void> _pickFile() async {
    final res = await FilePicker.platform.pickFiles();
    if (res != null && res.files.single.path != null) {
      setState(() { _attachPath = res.files.single.path; _attachName = res.files.single.name; });
    }
  }

  void _onTypeChanged(String type) {
    setState(() {
      _type = type;
      if (!_isTransfer && !_cats.contains(_category)) _category = _cats.first;
      if (_isTransfer && _toUnit.isEmpty && _units.length > 1) {
        _toUnit = _units.firstWhere((u) => u != _unit, orElse: () => _units.first);
      }
    });
    _refreshUnitBalance();
  }

  Future<void> _save({required bool submit}) async {
    final amount = parseRupiah(_amount.text);
    if (amount <= 0) { showSnack(context, 'Jumlah harus lebih dari Rp 0.', error: true); return; }
    if (_unit.isEmpty) { showSnack(context, 'Pilih unit dari daftar (ketik untuk mencari).', error: true); return; }
    if (!_units.contains(_unit)) { showSnack(context, 'Pilih unit dari daftar (ketik untuk mencari).', error: true); return; }
    final note = _desc.text.trim().isEmpty ? null : _desc.text.trim();
    final user = context.read<AppState>().user!;
    final repo = context.read<AppState>().repo;
    final dateStr = _date.toIso8601String().substring(0, 10);
    setState(() => _saving = true);
    try {
      if (_isTransfer) {
        // ---- Pindah Saldo antar UNIT (bukan antar rekening) ----
        if (_toUnit.isEmpty || !_units.contains(_toUnit)) { showSnack(context, 'Pilih unit tujuan dari daftar (ketik untuk mencari).', error: true); return; }
        if (_unit == _toUnit) { showSnack(context, 'Unit asal dan unit tujuan tidak boleh sama.', error: true); return; }
        if (_pairCode != null) {
          await repo.updateTransfer(_pairCode!, amount: amount, date: dateStr, note: note, by: user);
          if (mounted) showSnack(context, 'Draft pindah saldo diperbarui.');
        } else {
          await repo.transferBetweenUnits(
            fromUnit: _unit, toUnit: _toUnit, amount: amount, date: dateStr,
            note: note, attachmentPath: _attachPath, attachmentName: _attachName,
            by: user, submit: submit);
          if (mounted) {
            showSnack(context, submit
                ? 'Pindah saldo diajukan untuk persetujuan Ketua.'
                : 'Draft pindah saldo tersimpan.');
          }
        }
        if (mounted) Navigator.pop(context, true);
        return;
      }
      // ---- Pemasukan / Pengeluaran biasa ----
      // Kategori HARUS dari Master Data (pilih dari daftar/saran) —
      // ketikan bebas yang tidak ada di daftar ditolak supaya data konsisten.
      if (!_cats.contains(_category)) { showSnack(context, 'Pilih kategori dari daftar (ketik untuk mencari).', error: true); return; }
      String id;
      if (_existing != null) {
        final t = Tx(id: _existing!.id, number: _existing!.number, type: _type, category: _category,
            party: null, unit: _unit, amount: amount,
            paymentMethod: 'Tunai', accountId: _existing!.accountId, accountName: _existing!.accountName, date: dateStr,
            description: note,
            attachmentPath: _attachPath, attachmentName: _attachName,
            status: 'draft', createdBy: _existing!.createdBy, createdByName: _existing!.createdByName);
        await repo.updateTxDraft(t, user);
        id = t.id;
      } else {
        final t = Tx(id: '', number: '', type: _type, category: _category,
            party: null, unit: _unit, amount: amount,
            // Rekening TIDAK ditanyakan di form (v1.0.9) — insertTx memakai
            // rekening default di belakang layar.
            paymentMethod: 'Tunai', accountId: '', accountName: '', date: dateStr,
            description: note,
            attachmentPath: _attachPath, attachmentName: _attachName,
            status: 'draft', createdBy: user.id, createdByName: user.name);
        id = await repo.insertTx(t, user);
      }
      if (submit) {
        await repo.changeStatus(id, 'diajukan', user);
        if (mounted) showSnack(context, 'Transaksi diajukan untuk persetujuan.');
      } else {
        if (mounted) showSnack(context, 'Draft tersimpan.');
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      // Pesan validasi dari database (mis. saldo unit tidak mencukupi)
      // diteruskan apa adanya supaya Bendahara tahu persis penyebabnya.
      if (mounted) showSnack(context, 'Gagal menyimpan: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user!;
    return Scaffold(
      appBar: AppBar(title: Text(_existing == null
          ? 'Tambah Transaksi'
          : (_isTransfer ? 'Ubah Draft Pindah Saldo' : 'Ubah Draft Transaksi'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // 1) JENIS
                Row(children: [
                  Expanded(child: _typeTab('Pemasukan', 'pemasukan')),
                  const SizedBox(width: 8),
                  Expanded(child: _typeTab('Pengeluaran', 'pengeluaran')),
                  const SizedBox(width: 8),
                  Expanded(child: _typeTab('Pindah Saldo', 'transfer')),
                ]),
                const SizedBox(height: 16),
                // 2) TANGGAL
                _label('Tanggal *'),
                InkWell(
                  onTap: _pickDate,
                  child: InputDecorator(
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.calendar_today_outlined)),
                    child: Text(formatTanggal(_date)),
                  ),
                ),
                const SizedBox(height: 12),
                // 3) UNIT (asal)
                _label(_isTransfer ? 'Unit Asal *' : 'Unit *'),
                Autocomplete<String>(
                  key: ValueKey('unit-$_type'),
                  initialValue: TextEditingValue(text: _unit),
                  optionsBuilder: (value) {
                    final q = value.text.toLowerCase();
                    return _units.where((u) => q.isEmpty || u.toLowerCase().contains(q));
                  },
                  onSelected: (v) {
                    setState(() => _unit = v);
                    _refreshUnitBalance();
                  },
                  fieldViewBuilder: (ctx, controller, focusNode, onSubmit) => TextFormField(
                    controller: controller,
                    focusNode: focusNode,
                    decoration: const InputDecoration(hintText: 'Ketik untuk mencari unit / lembaga...'),
                    onChanged: (v) {
                      _unit = v;
                      if (_units.contains(v)) _refreshUnitBalance();
                    },
                  ),
                ),
                // Sisa saldo unit — supaya Bendahara tahu batasnya sebelum menyimpan.
                if (_unit.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(children: [
                    Icon(Icons.account_balance_wallet_outlined, size: 15, color: (_unitBalance ?? 0) < 0 ? AppColors.error : AppColors.teal),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _loadingBalance
                            ? 'Memuat saldo $_unit...'
                            : _unitBalance == null
                                ? 'Saldo $_unit belum dapat dimuat.'
                                : 'Saldo $_unit: ${formatRp(_unitBalance!)}${_type == 'pengeluaran' || _isTransfer ? ' (tersedia untuk dipakai)' : ''}',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
                            color: (_unitBalance ?? 0) < 0 ? AppColors.error : AppColors.teal),
                      ),
                    ),
                  ]),
                ],
                if (_isTransfer) ...[
                  const SizedBox(height: 12),
                  _label('Unit Tujuan *'),
                  Autocomplete<String>(
                    key: const ValueKey('unit-tujuan'),
                    initialValue: TextEditingValue(text: _toUnit),
                    optionsBuilder: (value) {
                      final q = value.text.toLowerCase();
                      return _units.where((u) => u != _unit && (q.isEmpty || u.toLowerCase().contains(q)));
                    },
                    onSelected: (v) => setState(() => _toUnit = v),
                    fieldViewBuilder: (ctx, controller, focusNode, onSubmit) => TextFormField(
                      controller: controller,
                      focusNode: focusNode,
                      decoration: const InputDecoration(hintText: 'Ketik untuk mencari unit tujuan...'),
                      onChanged: (v) => _toUnit = v,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text('Saldo global yayasan tidak berubah — hanya pindah antar unit.',
                      style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ],
                // 4) KATEGORI (tidak ada untuk Pindah Saldo — kategorinya tetap)
                if (!_isTransfer) ...[
                  const SizedBox(height: 12),
                  _label('Kategori *'),
                  // Auto-suggest dari Master Data: ketik huruf awal → saran muncul.
                  // Key per jenis supaya ganti Pemasukan/Pengeluaran me-reset isian.
                  Autocomplete<String>(
                    key: ValueKey('cat-$_type'),
                    initialValue: TextEditingValue(text: _category),
                    optionsBuilder: (value) {
                      final q = value.text.toLowerCase();
                      return _cats.where((c) => q.isEmpty || c.toLowerCase().contains(q));
                    },
                    onSelected: (v) => setState(() => _category = v),
                    fieldViewBuilder: (ctx, controller, focusNode, onSubmit) => TextFormField(
                      controller: controller,
                      focusNode: focusNode,
                      decoration: const InputDecoration(hintText: 'Ketik untuk mencari kategori...'),
                      onChanged: (v) => _category = v,
                    ),
                  ),
                ],
                // 5) KETERANGAN (opsional)
                const SizedBox(height: 12),
                _label('Keterangan (Opsional)'),
                TextField(controller: _desc, maxLines: 2, decoration: const InputDecoration(hintText: 'mis. beli Kertas F4')),
                // 6) JUMLAH
                const SizedBox(height: 12),
                _label('Jumlah (Rp) *'),
                TextField(
                  controller: _amount,
                  keyboardType: TextInputType.number,
                  inputFormatters: [RupiahInputFormatter()],
                  decoration: const InputDecoration(prefixText: 'Rp '),
                ),
                // 7) BUKTI (opsional)
                const SizedBox(height: 12),
                _label('Bukti (Opsional)'),
                Row(children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(12), color: Colors.white),
                      child: Text(_attachName ?? 'Belum ada file dipilih', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(onPressed: _pickFile, icon: const Icon(Icons.upload_file_outlined), label: const Text('Pilih File')),
                ]),
                const SizedBox(height: 8),
                const Text('Bukti disimpan sebagai file lokal di HP (path tersimpan di transaksi).', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                const SizedBox(height: 20),
                if (!user.canInput)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: AppColors.warning.withOpacity(.12), borderRadius: BorderRadius.circular(10)),
                    child: Text('Peran ${user.roleLabel} bersifat read-only dan tidak dapat menambah transaksi.', style: const TextStyle(fontSize: 13)),
                  )
                else ...[
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _saving ? null : () => _save(submit: false),
                      child: const Text('Simpan sebagai Draft'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: _saving ? null : () => _save(submit: true),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                      child: const Text('Simpan & Ajukan Persetujuan'),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
              ]),
            ),
    );
  }

  Widget _typeTab(String label, String value) {
    final selected = _type == value;
    return InkWell(
      onTap: () => _onTypeChanged(value),
      child: Container(
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? AppColors.primary : AppColors.border),
        ),
        child: Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: selected ? Colors.white : AppColors.ink)),
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
      );
}
