import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

class TransactionsScreen extends StatefulWidget {
  final bool standalone;
  const TransactionsScreen({super.key, this.standalone = false});
  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  String _filter = 'semua';
  String _query = '';
  String _unit = 'Semua';
  List<String> _units = ['Semua'];

  @override
  void initState() {
    super.initState();
    context.read<AppState>().repo.listUnits().then((u) {
      if (mounted) setState(() => _units = ['Semua', ...u]);
    });
  }

  Future<List<Tx>> _load() => context.read<AppState>().repo.listTransactions(filter: _filter, query: _query, unit: _unit);

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user!;
    final body = Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        // Baris filter bisa di-scroll horizontal: di layar sempit 3 chip +
        // dropdown unit tidak lagi meluber / terpotong di tepi kanan.
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final f in [('semua', 'Semua'), ('pemasukan', 'Pemasukan'), ('pengeluaran', 'Pengeluaran')])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(f.$2),
                  selected: _filter == f.$1,
                  selectedColor: AppColors.primary,
                  labelStyle: TextStyle(color: _filter == f.$1 ? Colors.white : AppColors.ink),
                  onSelected: (_) => setState(() => _filter = f.$1),
                ),
              ),
            const SizedBox(width: 4),
            DropdownButton<String>(
              value: _unit,
              underline: const SizedBox(),
              items: _units.map((u) => DropdownMenuItem(value: u, child: Text(u, style: const TextStyle(fontSize: 13)))).toList(),
              onChanged: (v) => setState(() => _unit = v ?? 'Semua'),
            ),
          ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextField(
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Cari transaksi...'),
          onChanged: (v) => setState(() => _query = v),
        ),
      ),
      const SizedBox(height: 8),
      Expanded(
        child: FutureBuilder<List<Tx>>(
          future: _load(),
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (snap.hasError) return Center(child: Text('Gagal memuat: ${snap.error}'));
            final list = snap.data!;
            if (list.isEmpty) {
              return const EmptyState(icon: Icons.receipt_long_outlined, title: 'Tidak ada transaksi', subtitle: 'Ubah filter/pencarian atau tambah transaksi baru.');
            }
            return RefreshIndicator(
              onRefresh: () async => setState(() {}),
              child: ListView.builder(
                // Padding bawah 96px: item terakhir bisa di-scroll penuh
                // di atas FAB (+), tidak lagi tertutup tombol.
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
                itemCount: list.length,
                itemBuilder: (c, i) => TxTile(list[i]),
              ),
            );
          },
        ),
      ),
    ]);

    if (widget.standalone) {
      return Scaffold(
        appBar: AppBar(title: const Text('Transaksi')),
        body: body,
        // Halaman Transaksi standalone (dibuka dari Dashboard "Lihat Semua"):
        // FAB juga di tengah bawah, lingkaran navy — konsisten dengan nav utama.
        floatingActionButton: user.canInput
            ? FloatingActionButton(
                onPressed: () => Navigator.pushNamed(context, '/transaction-form').then((_) => setState(() {})),
                backgroundColor: AppColors.navy,
                shape: const CircleBorder(),
                child: const Icon(Icons.add, color: Colors.white, size: 30),
              )
            : null,
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Transaksi')),
      body: body,
    );
  }
}
