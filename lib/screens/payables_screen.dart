import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';
import 'form_pages.dart';

const payableCategories = ['Listrik & Air', 'Pengadaan', 'Operasional', 'Gaji', 'Lainnya'];

/// Utang (Phase 5): daftar, tambah, bayar sebagian, riwayat pembayaran.
/// Utang yang belum dibayar TIDAK dihitung sebagai pengeluaran kas.
/// Pembayaran langsung TERCATAT sebagai transaksi pengeluaran — kas keluar
/// saat itu juga; bila pembayaran dibatalkan lewat reversal, sisa dikembalikan.
class PayablesScreen extends StatefulWidget {
  const PayablesScreen({super.key});
  @override
  State<PayablesScreen> createState() => _PayablesScreenState();
}

class _PayablesScreenState extends State<PayablesScreen> {
  Future<List<Payable>> _load() => context.read<AppState>().repo.listPayables();

  Color _statusColor(String s) => switch (s) {
        'Lunas' => AppColors.success,
        'Sebagian' => AppColors.warning,
        'Jatuh Tempo' => AppColors.error,
        _ => AppColors.primary,
      };

  // v1.2.1: tambah utang adalah HALAMAN (DebtFormPage), bukan dialog.
  Future<void> _addDialog() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => const DebtFormPage(
          kind: 'utang',
          categories: payableCategories,
          partyLabel: 'Nama Vendor / Pihak',
          partyHint: 'PLN',
        ),
      ),
    );
    if (saved == true && mounted) {
      showSnack(context, 'Utang tersimpan.');
      setState(() {});
    }
  }

  // v1.2.1: detail utang adalah HALAMAN (DebtDetailPage), bukan dialog.
  Future<void> _detailDialog(Payable p) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DebtDetailPage(kind: 'utang', debtId: p.id)),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user!;
    return Scaffold(
      appBar: AppBar(title: const Text('Utang')),
      floatingActionButton: user.canInput
          ? FloatingActionButton(onPressed: _addDialog, backgroundColor: AppColors.primary, child: const Icon(Icons.add, color: Colors.white))
          : null,
      body: FutureBuilder<List<Payable>>(
        future: _load(),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) return Center(child: Text('Gagal memuat utang: ${snap.error}'));
          final list = snap.data!;
          final totalSisa = list.fold<int>(0, (a, p) => a + p.remaining);
          if (list.isEmpty) {
            return const EmptyState(icon: Icons.receipt_long_outlined, title: 'Belum ada utang', subtitle: 'Tambah utang (tagihan vendor, biaya operasional) lewat tombol +.');
          }
          return ListView(padding: scrollBottomPadding(context), children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: AppColors.error, borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Total Sisa Utang', style: TextStyle(color: Colors.white70)),
                Text(formatRp(totalSisa), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                const Text('Utang belum dibayar TIDAK dihitung sebagai pengeluaran kas.', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            const SizedBox(height: 12),
            ...list.map((p) => Card(
                  child: InkWell(
                    onTap: () => _detailDialog(p),
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(p.party, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(color: _statusColor(p.status).withOpacity(.12), borderRadius: BorderRadius.circular(20)),
                            child: Text(p.status, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _statusColor(p.status))),
                          ),
                        ]),
                        const SizedBox(height: 2),
                        Text('${p.category} • ${p.unit} • Jatuh tempo ${formatTanggal(DateTime.parse(p.dueDate))}${p.isDueSoon ? ' • segera jatuh tempo' : ''}',
                            style: TextStyle(fontSize: 12, color: p.status == 'Jatuh Tempo' ? AppColors.error : AppColors.muted, fontWeight: p.isDueSoon || p.status == 'Jatuh Tempo' ? FontWeight.w700 : FontWeight.w400)),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: p.totalAmount > 0 ? (p.paidAmount / p.totalAmount).clamp(0, 1) : 0,
                            minHeight: 8, backgroundColor: AppColors.border,
                            valueColor: const AlwaysStoppedAnimation(AppColors.error),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Text('Total ${formatRp(p.totalAmount)} • Dibayar ${formatRp(p.paidAmount)}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                          Text('Sisa ${formatRp(p.remaining)}', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy)),
                        ]),
                      ]),
                    ),
                  ),
                )),
            const SizedBox(height: 8),
            const Text('Ketuk satu utang untuk melihat riwayat pembayaran dan mencatat pembayaran sebagian.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ]);
        },
      ),
    );
  }
}
