import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/logo.dart';
import '../core/theme.dart';
import '../data/local_notifications.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';
import 'transactions_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import 'splash_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user!;
    final pages = [
      const DashboardTab(),
      const TransactionsScreen(),
      const ReportsScreen(),
      const SettingsScreen(),
    ];
    return Scaffold(
      drawer: _AppDrawer(onNavigate: (tab) {
        Navigator.pop(context);
        setState(() => _tab = tab);
      }),
      body: pages[_tab],
      // FAB + di TENGAH bawah (centerDocked), menonjol ke atas dari bar
      // navigasi lewat notch BottomAppBar — seperti aplikasi profesional.
      // Tampil di semua tab selama peran boleh input (auditor: tidak ada).
      floatingActionButton: user.canInput
          ? FloatingActionButton(
              onPressed: () => Navigator.pushNamed(context, '/transaction-form'),
              backgroundColor: AppColors.navy,
              shape: const CircleBorder(),
              child: const Icon(Icons.add, color: Colors.white, size: 30),
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        shape: user.canInput ? const CircularNotchedRectangle() : null,
        notchMargin: 6,
        color: Colors.white,
        // Tinggi 80 dp sesuai standar (Material 3 NavigationBar); tiap item
        // memenuhi seluruh tinggi bar supaya target sentuh jauh di atas 48 dp.
        child: SizedBox(
          height: 80,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _navItem(0, Icons.home_outlined, Icons.home, 'Beranda'),
          _navItem(1, Icons.receipt_long_outlined, Icons.receipt_long, 'Transaksi'),
          if (user.canInput) const SizedBox(width: 64), // ruang untuk FAB tengah
          _navItem(2, Icons.bar_chart_outlined, Icons.bar_chart, 'Laporan'),
          _navItem(3, Icons.settings_outlined, Icons.settings, 'Pengaturan'),
          ]),
        ),
      ),
    );
  }

  /// Satu item navigasi bawah: 2 di kiri FAB, 2 di kanan FAB.
  Widget _navItem(int index, IconData icon, IconData activeIcon, String label) {
    final active = _tab == index;
    final color = active ? AppColors.primary : AppColors.muted;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _tab = index),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
          Icon(active ? activeIcon : icon, color: color, size: 24),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 12, color: color, fontWeight: active ? FontWeight.w700 : FontWeight.w400)),
        ]),
      ),
    );
  }
}

class _AppDrawer extends StatelessWidget {
  final void Function(int tab) onNavigate;
  const _AppDrawer({required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = app.user!;
    return Drawer(
      child: ListView(padding: EdgeInsets.zero, children: [
        DrawerHeader(
          decoration: const BoxDecoration(color: AppColors.navy),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const YayasanLogo(size: 44),
              const SizedBox(width: 10),
              const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('DaFin', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                const Text('v1.3.4 • SQLite lokal + Supabase', style: TextStyle(color: Colors.white70, fontSize: 11)),
              ])),
            ]),
            const SizedBox(height: 12),
            // Foto profil pengguna (v1.3.3) + nama & peran — foto tampil
            // bila ada, inisial bila tidak.
            Row(children: [
              UserAvatar(name: user.name, photoPath: user.photoPath, radius: 22),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(user.name, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(user.roleLabel, style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ])),
            ]),
          ]),
        ),
        _item(context, Icons.dashboard_outlined, 'Dashboard', () => onNavigate(0)),
        _item(context, Icons.receipt_long_outlined, 'Transaksi', () => onNavigate(1)),
        _item(context, Icons.bar_chart_outlined, 'Laporan', () => onNavigate(2)),
        _item(context, Icons.pie_chart_outline, 'Analisis Kategori', () => Navigator.pushNamed(context, '/category-analysis')),
        ListTile(
          leading: const Icon(Icons.rule_outlined),
          title: const Text('Permintaan Perubahan'),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            FutureBuilder<List<ChangeRequest>>(
              future: context.read<AppState>().repo.listChangeRequests(),
              builder: (context, snap) {
                final pending = (snap.data ?? []).where((r) => r.isPending).length;
                if (pending == 0) return const SizedBox.shrink();
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: AppColors.error, borderRadius: BorderRadius.circular(12)),
                  child: Text('$pending', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                );
              },
            ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right, size: 18, color: AppColors.muted),
          ]),
          onTap: () => Navigator.pushNamed(context, '/change-requests'),
        ),
        _item(context, Icons.account_balance_wallet_outlined, 'Anggaran', () => Navigator.pushNamed(context, '/budgets')),
        _item(context, Icons.account_balance_outlined, 'Kas & Bank', () => Navigator.pushNamed(context, '/cash-bank')),
        _item(context, Icons.handshake_outlined, 'Piutang', () => Navigator.pushNamed(context, '/receivables')),
        _item(context, Icons.receipt_long_outlined, 'Utang', () => Navigator.pushNamed(context, '/payables')),
        _item(context, Icons.category_outlined, 'Master Data', () => Navigator.pushNamed(context, '/master-data')),
        _item(context, Icons.history_outlined, 'Audit Log', () => Navigator.pushNamed(context, '/audit-log')),
        _item(context, Icons.settings_outlined, 'Pengaturan', () => onNavigate(3)),
        const Divider(),
        _item(context, Icons.logout_outlined, 'Keluar', () async {
          Navigator.pop(context);
          await app.logout();
          // v1.3.0: JANGAN hardcode '/login' — pengguna terakhir ber-PIN
          // harus ke layar kunci ('/pin-unlock'), bukan form login.
          if (!context.mounted) return;
          final route = await resolveRouteAfterLogout();
          if (context.mounted) Navigator.pushNamedAndRemoveUntil(context, route, (_) => false);
        }),
      ]),
    );
  }

  Widget _item(BuildContext context, IconData icon, String title, VoidCallback onTap) =>
      ListTile(leading: Icon(icon), title: Text(title), trailing: const Icon(Icons.chevron_right, size: 18, color: AppColors.muted), onTap: onTap);
}

class DashboardTab extends StatefulWidget {
  const DashboardTab({super.key});
  @override
  State<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab> {
  late Future<({int income, int expense, int balance})> _summary;
  late Future<List<({String label, int income, int expense})>> _monthly;
  late Future<List<Tx>> _latest;
  late Future<String> _org;
  late Future<({int receivable, int payable, int dueSoon})> _extra;
  late Future<({List<UnitBalance> units, int total, int opening, int global})> _unitBalances;

  @override
  void initState() {
    super.initState();
    _load();
    // v1.3.4: jadwalkan ulang pengingat harian Bendahara setiap kali
    // aplikasi dibuka (Android menghapus jadwal saat HP restart).
    // Hanya dijadwalkan bila peran pengguna adalah Bendahara; diam bila
    // bukan / fitur dimatikan / izin belum diberikan.
    unawaited(LocalNotifications.scheduleDailyReminder(
      role: context.read<AppState>().user?.role,
    ));
    // v1.3.4: bila aplikasi dibuka lewat ketukan notifikasi sistem saat
    // sesi masih terkunci, payload tersimpan sebagai pendingRoute — buka
    // rute itu sekarang (pengguna sudah lolos kunci karena sudah di Beranda).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final route = LocalNotifications.consumePendingRoute();
      if (route != null && mounted) {
        Navigator.pushNamed(context, route);
      }
    });
  }

  void _load() {
    final repo = context.read<AppState>().repo;
    _summary = repo.summary();
    _monthly = repo.monthly(DateTime.now().year);
    _latest = repo.listTransactions();
    _org = repo.orgName();
    _extra = repo.summaryExtra();
    _unitBalances = repo.unitBalances();
  }

  Future<void> _refresh() async {
    setState(_load);
    await _summary;
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user!;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () => Navigator.pushNamed(context, '/notifications'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder(
          future: Future.wait([_summary, _monthly, _latest, _org, _extra, _unitBalances]),
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 112), children: const [
                SkeletonBox(width: double.infinity, height: 84, radius: 14),
                SizedBox(height: 12),
                SkeletonKpiRow(),
                SizedBox(height: 12),
                SkeletonBox(width: double.infinity, height: 80, radius: 14),
                SizedBox(height: 16),
                SkeletonBox(width: double.infinity, height: 200, radius: 14),
                SizedBox(height: 12),
                SkeletonList(rows: 3),
              ]);
            }
            if (snap.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.error_outline, size: 48, color: AppColors.error),
                    const SizedBox(height: 12),
                    Text('Gagal memuat data: ${snap.error}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 14)),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh), label: const Text('Coba lagi')),
                  ]),
                ),
              );
            }
            final s = snap.data![0] as ({int income, int expense, int balance});
            final monthly = snap.data![1] as List<({String label, int income, int expense})>;
            final latest = (snap.data![2] as List<Tx>).take(5).toList();
            final org = snap.data![3] as String;
            final extra = snap.data![4] as ({int receivable, int payable, int dueSoon});
            final ub = snap.data![5] as ({List<UnitBalance> units, int total, int opening, int global});
            // v1.3.3: baris unit diurutkan saldo terbesar → terkecil.
            final sortedUnits = sortUnitsByBalanceDesc(ub.units);
            // Grafik: 6 bulan terakhir s.d. bulan berjalan di tahun ini.
            final now = DateTime.now();
            final endIdx = now.month; // eksklusif: monthly[0..11] = Jan..Des
            final startIdx = (endIdx - 6).clamp(0, 12);
            final chartData = monthly.sublist(startIdx, endIdx);
            final chartLabel = chartData.isEmpty
                ? 'Belum ada data grafik'
                : '${chartData.first.label}–${chartData.last.label} ${now.year} • dihitung dari transaksi yang tercatat';
            return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 112), children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    const YayasanLogo(size: 52),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(org, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.navy)),
                      Text('Periode: ${now.year}', style: const TextStyle(color: AppColors.muted, fontSize: 14)),
                      Text('Masuk sebagai ${user.name} • ${user.roleLabel}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                    ])),
                  ]),
                ),
              ),
              const SizedBox(height: 12),
              Row(children: [
                // v1.2.0: kartu bisa diketuk → rincian transaksi jenis itu
                // pada bulan berjalan (REQUIREMENTS_SPEC.md § Dashboard).
                Expanded(child: _sumCard(context, 'Total Pemasukan', s.income, AppColors.teal, Icons.arrow_downward, true)),
                const SizedBox(width: 12),
                Expanded(child: _sumCard(context, 'Total Pengeluaran', s.expense, AppColors.error, Icons.arrow_upward, false)),
              ]),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  const Icon(Icons.account_balance_wallet_outlined, color: Colors.white, size: 30),
                  const SizedBox(width: 12),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(formatRp(s.balance), style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    const Text('Saldo Saat Ini', style: TextStyle(color: Colors.white70)),
                  ]),
                  const Spacer(),
                ]),
              ),
              const SizedBox(height: 16),
              // Saldo per Unit (v1.0.9): pemasukan − pengeluaran yang sudah
              // tercatat, per lembaga. Unit bersaldo 0 tetap tampil.
              // Saldo Global = jumlah saldo semua unit (+ saldo awal rekening)
              // dan SAMA dengan 'Saldo Saat Ini' di atas — keduanya dari
              // transaksi Tercatat yang sama.
              // v1.1.0: daftar unit DILIPAT (ExpansionTile) supaya Dashboard
              // tidak jadi satu scroll panjang — total global tetap terlihat.
              Card(
                child: ExpansionTile(
                  leading: const Icon(Icons.account_balance_outlined, color: AppColors.primary, size: 20),
                  title: const Text('Saldo per Unit', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  subtitle: const Text('Ketuk unit untuk melihat pemasukan & pengeluaran per kategori.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  trailing: Text('Global: ${formatRp(ub.global)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      child: Column(children: [
                        // v1.3.1 — LAPORAN PER UNIT: ketuk unit → Analisis
                        // Kategori unit itu (pemasukan/pengeluaran per
                        // kategori). Touch target min 48dp (DESIGN_STANDARDS).
                        // v1.3.3 — BAR + PERSENTASE: tiap baris punya bar
                        // horizontal (panjang = pangsa terhadap Saldo Global)
                        // + persen di samping nominal; urut terbesar → terkecil.
                        ...sortedUnits.map((u) {
                          final share = unitShare(u.balance, ub.global);
                          return Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => Navigator.pushNamed(context, '/category-analysis', arguments: u.unit),
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Row(children: [
                                    Expanded(child: Text(u.unit, style: const TextStyle(fontSize: 14))),
                                    Text(formatRp(u.balance),
                                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700,
                                            color: u.balance < 0 ? AppColors.error : AppColors.ink)),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 52,
                                      child: Text(formatSharePercent(share),
                                          textAlign: TextAlign.right,
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(Icons.chevron_right, size: 20, color: AppColors.muted),
                                  ]),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(3),
                                    child: LinearProgressIndicator(
                                      value: share,
                                      minHeight: 6,
                                      backgroundColor: AppColors.border,
                                      valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
                                    ),
                                  ),
                                ]),
                              ),
                            ),
                          );
                        }),
                        const Divider(height: 16),
                        Row(children: [
                          const Expanded(child: Text('Saldo Global Yayasan', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14))),
                          Text(formatRp(ub.global), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.primary)),
                        ]),
                      ]),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: InkWell(
                  onTap: () => Navigator.pushNamed(context, '/receivables'),
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(children: [
                      const CircleAvatar(backgroundColor: AppColors.primary, child: Icon(Icons.handshake_outlined, color: Colors.white, size: 20)),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Piutang & Utang', style: TextStyle(fontWeight: FontWeight.w700)),
                        Text('Piutang ${formatRp(extra.receivable)} • Utang ${formatRp(extra.payable)}',
                            style: const TextStyle(fontSize: 14, color: AppColors.navy)),
                      ])),
                      if (extra.dueSoon > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(color: AppColors.error, borderRadius: BorderRadius.circular(20)),
                          child: Text('${extra.dueSoon} jatuh tempo ≤7 hari', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                      const SizedBox(width: 6),
                      const Icon(Icons.chevron_right, color: AppColors.muted),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      const Text('Grafik Keuangan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      TextButton(style: TextButton.styleFrom(minimumSize: const Size(0, 48)), onPressed: () => Navigator.pushNamed(context, '/report-chart'), child: const Text('Lihat Detail >')),
                    ]),
                    LineChartWidget(data: chartData),
                    const SizedBox(height: 4),
                    Text(chartLabel, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  ]),
                ),
              ),
              const SizedBox(height: 16),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('Transaksi Terbaru', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                TextButton(style: TextButton.styleFrom(minimumSize: const Size(0, 48)), onPressed: () => Navigator.pushNamed(context, '/transactions'), child: const Text('Lihat Semua >')),
              ]),
              ...latest.map((t) => TxTile(t)),
              if (latest.isEmpty) const EmptyState(icon: Icons.receipt_long_outlined, title: 'Belum ada transaksi', subtitle: 'Tambah transaksi pertama lewat tombol + di menu Transaksi.'),
              const SizedBox(height: 8),
              const Center(child: Text('DaFin v1.3.3 • SQLite lokal + Supabase', style: TextStyle(fontSize: 12, color: AppColors.muted))),
            ]);
          },
        ),
      ),
    );
  }

  Widget _sumCard(BuildContext context, String label, int value, Color color, IconData icon, bool income) {
    final now = DateTime.now();
    return InkWell(
      onTap: () => Navigator.pushNamed(
        context,
        '/transactions',
        arguments: TxFilter(
          type: income ? 'pemasukan' : 'pengeluaran',
          dateMode: 'bulan',
          month: now.month,
          year: now.year,
        ),
      ),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withOpacity(.09),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(.18)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 30, height: 30,
              decoration: BoxDecoration(color: color.withOpacity(.14), shape: BoxShape.circle),
              child: Icon(icon, size: 17, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted))),
            const Icon(Icons.chevron_right, size: 16, color: AppColors.muted),
          ]),
          const SizedBox(height: 10),
          Text(formatRp(value), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.navy)),
          const Text('Ketuk untuk rincian', style: TextStyle(fontSize: 11, color: AppColors.muted)),
        ]),
      ),
    );
  }
}

