import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';
import 'form_pages.dart';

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

  // v1.2.1: input nama/nominal adalah HALAMAN (TextInputPage),
  // bukan dialog — "Halaman semua".
  Future<String?> _textDialog(String title, String label, {String initial = ''}) async =>
      Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (_) => TextInputPage(title: title, label: label, initial: initial),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user!;
    final canEdit = user.canManageMaster;
    return Scaffold(
      appBar: AppBar(title: const Text('Master Data')),
      // v1.2.1 — TabBar PINDAH dari AppBar.bottom ke badan layar: di dalam
      // AppBar, teks tab terpotong di tepi bawah dan warnanya redup (label
      // tak aktif memakai warna gelap di atas biru). Di badan layar, tinggi
      // dan warna tab terkontrol penuh.
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              Material(
                color: AppColors.primary,
                child: TabBar(
                  controller: _tabs,
                  isScrollable: true,
                  labelColor: Colors.white,
                  unselectedLabelColor: Colors.white70,
                  indicatorColor: Colors.white,
                  indicatorWeight: 3,
                  indicatorSize: TabBarIndicatorSize.tab,
                  labelStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  unselectedLabelStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                  labelPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  tabs: const [
                    Tab(text: 'Kategori Masuk'),
                    Tab(text: 'Kategori Keluar'),
                    Tab(text: 'Unit / Lembaga'),
                    Tab(text: 'Rekening'),
                  ],
                ),
              ),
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
        SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(16, 0, 16, 16),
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
                // v1.2.4: saldo awal unit ditampilkan bila > 0 — saldo awal
                // ikut dihitung dalam saldo unit (lihat UnitFormPage).
                subtitle: Text(u.active
                    ? 'Aktif — bisa dipilih di transaksi${u.openingBalance > 0 ? ' • Saldo awal ${formatRp(u.openingBalance)}' : ''}'
                    : 'Nonaktif${u.openingBalance > 0 ? ' • Saldo awal ${formatRp(u.openingBalance)}' : ''}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (canEdit)
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      onPressed: () async {
                        // v1.2.4: ubah unit adalah HALAMAN (UnitFormPage:
                        // nama + saldo awal), bukan input satu field.
                        final saved = await Navigator.push<bool>(
                          context,
                          MaterialPageRoute(builder: (_) => UnitFormPage(unit: u)),
                        );
                        if (saved == true) {
                          await _load();
                          if (context.mounted) showSnack(context, 'Unit diubah.');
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
        SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () async {
                // v1.2.4: tambah unit adalah HALAMAN (UnitFormPage:
                // nama + saldo awal), bukan input satu field.
                final saved = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => const UnitFormPage()),
                );
                if (saved == true) {
                  await _load();
                  if (context.mounted) showSnack(context, 'Unit ditambahkan.');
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
        SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () async {
                final saved = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => const AccountFormPage()),
                );
                // Halaman sudah menyimpan; muat ulang daftar + beri kabar.
                if (saved == true) {
                  await _load();
                  if (context.mounted) showSnack(context, 'Rekening ditambahkan.');
                }
              },
              icon: const Icon(Icons.add),
              label: const Text('Tambah Rekening'),
            ),
          ),
        ),
    ]);
  }
}
