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
  Future<List<CashBankAccount>> listAccounts();
  Future<void> transfer(String fromId, String toId, int amount, AppUser by, String note);
  Future<List<Budget>> listBudgets(int year);
  Future<void> addBudget(String unit, String category, int year, int amount, AppUser by);
  Future<List<AuditLog>> listAuditLogs({int limit});
  Future<List<AppNotification>> listNotifications();
  Future<void> markNotificationsRead();
  Future<List<String>> listUnits();
  Future<String> orgName();
  Future<int> clearSeedData(AppUser by);
  Future<Map<String, Object?>> exportBackup();
  Future<int> importBackup(Map<String, Object?> data, AppUser by);
  Future<void> loginAudit(AppUser u);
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
  @override Future<List<CashBankAccount>> listAccounts() => _db.listAccounts();
  @override Future<void> transfer(String f, String t, int a, AppUser by, String n) => _db.transfer(f, t, a, by, n);
  @override Future<List<Budget>> listBudgets(int y) => _db.listBudgets(y);
  @override Future<void> addBudget(String u, String c, int y, int a, AppUser by) => _db.addBudget(u, c, y, a, by);
  @override Future<List<AuditLog>> listAuditLogs({int limit = 200}) => _db.listAuditLogs(limit: limit);
  @override Future<List<AppNotification>> listNotifications() => _db.listNotifications();
  @override Future<void> markNotificationsRead() => _db.markNotificationsRead();
  @override Future<List<String>> listUnits() => _db.listUnits();
  @override Future<String> orgName() => _db.orgName();
  @override Future<int> clearSeedData(AppUser by) => _db.clearSeedData(by);
  @override Future<Map<String, Object?>> exportBackup() => _db.exportBackup();
  @override Future<int> importBackup(Map<String, Object?> data, AppUser by) => _db.importBackup(data, by);
  @override Future<void> loginAudit(AppUser u) =>
      _db.audit(u.id, u.name, 'Login berhasil', 'Autentikasi');
}
