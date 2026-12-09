import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

class TransactionDetailScreen extends StatefulWidget {
  final String txId;
  const TransactionDetailScreen({super.key, required this.txId});
  @override
  State<TransactionDetailScreen> createState() => _TransactionDetailScreenState();
}

class _TransactionDetailScreenState extends State<TransactionDetailScreen> {
  Tx? _tx;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final tx = await context.read<AppState>().repo.getTx(widget.txId);
    if (mounted) setState(() { _tx = tx; _loading = false; });
  }

  /// Mengembalikan (dibatalkan, catatan). Catatan boleh kosong.
  Future<({bool cancelled, String? note})> _askNote(String title) async {
    final c = TextEditingController();
    final result = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, decoration: const InputDecoration(hintText: 'Catatan (opsional)', labelText: 'Catatan')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Kirim')),
        ],
      ),
    );
    if (result == null) return (cancelled: true, note: null);
    return (cancelled: false, note: result.isEmpty ? null : result);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user!;
    if (_loading) return Scaffold(appBar: AppBar(title: const Text('Detail Transaksi')), body: const Center(child: CircularProgressIndicator()));
    final t = _tx!;
    final isIn = t.isIncome;
    return Scaffold(
      appBar: AppBar(title: Text(t.number)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                Row(children: [
                  CircleAvatar(radius: 24, backgroundColor: (isIn ? AppColors.teal : AppColors.error).withOpacity(.12),
                      child: Icon(isIn ? Icons.attach_money : Icons.money_off_outlined, color: isIn ? AppColors.teal : AppColors.error)),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.category, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    Text('${t.party ?? '-'} • ${t.unit}', style: const TextStyle(color: AppColors.muted)),
                  ])),
                  StatusChip(t.status),
                ]),
                const SizedBox(height: 14),
                Text(t.signedAmount, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: isIn ? AppColors.teal : AppColors.error)),
                const Divider(height: 28),
                _row('Tanggal', formatTanggal(DateTime.parse(t.date))),
                _row('Metode', t.paymentMethod),
                _row('Rekening', t.accountName),
                _row('Dibuat oleh', t.createdByName),
                if (t.description != null) _row('Deskripsi', t.description!),
                if (t.reversedBy != null) _row('Direversal oleh', t.reversedBy!),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Jurnal Double-Entry (dibuat saat transaksi tercatat)', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                if (t.status == 'tercatat' || t.status == 'dibatalkan') ...[
                  for (final l in journalFor(t))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Expanded(child: Text(l.account, style: const TextStyle(fontSize: 13))),
                        Text(l.debit > 0 ? 'Dr ${formatRp(l.debit)}' : 'Cr ${formatRp(l.credit)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  const Divider(),
                  const Text('Total Debit = Total Kredit (tervalidasi sebelum posting).', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ] else
                  const Text('Transaksi ini tidak tercatat (data lama yang ditolak) — tidak ada jurnal.', style: TextStyle(fontSize: 13, color: AppColors.muted)),
              ]),
            ),
          ),
          if (t.attachmentPath != null) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.attach_file),
                // v1.0.1: HANYA nama file, 1 baris + ellipsis — path mentah
                // (/data/user/0/...) tidak lagi ditampilkan.
                title: Text(
                  (t.attachmentName ?? t.attachmentPath!.split('/').last).split('/').last,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: TextButton(onPressed: () => OpenFilex.open(t.attachmentPath!), child: const Text('Lihat')),
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (t.status == 'tercatat' && user.canInput) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final r = await _askNote('Reversal transaksi');
                  if (r.cancelled) return;
                  final ok = await confirmDialog(context, 'Reversal transaksi?',
                      'Transaksi ${t.number} akan dibatalkan lewat entri reversal. Saldo dikembalikan dan tercatat di audit log. Transaksi asal TIDAK dihapus.');
                  if (ok == true) {
                    try {
                      await context.read<AppState>().repo.reverseTx(t.id, user, note: r.note);
                      if (mounted) { showSnack(context, 'Reversal berhasil dicatat.'); await _load(); }
                    } catch (e) { if (mounted) showSnack(context, '$e', error: true); }
                  }
                },
                icon: const Icon(Icons.undo),
                label: const Text('Batalkan via Reversal'),
                style: OutlinedButton.styleFrom(foregroundColor: AppColors.error),
              ),
            ),
            const SizedBox(height: 8),
            const Text('Transaksi yang sudah tercatat tidak bisa diedit/dihapus diam-diam. Bila salah input, gunakan Reversal di atas.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ],
          const SizedBox(height: 16),
        ]),
      ),
    );
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 110, child: Text(k, style: const TextStyle(color: AppColors.muted, fontSize: 13))),
          Expanded(child: Text(v, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
        ]),
      );
}
