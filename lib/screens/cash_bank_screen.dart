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
                const Text('Saldo berjalan dihitung dari transaksi yang disetujui.', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            const SizedBox(height: 12),
            ...accounts.map((a) => Card(
                  child: ListTile(
                    leading: CircleAvatar(backgroundColor: AppColors.primary.withOpacity(.1), child: Icon(a.type == 'kas' ? Icons.money_outlined : Icons.account_balance_outlined, color: AppColors.primary)),
                    title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${a.type == 'kas' ? 'Kas Tunai' : 'Bank'}${a.accountNumber != null ? ' • ${a.accountNumber}' : ''}\nSaldo awal: ${formatRp(a.openingBalance)}'),
                    isThreeLine: true,
                    trailing: Text(formatRp(a.currentBalance), style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy)),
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
