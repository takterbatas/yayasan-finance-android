import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

/// Master Data (v1.0.7) — diatur admin (Super Admin / Ketua).
/// Bendahara/Auditor hanya LIHAT. Isi: Kategori Pemasukan, Kategori
/// Pengeluaran, Unit/Lembaga, Rekening Kas & Bank.
/// Tambah/ubah/nonaktifkan (bukan hapus) supaya transaksi lama yang memakai
/// nama itu tetap utuh.
class MasterDataScreen extends StatefulWidget {
  const MasterDataScreen({super.key});
  @override
  State<MasterDataScreen> createState() => _MasterDataScreenState();
}

class _MasterDataScreenState extends State<MasterDataScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  List<MasterCategory> _catsIn = [];
  List<MasterCategory> _catsEx = [];
  List<MasterUnit> _units = [];
  List<CashBankAccount> _accounts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _load();
  }

  Future<void> _load() async {
    final repo = context.read<AppState>().repo;
    final results = await Future.wait([
      repo.listCategories('pemasukan'),
      repo.listCategories('pengeluaran'),
      repo.listMasterUnits(),
      repo.listAccounts(),
    ]);
    if (!mounted) return;
    setState(() {
      _catsIn = results[0] as List<MasterCategory>;
      _catsEx = results[1] as List<MasterCategory>;
      _units = results[2] as List<MasterUnit>;
      _accounts = results[3] as List<CashBankAccount>;
      _loading = false;
    });
  }

  Future<void> _run(Future<void> Function() fn, String okMsg) async {
    try {
      await fn();
      await _load();
      if (mounted) showSnack(context, okMsg);
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    }
  }

  Future<String?> _textDialog(String title, String label, {String initial = ''}) async {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, decoration: InputDecoration(labelText: label)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Simpan')),
        ],
      ),
    );
  }

  Future<int?> _amountDialog(String title, int initial) async {
    final c = TextEditingController(text: formatRp(initial).replaceFirst('Rp ', ''));
    return showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [RupiahInputFormatter()],
          decoration: const InputDecoration(labelText: 'Nominal (Rp)', prefixText: 'Rp '),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, parseRupiah(c.text)), child: const Text('Simpan')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user!;
    final canEdit = user.canManageMaster;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Master Data'),
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Kategori Masuk'),
            Tab(text: 'Kategori Keluar'),
            Tab(text: 'Unit / Lembaga'),
            Tab(text: 'Rekening'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              if (!canEdit)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  color: AppColors.warning.withOpacity(.12),
                  child: Text('Peran ${user.roleLabel} hanya bisa melihat Master Data. Pengubahan hanya oleh Super Admin / Ketua Yayasan.',
                      style: const TextStyle(fontSize: 13)),
                ),
              Expanded(
                child: TabBarView(controller: _tabs, children: [
                  _categoryTab(_catsIn, 'pemasukan', canEdit),
                  _categoryTab(_catsEx, 'pengeluaran', canEdit),
                  _unitTab(canEdit),
                  _accountTab(canEdit),
                ]),
              ),
            ]),
    );
  }

  Widget _categoryTab(List<MasterCategory> list, String type, bool canEdit) {
    final user = context.read<AppState>().user!;
    final repo = context.read<AppState>().repo;
    return Column(children: [
      Expanded(
        child: ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: list.length,
          itemBuilder: (c, i) {
            final cat = list[i];
            return Card(
              child: ListTile(
                title: Text(cat.name, style: TextStyle(color: cat.active ? null : AppColors.muted, decoration: cat.active ? null : TextDecoration.lineThrough)),
                subtitle: Text(cat.active ? 'Aktif — muncul di form transaksi' : 'Nonaktif — tidak muncul di form'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (canEdit)
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      onPressed: () async {
                        final v = await _textDialog('Ubah Kategori', 'Nama kategori', initial: cat.name);
                        if (v != null && v.isNotEmpty && v != cat.name) {
                          await _run(() => repo.updateCategory(cat.id, v, user), 'Kategori diubah.');
                        }
                      },
                    ),
                  Switch(
                    value: cat.active,
                    onChanged: canEdit ? (v) => _run(() => repo.setCategoryActive(cat.id, v, user), v ? 'Kategori diaktifkan.' : 'Kategori dinonaktifkan.') : null,
                  ),
                ]),
              ),
            );
          },
        ),
      ),
      if (canEdit)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () async {
                final v = await _textDialog('Tambah Kategori ${type == 'pemasukan' ? 'Pemasukan' : 'Pengeluaran'}', 'Nama kategori baru');
                if (v != null && v.isNotEmpty) {
                  await _run(() => repo.addCategory(type, v, user), 'Kategori ditambahkan.');
                }
              },
              icon: const Icon(Icons.add),
              label: const Text('Tambah Kategori'),
            ),
          ),
        ),
    ]);
  }

  Widget _unitTab(bool canEdit) {
    final user = context.read<AppState>().user!;
    final repo = context.read<AppState>().repo;
    return Column(children: [
      Expanded(
        child: ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: _units.length,
          itemBuilder: (c, i) {
            final u = _units[i];
            return Card(
              child: ListTile(
                leading: const Icon(Icons.business_outlined, color: AppColors.primary),
                title: Text(u.name, style: TextStyle(color: u.active ? null : AppColors.muted, decoration: u.active ? null : TextDecoration.lineThrough)),
                subtitle: Text(u.active ? 'Aktif — bisa dipilih di transaksi' : 'Nonaktif'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (canEdit)
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      onPressed: () async {
                        final v = await _textDialog('Ubah Unit / Lembaga', 'Nama unit', initial: u.name);
                        if (v != null && v.isNotEmpty && v != u.name) {
                          await _run(() => repo.updateUnit(u.id, v, user), 'Unit diubah.');
                        }
                      },
                    ),
                  Switch(
                    value: u.active,
                    onChanged: canEdit ? (v) => _run(() => repo.setUnitActive(u.id, v, user), v ? 'Unit diaktifkan.' : 'Unit dinonaktifkan.') : null,
                  ),
                ]),
              ),
            );
          },
        ),
      ),
      if (canEdit)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () async {
                final v = await _textDialog('Tambah Unit / Lembaga', 'Nama lembaga baru');
                if (v != null && v.isNotEmpty) {
                  await _run(() => repo.addUnit(v, user), 'Unit ditambahkan.');
                }
              },
              icon: const Icon(Icons.add),
              label: const Text('Tambah Unit / Lembaga'),
            ),
          ),
        ),
    ]);
  }

  Widget _accountTab(bool canEdit) {
    final user = context.read<AppState>().user!;
    final repo = context.read<AppState>().repo;
    return Column(children: [
      Expanded(
        child: ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: _accounts.length,
          itemBuilder: (c, i) {
            final a = _accounts[i];
            return Card(
              child: ListTile(
                leading: Icon(a.type == 'kas' ? Icons.money_outlined : Icons.account_balance_outlined, color: AppColors.primary),
                title: Text(a.name, style: TextStyle(color: a.active ? null : AppColors.muted, decoration: a.active ? null : TextDecoration.lineThrough)),
                subtitle: Text('${a.type == 'kas' ? 'Kas Tunai' : 'Bank'}${a.accountNumber != null ? ' • ${a.accountNumber}' : ''} • Saldo ${formatRp(a.currentBalance)}'),
                trailing: Switch(
                  value: a.active,
                  onChanged: canEdit ? (v) => _run(() => repo.setAccountActive(a.id, v, user), v ? 'Rekening diaktifkan.' : 'Rekening dinonaktifkan.') : null,
                ),
              ),
            );
          },
        ),
      ),
      if (canEdit)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () async {
                final name = await _textDialog('Tambah Rekening', 'Nama rekening (mis. BCA)');
                if (name == null || name.isEmpty) return;
                final type = await showDialog<String>(
                  context: context,
                  builder: (ctx) => SimpleDialog(
                    title: const Text('Jenis Rekening'),
                    children: [
                      SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'kas'), child: const Text('Kas Tunai')),
                      SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'bank'), child: const Text('Bank')),
                    ],
                  ),
                );
                if (type == null || !mounted) return;
                final opening = await _amountDialog('Saldo Awal Rekening', 0);
                if (opening == null || !mounted) return;
                await _run(() => repo.addAccount(name, type, null, opening, user), 'Rekening ditambahkan.');
              },
              icon: const Icon(Icons.add),
              label: const Text('Tambah Rekening'),
            ),
          ),
        ),
    ]);
  }
}
