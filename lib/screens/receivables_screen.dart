import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';
import 'form_pages.dart';

const receivableCategories = ['SPP', 'Donasi dijanjikan', 'Infaq', 'Lainnya'];

/// Piutang (Phase 5): daftar, tambah, bayar sebagian, riwayat pembayaran.
/// Piutang yang belum dibayar TIDAK dihitung sebagai kas/saldo.
/// Pembayaran langsung TERCATAT sebagai transaksi pemasukan — kas masuk
/// saat itu juga; bila pembayaran dibatalkan lewat reversal, sisa dikembalikan.
class ReceivablesScreen extends StatefulWidget {
  const ReceivablesScreen({super.key});
  @override
  State<ReceivablesScreen> createState() => _ReceivablesScreenState();
}

class _ReceivablesScreenState extends State<ReceivablesScreen> {
  Future<List<Receivable>> _load() => context.read<AppState>().repo.listReceivables();

  Color _statusColor(String s) => switch (s) {
        'Lunas' => AppColors.success,
        'Sebagian' => AppColors.warning,
        'Jatuh Tempo' => AppColors.error,
        _ => AppColors.primary,
      };

  // v1.2.1: tambah piutang adalah HALAMAN (DebtFormPage), bukan dialog.
  Future<void> _addDialog() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => const DebtFormPage(
          kind: 'piutang',
          categories: receivableCategories,
          partyLabel: 'Nama Pihak',
          partyHint: 'Santri Kelas 7A',
        ),
      ),
    );
    if (saved == true && mounted) {
      showSnack(context, 'Piutang tersimpan.');
      setState(() {});
    }
  }

  // v1.2.1: detail piutang adalah HALAMAN (DebtDetailPage), bukan dialog.
  Future<void> _detailDialog(Receivable r) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DebtDetailPage(kind: 'piutang', debtId: r.id)),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user!;
    return Scaffold(
      appBar: AppBar(title: const Text('Piutang')),
      floatingActionButton: user.canInput
          ? FloatingActionButton(onPressed: _addDialog, backgroundColor: AppColors.primary, child: const Icon(Icons.add, color: Colors.white))
          : null,
      body: FutureBuilder<List<Receivable>>(
        future: _load(),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) return Center(child: Text('Gagal memuat piutang: ${snap.error}'));
          final list = snap.data!;
          final totalSisa = list.fold<int>(0, (a, r) => a + r.remaining);
          if (list.isEmpty) {
            return const EmptyState(icon: Icons.handshake_outlined, title: 'Belum ada piutang', subtitle: 'Tambah piutang (SPP, donasi yang dijanjikan, infaq) lewat tombol +.');
          }
          return ListView(padding: scrollBottomPadding(context), children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Total Sisa Piutang', style: TextStyle(color: Colors.white70)),
                Text(formatRp(totalSisa), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                const Text('Piutang belum dibayar TIDAK dihitung sebagai kas/saldo.', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            const SizedBox(height: 12),
            ...list.map((r) => Card(
                  child: InkWell(
                    onTap: () => _detailDialog(r),
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(r.party, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(color: _statusColor(r.status).withOpacity(.12), borderRadius: BorderRadius.circular(20)),
                            child: Text(r.status, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _statusColor(r.status))),
                          ),
                        ]),
                        const SizedBox(height: 2),
                        Text('${r.category} • ${r.unit} • Jatuh tempo ${formatTanggal(DateTime.parse(r.dueDate))}${r.isDueSoon ? ' • segera jatuh tempo' : ''}',
                            style: TextStyle(fontSize: 12, color: r.status == 'Jatuh Tempo' ? AppColors.error : AppColors.muted, fontWeight: r.isDueSoon || r.status == 'Jatuh Tempo' ? FontWeight.w700 : FontWeight.w400)),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: r.totalAmount > 0 ? (r.paidAmount / r.totalAmount).clamp(0, 1) : 0,
                            minHeight: 8, backgroundColor: AppColors.border,
                            valueColor: const AlwaysStoppedAnimation(AppColors.teal),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Text('Total ${formatRp(r.totalAmount)} • Dibayar ${formatRp(r.paidAmount)}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                          Text('Sisa ${formatRp(r.remaining)}', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy)),
                        ]),
                      ]),
                    ),
                  ),
                )),
            const SizedBox(height: 8),
            const Text('Ketuk satu piutang untuk melihat riwayat pembayaran dan mencatat pembayaran sebagian.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ]);
        },
      ),
    );
  }
}
