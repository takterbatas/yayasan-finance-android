import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

/// Layar Permintaan Perubahan (v1.2.0).
///
/// BUKAN kembalinya alur persetujuan pencatatan: transaksi baru TETAP
/// langsung Tercatat tanpa persetujuan (keputusan user 2026-12-09).
/// Yang diatur di sini HANYA edit/hapus transaksi yang SUDAH tercatat:
/// Bendahara mengajukan permintaan (dengan alasan), Super Admin
/// menyetujui/menolak. Semua tercatat di audit log: siapa mengajukan,
/// siapa memutuskan, kapan.
class ChangeRequestsScreen extends StatefulWidget {
  const ChangeRequestsScreen({super.key});
  @override
  State<ChangeRequestsScreen> createState() => _ChangeRequestsScreenState();
}

class _ChangeRequestsScreenState extends State<ChangeRequestsScreen> {
  Future<List<ChangeRequest>>? _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() => _future = context.read<AppState>().repo.listChangeRequests());
  }

  Future<void> _decide(ChangeRequest r, bool approve) async {
    final state = context.read<AppState>();
    final user = state.user;
    if (user == null) return;
    final ok = await confirmDialog(
      context,
      approve ? 'Setujui ${r.actionLabel}?' : 'Tolak ${r.actionLabel}?',
      '${r.actionLabel} transaksi ${r.txNumber}${r.reason != null ? '\n\nAlasan: ${r.reason}' : ''}',
    );
    if (ok != true) return;
    try {
      await state.repo.decideChangeRequest(r.id, approve, user);
      if (mounted) showSnack(context, approve ? 'Permintaan disetujui dan diterapkan.' : 'Permintaan ditolak.');
      _reload();
    } catch (e) {
      if (mounted) showSnack(context, 'Gagal: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final isAdmin = state.user?.isAdmin ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('Permintaan Perubahan')),
      body: FutureBuilder<List<ChangeRequest>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: SkeletonList(rows: 4),
            );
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
          final all = snap.data!;
          if (all.isEmpty) {
            return const EmptyState(
              icon: Icons.rule_outlined,
              title: 'Belum ada permintaan',
              subtitle: 'Permintaan edit atau hapus transaksi akan muncul di sini.',
            );
          }
          final pending = all.where((r) => r.isPending).toList();
          final decided = all.where((r) => !r.isPending).toList();
          return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
            if (pending.isNotEmpty) ...[
              const Text('Menunggu Keputusan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.navy)),
              const SizedBox(height: 8),
              ...pending.map(_requestCard),
              const SizedBox(height: 16),
            ],
            if (decided.isNotEmpty) ...[
              const Text('Riwayat Keputusan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.navy)),
              const SizedBox(height: 8),
              ...decided.map(_requestCard),
            ],
          ]);
        },
      ),
    );
  }

  Widget _requestCard(ChangeRequest r) {
    final isAdmin = context.read<AppState>().user?.isAdmin ?? false;
    final statusColor = r.status == 'menunggu'
        ? AppColors.warning
        : r.status == 'disetujui'
            ? AppColors.teal
            : AppColors.error;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(r.action == 'hapus' ? Icons.delete_outline : Icons.edit_outlined, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(child: Text('${r.actionLabel} • ${r.txNumber}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(color: statusColor.withOpacity(.12), borderRadius: BorderRadius.circular(20)),
              child: Text(
                r.status == 'menunggu' ? 'Menunggu' : r.status == 'disetujui' ? 'Disetujui' : 'Ditolak',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: statusColor),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Text('Diajukan oleh ${r.requestedByName} • ${formatTanggal(DateTime.parse(r.createdAt))}', style: const TextStyle(fontSize: 13, color: AppColors.muted)),
          if (r.reason != null && r.reason!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('Alasan: ${r.reason}', style: const TextStyle(fontSize: 13)),
          ],
          if (r.newValuesJson != null) ...[
            const SizedBox(height: 4),
            Text(_newValuesSummary(r.newValuesJson!), style: const TextStyle(fontSize: 13, color: AppColors.muted)),
          ],
          if (!r.isPending) ...[
            const SizedBox(height: 4),
            Text('Diputuskan oleh ${r.decidedByName ?? '-'} • ${r.decidedAt != null ? formatTanggal(DateTime.parse(r.decidedAt!)) : ''}', style: const TextStyle(fontSize: 13, color: AppColors.muted)),
          ],
          if (r.isPending && isAdmin) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _decide(r, false),
                  icon: const Icon(Icons.close, size: 18),
                  label: const Text('Tolak'),
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.error, minimumSize: const Size.fromHeight(48)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _decide(r, true),
                  icon: const Icon(Icons.check, size: 18),
                  label: const Text('Setujui'),
                ),
              ),
            ]),
          ],
        ]),
      ),
    );
  }

  String _newValuesSummary(String json) {
    try {
      final map = jsonDecode(json) as Map<String, dynamic>;
      final parts = <String>[];
      if (map['amount'] != null) parts.add('jumlah ${formatRp((map['amount'] as num).toInt())}');
      if (map['category'] != null) parts.add('kategori ${map['category']}');
      if (map['unit'] != null) parts.add('unit ${map['unit']}');
      if (map['description'] != null) parts.add('keterangan "${map['description']}"');
      if (map['date'] != null) parts.add('tanggal ${map['date']}');
      if (parts.isEmpty) return 'Perubahan diajukan.';
      return 'Nilai baru: ${parts.join(', ')}.';
    } catch (_) {
      return 'Perubahan diajukan.';
    }
  }
}
