import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';
import 'form_pages.dart';

class CashBankScreen extends StatefulWidget {
  const CashBankScreen({super.key});
  @override
  State<CashBankScreen> createState() => _CashBankScreenState();
}

class _CashBankScreenState extends State<CashBankScreen> {
  Future<List<CashBankAccount>> _load() => context.read<AppState>().repo.listAccounts();

  // v1.2.1: transfer internal adalah HALAMAN (TransferPage), bukan dialog.
  Future<void> _transfer(List<CashBankAccount> accounts) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => TransferPage(accounts: accounts)),
    );
    if (saved == true && mounted) {
      showSnack(context, 'Transfer internal berhasil (bukan pemasukan/pengeluaran).');
      setState(() {});
    }
  }

  // v1.2.1: rekonsiliasi adalah HALAMAN (ReconciliationPage), bukan dialog.
  Future<void> _reconcile(CashBankAccount a) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => ReconciliationPage(account: a)),
    );
    if (saved == true && mounted) {
      showSnack(context, 'Rekonsiliasi tersimpan (selisih dicatat, saldo tidak diubah).');
      setState(() {});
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
          return ListView(padding: scrollBottomPadding(context), children: [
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
