import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

class CashBankScreen extends StatefulWidget {
  const CashBankScreen({super.key});
  @override
  State<CashBankScreen> createState() => _CashBankScreenState();
}

class _CashBankScreenState extends State<CashBankScreen> {
  Future<List<CashBankAccount>> _load() => context.read<AppState>().repo.listAccounts();

  Future<void> _transfer(List<CashBankAccount> accounts) async {
    final user = context.read<AppState>().user!;
    String from = accounts.first.id;
    String to = accounts.length > 1 ? accounts[1].id : accounts.first.id;
    final amountC = TextEditingController();
    final noteC = TextEditingController(text: 'Transfer internal');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Transfer Internal'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            value: from,
            decoration: const InputDecoration(labelText: 'Dari rekening'),
            items: accounts.map((a) => DropdownMenuItem(value: a.id, child: Text('${a.name} — ${formatRp(a.currentBalance)}'))).toList(),
            onChanged: (v) => from = v ?? from,
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: to,
            decoration: const InputDecoration(labelText: 'Ke rekening'),
            items: accounts.map((a) => DropdownMenuItem(value: a.id, child: Text(a.name))).toList(),
            onChanged: (v) => to = v ?? to,
          ),
          const SizedBox(height: 8),
          TextField(controller: amountC, keyboardType: TextInputType.number, inputFormatters: [RupiahInputFormatter()], decoration: const InputDecoration(labelText: 'Jumlah (Rp)', prefixText: 'Rp ')),
          const SizedBox(height: 8),
          TextField(controller: noteC, decoration: const InputDecoration(labelText: 'Catatan')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Transfer')),
        ],
      ),
    );
    if (ok != true) return;
    final amount = parseRupiah(amountC.text);
    try {
      await context.read<AppState>().repo.transfer(from, to, amount, user, noteC.text.trim());
      if (mounted) { showSnack(context, 'Transfer internal berhasil (bukan pemasukan/pengeluaran).'); setState(() {}); }
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    }
  }

  Future<void> _reconcile(CashBankAccount a) async {
    final user = context.read<AppState>().user!;
    final actualC = TextEditingController(text: a.currentBalance.toString());
    final noteC = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Rekonsiliasi — ${a.name}'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _recRow('Saldo aplikasi', formatRp(a.currentBalance)),
              const SizedBox(height: 8),
              TextField(
                controller: actualC,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahInputFormatter()],
                decoration: const InputDecoration(labelText: 'Saldo Nyata (Rp) *', prefixText: 'Rp ', helperText: 'Dari buku bank / hitung kas fisik'),
                onChanged: (_) => setD(() {}),
              ),
              const SizedBox(height: 8),
              _recRow('Selisih (nyata − aplikasi)', formatRp(parseRupiah(actualC.text) - a.currentBalance)),
              const SizedBox(height: 8),
              TextField(controller: noteC, decoration: const InputDecoration(labelText: 'Catatan (Opsional)')),
              const SizedBox(height: 8),
              const Text('Rekonsiliasi HANYA mencatat selisih — saldo aplikasi TIDAK diubah. Perbaikan saldo hanya lewat transaksi koreksi yang tercatat (reversal).',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Simpan Rekonsiliasi')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await context.read<AppState>().repo.recordReconciliation(
          a.id, parseRupiah(actualC.text), DateTime.now().toIso8601String().substring(0, 10),
          noteC.text.trim().isEmpty ? null : noteC.text.trim(), user);
      if (mounted) { showSnack(context, 'Rekonsiliasi tersimpan (selisih dicatat, saldo tidak diubah).'); setState(() {}); }
    } catch (e) {
      if (mounted) showSnack(context, 'Gagal menyimpan: $e', error: true);
    }
  }

  Widget _recRow(String k, String v) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [Text(k), Text(v, style: const TextStyle(fontWeight: FontWeight.w700))],
      );

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user!;
    return Scaffold(
      appBar: AppBar(title: const Text('Kas & Bank')),
      body: FutureBuilder<List<CashBankAccount>>(
        future: _load(),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          final accounts = snap.data!;
          final total = accounts.fold<int>(0, (a, x) => a + x.currentBalance);
          return ListView(padding: const EdgeInsets.all(16), children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Total Kas & Bank', style: TextStyle(color: Colors.white70)),
                Text(formatRp(total), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                const Text('Saldo berjalan dihitung dari transaksi yang tercatat.', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            const SizedBox(height: 12),
            ...accounts.map((a) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(backgroundColor: AppColors.primary.withOpacity(.1), child: Icon(a.type == 'kas' ? Icons.money_outlined : Icons.account_balance_outlined, color: AppColors.primary)),
                        title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text('${a.type == 'kas' ? 'Kas Tunai' : 'Bank'}${a.accountNumber != null ? ' • ${a.accountNumber}' : ''}\nSaldo awal: ${formatRp(a.openingBalance)}'),
                        isThreeLine: true,
                        trailing: Text(formatRp(a.currentBalance), style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy)),
                      ),
                      FutureBuilder<Reconciliation?>(
                        future: context.read<AppState>().repo.latestReconciliation(a.id),
                        builder: (c, rsnap) {
                          final r = rsnap.data;
                          if (r == null) return const Text('Belum pernah direkonsiliasi.', style: TextStyle(fontSize: 12, color: AppColors.muted));
                          final diffColor = r.difference == 0 ? AppColors.success : AppColors.error;
                          return Text(
                            'Rekonsiliasi terakhir ${formatTanggal(DateTime.parse(r.date))}: nyata ${formatRp(r.actualBalance)} • selisih ${formatRp(r.difference)}',
                            style: TextStyle(fontSize: 12, color: diffColor, fontWeight: FontWeight.w700),
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                          onPressed: user.canInput ? () => _reconcile(a) : null,
                          icon: const Icon(Icons.fact_check_outlined, size: 18),
                          label: const Text('Rekonsiliasi'),
                        ),
                      ),
                    ]),
                  ),
                )),
            const SizedBox(height: 12),
            if (user.canInput)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(onPressed: () => _transfer(accounts), icon: const Icon(Icons.swap_horiz), label: const Text('Transfer Internal')),
              ),
            const SizedBox(height: 8),
            const Text('Transfer internal memindahkan saldo antar rekening dan TIDAK dicatat sebagai pemasukan/pengeluaran.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ]);
        },
      ),
    );
  }
}
