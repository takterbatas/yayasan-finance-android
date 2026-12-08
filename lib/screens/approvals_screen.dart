import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

class ApprovalsScreen extends StatefulWidget {
  const ApprovalsScreen({super.key});
  @override
  State<ApprovalsScreen> createState() => _ApprovalsScreenState();
}

class _ApprovalsScreenState extends State<ApprovalsScreen> {
  Future<List<Tx>> _load() => context.read<AppState>().repo.listTransactions(query: '');
  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user!;
    return Scaffold(
      appBar: AppBar(title: const Text('Persetujuan')),
      body: FutureBuilder<List<Tx>>(
        future: _load(),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          final pending = snap.data!.where((t) => t.status == 'diajukan').toList();
          final history = snap.data!.where((t) => t.status == 'disetujui' || t.status == 'ditolak').take(10).toList();
          if (pending.isEmpty && history.isEmpty) {
            return const EmptyState(icon: Icons.check_circle_outline, title: 'Tidak ada pengajuan', subtitle: 'Transaksi yang diajukan akan muncul di sini untuk disetujui/ditolak.');
          }
          return ListView(padding: const EdgeInsets.all(12), children: [
            if (pending.isNotEmpty) ...[
              const Padding(padding: EdgeInsets.all(4), child: Text('Menunggu Persetujuan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
              ...pending.map((t) => TxTile(t)),
              if (!user.canApprove)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text('Anda masuk sebagai ${user.roleLabel}. Hanya Ketua Yayasan yang dapat menyetujui/menolak.', style: const TextStyle(color: Colors.grey)),
                ),
            ],
            if (history.isNotEmpty) ...[
              const Padding(padding: EdgeInsets.all(4), child: Text('Riwayat Keputusan Terakhir', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
              ...history.map((t) => TxTile(t)),
            ],
          ]);
        },
      ),
    );
  }
}
