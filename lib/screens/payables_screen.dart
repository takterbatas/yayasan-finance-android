import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

const payableCategories = ['Listrik & Air', 'Pengadaan', 'Operasional', 'Gaji', 'Lainnya'];

/// Utang (Phase 5): daftar, tambah, bayar sebagian, riwayat pembayaran.
/// Utang yang belum dibayar TIDAK dihitung sebagai pengeluaran kas.
/// Pembayaran dicatat sebagai transaksi pengeluaran Diajukan — kas baru
/// keluar saat Ketua menyetujui; bila ditolak, sisa dikembalikan.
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

  Future<void> _addDialog() async {
    final user = context.read<AppState>().user!;
    final units = await context.read<AppState>().repo.listUnits();
    String category = payableCategories.first;
    String unit = units.isNotEmpty ? units.first : 'Operasional';
    DateTime due = DateTime.now().add(const Duration(days: 14));
    final partyC = TextEditingController();
    final amountC = TextEditingController();
    final descC = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Tambah Utang'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: partyC, decoration: const InputDecoration(labelText: 'Nama Vendor / Pihak *', hintText: 'PLN')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: category,
                decoration: const InputDecoration(labelText: 'Kategori'),
                items: payableCategories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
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
      await context.read<AppState>().repo.addPayable(
            Payable(id: '', party: partyC.text.trim(), category: category, unit: unit,
                totalAmount: amount, paidAmount: 0, dueDate: due.toIso8601String().substring(0, 10),
                date: DateTime.now().toIso8601String().substring(0, 10),
                description: descC.text.trim().isEmpty ? null : descC.text.trim()),
            user);
      if (mounted) { showSnack(context, 'Utang tersimpan.'); setState(() {}); }
    } catch (e) {
      if (mounted) showSnack(context, 'Gagal menyimpan: $e', error: true);
    }
  }

  Future<void> _payDialog(Payable p) async {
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
          title: Text('Bayar Utang — ${p.party}'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Sisa utang: ${formatRp(p.remaining)}', style: const TextStyle(fontWeight: FontWeight.w700)),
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
                decoration: const InputDecoration(labelText: 'Rekening Sumber'),
                items: accounts.map((a) => DropdownMenuItem(value: a.id, child: Text('${a.name} — ${formatRp(a.currentBalance)}'))).toList(),
                onChanged: (v) => setD(() => accountId = v ?? accountId),
              ),
              const SizedBox(height: 8),
              const Text('Pembayaran dibuat sebagai transaksi pengeluaran Diajukan — kas baru keluar saat Ketua menyetujui. Bila ditolak, sisa utang dikembalikan.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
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
      final number = await context.read<AppState>().repo.recordPayablePayment(
          p.id, amount, date.toIso8601String().substring(0, 10), method, accountId, user);
      if (mounted) { showSnack(context, 'Pembayaran dicatat: $number (menunggu persetujuan Ketua).'); setState(() {}); }
    } catch (e) {
      if (mounted) showSnack(context, 'Gagal mencatat pembayaran: $e', error: true);
    }
  }

  Future<void> _detailDialog(Payable p) async {
    final payments = await context.read<AppState>().repo.listPayablePayments(p.id);
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(p.party),
        content: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('${p.category} • ${p.unit}', style: const TextStyle(color: AppColors.muted)),
            const SizedBox(height: 8),
            _row('Total', formatRp(p.totalAmount)),
            _row('Sudah Dibayar', formatRp(p.paidAmount)),
            _row('Sisa', formatRp(p.remaining)),
            _row('Jatuh Tempo', formatTanggal(DateTime.parse(p.dueDate))),
            if (p.description != null) ...[const SizedBox(height: 6), Text(p.description!, style: const TextStyle(fontSize: 13))],
            const SizedBox(height: 12),
            const Text('Riwayat Pembayaran', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            if (payments.isEmpty) const Text('Belum ada pembayaran.', style: TextStyle(color: AppColors.muted)),
            ...payments.map((pay) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(children: [
                    Expanded(child: Text('${formatTanggal(DateTime.parse(pay.date))} • ${pay.paymentMethod} • ${pay.accountName}')),
                    Text(formatRp(pay.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(width: 6),
                    StatusChip(pay.status == 'disetujui' ? 'disetujui' : (pay.status == 'ditolak' ? 'ditolak' : 'diajukan')),
                  ]),
                )),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tutup')),
          if (p.remaining > 0 && context.read<AppState>().user!.canInput)
            ElevatedButton(onPressed: () { Navigator.pop(ctx); _payDialog(p); }, child: const Text('Bayar')),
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
          return ListView(padding: const EdgeInsets.all(16), children: [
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
                            child: Text(p.status, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _statusColor(p.status))),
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
