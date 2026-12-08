import '../models/models.dart';
import 'database.dart';

/// Interface repository — SATU kontrak untuk semua sumber data.
/// Phase 1: implementasi SQLite lokal ([SqliteFinanceRepository]).
/// Fase berikutnya: [SupabaseFinanceRepository] (belum dibuat — menunggu
/// proyek Supabase dari user) mengimplementasikan interface yang sama,
/// sehingga UI/provider TIDAK berubah saat pindah ke Supabase.
abstract class FinanceRepository {
  Future<AppUser?> login(String emailOrUsername, String password);
  Future<List<AppUser>> listUsers();
  Future<({int income, int expense, int balance, int pending})> summary();
  Future<List<({String label, int income, int expense})>> monthly(int year);
  Future<List<Tx>> listTransactions({String filter, String query, String unit});
  Future<Tx?> getTx(String id);
  Future<String> insertTx(Tx tx, AppUser by);
  Future<void> updateTxDraft(Tx tx, AppUser by);
  Future<void> deleteTxDraft(String id, AppUser by);
  Future<void> changeStatus(String txId, String to, AppUser by, {String? note});
  Future<void> reverseTx(String txId, AppUser by, {String? note});
  // Saldo per unit & rekening default (v1.0.9) — Bendahara tidak lagi
  // ditanya rekening; saldo dihitung & ditampilkan per unit.
  Future<({String id, String name})> defaultAccount();
  Future<int> unitBalance(String unit);
  Future<({List<UnitBalance> units, int total, int opening, int global})> unitBalances();
  // Pindah Saldo antar unit (v1.0.9): 2 transaksi berpasangan.
  Future<({String pairCode, String outId, String inId})> transferBetweenUnits({
    required String fromUnit, required String toUnit, required int amount,
    required String date, String? note, String? attachmentPath,
    String? attachmentName, required AppUser by, required bool submit,
  });
  Future<void> updateTransfer(String pairCode, {required int amount, required String date, String? note, required AppUser by});
  Future<List<CashBankAccount>> listAccounts();
  Future<void> transfer(String fromId, String toId, int amount, AppUser by, String note);
  Future<List<Budget>> listBudgets(int year);
  Future<void> addBudget(String unit, String category, int year, int amount, AppUser by);
  Future<List<AuditLog>> listAuditLogs({int limit});
  Future<List<AppNotification>> listNotifications();
  Future<void> markNotificationsRead();
  Future<List<String>> listUnits();
  Future<String> orgName();
  Future<OrgProfile> orgProfile();
  Future<void> updateOrgProfile(OrgProfile p, AppUser by);
  Future<String?> nameByRole(String role);
  Future<int> clearSeedData(AppUser by);
  Future<Map<String, Object?>> exportBackup();
  Future<int> importBackup(Map<String, Object?> data, AppUser by);
  Future<void> loginAudit(AppUser u);
  // Master Data (v1.0.7) — diatur admin (Super Admin / Ketua).
  Future<List<MasterCategory>> listCategories(String type);
  Future<List<String>> listActiveCategoryNames(String type);
  Future<void> addCategory(String type, String name, AppUser by);
  Future<void> updateCategory(String id, String name, AppUser by);
  Future<void> setCategoryActive(String id, bool active, AppUser by);
  Future<List<MasterUnit>> listMasterUnits();
  Future<void> addUnit(String name, AppUser by);
  Future<void> updateUnit(String id, String name, AppUser by);
  Future<void> setUnitActive(String id, bool active, AppUser by);
  Future<List<CashBankAccount>> listActiveAccounts();
  Future<void> addAccount(String name, String type, String? number, int openingBalance, AppUser by);
  Future<void> setAccountActive(String id, bool active, AppUser by);
  // Phase 5 — Piutang & Utang (v1.0.3).
  Future<List<Receivable>> listReceivables();
  Future<void> addReceivable(Receivable r, AppUser by);
  Future<List<ReceivablePayment>> listReceivablePayments(String receivableId);
  Future<String> recordReceivablePayment(String receivableId, int amount, String date, String method, String accountId, AppUser by);
  Future<List<Payable>> listPayables();
  Future<void> addPayable(Payable p, AppUser by);
  Future<List<PayablePayment>> listPayablePayments(String payableId);
  Future<String> recordPayablePayment(String payableId, int amount, String date, String method, String accountId, AppUser by);
  // Phase 5 — Rekonsiliasi (v1.0.3).
  Future<List<Reconciliation>> listReconciliations({String? accountId, int limit});
  Future<Reconciliation?> latestReconciliation(String accountId);
  Future<void> recordReconciliation(String accountId, int actualBalance, String date, String? note, AppUser by);
  // Phase 5/6 — Ringkasan & laporan (v1.0.3).
  Future<({int receivable, int payable, int dueSoon})> summaryExtra();
  Future<List<({String date, String number, String description, String account, int debit, int credit})>> ledgerLines();
  Future<List<({String account, int debit, int credit})>> trialBalance();
  Future<({int cash, int receivable, int payable, int netAssets})> balanceSheet();
  // Phase 6 — Laporan Arus Kas formal (v1.0.6). Rentang [start, end),
  // tanggal YYYY-MM-DD.
  Future<({
    int opening, int closing, int netChange, int check,
    List<({String label, int amount})> operatingIn,
    List<({String label, int amount})> operatingOut,
    List<({String label, int amount})> investingIn,
    List<({String label, int amount})> investingOut,
    List<({String label, int amount})> financingIn,
    List<({String label, int amount})> financingOut,
  })> cashFlow(String start, String end);
}

class SqliteFinanceRepository implements FinanceRepository {
  final AppDb _db = AppDb.instance;
  @override Future<AppUser?> login(String e, String p) => _db.login(e, p);
  @override Future<List<AppUser>> listUsers() => _db.listUsers();
  @override Future<({int income, int expense, int balance, int pending})> summary() => _db.summary();
  @override Future<List<({String label, int income, int expense})>> monthly(int y) => _db.monthly(y);
  @override Future<List<Tx>> listTransactions({String filter = 'semua', String query = '', String unit = 'Semua'}) => _db.listTransactions(filter: filter, query: query, unit: unit);
  @override Future<Tx?> getTx(String id) => _db.getTx(id);
  @override Future<String> insertTx(Tx tx, AppUser by) => _db.insertTx(tx, by);
  @override Future<void> updateTxDraft(Tx tx, AppUser by) => _db.updateTxDraft(tx, by);
  @override Future<void> deleteTxDraft(String id, AppUser by) => _db.deleteTxDraft(id, by);
  @override Future<void> changeStatus(String id, String to, AppUser by, {String? note}) => _db.changeStatus(id, to, by, note: note);
  @override Future<void> reverseTx(String id, AppUser by, {String? note}) => _db.reverseTx(id, by, note: note);
  @override Future<({String id, String name})> defaultAccount() => _db.defaultAccount();
  @override Future<int> unitBalance(String unit) => _db.unitBalance(unit);
  @override Future<({List<UnitBalance> units, int total, int opening, int global})> unitBalances() => _db.unitBalances();
  @override Future<({String pairCode, String outId, String inId})> transferBetweenUnits({
    required String fromUnit, required String toUnit, required int amount,
    required String date, String? note, String? attachmentPath,
    String? attachmentName, required AppUser by, required bool submit,
  }) => _db.transferBetweenUnits(fromUnit: fromUnit, toUnit: toUnit, amount: amount, date: date, note: note, attachmentPath: attachmentPath, attachmentName: attachmentName, by: by, submit: submit);
  @override Future<void> updateTransfer(String pairCode, {required int amount, required String date, String? note, required AppUser by}) => _db.updateTransfer(pairCode, amount: amount, date: date, note: note, by: by);
  @override Future<List<CashBankAccount>> listAccounts() => _db.listAccounts();
  @override Future<void> transfer(String f, String t, int a, AppUser by, String n) => _db.transfer(f, t, a, by, n);
  @override Future<List<Budget>> listBudgets(int y) => _db.listBudgets(y);
  @override Future<void> addBudget(String u, String c, int y, int a, AppUser by) => _db.addBudget(u, c, y, a, by);
  @override Future<List<AuditLog>> listAuditLogs({int limit = 200}) => _db.listAuditLogs(limit: limit);
  @override Future<List<AppNotification>> listNotifications() => _db.listNotifications();
  @override Future<void> markNotificationsRead() => _db.markNotificationsRead();
  @override Future<List<String>> listUnits() => _db.listUnits();
  @override Future<String> orgName() => _db.orgName();
  @override Future<OrgProfile> orgProfile() => _db.orgProfile();
  @override Future<void> updateOrgProfile(OrgProfile p, AppUser by) => _db.updateOrgProfile(p, by);
  @override Future<String?> nameByRole(String role) => _db.nameByRole(role);
  @override Future<int> clearSeedData(AppUser by) => _db.clearSeedData(by);
  @override Future<Map<String, Object?>> exportBackup() => _db.exportBackup();
  @override Future<int> importBackup(Map<String, Object?> data, AppUser by) => _db.importBackup(data, by);
  @override Future<void> loginAudit(AppUser u) =>
      _db.audit(u.id, u.name, 'Login berhasil', 'Autentikasi');
  @override Future<List<MasterCategory>> listCategories(String type) => _db.listCategories(type);
  @override Future<List<String>> listActiveCategoryNames(String type) => _db.listActiveCategoryNames(type);
  @override Future<void> addCategory(String type, String name, AppUser by) => _db.addCategory(type, name, by);
  @override Future<void> updateCategory(String id, String name, AppUser by) => _db.updateCategory(id, name, by);
  @override Future<void> setCategoryActive(String id, bool active, AppUser by) => _db.setCategoryActive(id, active, by);
  @override Future<List<MasterUnit>> listMasterUnits() => _db.listMasterUnits();
  @override Future<void> addUnit(String name, AppUser by) => _db.addUnit(name, by);
  @override Future<void> updateUnit(String id, String name, AppUser by) => _db.updateUnit(id, name, by);
  @override Future<void> setUnitActive(String id, bool active, AppUser by) => _db.setUnitActive(id, active, by);
  @override Future<List<CashBankAccount>> listActiveAccounts() => _db.listActiveAccounts();
  @override Future<void> addAccount(String name, String type, String? number, int openingBalance, AppUser by) => _db.addAccount(name, type, number, openingBalance, by);
  @override Future<void> setAccountActive(String id, bool active, AppUser by) => _db.setAccountActive(id, active, by);
  @override Future<List<Receivable>> listReceivables() => _db.listReceivables();
  @override Future<void> addReceivable(Receivable r, AppUser by) => _db.addReceivable(r, by);
  @override Future<List<ReceivablePayment>> listReceivablePayments(String id) => _db.listReceivablePayments(id);
  @override Future<String> recordReceivablePayment(String id, int a, String d, String m, String acc, AppUser by) => _db.recordReceivablePayment(id, a, d, m, acc, by);
  @override Future<List<Payable>> listPayables() => _db.listPayables();
  @override Future<void> addPayable(Payable p, AppUser by) => _db.addPayable(p, by);
  @override Future<List<PayablePayment>> listPayablePayments(String id) => _db.listPayablePayments(id);
  @override Future<String> recordPayablePayment(String id, int a, String d, String m, String acc, AppUser by) => _db.recordPayablePayment(id, a, d, m, acc, by);
  @override Future<List<Reconciliation>> listReconciliations({String? accountId, int limit = 50}) => _db.listReconciliations(accountId: accountId, limit: limit);
  @override Future<Reconciliation?> latestReconciliation(String id) => _db.latestReconciliation(id);
  @override Future<void> recordReconciliation(String id, int actual, String d, String? note, AppUser by) => _db.recordReconciliation(id, actual, d, note, by);
  @override Future<({int receivable, int payable, int dueSoon})> summaryExtra() => _db.summaryExtra();
  @override Future<List<({String date, String number, String description, String account, int debit, int credit})>> ledgerLines() => _db.ledgerLines();
  @override Future<List<({String account, int debit, int credit})>> trialBalance() => _db.trialBalance();
  @override Future<({int cash, int receivable, int payable, int netAssets})> balanceSheet() => _db.balanceSheet();
  @override Future<({
    int opening, int closing, int netChange, int check,
    List<({String label, int amount})> operatingIn,
    List<({String label, int amount})> operatingOut,
    List<({String label, int amount})> investingIn,
    List<({String label, int amount})> investingOut,
    List<({String label, int amount})> financingIn,
    List<({String label, int amount})> financingOut,
  })> cashFlow(String start, String end) => _db.cashFlow(start, end);
}
