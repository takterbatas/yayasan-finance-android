import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

const receivableCategories = ['SPP', 'Donasi dijanjikan', 'Infaq', 'Lainnya'];

/// Piutang (Phase 5): daftar, tambah, bayar sebagian, riwayat pembayaran.
/// Piutang yang belum dibayar TIDAK dihitung sebagai kas/saldo.
/// Pembayaran dicatat sebagai transaksi pemasukan Diajukan — kas baru
/// bergerak saat Ketua menyetujui; bila ditolak, sisa dikembalikan.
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

  Future<void> _addDialog() async {
    final user = context.read<AppState>().user!;
    final units = await context.read<AppState>().repo.listUnits();
    String category = receivableCategories.first;
    String unit = units.isNotEmpty ? units.first : 'Pendidikan';
    DateTime due = DateTime.now().add(const Duration(days: 14));
    final partyC = TextEditingController();
    final amountC = TextEditingController();
    final descC = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Tambah Piutang'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: partyC, decoration: const InputDecoration(labelText: 'Nama Pihak *', hintText: 'Santri Kelas 7A')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: category,
                decoration: const InputDecoration(labelText: 'Kategori'),
                items: receivableCategories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                onChanged: (v) => setD(() => category = v ?? category),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: unit,
                decoration: const InputDecoration(labelText: 'Unit'),
                items: units.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                onChanged: (v) => setD(() => unit = v ?? unit),
              ),
              const SizedBox(height: 8),
              TextField(controller: amountC, keyboardType: TextInputType.number, inputFormatters: [RupiahInputFormatter()], decoration: const InputDecoration(labelText: 'Jumlah Total (Rp) *', prefixText: 'Rp ')),
              const SizedBox(height: 8),
              InkWell(
                onTap: () async {
                  final d = await showDatePicker(context: ctx, initialDate: due, firstDate: DateTime(2020), lastDate: DateTime(2035));
                  if (d != null) setD(() => due = d);
                },
                child: InputDecorator(
                  decoration: const InputDecoration(labelText: 'Jatuh Tempo *', prefixIcon: Icon(Icons.calendar_today_outlined)),
                  child: Text(formatTanggal(due)),
                ),
              ),
              const SizedBox(height: 8),
              TextField(controller: descC, decoration: const InputDecoration(labelText: 'Keterangan (Opsional)')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Simpan')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final amount = parseRupiah(amountC.text);
    if (partyC.text.trim().isEmpty || amount <= 0) {
      if (mounted) showSnack(context, 'Nama pihak dan jumlah wajib diisi.', error: true);
      return;
    }
    try {
      await context.read<AppState>().repo.addReceivable(
            Receivable(id: '', party: partyC.text.trim(), category: category, unit: unit,
                totalAmount: amount, paidAmount: 0, dueDate: due.toIso8601String().substring(0, 10),
                date: DateTime.now().toIso8601String().substring(0, 10),
                description: descC.text.trim().isEmpty ? null : descC.text.trim()),
            user);
      if (mounted) { showSnack(context, 'Piutang tersimpan.'); setState(() {}); }
    } catch (e) {
      if (mounted) showSnack(context, 'Gagal menyimpan: $e', error: true);
    }
  }

  Future<void> _payDialog(Receivable r) async {
    final user = context.read<AppState>().user!;
    final accounts = await context.read<AppState>().repo.listAccounts();
    if (accounts.isEmpty) { showSnack(context, 'Tidak ada rekening kas/bank.', error: true); return; }
    String accountId = accounts.first.id;
    String method = 'Transfer Bank';
    DateTime date = DateTime.now();
    final amountC = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Bayar Piutang — ${r.party}'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Sisa piutang: ${formatRp(r.remaining)}', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              TextField(controller: amountC, keyboardType: TextInputType.number, inputFormatters: [RupiahInputFormatter()], decoration: const InputDecoration(labelText: 'Jumlah Bayar (Rp) *', prefixText: 'Rp ')),
              const SizedBox(height: 8),
              InkWell(
                onTap: () async {
                  final d = await showDatePicker(context: ctx, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime(2035));
                  if (d != null) setD(() => date = d);
                },
                child: InputDecorator(
                  decoration: const InputDecoration(labelText: 'Tanggal Bayar', prefixIcon: Icon(Icons.calendar_today_outlined)),
                  child: Text(formatTanggal(date)),
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: method,
                decoration: const InputDecoration(labelText: 'Metode Pembayaran'),
                items: ['Tunai', 'Transfer Bank', 'QRIS', 'Cek/Giro'].map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                onChanged: (v) => setD(() => method = v ?? method),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: accountId,
                decoration: const InputDecoration(labelText: 'Rekening Tujuan'),
                items: accounts.map((a) => DropdownMenuItem(value: a.id, child: Text('${a.name} — ${formatRp(a.currentBalance)}'))).toList(),
                onChanged: (v) => setD(() => accountId = v ?? accountId),
              ),
              const SizedBox(height: 8),
              const Text('Pembayaran dibuat sebagai transaksi pemasukan Diajukan — kas baru masuk saat Ketua menyetujui. Bila ditolak, sisa piutang dikembalikan.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Catat Pembayaran')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final amount = parseRupiah(amountC.text);
    try {
      final number = await context.read<AppState>().repo.recordReceivablePayment(
          r.id, amount, date.toIso8601String().substring(0, 10), method, accountId, user);
      if (mounted) { showSnack(context, 'Pembayaran dicatat: $number (menunggu persetujuan Ketua).'); setState(() {}); }
    } catch (e) {
      if (mounted) showSnack(context, 'Gagal mencatat pembayaran: $e', error: true);
    }
  }

  Future<void> _detailDialog(Receivable r) async {
    final payments = await context.read<AppState>().repo.listReceivablePayments(r.id);
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(r.party),
        content: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('${r.category} • ${r.unit}', style: const TextStyle(color: AppColors.muted)),
            const SizedBox(height: 8),
            _row('Total', formatRp(r.totalAmount)),
            _row('Sudah Dibayar', formatRp(r.paidAmount)),
            _row('Sisa', formatRp(r.remaining)),
            _row('Jatuh Tempo', formatTanggal(DateTime.parse(r.dueDate))),
            if (r.description != null) ...[const SizedBox(height: 6), Text(r.description!, style: const TextStyle(fontSize: 13))],
            const SizedBox(height: 12),
            const Text('Riwayat Pembayaran', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            if (payments.isEmpty) const Text('Belum ada pembayaran.', style: TextStyle(color: AppColors.muted)),
            ...payments.map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(children: [
                    Expanded(child: Text('${formatTanggal(DateTime.parse(p.date))} • ${p.paymentMethod} • ${p.accountName}')),
                    Text(formatRp(p.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(width: 6),
                    StatusChip(p.status == 'disetujui' ? 'disetujui' : (p.status == 'ditolak' ? 'ditolak' : 'diajukan')),
                  ]),
                )),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tutup')),
          if (r.remaining > 0 && context.read<AppState>().user!.canInput)
            ElevatedButton(onPressed: () { Navigator.pop(ctx); _payDialog(r); }, child: const Text('Bayar')),
        ],
      ),
    );
    if (mounted) setState(() {});
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(k), Text(v, style: const TextStyle(fontWeight: FontWeight.w700))]),
      );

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
          return ListView(padding: const EdgeInsets.all(16), children: [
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
                            child: Text(r.status, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _statusColor(r.status))),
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
