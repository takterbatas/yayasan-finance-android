import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

/// Detail transaksi (v1.2.0).
///
/// Bendahara TIDAK bisa langsung edit/hapus transaksi tercatat. Ia
/// mengajukan PERMINTAAN perubahan/penghapusan (dengan alasan) ke Admin;
/// Admin menyetujui/menolak di layar Permintaan Perubahan. Reversal
/// koreksi hanya boleh dilakukan langsung oleh Super Admin (itu koreksi
/// admin, bukan edit bendahara). Pencatatan baru tetap langsung Tercatat.
class TransactionDetailScreen extends StatefulWidget {
  final String txId;
  const TransactionDetailScreen({super.key, required this.txId});
  @override
  State<TransactionDetailScreen> createState() => _TransactionDetailScreenState();
}

class _TransactionDetailScreenState extends State<TransactionDetailScreen> {
  Tx? _tx;
  bool _loading = true;
  bool _hasPendingRequest = false;
  List<MasterCategory> _categories = [];
  List<String> _units = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = context.read<AppState>().repo;
    final tx = await repo.getTx(widget.txId);
    if (tx != null) {
      final requests = await repo.listChangeRequests();
      final cats = await repo.listCategories(tx.type);
      final units = await repo.listUnits();
      if (mounted) {
        setState(() {
          _tx = tx;
          _categories = cats;
          _units = units;
          _hasPendingRequest = requests.any((r) => r.txId == tx.id && r.isPending);
          _loading = false;
        });
      }
    } else if (mounted) {
      setState(() => _loading = false);
    }
  }

  /// Dialog alasan (wajib diisi) — dipakai untuk pengajuan perubahan/hapus.
  Future<String?> _askReason(String title, String hint) async {
    final c = TextEditingController();
    String? error;
    final result = await showDialog<String?>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(title),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: c,
              maxLines: 3,
              decoration: InputDecoration(hintText: hint, labelText: 'Alasan', errorText: error),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () {
                if (c.text.trim().isEmpty) {
                  setDlg(() => error = 'Alasan wajib diisi.');
                  return;
                }
                Navigator.pop(ctx, c.text.trim());
              },
              child: const Text('Kirim Permintaan'),
            ),
          ],
        ),
      ),
    );
    return result;
  }

  Future<void> _requestDelete(Tx t, AppUser user) async {
    final reason = await _askReason('Ajukan Penghapusan', 'Contoh: salah input, transaksi ganda, dsb.');
    if (reason == null) return;
    try {
      await context.read<AppState>().repo.submitChangeRequest(
            txId: t.id,
            action: 'hapus',
            by: user,
            reason: reason,
          );
      if (mounted) {
        showSnack(context, 'Permintaan penghapusan diajukan ke Admin.');
        await _load();
      }
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    }
  }

  Future<void> _requestEdit(Tx t, AppUser user) async {
    final amountC = TextEditingController(text: t.amount.toString());
    String category = t.category;
    String unit = t.unit;
    DateTime date = DateTime.parse(t.date);
    final descC = TextEditingController(text: t.description ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Ajukan Perubahan'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Nilai baru yang diajukan — berlaku hanya bila Admin menyetujui.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
              const SizedBox(height: 12),
              TextField(
                controller: amountC,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Jumlah (Rp)', prefixText: 'Rp '),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _categories.any((c) => c.name == category) ? category : null,
                decoration: const InputDecoration(labelText: 'Kategori'),
                items: _categories.map((c) => DropdownMenuItem(value: c.name, child: Text(c.name))).toList(),
                onChanged: (v) => setDlg(() => category = v ?? category),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _units.contains(unit) ? unit : null,
                decoration: const InputDecoration(labelText: 'Unit'),
                items: _units.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                onChanged: (v) => setDlg(() => unit = v ?? unit),
              ),
              const SizedBox(height: 10),
              InkWell(
                onTap: () async {
                  final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime(2035));
                  if (d != null) setDlg(() => date = d);
                },
                child: InputDecorator(
                  decoration: const InputDecoration(labelText: 'Tanggal'),
                  child: Text(formatTanggal(date)),
                ),
              ),
              const SizedBox(height: 10),
              TextField(controller: descC, decoration: const InputDecoration(labelText: 'Keterangan')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Lanjut')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final amount = int.tryParse(amountC.text.trim());
    if (amount == null || amount <= 0) {
      if (mounted) showSnack(context, 'Jumlah harus lebih dari 0.', error: true);
      return;
    }
    final reason = await _askReason('Alasan perubahan', 'Contoh: jumlah salah ketik, kategori keliru, dsb.');
    if (reason == null) return;
    try {
      await context.read<AppState>().repo.submitChangeRequest(
            txId: t.id,
            action: 'edit',
            by: user,
            reason: reason,
            newValues: {
              'amount': amount,
              'category': category,
              'unit': unit,
              'description': descC.text.trim(),
              'date': '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
            },
          );
      if (mounted) {
        showSnack(context, 'Permintaan perubahan diajukan ke Admin.');
        await _load();
      }
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    }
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
          if (t.status == 'tercatat') ...[
            if (_hasPendingRequest)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Row(children: [
                    Icon(Icons.hourglass_top, color: AppColors.warning),
                    SizedBox(width: 10),
                    Expanded(child: Text('Ada permintaan perubahan/penghapusan untuk transaksi ini yang masih menunggu keputusan Admin.', style: TextStyle(fontSize: 13))),
                  ]),
                ),
              )
            else if (user.canInput) ...[
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _requestEdit(t, user),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Ajukan Perubahan'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _requestDelete(t, user),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Ajukan Penghapusan'),
                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.error),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              const Text('Perubahan/penghapusan transaksi tercatat harus disetujui Admin. Pengajuan dicatat di audit log beserta alasannya.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ],
            if (user.isAdmin) ...[
              const SizedBox(height: 12),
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
                  label: const Text('Batalkan via Reversal (Admin)'),
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.error),
                ),
              ),
              const SizedBox(height: 8),
              const Text('Reversal adalah koreksi langsung oleh Admin — bukan edit bendahara.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ],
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
