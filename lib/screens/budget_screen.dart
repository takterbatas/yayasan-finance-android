import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';
import 'form_pages.dart';

class BudgetScreen extends StatefulWidget {
  const BudgetScreen({super.key});
  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen> {
  Future<List<Budget>> _load() => context.read<AppState>().repo.listBudgets(2025);

  // v1.2.1: tambah anggaran adalah HALAMAN (BudgetFormPage), bukan dialog.
  Future<void> _addBudget() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const BudgetFormPage()),
    );
    if (saved == true && mounted) {
      showSnack(context, 'Anggaran tersimpan.');
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user!;
    return Scaffold(
      appBar: AppBar(title: const Text('Anggaran')),
      floatingActionButton: user.canInput
          ? FloatingActionButton(onPressed: _addBudget, backgroundColor: AppColors.primary, child: const Icon(Icons.add, color: Colors.white))
          : null,
      body: FutureBuilder<List<Budget>>(
        future: _load(),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          if (list.isEmpty) return const EmptyState(icon: Icons.account_balance_wallet_outlined, title: 'Belum ada anggaran', subtitle: 'Tambah anggaran tahunan lewat tombol +.');
          return ListView.builder(
            padding: scrollBottomPadding(context),
            itemCount: list.length,
            itemBuilder: (c, i) {
              final b = list[i];
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Expanded(child: Text('${b.unit} • ${b.category}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(color: (b.over90 ? AppColors.error : AppColors.success).withOpacity(.12), borderRadius: BorderRadius.circular(20)),
                        child: Text('${b.percent.toStringAsFixed(0)}%', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: b.over90 ? AppColors.error : AppColors.success)),
                      ),
                    ]),
                    const SizedBox(height: 4),
                    Text('Tahun ${b.year}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(value: (b.percent / 100).clamp(0, 1), minHeight: 10, backgroundColor: AppColors.border, valueColor: AlwaysStoppedAnimation(b.over90 ? AppColors.error : AppColors.primary)),
                    ),
                    const SizedBox(height: 10),
                    _row('Anggaran', formatRp(b.amount)),
                    _row('Realisasi (${b.percent.toStringAsFixed(0)}%)', formatRp(b.realized)),
                    _row('Sisa', formatRp(b.remaining)),
                    if (b.over90)
                      Container(
                        margin: const EdgeInsets.only(top: 8),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(color: AppColors.error.withOpacity(.1), borderRadius: BorderRadius.circular(8)),
                        child: const Text('Peringatan: realisasi sudah ≥ 90% dari anggaran.', style: TextStyle(color: AppColors.error, fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                    const SizedBox(height: 4),
                    const Text('Realisasi = total pengeluaran TERCATAT pada cakupan anggaran.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  ]),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(k, style: const TextStyle(fontSize: 13)), Text(v, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))]),
      );
}
