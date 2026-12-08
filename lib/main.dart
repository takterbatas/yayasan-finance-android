import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/theme.dart';
import 'providers/app_state.dart';
import 'screens/audit_log_screen.dart';
import 'screens/approvals_screen.dart';
import 'screens/budget_screen.dart';
import 'screens/cash_bank_screen.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/master_data_screen.dart';
import 'screens/org_profile_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/transaction_detail_screen.dart';
import 'screens/transaction_form_screen.dart';
import 'screens/transactions_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/payables_screen.dart';
import 'screens/receivables_screen.dart';
import 'screens/settings_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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
      title: 'YaFi',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      initialRoute: '/',
      routes: {
        '/': (_) => const SplashScreen(),
        '/login': (_) => const LoginScreen(),
        '/home': (_) => const HomeScreen(),
        '/transactions': (_) => const TransactionsScreen(standalone: true),
        '/reports': (_) => const ReportsScreen(),
        '/transaction-form': (_) => const TransactionFormScreen(),
        '/approvals': (_) => const ApprovalsScreen(),
        '/budgets': (_) => const BudgetScreen(),
        '/cash-bank': (_) => const CashBankScreen(),
        '/receivables': (_) => const ReceivablesScreen(),
        '/payables': (_) => const PayablesScreen(),
        '/audit-log': (_) => const AuditLogScreen(),
        '/notifications': (_) => const NotificationsScreen(),
        '/users': (_) => const UsersScreen(),
        '/master-data': (_) => const MasterDataScreen(),
        '/org-profile': (_) => const OrgProfileScreen(),
      },
      onGenerateRoute: (settings) {
        if (settings.name == '/transaction-detail') {
          final id = settings.arguments as String;
          return MaterialPageRoute(builder: (_) => TransactionDetailScreen(txId: id));
        }
        if (settings.name == '/transaction-form-edit') {
          final id = settings.arguments as String;
          return MaterialPageRoute(builder: (_) => TransactionFormScreen(existingId: id));
        }
        return null;
      },
    );
  }
}
