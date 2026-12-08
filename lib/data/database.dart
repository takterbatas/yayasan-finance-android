import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../core/theme.dart';
import '../models/models.dart';

/// Lapisan data SQLite lokal (Phase 1 — OFFLINE).
/// Semua saldo/total dihitung dari tabel ini, bukan angka hardcode di UI.
/// Struktur repository dibuat siap diganti implementasi Supabase di fase
/// berikutnya tanpa mengubah UI (lihat lib/data/repository.dart).
class AppDb {
  static final AppDb instance = AppDb._();
  AppDb._();
  Database? _db;

  Future<Database> get db async {
    _db ??= await _open();
    return _db!;
  }

  Future<Database> _open() async {
    final dir = await getDatabasesPath();
    final path = p.join(dir, 'yayasan_finance.db');
    return openDatabase(path, version: 1, onCreate: (d, v) async {
      await d.execute('''CREATE TABLE organizations(
        id TEXT PRIMARY KEY, name TEXT NOT NULL, address TEXT, phone TEXT,
        email TEXT, npwp TEXT, period_year INTEGER NOT NULL DEFAULT 2025,
        created_at TEXT NOT NULL)''');
      await d.execute('''CREATE TABLE organizational_units(
        id TEXT PRIMARY KEY, org_id TEXT NOT NULL, name TEXT NOT NULL,
        created_at TEXT NOT NULL)''');
      await d.execute('''CREATE TABLE users(
        id TEXT PRIMARY KEY, name TEXT NOT NULL, email TEXT NOT NULL UNIQUE,
        password_hash TEXT NOT NULL, salt TEXT NOT NULL, role TEXT NOT NULL,
        unit TEXT, active INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL)''');
      await d.execute('''CREATE TABLE cash_bank_accounts(
        id TEXT PRIMARY KEY, name TEXT NOT NULL, type TEXT NOT NULL,
        account_number TEXT, opening_balance INTEGER NOT NULL DEFAULT 0,
        current_balance INTEGER NOT NULL DEFAULT 0, active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL)''');
      await d.execute('''CREATE TABLE chart_of_accounts(
        id TEXT PRIMARY KEY, code TEXT NOT NULL UNIQUE, name TEXT NOT NULL,
        category TEXT NOT NULL, parent_id TEXT, normal_balance TEXT NOT NULL,
        active INTEGER NOT NULL DEFAULT 1)''');
      await d.execute('''CREATE TABLE transactions(
        id TEXT PRIMARY KEY, number TEXT NOT NULL UNIQUE, type TEXT NOT NULL,
        category TEXT NOT NULL, party TEXT, unit TEXT NOT NULL,
        amount INTEGER NOT NULL, payment_method TEXT NOT NULL,
        account_id TEXT NOT NULL, account_name TEXT NOT NULL,
        date TEXT NOT NULL, description TEXT,
        attachment_path TEXT, attachment_name TEXT,
        status TEXT NOT NULL DEFAULT 'draft',
        created_by TEXT NOT NULL, created_by_name TEXT NOT NULL,
        is_seed INTEGER NOT NULL DEFAULT 0, reversed_by TEXT,
        created_at TEXT NOT NULL, updated_at TEXT NOT NULL)''');
      await d.execute('''CREATE TABLE journal_entries(
        id TEXT PRIMARY KEY, tx_id TEXT NOT NULL, number TEXT NOT NULL,
        date TEXT NOT NULL, description TEXT, created_at TEXT NOT NULL)''');
      await d.execute('''CREATE TABLE journal_lines(
        id TEXT PRIMARY KEY, journal_id TEXT NOT NULL, account TEXT NOT NULL,
        debit INTEGER NOT NULL DEFAULT 0, credit INTEGER NOT NULL DEFAULT 0)''');
      await d.execute('''CREATE TABLE budgets(
        id TEXT PRIMARY KEY, unit TEXT NOT NULL, category TEXT NOT NULL,
        year INTEGER NOT NULL, amount INTEGER NOT NULL,
        created_at TEXT NOT NULL)''');
      await d.execute('''CREATE TABLE approvals(
        id TEXT PRIMARY KEY, tx_id TEXT NOT NULL, tx_number TEXT NOT NULL,
        approver_id TEXT NOT NULL, approver_name TEXT NOT NULL,
        decision TEXT NOT NULL, note TEXT, prev_status TEXT NOT NULL,
        new_status TEXT NOT NULL, created_at TEXT NOT NULL)''');
      await d.execute('''CREATE TABLE attachments(
        id TEXT PRIMARY KEY, tx_id TEXT NOT NULL, file_name TEXT NOT NULL,
        file_path TEXT NOT NULL, created_at TEXT NOT NULL)''');
      await d.execute('''CREATE TABLE notifications(
        id TEXT PRIMARY KEY, user_id TEXT NOT NULL DEFAULT '', title TEXT NOT NULL,
        body TEXT NOT NULL, tx_id TEXT, is_read INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL)''');
      await d.execute('''CREATE TABLE audit_logs(
        id TEXT PRIMARY KEY, user_id TEXT NOT NULL, user_name TEXT NOT NULL,
        action TEXT NOT NULL, module TEXT NOT NULL, record_id TEXT,
        detail TEXT, created_at TEXT NOT NULL)''');
      await d.execute('CREATE INDEX idx_tx_status ON transactions(status)');
      await d.execute('CREATE INDEX idx_tx_date ON transactions(date)');
      await d.execute('CREATE INDEX idx_tx_type ON transactions(type)');
      await d.execute('CREATE INDEX idx_audit_created ON audit_logs(created_at)');
      await _seed(d);
    });
  }

  // ---- hash password lokal sederhana (salt + iterasi). ----
  // BUKAN pengganti Supabase Auth: hanya untuk login offline Phase 1.
  // Saat pindah ke Supabase, autentikasi diganti penuh (lihat SECURITY di README).
  static String hashPassword(String password, String salt) {
    var h = 2166136261;
    final input = '$salt::$password::$salt';
    for (var round = 0; round < 64; round++) {
      for (var i = 0; i < input.length; i++) {
        h ^= input.codeUnitAt(i) + round;
        h = (h * 16777619) & 0xFFFFFFFF;
      }
    }
    return h.toRadixString(16).padLeft(8, '0');
  }

  String _now() => DateTime.now().toIso8601String();
  String _id(String prefix) => '$prefix-${DateTime.now().microsecondsSinceEpoch}-${(DateTime.now().millisecond % 997)}';

  Future<void> audit(String userId, String userName, String action, String module, {String? recordId, String? detail}) async {
    final d = await db;
    await d.insert('audit_logs', {
      'id': _id('aud'), 'user_id': userId, 'user_name': userName,
      'action': action, 'module': module, 'record_id': recordId,
      'detail': detail, 'created_at': _now(),
    });
  }

  Future<void> notify(String title, String body, {String userId = '', String? txId}) async {
    final d = await db;
    await d.insert('notifications', {
      'id': _id('ntf'), 'user_id': userId, 'title': title, 'body': body,
      'tx_id': txId, 'is_read': 0, 'created_at': _now(),
    });
  }

  // ================= AUTH =================
  Future<AppUser?> login(String emailOrUsername, String password) async {
    final d = await db;
    final rows = await d.query('users', where: 'LOWER(email) = ? AND active = 1', whereArgs: [emailOrUsername.trim().toLowerCase()]);
    if (rows.isEmpty) return null;
    final r = rows.first;
    if (hashPassword(password, r['salt'] as String) != r['password_hash']) return null;
    return AppUser(id: r['id'] as String, name: r['name'] as String, email: r['email'] as String, role: r['role'] as String, unit: r['unit'] as String?);
  }

  Future<List<AppUser>> listUsers() async {
    final d = await db;
    final rows = await d.query('users', orderBy: 'name ASC');
    return rows.map((r) => AppUser(id: r['id'] as String, name: r['name'] as String, email: r['email'] as String, role: r['role'] as String, unit: r['unit'] as String?)).toList();
  }

  // ================= DASHBOARD (dihitung dari data nyata) =================
  Future<({int income, int expense, int balance, int pending})> summary() async {
    final d = await db;
    Future<int> sum(String type) async {
      final r = await d.rawQuery("SELECT COALESCE(SUM(amount),0) AS t FROM transactions WHERE type=? AND status='disetujui'", [type]);
      return (r.first['t'] as num).toInt();
    }
    final income = await sum('pemasukan');
    final expense = await sum('pengeluaran');
    final bal = await d.rawQuery('SELECT COALESCE(SUM(current_balance),0) AS t FROM cash_bank_accounts WHERE active=1');
    final pend = await d.rawQuery("SELECT COUNT(*) AS c FROM transactions WHERE status='diajukan'");
    return (income: income, expense: expense, balance: (bal.first['t'] as num).toInt(), pending: (pend.first['c'] as num).toInt());
  }

  Future<List<({String label, int income, int expense})>> monthly(int year) async {
    final d = await db;
    final rows = await d.rawQuery(
      "SELECT strftime('%m', date) AS m, type, COALESCE(SUM(amount),0) AS t "
      "FROM transactions WHERE status='disetujui' AND strftime('%Y', date)=? GROUP BY m, type",
      [year.toString()]);
    const labels = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
    final out = List.generate(12, (i) => (label: labels[i], income: 0, expense: 0));
    for (final r in rows) {
      final idx = int.parse(r['m'] as String) - 1;
      final t = (r['t'] as num).toInt();
      if (r['type'] == 'pemasukan') {
        out[idx] = (label: out[idx].label, income: t, expense: out[idx].expense);
      } else {
        out[idx] = (label: out[idx].label, income: out[idx].income, expense: t);
      }
    }
    return out;
  }

  // ================= TRANSAKSI =================
  Future<List<Tx>> listTransactions({String filter = 'semua', String query = '', String unit = 'Semua'}) async {
    final d = await db;
    final where = <String>[];
    final args = <Object?>[];
    if (filter != 'semua') { where.add('type = ?'); args.add(filter); }
    if (unit != 'Semua') { where.add('unit = ?'); args.add(unit); }
    if (query.trim().isNotEmpty) {
      where.add('(number LIKE ? OR category LIKE ? OR party LIKE ? OR description LIKE ?)');
      final q = '%${query.trim()}%';
      args.addAll([q, q, q, q]);
    }
    final rows = await d.query('transactions',
        where: where.isEmpty ? null : where.join(' AND '), whereArgs: args.isEmpty ? null : args,
        orderBy: 'date DESC, created_at DESC');
    return rows.map(_txFromRow).toList();
  }

  Tx _txFromRow(Map<String, Object?> r) => Tx(
        id: r['id'] as String, number: r['number'] as String, type: r['type'] as String,
        category: r['category'] as String, party: r['party'] as String?,
        unit: r['unit'] as String, amount: (r['amount'] as num).toInt(),
        paymentMethod: r['payment_method'] as String, accountId: r['account_id'] as String,
        accountName: r['account_name'] as String, date: r['date'] as String,
        description: r['description'] as String?, attachmentPath: r['attachment_path'] as String?,
        attachmentName: r['attachment_name'] as String?, status: r['status'] as String,
        createdBy: r['created_by'] as String, createdByName: r['created_by_name'] as String,
        isSeed: (r['is_seed'] as num).toInt(), reversedBy: r['reversed_by'] as String?);

  Future<Tx?> getTx(String id) async {
    final d = await db;
    final rows = await d.query('transactions', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _txFromRow(rows.first);
  }

  Future<String> nextTxNumber() async {
    final d = await db;
    final y = DateTime.now().year;
    final r = await d.rawQuery('SELECT COUNT(*) AS c FROM transactions WHERE number LIKE ?', ['TRX-$y-%']);
    final n = (r.first['c'] as num).toInt() + 1;
    return 'TRX-$y-${n.toString().padLeft(4, '0')}';
  }

  Future<String> insertTx(Tx tx, AppUser by) async {
    final d = await db;
    final id = _id('trx');
    final number = await nextTxNumber();
    await d.insert('transactions', {
      'id': id, 'number': number, 'type': tx.type, 'category': tx.category,
      'party': tx.party, 'unit': tx.unit, 'amount': tx.amount,
      'payment_method': tx.paymentMethod, 'account_id': tx.accountId,
      'account_name': tx.accountName, 'date': tx.date, 'description': tx.description,
      'attachment_path': tx.attachmentPath, 'attachment_name': tx.attachmentName,
      'status': 'draft', 'created_by': by.id, 'created_by_name': by.name,
      'is_seed': 0, 'created_at': _now(), 'updated_at': _now(),
    });
    await audit(by.id, by.name, 'Buat transaksi $number (${tx.type} ${formatRp(tx.amount)})', 'Transaksi', recordId: id);
    return id;
  }

  Future<void> updateTxDraft(Tx tx, AppUser by) async {
    final d = await db;
    final cur = await getTx(tx.id);
    if (cur == null || cur.status != 'draft') throw StateError('Hanya transaksi Draft yang bisa diubah.');
    await d.update('transactions', {
      'category': tx.category, 'party': tx.party, 'unit': tx.unit, 'amount': tx.amount,
      'payment_method': tx.paymentMethod, 'account_id': tx.accountId,
      'account_name': tx.accountName, 'date': tx.date, 'description': tx.description,
      'attachment_path': tx.attachmentPath, 'attachment_name': tx.attachmentName,
      'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [tx.id]);
    await audit(by.id, by.name, 'Ubah draft ${cur.number}', 'Transaksi', recordId: tx.id);
  }

  Future<void> deleteTxDraft(String id, AppUser by) async {
    final d = await db;
    final cur = await getTx(id);
    if (cur == null || cur.status != 'draft') throw StateError('Hanya transaksi Draft yang bisa dihapus.');
    await d.delete('transactions', where: 'id = ?', whereArgs: [id]);
    await audit(by.id, by.name, 'Hapus draft ${cur.number}', 'Transaksi', recordId: id);
  }

  /// Ubah status dengan aturan transisi + pemisahan tugas + posting jurnal.
  /// Semua perubahan saldo & jurnal berjalan dalam SATU transaksi DB (atomik).
  Future<void> changeStatus(String txId, String to, AppUser by, {String? note}) async {
    final d = await db;
    final tx = await getTx(txId);
    if (tx == null) throw StateError('Transaksi tidak ditemukan.');
    if (!canTransition(tx.status, to)) throw StateError('Transisi ${tx.status} -> $to tidak diizinkan.');
    if (to == 'disetujui') {
      if (!by.canApprove) throw StateError('Peran ${by.roleLabel} tidak boleh menyetujui transaksi.');
      if (tx.createdBy == by.id) throw StateError('Tidak boleh menyetujui transaksi sendiri (pemisahan tugas).');
    }
    if (to == 'diajukan' && tx.createdBy != by.id && by.role != 'super_admin') {
      throw StateError('Hanya pembuat transaksi yang boleh mengajukannya.');
    }
    await d.transaction((txn) async {
      await txn.update('transactions', {'status': to, 'updated_at': _now()}, where: 'id = ?', whereArgs: [txId]);
      await txn.insert('approvals', {
        'id': _id('apr'), 'tx_id': txId, 'tx_number': tx.number,
        'approver_id': by.id, 'approver_name': by.name,
        'decision': to == 'disetujui' ? 'disetujui' : (to == 'ditolak' ? 'ditolak' : to),
        'note': note, 'prev_status': tx.status, 'new_status': to, 'created_at': _now(),
      });
      if (to == 'disetujui') {
        // Jurnal double-entry seimbang + update saldo kas/bank — atomik.
        final lines = journalFor(tx);
        if (!isJournalBalanced(lines.map((l) => (debit: l.debit, credit: l.credit)).toList())) {
          throw StateError('Jurnal tidak seimbang — posting dibatalkan.');
        }
        final jid = _id('jrn');
        await txn.insert('journal_entries', {
          'id': jid, 'tx_id': txId, 'number': 'JRN-${tx.number.substring(4)}',
          'date': tx.date, 'description': '${tx.category} — ${tx.party ?? ''}', 'created_at': _now(),
        });
        for (final l in lines) {
          await txn.insert('journal_lines', {'id': _id('jln'), 'journal_id': jid, 'account': l.account, 'debit': l.debit, 'credit': l.credit});
        }
        final delta = tx.isIncome ? tx.amount : -tx.amount;
        final n = await txn.rawUpdate(
          'UPDATE cash_bank_accounts SET current_balance = current_balance + ? WHERE id = ?', [delta, tx.accountId]);
        if (n != 1) throw StateError('Rekening kas/bank tidak ditemukan.');
      }
      await txn.insert('audit_logs', {
        'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
        'action': 'Status ${tx.number}: ${tx.status} -> $to${note != null ? ' ($note)' : ''}',
        'module': 'Persetujuan', 'record_id': txId, 'detail': null, 'created_at': _now(),
      });
    });
    if (to == 'diajukan') await notify('Pengajuan baru: ${tx.number}', '${tx.createdByName} mengajukan ${tx.type} ${formatRp(tx.amount)} (${tx.category}).', txId: txId);
    if (to == 'disetujui') await notify('Disetujui: ${tx.number}', '${by.name} menyetujui ${tx.type} ${formatRp(tx.amount)}.', txId: txId);
    if (to == 'ditolak') await notify('Ditolak: ${tx.number}', '${by.name} menolak ${tx.type} ${formatRp(tx.amount)}.${note != null ? ' Alasan: $note' : ''}', txId: txId);
  }

  /// Reversal: transaksi yang sudah disetujui TIDAK dihapus/diedit diam-diam.
  /// Dibuat transaksi reversal berlawanan + jurnal pembalik, saldo dikembalikan.
  Future<void> reverseTx(String txId, AppUser by, {String? note}) async {
    final d = await db;
    final tx = await getTx(txId);
    if (tx == null || tx.status != 'disetujui') throw StateError('Hanya transaksi Disetujui yang bisa direversal.');
    if (tx.reversedBy != null) throw StateError('Transaksi ini sudah pernah direversal.');
    await d.transaction((txn) async {
      final revId = _id('trx');
      final revNumber = await nextTxNumber();
      final revType = tx.isIncome ? 'pengeluaran' : 'pemasukan';
      await txn.insert('transactions', {
        'id': revId, 'number': revNumber, 'type': revType, 'category': 'Reversal ${tx.category}',
        'party': tx.party, 'unit': tx.unit, 'amount': tx.amount,
        'payment_method': tx.paymentMethod, 'account_id': tx.accountId,
        'account_name': tx.accountName, 'date': DateTime.now().toIso8601String().substring(0, 10),
        'description': 'Reversal dari ${tx.number}. ${note ?? ''}',
        'status': 'disetujui', 'created_by': by.id, 'created_by_name': by.name,
        'is_seed': 0, 'created_at': _now(), 'updated_at': _now(),
      });
      // Jurnal pembalik (kebalikan debit/kredit jurnal asal).
      final jid = _id('jrn');
      await txn.insert('journal_entries', {
        'id': jid, 'tx_id': revId, 'number': 'JRN-${revNumber.substring(4)}',
        'date': DateTime.now().toIso8601String().substring(0, 10),
        'description': 'Reversal ${tx.number}', 'created_at': _now(),
      });
      for (final l in journalFor(tx)) {
        await txn.insert('journal_lines', {'id': _id('jln'), 'journal_id': jid, 'account': l.account, 'debit': l.credit, 'credit': l.debit});
      }
      final delta = tx.isIncome ? -tx.amount : tx.amount;
      await txn.rawUpdate('UPDATE cash_bank_accounts SET current_balance = current_balance + ? WHERE id = ?', [delta, tx.accountId]);
      await txn.update('transactions', {'status': 'dibatalkan', 'reversed_by': revId, 'updated_at': _now()}, where: 'id = ?', whereArgs: [txId]);
      await txn.insert('audit_logs', {
        'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
        'action': 'Reversal ${tx.number} -> $revNumber (saldo dikembalikan ${formatRp(tx.amount)})',
        'module': 'Transaksi', 'record_id': txId, 'detail': note, 'created_at': _now(),
      });
    });
  }

  // ================= KAS & BANK =================
  Future<List<CashBankAccount>> listAccounts() async {
    final d = await db;
    final rows = await d.query('cash_bank_accounts', orderBy: 'name ASC');
    return rows.map((r) => CashBankAccount(
      id: r['id'] as String, name: r['name'] as String, type: r['type'] as String,
      accountNumber: r['account_number'] as String?,
      openingBalance: (r['opening_balance'] as num).toInt(),
      currentBalance: (r['current_balance'] as num).toInt(),
      active: (r['active'] as num).toInt() == 1)).toList();
  }

  Future<void> transfer(String fromId, String toId, int amount, AppUser by, String note) async {
    if (fromId == toId) throw StateError('Rekening asal dan tujuan tidak boleh sama.');
    if (amount <= 0) throw StateError('Jumlah transfer harus lebih dari 0.');
    final d = await db;
    await d.transaction((txn) async {
      final from = await txn.query('cash_bank_accounts', where: 'id = ?', whereArgs: [fromId]);
      final to = await txn.query('cash_bank_accounts', where: 'id = ?', whereArgs: [toId]);
      if (from.isEmpty || to.isEmpty) throw StateError('Rekening tidak ditemukan.');
      if ((from.first['current_balance'] as num).toInt() < amount) throw StateError('Saldo rekening asal tidak mencukupi.');
      await txn.rawUpdate('UPDATE cash_bank_accounts SET current_balance = current_balance - ? WHERE id = ?', [amount, fromId]);
      await txn.rawUpdate('UPDATE cash_bank_accounts SET current_balance = current_balance + ? WHERE id = ?', [amount, toId]);
      await txn.insert('audit_logs', {
        'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
        'action': 'Transfer internal ${formatRp(amount)}: ${from.first['name']} -> ${to.first['name']} ($note)',
        'module': 'Kas & Bank', 'record_id': null, 'detail': note, 'created_at': _now(),
      });
    });
  }

  // ================= ANGGARAN =================
  Future<List<Budget>> listBudgets(int year) async {
    final d = await db;
    final rows = await d.query('budgets', where: 'year = ?', whereArgs: [year], orderBy: 'unit ASC, category ASC');
    final out = <Budget>[];
    for (final r in rows) {
      final unit = r['unit'] as String;
      final cat = r['category'] as String;
      // Realisasi = total pengeluaran DISETUJUI pada cakupan anggaran.
      // Cakupan 'Semua' (yayasan) mencakup semua unit; selain itu per unit.
      final q = unit == 'Semua'
          ? await d.rawQuery("SELECT COALESCE(SUM(amount),0) AS t FROM transactions WHERE type='pengeluaran' AND status='disetujui' AND strftime('%Y', date)=?", [year.toString()])
          : await d.rawQuery("SELECT COALESCE(SUM(amount),0) AS t FROM transactions WHERE type='pengeluaran' AND status='disetujui' AND unit=? AND strftime('%Y', date)=?", [unit, year.toString()]);
      out.add(Budget(id: r['id'] as String, unit: unit, category: cat, year: (r['year'] as num).toInt(), amount: (r['amount'] as num).toInt(), realized: (q.first['t'] as num).toInt()));
    }
    return out;
  }

  Future<void> addBudget(String unit, String category, int year, int amount, AppUser by) async {
    final d = await db;
    await d.insert('budgets', {'id': _id('bdg'), 'unit': unit, 'category': category, 'year': year, 'amount': amount, 'created_at': _now()});
    await audit(by.id, by.name, 'Buat anggaran $unit/$category $year: ${formatRp(amount)}', 'Anggaran');
  }

  // ================= AUDIT / NOTIFIKASI / LAINNYA =================
  Future<List<AuditLog>> listAuditLogs({int limit = 200}) async {
    final d = await db;
    final rows = await d.query('audit_logs', orderBy: 'created_at DESC', limit: limit);
    return rows.map((r) => AuditLog(id: r['id'] as String, userId: r['user_id'] as String, userName: r['user_name'] as String, action: r['action'] as String, module: r['module'] as String, recordId: r['record_id'] as String?, detail: r['detail'] as String?, createdAt: r['created_at'] as String)).toList();
  }

  Future<List<AppNotification>> listNotifications() async {
    final d = await db;
    final rows = await d.query('notifications', orderBy: 'created_at DESC', limit: 100);
    return rows.map((r) => AppNotification(id: r['id'] as String, userId: r['user_id'] as String, title: r['title'] as String, body: r['body'] as String, txId: r['tx_id'] as String?, isRead: (r['is_read'] as num).toInt(), createdAt: r['created_at'] as String)).toList();
  }

  Future<void> markNotificationsRead() async {
    final d = await db;
    await d.update('notifications', {'is_read': 1});
  }

  Future<List<String>> listUnits() async {
    final d = await db;
    final rows = await d.query('organizational_units', orderBy: 'name ASC');
    return rows.map((r) => r['name'] as String).toList();
  }

  Future<String> orgName() async {
    final d = await db;
    final rows = await d.query('organizations', limit: 1);
    return rows.isEmpty ? 'Yayasan' : rows.first['name'] as String;
  }

  /// Hapus SEMUA data contoh (seed). Data transaksi asli pengguna tidak tersentuh.
  Future<int> clearSeedData(AppUser by) async {
    final d = await db;
    var removed = 0;
    await d.transaction((txn) async {
      removed = await txn.delete('transactions', where: 'is_seed = 1');
      await txn.delete('journal_entries', where: "description LIKE 'Reversal%'");
      await txn.delete('journal_lines', where: "journal_id NOT IN (SELECT id FROM journal_entries)");
      await txn.delete('journal_entries', where: "tx_id NOT IN (SELECT id FROM transactions)");
      // Hitung ulang saldo dari transaksi DISETUJUI yang tersisa (bukan reset 0),
      // supaya transaksi asli pengguna tetap memengaruhi saldo dengan benar.
      await txn.rawUpdate('''UPDATE cash_bank_accounts SET current_balance = opening_balance +
        COALESCE((SELECT SUM(CASE WHEN type='pemasukan' THEN amount ELSE -amount END)
                  FROM transactions WHERE account_id = cash_bank_accounts.id AND status='disetujui'), 0)''');
      await txn.insert('audit_logs', {
        'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
        'action': 'Hapus data contoh ($removed transaksi) — saldo kas/bank dihitung ulang',
        'module': 'Pengaturan', 'record_id': null, 'detail': null, 'created_at': _now(),
      });
    });
    return removed;
  }

  // ================= BACKUP & PULIHKAN (v1.0.1) =================
  // Backup = satu file JSON berisi SEMUA data keuangan (transaksi, jurnal,
  // kas/bank, anggaran, persetujuan, audit log, notifikasi). Dipakai sebelum
  // uninstall/update — karena APK masih signing debug, update TIDAK selalu
  // bisa menimpa versi lama, dan tanpa backup data di HP akan hilang.
  // Akun pengguna (users) SENGAJA tidak ikut dibackup: berisi hash password,
  // dan akun demo sudah ada di instalasi baru (seed).
  static const _backupTables = [
    'organizations', 'organizational_units', 'cash_bank_accounts', 'budgets',
    'transactions', 'journal_entries', 'journal_lines', 'approvals',
    'attachments', 'notifications', 'audit_logs',
  ];

  Future<Map<String, Object?>> exportBackup() async {
    final d = await db;
    final tables = <String, Object?>{};
    for (final t in _backupTables) {
      tables[t] = await d.query(t);
    }
    return {
      'app': 'yayasan-finance',
      'formatVersion': 1,
      'exportedAt': _now(),
      'tables': tables,
    };
  }

  /// Pulihkan dari file backup. MENGGANTI semua data saat ini dengan isi
  /// backup (bukan digabung) — UI wajib meminta konfirmasi dulu.
  /// Mengembalikan jumlah transaksi yang dipulihkan.
  Future<int> importBackup(Map<String, Object?> data, AppUser by) async {
    if (data['app'] != 'yayasan-finance') {
      throw StateError('File ini bukan backup Yayasan Finance.');
    }
    final tables = data['tables'];
    if (tables is! Map) throw StateError('Isi file backup tidak valid (tabel tidak ditemukan).');
    final d = await db;
    var txCount = 0;
    await d.transaction((txn) async {
      // Hapus data lama (anak dulu, baru induk) lalu isi dari backup.
      for (final t in ['journal_lines', 'journal_entries', 'approvals', 'attachments', 'transactions', 'budgets', 'cash_bank_accounts', 'notifications', 'audit_logs', 'organizational_units', 'organizations']) {
        await txn.delete(t);
      }
      const order = ['organizations', 'organizational_units', 'cash_bank_accounts', 'budgets', 'transactions', 'journal_entries', 'journal_lines', 'approvals', 'attachments', 'notifications', 'audit_logs'];
      for (final t in order) {
        final rows = tables[t];
        if (rows is! List) continue;
        for (final row in rows) {
          if (row is! Map) continue;
          await txn.insert(t, Map<String, Object?>.from(row), conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
      txCount = tables['transactions'] is List ? (tables['transactions'] as List).length : 0;
      // Hitung ulang saldo dari saldo awal + transaksi DISETUJUI yang dipulihkan,
      // supaya saldo selalu konsisten dengan transaksi (bukan sekadar angka tersimpan).
      await txn.rawUpdate('''UPDATE cash_bank_accounts SET current_balance = opening_balance +
        COALESCE((SELECT SUM(CASE WHEN type='pemasukan' THEN amount ELSE -amount END)
                  FROM transactions WHERE account_id = cash_bank_accounts.id AND status='disetujui'), 0)''');
      await txn.insert('audit_logs', {
        'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
        'action': 'Pulihkan data dari backup ($txCount transaksi) — data lama diganti',
        'module': 'Pengaturan', 'record_id': null, 'detail': null, 'created_at': _now(),
      });
    });
    return txCount;
  }

  // ================= SEED (data contoh, ditandai is_seed=1) =================
  Future<void> _seed(Database d) async {
    final now = _now();
    await d.insert('organizations', {'id': 'org-1', 'name': 'Yayasan Pendidikan Al-Muttaqin', 'address': 'Jl. Pendidikan No. 1', 'phone': '(021) 555-0100', 'email': 'info@yayasan.or.id', 'npwp': '-', 'period_year': 2025, 'created_at': now});
    const units = ['Pendidikan', 'Pesantren', 'Madrasah', 'Sosial', 'Operasional'];
    for (var i = 0; i < units.length; i++) {
      await d.insert('organizational_units', {'id': 'unit-${i + 1}', 'org_id': 'org-1', 'name': units[i], 'created_at': now});
    }
    // Akun demo (password sementara — ganti setelah login pertama).
    final users = [
      ('u-bendahara', 'Ahmad Fauzi', 'bendahara@yayasan.or.id', 'bendahara123', 'bendahara', null),
      ('u-ketua', 'H. Mahmud Yunus', 'ketua@yayasan.or.id', 'ketua123', 'ketua', null),
      ('u-auditor', 'Siti Rahma', 'auditor@yayasan.or.id', 'auditor123', 'auditor', null),
    ];
    for (final u in users) {
      await d.insert('users', {'id': u.$1, 'name': u.$2, 'email': u.$3, 'password_hash': hashPassword(u.$4, u.$1), 'salt': u.$1, 'role': u.$5, 'unit': u.$6, 'active': 1, 'created_at': now});
    }
    // Rekening kas & bank — saldo awal 0; saldo berjalan berasal dari transaksi disetujui.
    final accounts = [
      ('acc-kas', 'Kas Tunai', 'kas', null), ('acc-bri', 'BRI', 'bank', '•••• 1234'),
      ('acc-bni', 'BNI', 'bank', '•••• 5678'), ('acc-bsi', 'BSI', 'bank', '•••• 9012'),
      ('acc-mandiri', 'Mandiri', 'bank', '•••• 3456'),
    ];
    for (final a in accounts) {
      await d.insert('cash_bank_accounts', {'id': a.$1, 'name': a.$2, 'type': a.$3, 'account_number': a.$4, 'opening_balance': 0, 'current_balance': 0, 'active': 1, 'created_at': now});
    }
    // Chart of Accounts default.
    const coa = [
      ('101', 'Kas Tunai', 'Aset', 'Debit'), ('102', 'Bank BRI', 'Aset', 'Debit'),
      ('103', 'Bank BNI', 'Aset', 'Debit'), ('104', 'Bank BSI', 'Aset', 'Debit'),
      ('105', 'Bank Mandiri', 'Aset', 'Debit'), ('201', 'Utang Usaha', 'Kewajiban', 'Kredit'),
      ('301', 'Aset Neto', 'Aset Neto', 'Kredit'), ('401', 'Pendapatan Donasi', 'Pendapatan', 'Kredit'),
      ('402', 'Pendapatan SPP', 'Pendapatan', 'Kredit'), ('403', 'Pendapatan Lainnya', 'Pendapatan', 'Kredit'),
      ('501', 'Beban Gaji & Honorarium', 'Beban', 'Debit'), ('502', 'Beban Operasional', 'Beban', 'Debit'),
      ('503', 'Beban Listrik & Air', 'Beban', 'Debit'), ('504', 'Beban Pemeliharaan', 'Beban', 'Debit'),
    ];
    for (final c in coa) {
      await d.insert('chart_of_accounts', {'id': 'coa-${c.$1}', 'code': c.$1, 'name': c.$2, 'category': c.$3, 'parent_id': null, 'normal_balance': c.$4, 'active': 1});
    }
    // Anggaran tahunan 2025 (cakupan yayasan).
    await d.insert('budgets', {'id': 'bdg-1', 'unit': 'Semua', 'category': 'Semua Kategori', 'year': 2025, 'amount': 300000000, 'created_at': now});
    // --- Transaksi contoh (is_seed=1) ---
    // Total disetujui: pemasukan Rp 245.750.000, pengeluaran Rp 189.420.000,
    // saldo Rp 56.330.000 — sama dengan angka mockup, dihitung dari data ini.
    var n = 0;
    Future<void> seedTx(String type, String cat, String? party, String unit, int amount, String method, String accId, String accName, String date, String desc, String status) async {
      n++;
      final id = 'seed-tx-$n';
      await d.insert('transactions', {
        'id': id, 'number': 'TRX-2025-${n.toString().padLeft(4, '0')}', 'type': type,
        'category': cat, 'party': party, 'unit': unit, 'amount': amount,
        'payment_method': method, 'account_id': accId, 'account_name': accName,
        'date': date, 'description': desc, 'status': status,
        'created_by': 'u-bendahara', 'created_by_name': 'Ahmad Fauzi',
        'is_seed': 1, 'created_at': now, 'updated_at': now,
      });
      if (status == 'disetujui') {
        final tx = Tx(id: id, number: 'TRX-2025-${n.toString().padLeft(4, '0')}', type: type, category: cat, party: party, unit: unit, amount: amount, paymentMethod: method, accountId: accId, accountName: accName, date: date, description: desc, status: status, createdBy: 'u-bendahara', createdByName: 'Ahmad Fauzi', isSeed: 1);
        final jid = 'seed-jrn-$n';
        await d.insert('journal_entries', {'id': jid, 'tx_id': id, 'number': 'JRN-2025-${n.toString().padLeft(4, '0')}', 'date': date, 'description': '$cat — ${party ?? ''}', 'created_at': now});
        for (final l in journalFor(tx)) {
          await d.insert('journal_lines', {'id': 'seed-jln-$n-${l.debit > 0 ? 'd' : 'k'}', 'journal_id': jid, 'account': l.account, 'debit': l.debit, 'credit': l.credit});
        }
        final delta = tx.isIncome ? amount : -amount;
        await d.rawUpdate('UPDATE cash_bank_accounts SET current_balance = current_balance + ? WHERE id = ?', [delta, accId]);
      }
    }

    // Jan–Mei 2025: pemasukan 47.050.000/bln, pengeluaran 37.494.000/bln.
    // Rekening dipilih supaya tidak ada saldo negatif: BRI 33.500.000,
    // BNI 20.000.000, Kas 2.830.000, BSI 0, Mandiri 0 (total 56.330.000).
    const months = ['01', '02', '03', '04', '05'];
    for (final m in months) {
      await seedTx('pemasukan', 'SPP Santri', 'Santri', 'Pendidikan', 30000000, 'Transfer Bank', 'acc-bri', 'BRI', '2025-$m-10', 'SPP santri bulan $m/2025', 'disetujui');
      await seedTx('pemasukan', 'Donasi Pendidikan', 'Donatur', 'Pendidikan', 12000000, 'Transfer Bank', 'acc-bni', 'BNI', '2025-$m-15', 'Donasi pendidikan', 'disetujui');
      await seedTx('pemasukan', 'Donasi Sosial', 'Donatur', 'Sosial', 5050000, 'Tunai', 'acc-kas', 'Kas Tunai', '2025-$m-20', 'Donasi sosial', 'disetujui');
      await seedTx('pengeluaran', 'Gaji Guru', 'Guru', 'Pendidikan', 25000000, 'Transfer Bank', 'acc-bri', 'BRI', '2025-$m-05', 'Gaji guru bulan $m/2025', 'disetujui');
      await seedTx('pengeluaran', 'Operasional', 'Vendor', 'Operasional', 8000000, 'Transfer Bank', 'acc-bni', 'BNI', '2025-$m-12', 'Biaya operasional', 'disetujui');
      await seedTx('pengeluaran', 'Listrik & Air', 'PLN', 'Operasional', 2494000, 'Tunai', 'acc-kas', 'Kas Tunai', '2025-$m-18', 'Listrik dan air', 'disetujui');
      await seedTx('pengeluaran', 'Pemeliharaan', 'Vendor', 'Pendidikan', 2000000, 'Tunai', 'acc-kas', 'Kas Tunai', '2025-$m-22', 'Pemeliharaan gedung', 'disetujui');
    }
    // Juni 2025 — sesuai mockup.
    await seedTx('pemasukan', 'Donasi Pendidikan', 'Bapak Ahmad', 'Pendidikan', 5000000, 'Transfer Bank', 'acc-bri', 'BRI', '2025-06-14', 'Donasi untuk kegiatan pendidikan', 'disetujui');
    await seedTx('pengeluaran', 'Pembelian ATK', 'Toko ATK', 'Pendidikan', 750000, 'Tunai', 'acc-kas', 'Kas Tunai', '2025-06-13', 'Pembelian ATK', 'disetujui');
    await seedTx('pemasukan', 'SPP Santri', 'Santri', 'Pendidikan', 3500000, 'Transfer Bank', 'acc-bri', 'BRI', '2025-06-12', 'SPP Santri', 'disetujui');
    await seedTx('pengeluaran', 'Listrik & Air', 'PLN', 'Operasional', 1200000, 'Tunai', 'acc-kas', 'Kas Tunai', '2025-06-11', 'Biaya listrik', 'disetujui');
    await seedTx('pemasukan', 'Donasi Sosial', 'Donatur', 'Sosial', 2000000, 'Tunai', 'acc-kas', 'Kas Tunai', '2025-06-10', 'Donasi sosial', 'disetujui');
    // 2 transaksi menunggu persetujuan (badge Persetujuan = 2).
    await seedTx('pemasukan', 'Infaq', 'Jamaah', 'Sosial', 1500000, 'Tunai', 'acc-kas', 'Kas Tunai', '2025-06-15', 'Infaq Jumat', 'diajukan');
    await seedTx('pengeluaran', 'Pembelian Buku', 'Toko Buku', 'Pendidikan', 2300000, 'Transfer Bank', 'acc-bri', 'BRI', '2025-06-15', 'Pembelian buku pelajaran', 'diajukan');
    await d.insert('audit_logs', {'id': 'aud-seed', 'user_id': 'system', 'user_name': 'Sistem', 'action': 'Database dibuat + data contoh dimuat (40 transaksi disetujui, 2 diajukan)', 'module': 'Sistem', 'record_id': null, 'detail': null, 'created_at': now});
  }
}
