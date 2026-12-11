import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

/// Layar Laporan (v1.2.0) — HUB, bukan laporan 3 halaman.
/// Koreksi user 2026-12-09: TIDAK ADA laporan 3 halaman berganti
/// (tab Grafik/Kesimpulan/Rincian dari v1.1.0 DIBATALKAN).
/// Laporan mengikuti REQUIREMENTS_SPEC.md: halaman Grafik, halaman Analisis
/// Kategori, halaman Rincian Transaksi (dengan filter lengkap), dan layar
/// Cetak Laporan tersendiri — masing-masing layar sendiri.
class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Laporan Keuangan')),
      body: FutureBuilder<({int income, int expense, int balance})>(
        future: context.read<AppState>().repo.summary(),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 112), children: const [
              SkeletonBox(width: double.infinity, height: 110, radius: 16),
              SizedBox(height: 12),
              SkeletonKpiRow(),
              SizedBox(height: 12),
              SkeletonBox(width: double.infinity, height: 76, radius: 14),
              SizedBox(height: 12),
              SkeletonBox(width: double.infinity, height: 76, radius: 14),
            ]);
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.error_outline, size: 48, color: AppColors.error),
                  const SizedBox(height: 12),
                  Text('Gagal memuat: ${snap.error}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 14)),
                ]),
              ),
            );
          }
          final s = snap.data!;
          final now = DateTime.now();
          return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 112), children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Saldo Saat Ini (keseluruhan)', style: TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 4),
                Text(formatRp(s.balance), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text('Pemasukan ${formatRp(s.income)} • Pengeluaran ${formatRp(s.expense)} • Tahun ${now.year}',
                    style: const TextStyle(color: Colors.white70, fontSize: 13)),
              ]),
            ),
            const SizedBox(height: 16),
            const Text('Pilih laporan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.navy)),
            const SizedBox(height: 10),
            _menuCard(
              context,
              icon: Icons.bar_chart_outlined,
              title: 'Grafik Keuangan',
              subtitle: 'Batang atau garis, pemasukan vs pengeluaran. Filter harian, mingguan, bulanan, tahunan, atau rentang tanggal.',
              onTap: () => Navigator.pushNamed(context, '/report-chart'),
            ),
            _menuCard(
              context,
              icon: Icons.pie_chart_outline,
              title: 'Analisis Kategori',
              subtitle: 'Total dan % tiap kategori. Urutkan terbesar–terkecil, ketuk kategori untuk rincian, lalu export PDF.',
              onTap: () => Navigator.pushNamed(context, '/category-analysis'),
            ),
            _menuCard(
              context,
              icon: Icons.receipt_long_outlined,
              title: 'Rincian Transaksi',
              subtitle: 'Daftar transaksi dengan filter lengkap (tanggal, unit, kategori) dan export mengikuti filter.',
              onTap: () => Navigator.pushNamed(context, '/transactions'),
            ),
            _menuCard(
              context,
              icon: Icons.print_outlined,
              title: 'Cetak Laporan',
              subtitle: 'Pratinjau laporan resmi (kop, ringkasan, rincian, tanda tangan) lalu unduh PDF A4.',
              onTap: () => Navigator.pushNamed(context, '/print-report'),
            ),
            const SizedBox(height: 8),
            const Text(
              'Semua export PDF memakai kertas A4 dan mengikuti filter yang sedang dipakai.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ]);
        },
      ),
    );
  }

  Widget _menuCard(BuildContext context, {required IconData icon, required String title, required String subtitle, required VoidCallback onTap}) => Card(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Container(
                width: 48, height: 48,
                decoration: BoxDecoration(color: AppColors.primary.withOpacity(.1), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: AppColors.primary, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(subtitle, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
              ])),
              const Icon(Icons.chevron_right, color: AppColors.muted),
            ]),
          ),
        ),
      );
}
