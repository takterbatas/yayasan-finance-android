import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

/// Halaman Unit / Lembaga (v1.3.5, ide user 2026-12-10 agar Beranda lebih
/// efektif & efisien): ganti section "Saldo per Unit" di Beranda — section
/// itu dihapus, dan pintu masuknya adalah kartu biru "Saldo Saat Ini"
/// (Saldo Global) di Beranda yang bisa diketuk.
///
/// Isi halaman: Saldo Global di atas, lalu daftar SEMUA unit dengan saldo
/// + bar horizontal + % pangsa terhadap Saldo Global, urut saldo terbesar
/// → terkecil — desain v1.3.3 dipakai ulang (bar sepanjang pangsa, persen
/// menampilkan pangsa yang sama). Ketuk unit → Analisis Kategori unit itu
/// (drill-down v1.3.1/v1.3.3: ketuk kategori → Rincian Transaksi unit +
/// kategori itu).
class UnitsScreen extends StatefulWidget {
  const UnitsScreen({super.key});
  @override
  State<UnitsScreen> createState() => _UnitsScreenState();
}

/// Baris tampilan halaman Unit/Lembaga (v1.3.5, fungsi murni supaya bisa
/// diuji tanpa widget): unit terurut saldo terbesar → terkecil, tiap baris
/// membawa pangsa terhadap Saldo Global (dipakai panjang bar + persen —
/// keduanya selaras). Kasus tepi mengikuti [unitShare]: Global <= 0 atau
/// saldo <= 0 → pangsa 0 (bar kosong, persen 0,0%).
List<({String unit, int balance, double share})> unitsPageRows(
        List<UnitBalance> units, int global) =>
    sortUnitsByBalanceDesc(units)
        .map((u) => (
              unit: u.unit,
              balance: u.balance,
              share: unitShare(u.balance, global),
            ))
        .toList();

class _UnitsScreenState extends State<UnitsScreen> {
  late Future<({List<UnitBalance> units, int total, int opening, int global})>
      _balances;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _balances = context.read<AppState>().repo.unitBalances();
  }

  void _refresh() => setState(_load);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Unit / Lembaga')),
      body: FutureBuilder(
        future: _balances,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
              children: const [
                SkeletonBox(width: double.infinity, height: 80, radius: 14),
                SizedBox(height: 16),
                SkeletonList(rows: 5),
              ],
            );
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.error_outline,
                      size: 48, color: AppColors.error),
                  const SizedBox(height: 12),
                  Text('Gagal memuat data: ${snap.error}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 14)),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Coba lagi')),
                ]),
              ),
            );
          }
          final data = snap.data!;
          final rows = unitsPageRows(data.units, data.global);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  const Icon(Icons.account_balance_wallet_outlined,
                      color: Colors.white, size: 30),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(formatRp(data.global),
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w800)),
                        const Text('Saldo Global Yayasan',
                            style: TextStyle(color: Colors.white70)),
                      ])),
                ]),
              ),
              const SizedBox(height: 16),
              if (rows.isEmpty)
                const EmptyState(
                    icon: Icons.account_balance_outlined,
                    title: 'Belum ada unit',
                    subtitle:
                        'Unit/lembaga diatur Admin lewat Master Data.'),
              if (rows.isNotEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                              'Ketuk unit untuk melihat pemasukan & pengeluaran per kategori.',
                              style: TextStyle(
                                  fontSize: 12, color: AppColors.muted)),
                          const SizedBox(height: 8),
                          ...rows.map((u) => Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () => Navigator.pushNamed(
                                      context, '/category-analysis',
                                      arguments: u.unit),
                                  borderRadius: BorderRadius.circular(8),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 10, horizontal: 4),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(children: [
                                            Expanded(
                                                child: Text(u.unit,
                                                    style: const TextStyle(
                                                        fontSize: 14))),
                                            Text(formatRp(u.balance),
                                                style: TextStyle(
                                                    fontSize: 14,
                                                    fontWeight:
                                                        FontWeight.w700,
                                                    color: u.balance < 0
                                                        ? AppColors.error
                                                        : AppColors.ink)),
                                            const SizedBox(width: 8),
                                            SizedBox(
                                              width: 52,
                                              child: Text(
                                                  formatSharePercent(u.share),
                                                  textAlign: TextAlign.right,
                                                  style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color:
                                                          AppColors.primary)),
                                            ),
                                            const SizedBox(width: 4),
                                            const Icon(Icons.chevron_right,
                                                size: 20,
                                                color: AppColors.muted),
                                          ]),
                                          const SizedBox(height: 6),
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(3),
                                            child: LinearProgressIndicator(
                                              value: u.share,
                                              minHeight: 6,
                                              backgroundColor:
                                                  AppColors.border,
                                              valueColor:
                                                  const AlwaysStoppedAnimation<
                                                          Color>(
                                                      AppColors.primary),
                                            ),
                                          ),
                                        ]),
                                  ),
                                ),
                              )),
                        ]),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
