import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/theme.dart';
import 'data/local_notifications.dart';
import 'models/models.dart';
import 'providers/app_state.dart';
import 'screens/app_update_screen.dart';
import 'screens/app_version_screen.dart';
import 'screens/audit_log_screen.dart';
import 'screens/budget_screen.dart';
import 'screens/cash_bank_screen.dart';
import 'screens/category_analysis_screen.dart';
import 'screens/change_requests_screen.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/master_data_screen.dart';
import 'screens/org_profile_screen.dart';
import 'screens/pin_unlock_screen.dart';
import 'screens/print_report_screen.dart';
import 'screens/report_chart_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/transaction_detail_screen.dart';
import 'screens/transaction_form_screen.dart';
import 'screens/transactions_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/payables_screen.dart';
import 'screens/receivables_screen.dart';
import 'screens/relink_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/units_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // v1.3.4: inisialisasi notifikasi lokal sistem (tidak meminta izin —
  // izin tetap hanya lewat tombol "Aktifkan notifikasi"). init() tidak
  // pernah throw; gagal inisialisasi = notifikasi sistem mati diam-diam,
  // aplikasi tetap jalan.
  await LocalNotifications.init();
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState(),
      child: const YayasanFinanceApp(),
    ),
  );
}

class YayasanFinanceApp extends StatelessWidget {
  const YayasanFinanceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DaFin',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      // v1.3.4: navigatorKey + observer untuk notifikasi lokal — ketukan
      // notifikasi membuka rute tujuan (lihat local_notifications.dart).
      navigatorKey: LocalNotifications.navigatorKey,
      navigatorObservers: [LocalNotifications.routeObserver],
      initialRoute: '/',
      routes: {
        '/': (_) => const SplashScreen(),
        '/login': (_) => const LoginScreen(),
        '/pin-unlock': (_) => const PinUnlockScreen(),
        '/home': (_) => const HomeScreen(),
        '/reports': (_) => const ReportsScreen(),
        '/report-chart': (_) => const ReportChartScreen(),
        '/print-report': (_) => const PrintReportScreen(),
        '/change-requests': (_) => const ChangeRequestsScreen(),
        '/transaction-form': (_) => const TransactionFormScreen(),
        '/budgets': (_) => const BudgetScreen(),
        '/cash-bank': (_) => const CashBankScreen(),
        '/receivables': (_) => const ReceivablesScreen(),
        '/payables': (_) => const PayablesScreen(),
        '/audit-log': (_) => const AuditLogScreen(),
        '/notifications': (_) => const NotificationsScreen(),
        '/users': (_) => const UsersScreen(),
        '/units': (_) => const UnitsScreen(),
        '/profile': (_) => const ProfileScreen(),
        '/change-password': (_) => const ChangePasswordScreen(),
        '/security': (_) => const SecurityScreen(),
        '/master-data': (_) => const MasterDataScreen(),
        '/org-profile': (_) => const OrgProfileScreen(),
        // v1.3.6: layar admin "Versi Aplikasi" (Super Admin) — atur
        // versi terbaru + tautan unduh APK di Supabase (tabel app_info).
        '/app-version': (_) => const AppVersionScreen(),
      },
      onGenerateRoute: (settings) {
        if (settings.name == '/app-update') {
          // v1.3.6: layar unduh + install update (di dalam aplikasi).
          // Argumen bool forced: true = BLOKIR WAJIB (versi < min_version,
          // tanpa tombol kembali); false/absen = update opsional.
          final forced =
              settings.arguments is bool ? settings.arguments as bool : false;
          return MaterialPageRoute(
              builder: (_) => AppUpdateScreen(forced: forced));
        }
        if (settings.name == '/category-analysis') {
          // v1.3.1: halaman Analisis Kategori menerima nama unit (String)
          // — dipakai saat ketuk unit di halaman Unit/Lembaga (v1.3.5;
          // sebelumnya di section Saldo per Unit Beranda); tanpa argumen =
          // semua unit. Pola sama seperti '/transactions' di bawah.
          // v1.3.8: argumen bisa juga record ({unit, type}) — dipakai
          // kartu Pemasukan/Pengeluaran Beranda (semua unit + jenis
          // kartu); String polos tetap berarti nama unit.
          final args = categoryAnalysisArgs(settings.arguments);
          return MaterialPageRoute(
              builder: (_) => CategoryAnalysisScreen(
                  initialUnit: args.unit, initialType: args.type));
        }
        if (settings.name == '/transactions') {
          // v1.2.0: halaman Transaksi menerima filter awal (TxFilter) —
          // dipakai saat ketuk kartu Dashboard dan ketuk kategori.
          final filter = settings.arguments as TxFilter?;
          return MaterialPageRoute(builder: (_) => TransactionsScreen(standalone: true, initialFilter: filter));
        }
        if (settings.name == '/transaction-detail') {
          final id = settings.arguments as String;
          return MaterialPageRoute(builder: (_) => TransactionDetailScreen(txId: id));
        }
        if (settings.name == '/relink-auth') {
          // v1.3.0: halaman hubungkan ulang sinkronisasi — argumen:
          // {user: AppUser, newPassword: String?} (newPassword = kata
          // sandi lokal saat ini bila diketahui dari login; null bila
          // dibuka dari Pengaturan — pengguna mengisinya sendiri).
          final args = settings.arguments as Map<String, Object?>;
          return MaterialPageRoute(
            builder: (_) => RelinkAuthPage(
              user: args['user'] as AppUser,
              newPassword: args['newPassword'] as String?,
            ),
          );
        }
        return null;
      },
    );
  }
}
