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
const paymentMethods = ['Tunai', 'Transfer Bank', 'QRIS', 'Cek/Giro'];

class TransactionFormScreen extends StatefulWidget {
  /// Jika [existingId] diisi -> mode edit draft.
  final String? existingId;
  const TransactionFormScreen({super.key, this.existingId});
  @override
  State<TransactionFormScreen> createState() => _TransactionFormScreenState();
}

class _TransactionFormScreenState extends State<TransactionFormScreen> {
  String _type = 'pemasukan';
  String _category = incomeCategories.first;
  String _unit = 'Pendidikan';
  String _method = 'Transfer Bank';
  String _accountId = '';
  DateTime _date = DateTime.now();
  final _party = TextEditingController();
  final _amount = TextEditingController();
  final _desc = TextEditingController();
  String? _attachPath;
  String? _attachName;
  List<CashBankAccount> _accounts = [];
  List<String> _units = ['Pendidikan'];
  List<String> _incomeCats = incomeCategories;
  List<String> _expenseCats = expenseCategories;
  bool _loading = true;
  bool _saving = false;
  Tx? _existing;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final repo = context.read<AppState>().repo;
    // Rekening aktif saja (yang dinonaktifkan di Master Data tidak muncul).
    // Kategori & unit dari Master Data (diatur admin); fallback ke daftar
    // lama bila Master Data kosong supaya form tidak pernah kosong.
    final results = await Future.wait([
      repo.listActiveAccounts(),
      repo.listUnits(),
      repo.listActiveCategoryNames('pemasukan'),
      repo.listActiveCategoryNames('pengeluaran'),
    ]);
    _accounts = results[0] as List<CashBankAccount>;
    _units = results[1] as List<String>;
    final inc = results[2] as List<String>;
    final exp = results[3] as List<String>;
    if (inc.isNotEmpty) _incomeCats = inc;
    if (exp.isNotEmpty) _expenseCats = exp;
    if (_accounts.isNotEmpty) _accountId = _accounts.first.id;
    if (widget.existingId != null) {
      _existing = await repo.getTx(widget.existingId!);
      final t = _existing!;
      _type = t.type;
      _category = t.category;
      _unit = t.unit;
      _method = t.paymentMethod;
      _accountId = t.accountId;
      _date = DateTime.parse(t.date);
      _party.text = t.party ?? '';
      _amount.text = formatRp(t.amount).replaceFirst('Rp ', '');
      _desc.text = t.description ?? '';
      _attachPath = t.attachmentPath;
      _attachName = t.attachmentName;
      // Draft lama boleh memakai kategori/unit yang sudah dinonaktifkan —
      // tetap tampilkan supaya bisa disimpan kembali.
      if (!_cats.contains(_category)) _cats.add(_category);
      if (!_units.contains(_unit)) _units = [..._units, _unit];
    }
    if (mounted) setState(() => _loading = false);
  }

  List<String> get _cats => _type == 'pemasukan' ? _incomeCats : _expenseCats;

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

  Future<void> _save({required bool submit}) async {
    final amount = parseRupiah(_amount.text);
    if (amount <= 0) { showSnack(context, 'Jumlah harus lebih dari Rp 0.', error: true); return; }
    if (_accountId.isEmpty) { showSnack(context, 'Pilih rekening kas/bank.', error: true); return; }
    // Kategori & unit HARUS dari Master Data (pilih dari daftar/saran) —
    // ketikan bebas yang tidak ada di daftar ditolak supaya data konsisten.
    if (!_cats.contains(_category)) { showSnack(context, 'Pilih kategori dari daftar (ketik untuk mencari).', error: true); return; }
    if (!_units.contains(_unit)) { showSnack(context, 'Pilih unit dari daftar (ketik untuk mencari).', error: true); return; }
    final user = context.read<AppState>().user!;
    setState(() => _saving = true);
    try {
      final repo = context.read<AppState>().repo;
      final acc = _accounts.firstWhere((a) => a.id == _accountId);
      final dateStr = _date.toIso8601String().substring(0, 10);
      String id;
      if (_existing != null) {
        final t = Tx(id: _existing!.id, number: _existing!.number, type: _type, category: _category,
            party: _party.text.trim().isEmpty ? null : _party.text.trim(), unit: _unit, amount: amount,
            paymentMethod: _method, accountId: _accountId, accountName: acc.name, date: dateStr,
            description: _desc.text.trim().isEmpty ? null : _desc.text.trim(),
            attachmentPath: _attachPath, attachmentName: _attachName,
            status: 'draft', createdBy: _existing!.createdBy, createdByName: _existing!.createdByName);
        await repo.updateTxDraft(t, user);
        id = t.id;
      } else {
        final t = Tx(id: '', number: '', type: _type, category: _category,
            party: _party.text.trim().isEmpty ? null : _party.text.trim(), unit: _unit, amount: amount,
            paymentMethod: _method, accountId: _accountId, accountName: acc.name, date: dateStr,
            description: _desc.text.trim().isEmpty ? null : _desc.text.trim(),
            attachmentPath: _attachPath, attachmentName: _attachName,
            status: 'draft', createdBy: user.id, createdByName: user.name);
        id = await repo.insertTx(t, user);
        if (_attachPath != null) {
          // Bukti dicatat di tabel attachments lewat jalur yang sama (path tersimpan di transaksi).
        }
      }
      if (submit) {
        await repo.changeStatus(id, 'diajukan', user);
        if (mounted) showSnack(context, 'Transaksi diajukan untuk persetujuan.');
      } else {
        if (mounted) showSnack(context, 'Draft tersimpan.');
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, 'Gagal menyimpan: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user!;
    return Scaffold(
      appBar: AppBar(title: Text(_existing == null ? 'Tambah Transaksi' : 'Ubah Draft Transaksi')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: _typeTab('Pemasukan', 'pemasukan')),
                  const SizedBox(width: 10),
                  Expanded(child: _typeTab('Pengeluaran', 'pengeluaran')),
                ]),
                const SizedBox(height: 16),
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
                const SizedBox(height: 12),
                _label('Tanggal *'),
                InkWell(
                  onTap: _pickDate,
                  child: InputDecorator(
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.calendar_today_outlined)),
                    child: Text(formatTanggal(_date)),
                  ),
                ),
                const SizedBox(height: 12),
                _label(_type == 'pemasukan' ? 'Nama Donatur' : 'Nama Penerima / Vendor'),
                TextField(controller: _party, decoration: InputDecoration(hintText: _type == 'pemasukan' ? 'Bapak Ahmad' : 'Toko ATK')),
                const SizedBox(height: 12),
                _label('Unit *'),
                Autocomplete<String>(
                  initialValue: TextEditingValue(text: _unit),
                  optionsBuilder: (value) {
                    final q = value.text.toLowerCase();
                    return _units.where((u) => q.isEmpty || u.toLowerCase().contains(q));
                  },
                  onSelected: (v) => setState(() => _unit = v),
                  fieldViewBuilder: (ctx, controller, focusNode, onSubmit) => TextFormField(
                    controller: controller,
                    focusNode: focusNode,
                    decoration: const InputDecoration(hintText: 'Ketik untuk mencari unit / lembaga...'),
                    onChanged: (v) => _unit = v,
                  ),
                ),
                const SizedBox(height: 12),
                _label('Jumlah (Rp) *'),
                TextField(
                  controller: _amount,
                  keyboardType: TextInputType.number,
                  inputFormatters: [RupiahInputFormatter()],
                  decoration: const InputDecoration(prefixText: 'Rp '),
                ),
                const SizedBox(height: 12),
                _label('Metode Pembayaran'),
                DropdownButtonFormField<String>(
                  value: _method,
                  items: paymentMethods.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                  onChanged: (v) => setState(() => _method = v ?? paymentMethods.first),
                  decoration: const InputDecoration(),
                ),
                const SizedBox(height: 12),
                _label('Rekening Kas/Bank *'),
                DropdownButtonFormField<String>(
                  value: _accountId.isEmpty ? null : _accountId,
                  items: _accounts.map((a) => DropdownMenuItem(value: a.id, child: Text('${a.name} — ${formatRp(a.currentBalance)}'))).toList(),
                  onChanged: (v) => setState(() => _accountId = v ?? ''),
                  decoration: const InputDecoration(),
                ),
                const SizedBox(height: 12),
                _label('Deskripsi (Opsional)'),
                TextField(controller: _desc, maxLines: 2, decoration: const InputDecoration(hintText: 'Donasi untuk kegiatan pendidikan')),
                const SizedBox(height: 12),
                _label('Upload Bukti (Opsional)'),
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
      onTap: () => setState(() {
        _type = value;
        if (!_cats.contains(_category)) _category = _cats.first;
      }),
      child: Container(
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? AppColors.primary : AppColors.border),
        ),
        child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: selected ? Colors.white : AppColors.ink)),
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
      );
}
