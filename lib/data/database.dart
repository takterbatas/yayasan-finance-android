import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../core/theme.dart';
import '../models/models.dart';

/// 10 lembaga/unit Yayasan Darul Fiqhi Abadi (master data, v1.0.7).
/// Dipakai seed master_units + tabel legacy organizational_units.
const List<String> darulFiqhiUnits = [
  'Pondok Pesantren Putra',
  'Pondok Pesantren Putri',
  'Kesslog',
  'Litbang',
  'Kesehatan',
  'Pembangunan',
  'Lazisda',
  'MTs Al-Ihsan',
  'MA Al-Ihsan',
  'MADIN',
];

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
    return openDatabase(path, version: 3, onCreate: (d, v) async {
      await _createV1Tables(d);
      await _createV2Tables(d);
      await _createV3Tables(d);
      await _seed(d);
      await _seedDebts(d);
      await _seedMasterData(d);
    }, onUpgrade: (d, oldV, newV) async {
      // Migrasi AMAN untuk pengguna v1.0.2 (DB versi 1): tabel baru dibuat
      // bila belum ada, data lama (transaksi, saldo) TIDAK disentuh.
      if (oldV < 2) {
        await _createV2Tables(d);
        await _seedDebts(d);
      }
      if (oldV < 3) {
        // v1.0.7: Master Data (kategori, unit) + akun Super Admin.
        await _createV3Tables(d);
        await _seedMasterData(d);
        await _migrateOrgToDarulFiqhi(d);
      }
    });
  }

  Future<void> _createV1Tables(DatabaseExecutor d) async {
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
  }

  /// Tabel Phase 5 (v1.0.3, DB versi 2): piutang, utang, pembayaran, rekonsiliasi.
  /// CREATE TABLE IF NOT EXISTS supaya onUpgrade aman dijalankan ulang.
  Future<void> _createV2Tables(DatabaseExecutor d) async {
    await d.execute('''CREATE TABLE IF NOT EXISTS receivables(
      id TEXT PRIMARY KEY, party TEXT NOT NULL, category TEXT NOT NULL,
      unit TEXT NOT NULL, total_amount INTEGER NOT NULL,
      paid_amount INTEGER NOT NULL DEFAULT 0, due_date TEXT NOT NULL,
      date TEXT NOT NULL, description TEXT, is_seed INTEGER NOT NULL DEFAULT 0,
      created_by TEXT NOT NULL, created_by_name TEXT NOT NULL,
      created_at TEXT NOT NULL)''');
    await d.execute('''CREATE TABLE IF NOT EXISTS receivable_payments(
      id TEXT PRIMARY KEY, receivable_id TEXT NOT NULL, amount INTEGER NOT NULL,
      date TEXT NOT NULL, payment_method TEXT NOT NULL,
      account_id TEXT NOT NULL, account_name TEXT NOT NULL,
      tx_id TEXT, status TEXT NOT NULL DEFAULT 'diajukan',
      created_by TEXT NOT NULL, created_by_name TEXT NOT NULL,
      created_at TEXT NOT NULL)''');
    await d.execute('''CREATE TABLE IF NOT EXISTS payables(
      id TEXT PRIMARY KEY, party TEXT NOT NULL, category TEXT NOT NULL,
      unit TEXT NOT NULL, total_amount INTEGER NOT NULL,
      paid_amount INTEGER NOT NULL DEFAULT 0, due_date TEXT NOT NULL,
      date TEXT NOT NULL, description TEXT, is_seed INTEGER NOT NULL DEFAULT 0,
      created_by TEXT NOT NULL, created_by_name TEXT NOT NULL,
      created_at TEXT NOT NULL)''');
    await d.execute('''CREATE TABLE IF NOT EXISTS payable_payments(
      id TEXT PRIMARY KEY, payable_id TEXT NOT NULL, amount INTEGER NOT NULL,
      date TEXT NOT NULL, payment_method TEXT NOT NULL,
      account_id TEXT NOT NULL, account_name TEXT NOT NULL,
      tx_id TEXT, status TEXT NOT NULL DEFAULT 'diajukan',
      created_by TEXT NOT NULL, created_by_name TEXT NOT NULL,
      created_at TEXT NOT NULL)''');
    await d.execute('''CREATE TABLE IF NOT EXISTS reconciliations(
      id TEXT PRIMARY KEY, account_id TEXT NOT NULL, account_name TEXT NOT NULL,
      app_balance INTEGER NOT NULL, actual_balance INTEGER NOT NULL,
      difference INTEGER NOT NULL, date TEXT NOT NULL, note TEXT,
      created_by TEXT NOT NULL, created_by_name TEXT NOT NULL,
      created_at TEXT NOT NULL)''');
    await d.execute('CREATE INDEX IF NOT EXISTS idx_rcv_due ON receivables(due_date)');
    await d.execute('CREATE INDEX IF NOT EXISTS idx_pay_due ON payables(due_date)');
    await d.execute('CREATE INDEX IF NOT EXISTS idx_rec_acc ON reconciliations(account_id)');
  }

  /// Tabel v1.0.7 (DB versi 3): Master Data (kategori, unit).
  /// CREATE TABLE IF NOT EXISTS supaya onUpgrade aman dijalankan ulang.
  /// CATATAN: Syahriyah TIDAK ada di aplikasi ini (ditangani aplikasi lain,
  /// koreksi user 2026-12-08) — tidak ada tabel/aturan Syahriyah.
  Future<void> _createV3Tables(DatabaseExecutor d) async {
    await d.execute('''CREATE TABLE IF NOT EXISTS master_categories(
      id TEXT PRIMARY KEY, type TEXT NOT NULL, name TEXT NOT NULL,
      active INTEGER NOT NULL DEFAULT 1, sort_order INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL, UNIQUE(type, name))''');
    await d.execute('''CREATE TABLE IF NOT EXISTS master_units(
      id TEXT PRIMARY KEY, name TEXT NOT NULL UNIQUE,
      active INTEGER NOT NULL DEFAULT 1, sort_order INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL)''');
  }

  /// Seed Master Data (hanya bila tabel masih kosong — aman untuk onUpgrade).
  /// Kategori dari daftar hardcode lama; unit = 10 lembaga Darul Fiqhi Abadi.
  /// Juga menambah akun demo Super Admin (sebelumnya tidak ada yang bisa
  /// login sebagai Super Admin, padahal hanya peran itu yang bisa kelola
  /// pengguna & Master Data).
  Future<void> _seedMasterData(DatabaseExecutor d) async {
    final now = _now();
    final catCount = await d.rawQuery('SELECT COUNT(*) AS c FROM master_categories');
    if ((catCount.first['c'] as num).toInt() == 0) {
      // Kategori agregat: Bendahara input JUMLAH AGREGAT (mis. terima
      // Rp 5.000.000 selama beberapa hari ditulis 5 juta dalam satu transaksi).
      // 'Syahriyah' / 'Pembayaran Santri' menampung setoran lump-sum dari
      // aplikasi Syahriyah lain — TANPA rincian per santri di aplikasi ini.
      const income = ['Donasi', 'Donasi Pendidikan', 'Donasi Sosial', 'Infaq', 'Shadaqah', 'Zakat', 'SPP Santri', 'Syahriyah', 'Pembayaran Santri', 'Biaya Pendidikan', 'Pendapatan Usaha', 'Bantuan Lembaga', 'Pendapatan Lainnya'];
      const expense = ['Gaji Guru', 'Honorarium', 'Operasional', 'Pembelian ATK', 'Pembelian Buku', 'Listrik & Air', 'Pemeliharaan', 'Kegiatan Pendidikan', 'Transportasi', 'Kegiatan Sosial', 'Pengadaan', 'Beban Lainnya'];
      var i = 0;
      for (final c in income) {
        i++;
        await d.insert('master_categories', {'id': 'cat-in-$i', 'type': 'pemasukan', 'name': c, 'active': 1, 'sort_order': i, 'created_at': now});
      }
      i = 0;
      for (final c in expense) {
        i++;
        await d.insert('master_categories', {'id': 'cat-ex-$i', 'type': 'pengeluaran', 'name': c, 'active': 1, 'sort_order': i, 'created_at': now});
      }
    }
    final unitCount = await d.rawQuery('SELECT COUNT(*) AS c FROM master_units');
    if ((unitCount.first['c'] as num).toInt() == 0) {
      for (var i = 0; i < darulFiqhiUnits.length; i++) {
        await d.insert('master_units', {'id': 'mu-${i + 1}', 'name': darulFiqhiUnits[i], 'active': 1, 'sort_order': i + 1, 'created_at': now});
      }
    }
    // Akun demo Super Admin (baru di v1.0.7).
    await d.insert('users',
        {'id': 'u-admin', 'name': 'Administrator', 'email': 'admin@yayasan.or.id',
         'password_hash': hashPassword('admin123', 'u-admin'), 'salt': 'u-admin',
         'role': 'super_admin', 'unit': null, 'active': 1, 'created_at': now},
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  /// Migrasi nama yayasan contoh → Yayasan Darul Fiqhi Abadi (upgrade dari
  /// DB lama). Alamat & telepon resmi dari user (2026-12-08); bisa diubah
  /// admin di Pengaturan → Profil Yayasan.
  Future<void> _migrateOrgToDarulFiqhi(DatabaseExecutor d) async {
    await d.update('organizations',
        {'name': 'Yayasan Darul Fiqhi Abadi',
         'address': 'Dusun Ngepung, Desa Rejosari, Kecamatan Deket, Kabupaten Lamongan, Kode Pos 62991',
         'phone': '(0322) 317328', 'email': '', 'npwp': ''},
        where: "id = 'org-1'");
    // Unit lama (contoh) diganti 10 lembaga Darul Fiqhi di tabel legacy juga,
    // supaya konsisten dengan master_units. Transaksi lama KEBAL: unit
    // tersimpan sebagai teks di tiap transaksi, tidak ikut berubah.
    await d.delete('organizational_units');
    final now = _now();
    for (var i = 0; i < darulFiqhiUnits.length; i++) {
      await d.insert('organizational_units', {'id': 'unit-${i + 1}', 'org_id': 'org-1', 'name': darulFiqhiUnits[i], 'created_at': now});
    }
  }

  /// Seed piutang/utang contoh (hanya bila tabel masih kosong — aman untuk
  /// onUpgrade: pengguna lama tidak mendapat duplikat).
  /// PENTING: piutang/utang BUKAN kas — total Dashboard tidak berubah.
  /// Pembayaran seed adalah catatan historis (tanpa transaksi kas terkait),
  /// supaya saldo kas tetap sama dengan sebelum v1.0.3.
  Future<void> _seedDebts(DatabaseExecutor d) async {
    final count = await d.rawQuery('SELECT COUNT(*) AS c FROM receivables');
    if ((count.first['c'] as num).toInt() > 0) return;
    final now = _now();
    const by = 'u-bendahara';
    const byName = 'Ahmad Fauzi';
    Future<void> rcv(String id, String party, String cat, String unit, int total, int paid, String due, String date, String desc) async {
      await d.insert('receivables', {'id': id, 'party': party, 'category': cat, 'unit': unit, 'total_amount': total, 'paid_amount': paid, 'due_date': due, 'date': date, 'description': desc, 'is_seed': 1, 'created_by': by, 'created_by_name': byName, 'created_at': now});
    }
    Future<void> rcvPay(String id, String rcvId, int amount, String date, String method, String accId, String accName) async {
      await d.insert('receivable_payments', {'id': id, 'receivable_id': rcvId, 'amount': amount, 'date': date, 'payment_method': method, 'account_id': accId, 'account_name': accName, 'tx_id': null, 'status': 'disetujui', 'created_by': by, 'created_by_name': byName, 'created_at': now});
    }
    Future<void> pay(String id, String party, String cat, String unit, int total, int paid, String due, String date, String desc) async {
      await d.insert('payables', {'id': id, 'party': party, 'category': cat, 'unit': unit, 'total_amount': total, 'paid_amount': paid, 'due_date': due, 'date': date, 'description': desc, 'is_seed': 1, 'created_by': by, 'created_by_name': byName, 'created_at': now});
    }
    Future<void> payPay(String id, String payId, int amount, String date, String method, String accId, String accName) async {
      await d.insert('payable_payments', {'id': id, 'payable_id': payId, 'amount': amount, 'date': date, 'payment_method': method, 'account_id': accId, 'account_name': accName, 'tx_id': null, 'status': 'disetujui', 'created_by': by, 'created_by_name': byName, 'created_at': now});
    }
    await rcv('seed-rcv-1', 'Santri Kelas 7A', 'SPP', 'Pendidikan', 2000000, 500000, '2026-12-12', '2026-12-01', 'SPP Desember 2026 (sisa setelah angsuran pertama)');
    await rcvPay('seed-rcv-pay-1', 'seed-rcv-1', 500000, '2026-12-05', 'Transfer Bank', 'acc-bri', 'BRI');
    await rcv('seed-rcv-2', 'H. Budi Santoso', 'Donasi dijanjikan', 'Sosial', 5000000, 0, '2026-12-20', '2026-12-03', 'Janji donasi pembangunan');
    await rcv('seed-rcv-3', 'Jamaah Masjid', 'Infaq', 'Sosial', 1000000, 1000000, '2026-12-05', '2026-12-01', 'Infaq Jumat — lunas');
    await rcvPay('seed-rcv-pay-2', 'seed-rcv-3', 1000000, '2026-12-05', 'Tunai', 'acc-kas', 'Kas Tunai');
    await pay('seed-pay-1', 'PLN', 'Listrik & Air', 'Operasional', 1200000, 0, '2026-12-12', '2026-12-08', 'Tagihan listrik Desember 2026');
    await pay('seed-pay-2', 'Toko ATK', 'Pengadaan', 'Pendidikan', 750000, 250000, '2026-12-20', '2026-12-02', 'Pembelian ATK (DP Rp 250.000)');
    await payPay('seed-pay-pay-1', 'seed-pay-2', 250000, '2026-12-02', 'Tunai', 'acc-kas', 'Kas Tunai');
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
  // Pindah Saldo antar unit DIKECUALIKAN dari total pemasukan/pengeluaran
  // (v1.0.9): itu bukan uang masuk/keluar yayasan, hanya pindah antar unit —
  // kalau dihitung, total pemasukan & pengeluaran membengkak padahal saldo
  // global tidak berubah. Saldo per unit TETAP menghitungnya (lihat
  // unitBalances): kaki keluar mengurangi unit asal, kaki masuk menambah
  // unit tujuan.
  Future<({int income, int expense, int balance, int pending})> summary() async {
    final d = await db;
    Future<int> sum(String type) async {
      final r = await d.rawQuery(
          "SELECT COALESCE(SUM(amount),0) AS t FROM transactions WHERE type=? AND status='disetujui' "
          "AND category NOT IN ('Pindah Saldo', 'Reversal Pindah Saldo')", [type]);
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
      "FROM transactions WHERE status='disetujui' AND strftime('%Y', date)=? "
      "AND category NOT IN ('Pindah Saldo', 'Reversal Pindah Saldo') GROUP BY m, type",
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

  /// Saldo unit = pemasukan − pengeluaran DISETUJUI untuk unit itu (v1.0.9).
  /// Dipakai validasi (pengeluaran tidak boleh melebihi saldo unit) dan
  /// tampilan sisa saldo di form. Bila [exec] diisi, query berjalan di DALAM
  /// transaksi DB itu (dipakai saat persetujuan, supaya cek & posting atomik).
  /// Kaki Pindah Saldo ikut dihitung (keluar mengurangi asal, masuk menambah
  /// tujuan), begitu pula reversal — jadi saldo unit selalu konsisten dengan
  /// transaksi yang sudah disetujui.
  Future<int> _unitBalance(DatabaseExecutor exec, String unit) async {
    final r = await exec.rawQuery(
      "SELECT COALESCE(SUM(CASE WHEN type='pemasukan' THEN amount ELSE -amount END),0) AS t "
      "FROM transactions WHERE status='disetujui' AND unit=?", [unit]);
    return (r.first['t'] as num).toInt();
  }

  /// Saldo unit saat ini (dari transaksi yang sudah disetujui).
  Future<int> unitBalance(String unit) async => _unitBalance(await db, unit);

  /// Rekening default untuk transaksi baru (v1.0.9): Bendahara TIDAK lagi
  /// ditanya rekening di form — semua transaksi baru memakai rekening ini di
  /// belakang layar. Diutamakan 'Kas Tunai' (tipe kas); bila tidak ada,
  /// rekening aktif pertama menurut nama. Rekening tetap ada sebagai data
  /// (jurnal, saldo, Rekonsiliasi) — hanya tidak ditanyakan saat input.
  Future<({String id, String name})> defaultAccount() async {
    final d = await db;
    var rows = await d.query('cash_bank_accounts',
        where: "active = 1 AND type = 'kas'", orderBy: 'name ASC', limit: 1);
    rows = rows.isEmpty
        ? await d.query('cash_bank_accounts', where: 'active = 1', orderBy: 'name ASC', limit: 1)
        : rows;
    if (rows.isEmpty) throw StateError('Tidak ada rekening kas/bank aktif — hubungi admin (Master Data → Rekening).');
    return (id: rows.first['id'] as String, name: rows.first['name'] as String);
  }

  /// Saldo per unit untuk Dashboard & Laporan (v1.0.9).
  /// - [units]: saldo semua unit aktif dari Master Data (termasuk yang 0),
  ///   plus unit lain yang muncul di transaksi (nama unit lama pada data
  ///   contoh) supaya totalnya = saldo global.
  /// - [total]: jumlah saldo semua unit (= pemasukan − pengeluaran disetujui).
  /// - [opening]: total saldo awal rekening aktif.
  /// - [global]: total + opening — SAMA dengan saldo kas/bank di `summary()`
  ///   (identitas: saldo rekening = saldo awal + arus transaksi disetujui).
  Future<({
    List<UnitBalance> units, int total, int opening, int global,
  })> unitBalances() async {
    final d = await db;
    final units = await listUnits();
    final rows = await d.rawQuery(
      "SELECT unit, type, COALESCE(SUM(amount),0) AS t FROM transactions "
      "WHERE status='disetujui' GROUP BY unit, type");
    final balances = unitBalancesFromRows(
      rows.map((r) => (unit: r['unit'] as String, type: r['type'] as String, amount: (r['t'] as num).toInt())).toList(),
      units);
    final total = balances.fold<int>(0, (a, b) => a + b.balance);
    final open = await d.rawQuery('SELECT COALESCE(SUM(opening_balance),0) AS t FROM cash_bank_accounts WHERE active=1');
    final opening = (open.first['t'] as num).toInt();
    return (units: balances, total: total, opening: opening, global: total + opening);
  }

  Future<String> insertTx(Tx tx, AppUser by) async {
    final d = await db;
    // Disiplin anggaran (v1.0.9): pengeluaran TIDAK BOLEH melebihi saldo unit
    // — berlaku untuk SEMUA peran, tanpa pengecualian. Cek memakai saldo
    // unit dari transaksi yang sudah disetujui.
    if (tx.type == 'pengeluaran') {
      final bal = await _unitBalance(d, tx.unit);
      if (tx.amount > bal) {
        throw StateError('Saldo unit ${tx.unit} tidak mencukupi: tersedia ${formatRp(bal)}, dibutuhkan ${formatRp(tx.amount)}. Catat pemasukan untuk unit ini dulu, atau kurangi jumlahnya.');
      }
    }
    // Rekening default bila pemanggil tidak mengisi (form v1.0.9 tidak lagi
    // menanyakan rekening) — jurnal & saldo tetap berjalan seperti biasa.
    final acc = tx.accountId.isEmpty ? await defaultAccount() : (id: tx.accountId, name: tx.accountName);
    final id = _id('trx');
    final number = await nextTxNumber();
    await d.insert('transactions', {
      'id': id, 'number': number, 'type': tx.type, 'category': tx.category,
      'party': tx.party, 'unit': tx.unit, 'amount': tx.amount,
      'payment_method': tx.paymentMethod, 'account_id': acc.id,
      'account_name': acc.name, 'date': tx.date, 'description': tx.description,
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
    // Kaki Pindah Saldo TIDAK boleh diubah sendirian (akan merusak pasangan)
    // — ubah lewat updateTransfer (kedua kaki sekaligus).
    if (cur.category == 'Pindah Saldo') {
      throw StateError('Pindah saldo harus diubah lewat form Pindah Saldo (kedua kaki sekaligus).');
    }
    if (tx.type == 'pengeluaran') {
      final bal = await _unitBalance(d, tx.unit);
      if (tx.amount > bal) {
        throw StateError('Saldo unit ${tx.unit} tidak mencukupi: tersedia ${formatRp(bal)}, dibutuhkan ${formatRp(tx.amount)}. Catat pemasukan untuk unit ini dulu, atau kurangi jumlahnya.');
      }
    }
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
    // Kaki Pindah Saldo dihapus BERPASANGAN (v1.0.9): menghapus satu kaki
    // tanpa pasangannya akan merusak transfer — hapus keduanya sekaligus.
    final code = transferPairCodeOf(cur.description);
    if (cur.category == 'Pindah Saldo' && code != null) {
      final sib = await d.query('transactions',
          where: "category = 'Pindah Saldo' AND description LIKE ? AND id != ?",
          whereArgs: ['%[$code]%', id]);
      for (final s in sib) {
        final st = s['status'] as String;
        if (st != 'draft') throw StateError('Pasangan pindah saldo sudah tidak berstatus Draft — tidak bisa dihapus.');
      }
      for (final s in sib) {
        await d.delete('transactions', where: 'id = ?', whereArgs: [s['id']]);
      }
      await audit(by.id, by.name, 'Hapus draft pindah saldo $code (${cur.number} + pasangan)', 'Transaksi', recordId: id);
    }
    await d.delete('transactions', where: 'id = ?', whereArgs: [id]);
    await audit(by.id, by.name, 'Hapus draft ${cur.number}', 'Transaksi', recordId: id);
  }

  /// Deskripsi kaki transfer: kode pasangan di depan (untuk penautan),
  /// lalu unit asal → tujuan, lalu keterangan bebas pengguna.
  String _transferDescription(String pairCode, String from, String to, String? note) {
    final base = '[$pairCode] Pindah saldo: $from → $to';
    final n = (note ?? '').trim();
    return n.isEmpty ? base : '$base — $n';
  }

  /// Pindah Saldo antar UNIT (v1.0.9) — menggantikan makna lama "pindah
  /// antar rekening" (yang tetap ada sebagai Transfer Internal di layar
  /// Kas & Bank, untuk admin).
  ///
  /// Dipilih 2 transaksi BERPASANGAN (bukan 1 transaksi dengan kolom unit
  /// asal/tujuan) karena: (1) TANPA mengubah skema database — Tx hanya
  /// punya satu kolom `unit`; (2) jurnal yang sudah ada langsung konsisten
  /// — tiap kaki memposting jurnalnya sendiri lewat `journalFor` (keluar:
  /// Beban Pindah Saldo / Kas; masuk: Kas / Pendapatan Pindah Saldo),
  /// keduanya seimbang; (3) alur persetujuan yang sama berlaku untuk kedua
  /// kaki secara atomik (lihat changeStatus). Konsekuensi yang disadari:
  /// kedua kaki DIKECUALIKAN dari total pemasukan/pengeluaran, grafik,
  /// kesimpulan per kategori, dan arus kas (bukan uang masuk/keluar
  /// yayasan), tapi TETAP dihitung di saldo per unit dan rincian.
  /// Saldo global TIDAK berubah (bersih nol); kedua kaki memakai rekening
  /// default yang sama (Kas Tunai) supaya saldo rekening ikut bersih nol.
  /// Mengembalikan kode pasangan + id kedua kaki.
  Future<({String pairCode, String outId, String inId})> transferBetweenUnits({
    required String fromUnit,
    required String toUnit,
    required int amount,
    required String date,
    String? note,
    String? attachmentPath,
    String? attachmentName,
    required AppUser by,
    required bool submit,
  }) async {
    final from = fromUnit.trim();
    final to = toUnit.trim();
    if (from.isEmpty || to.isEmpty) throw StateError('Unit asal dan unit tujuan wajib diisi.');
    if (from == to) throw StateError('Unit asal dan unit tujuan tidak boleh sama.');
    if (amount <= 0) throw StateError('Jumlah pindah saldo harus lebih dari Rp 0.');
    final d = await db;
    final bal = await _unitBalance(d, from);
    if (amount > bal) {
      throw StateError('Saldo unit $from tidak mencukupi: tersedia ${formatRp(bal)}, dibutuhkan ${formatRp(amount)}. Catat pemasukan untuk unit ini dulu, atau kurangi jumlahnya.');
    }
    final acc = await defaultAccount();
    final outId = _id('trx');
    final inId = _id('trx');
    var pairCode = '';
    await d.transaction((txn) async {
      final outNumber = await _nextTxNumberTxn(txn);
      pairCode = transferPairCode(outNumber);
      final desc = _transferDescription(pairCode, from, to, note);
      final now = _now();
      await txn.insert('transactions', {
        'id': outId, 'number': outNumber, 'type': 'pengeluaran', 'category': 'Pindah Saldo',
        'party': null, 'unit': from, 'amount': amount,
        'payment_method': 'Tunai', 'account_id': acc.id, 'account_name': acc.name,
        'date': date, 'description': desc,
        'attachment_path': attachmentPath, 'attachment_name': attachmentName,
        'status': 'draft', 'created_by': by.id, 'created_by_name': by.name,
        'is_seed': 0, 'created_at': now, 'updated_at': now,
      });
      final inNumber = await _nextTxNumberTxn(txn);
      await txn.insert('transactions', {
        'id': inId, 'number': inNumber, 'type': 'pemasukan', 'category': 'Pindah Saldo',
        'party': null, 'unit': to, 'amount': amount,
        'payment_method': 'Tunai', 'account_id': acc.id, 'account_name': acc.name,
        'date': date, 'description': desc,
        'attachment_path': attachmentPath, 'attachment_name': attachmentName,
        'status': 'draft', 'created_by': by.id, 'created_by_name': by.name,
        'is_seed': 0, 'created_at': now, 'updated_at': now,
      });
      await txn.insert('audit_logs', {
        'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
        'action': 'Buat pindah saldo $pairCode: $from → $to ${formatRp(amount)}',
        'module': 'Transaksi', 'record_id': outId, 'detail': note, 'created_at': now,
      });
    });
    // Ajukan langsung bila diminta — changeStatus menerapkan ke PASANGAN
    // secara atomik (kedua kaki jadi 'diajukan' bersamaan).
    if (submit) await changeStatus(outId, 'diajukan', by);
    return (pairCode: pairCode, outId: outId, inId: inId);
  }

  /// Ubah draft pindah saldo (kedua kaki sekaligus, atomik). Hanya bila
  /// kedua kaki masih berstatus Draft.
  Future<void> updateTransfer(String pairCode, {required int amount, required String date, String? note, required AppUser by}) async {
    final d = await db;
    final rows = await d.query('transactions',
        where: "category = 'Pindah Saldo' AND description LIKE ?", whereArgs: ['%[$pairCode]%']);
    if (rows.length != 2) throw StateError('Pasangan pindah saldo $pairCode tidak lengkap (ditemukan ${rows.length} kaki).');
    for (final r in rows) {
      if ((r['status'] as String) != 'draft') throw StateError('Hanya pindah saldo berstatus Draft yang bisa diubah.');
    }
    final out = rows.firstWhere((r) => (r['type'] as String) == 'pengeluaran');
    final units = transferPairUnitsOf(out['description'] as String?);
    if (units == null) throw StateError('Deskripsi pindah saldo tidak dikenali.');
    if (amount <= 0) throw StateError('Jumlah pindah saldo harus lebih dari Rp 0.');
    final bal = await _unitBalance(d, units.from);
    if (amount > bal) {
      throw StateError('Saldo unit ${units.from} tidak mencukupi: tersedia ${formatRp(bal)}, dibutuhkan ${formatRp(amount)}. Catat pemasukan untuk unit ini dulu, atau kurangi jumlahnya.');
    }
    final desc = _transferDescription(pairCode, units.from, units.to, note);
    await d.transaction((txn) async {
      for (final r in rows) {
        await txn.update('transactions',
            {'amount': amount, 'date': date, 'description': desc, 'updated_at': _now()},
            where: 'id = ?', whereArgs: [r['id']]);
      }
      await txn.insert('audit_logs', {
        'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
        'action': 'Ubah draft pindah saldo $pairCode: ${units.from} → ${units.to} ${formatRp(amount)}',
        'module': 'Transaksi', 'record_id': out['id'] as String, 'detail': note, 'created_at': _now(),
      });
    });
  }

  /// Ubah status dengan aturan transisi + pemisahan tugas + posting jurnal.
  /// Semua perubahan saldo & jurnal berjalan dalam SATU transaksi DB (atomik).
  /// Pindah Saldo antar unit (v1.0.9): kedua kaki transfer SELALU berubah
  /// status BERSAMA-SAMA (atomik) — menyetujui/menolak satu kaki tanpa
  /// pasangannya akan membuat uang "hilang" di tengah jalan (keluar sudah
  /// disetujui tapi masuk belum). Karena itu perubahan status diterapkan ke
  /// pasangan lewat `_applyStatus` yang sama, di transaksi DB yang sama.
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
    // Pasangan kaki transfer (bila ini kaki Pindah Saldo).
    Tx? sibling;
    final pairCode = transferPairCodeOf(tx.description);
    if (tx.category == 'Pindah Saldo' && pairCode != null) {
      final rows = await d.query('transactions',
          where: "category = 'Pindah Saldo' AND description LIKE ? AND id != ?",
          whereArgs: ['%[$pairCode]%', txId]);
      if (rows.isNotEmpty) sibling = _txFromRow(rows.first);
    }
    if (sibling != null && !canTransition(sibling.status, to)) {
      throw StateError('Pasangan pindah saldo berstatus ${sibling.status} — tidak bisa diubah ke $to bersamaan.');
    }
    await d.transaction((txn) async {
      await _applyStatus(txn, tx, to, by, note: note);
      if (sibling != null) await _applyStatus(txn, sibling, to, by, note: note);
    });
    if (sibling != null) {
      final units = transferPairUnitsOf(tx.description);
      final label = units != null ? '${units.from} → ${units.to}' : pairCode!;
      if (to == 'diajukan') await notify('Pengajuan pindah saldo: $label', '${tx.createdByName} mengajukan pindah saldo ${formatRp(tx.amount)} ($label).', txId: txId);
      if (to == 'disetujui') await notify('Pindah saldo disetujui: $label', '${by.name} menyetujui pindah saldo ${formatRp(tx.amount)} ($label).');
      if (to == 'ditolak') await notify('Pindah saldo ditolak: $label', '${by.name} menolak pindah saldo ${formatRp(tx.amount)} ($label).${note != null ? ' Alasan: $note' : ''}');
      return;
    }
    if (to == 'diajukan') await notify('Pengajuan baru: ${tx.number}', '${tx.createdByName} mengajukan ${tx.type} ${formatRp(tx.amount)} (${tx.category}).', txId: txId);
    if (to == 'disetujui') await notify('Disetujui: ${tx.number}', '${by.name} menyetujui ${tx.type} ${formatRp(tx.amount)}.', txId: txId);
    if (to == 'ditolak') await notify('Ditolak: ${tx.number}', '${by.name} menolak ${tx.type} ${formatRp(tx.amount)}.${note != null ? ' Alasan: $note' : ''}', txId: txId);
  }

  /// Terapkan SATU perubahan status di DALAM transaksi DB [txn] (dipanggil
  /// changeStatus; untuk kaki transfer dipanggil dua kali: transaksi + pasangan).
  Future<void> _applyStatus(Transaction txn, Tx tx, String to, AppUser by, {String? note}) async {
    await txn.update('transactions', {'status': to, 'updated_at': _now()}, where: 'id = ?', whereArgs: [tx.id]);
    await txn.insert('approvals', {
      'id': _id('apr'), 'tx_id': tx.id, 'tx_number': tx.number,
      'approver_id': by.id, 'approver_name': by.name,
      'decision': to == 'disetujui' ? 'disetujui' : (to == 'ditolak' ? 'ditolak' : to),
      'note': note, 'prev_status': tx.status, 'new_status': to, 'created_at': _now(),
    });
    if (to == 'disetujui') {
      // Disiplin anggaran (v1.0.9): saat MENYETUJUI pengeluaran, cek ULANG
      // saldo unit — saldo bisa berubah sejak draft dibuat (transaksi lain
      // disetujui duluan). Cek di dalam transaksi DB yang sama supaya
      // cek & posting tidak terpisah. Berlaku untuk SEMUA peran.
      if (tx.type == 'pengeluaran') {
        final bal = await _unitBalance(txn, tx.unit);
        if (tx.amount > bal) {
          throw StateError('Saldo unit ${tx.unit} tidak mencukupi: tersedia ${formatRp(bal)}, dibutuhkan ${formatRp(tx.amount)}. Persetujuan dibatalkan.');
        }
      }
      // Jurnal double-entry seimbang + update saldo kas/bank — atomik.
      final lines = journalFor(tx);
      if (!isJournalBalanced(lines.map((l) => (debit: l.debit, credit: l.credit)).toList())) {
        throw StateError('Jurnal tidak seimbang — posting dibatalkan.');
      }
      final jid = _id('jrn');
      await txn.insert('journal_entries', {
        'id': jid, 'tx_id': tx.id, 'number': 'JRN-${tx.number.substring(4)}',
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
    // v1.0.3 — transaksi ini mungkin pembayaran piutang/utang (tertaut lewat
    // tx_id di tabel pembayaran). Sisa piutang/utang berkurang saat pembayaran
    // DICATAT (bukan saat disetujui), supaya bendahara langsung melihat sisa
    // terbaru — tapi kas baru bergerak saat disetujui (blok di atas).
    // Karena itu: bila Ketua MENOLAK, sisa harus dikembalikan; bila
    // transaksi ditolak lalu diajukan ulang, sisa diterapkan kembali.
    await _syncPaymentLink(txn, tx.id, tx.amount, to);
    await txn.insert('audit_logs', {
      'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
      'action': 'Status ${tx.number}: ${tx.status} -> $to${note != null ? ' ($note)' : ''}',
      'module': 'Persetujuan', 'record_id': tx.id, 'detail': null, 'created_at': _now(),
    });
  }

  // ================= PIUTANG & UTANG (v1.0.3, Phase 5) =================
  // Aturan: piutang/utang yang BELUM dibayar TIDAK dihitung sebagai kas.
  // Pembayaran dicatat sebagai transaksi Diajukan (menunggu Ketua); kas baru
  // bergerak saat disetujui. Sisa berkurang saat pembayaran DICATAT, dan
  // dikembalikan bila Ketua menolak (lihat _syncPaymentLink).

  Future<String> _nextTxNumberTxn(Transaction txn) async {
    final y = DateTime.now().year;
    final r = await txn.rawQuery('SELECT COUNT(*) AS c FROM transactions WHERE number LIKE ?', ['TRX-$y-%']);
    final n = (r.first['c'] as num).toInt() + 1;
    return 'TRX-$y-${n.toString().padLeft(4, '0')}';
  }

  /// Sinkronkan pembayaran tertaut saat status transaksi berubah.
  /// Dipanggil di DALAM transaksi DB (changeStatus / reverseTx).
  Future<void> _syncPaymentLink(Transaction txn, String txId, int amount, String to) async {
    final rp = await txn.query('receivable_payments', where: 'tx_id = ?', whereArgs: [txId]);
    if (rp.isNotEmpty) {
      final p = rp.first;
      final rid = p['receivable_id'] as String;
      final cur = p['status'] as String;
      if (to == 'disetujui') {
        await txn.update('receivable_payments', {'status': 'disetujui'}, where: 'id = ?', whereArgs: [p['id']]);
      } else if (to == 'ditolak' || to == 'dibatalkan') {
        if (cur != 'ditolak' && cur != 'dibatalkan') {
          await txn.rawUpdate('UPDATE receivables SET paid_amount = paid_amount - ? WHERE id = ?', [amount, rid]);
        }
        await txn.update('receivable_payments', {'status': to}, where: 'id = ?', whereArgs: [p['id']]);
      } else if (to == 'diajukan' && cur == 'ditolak') {
        await txn.rawUpdate('UPDATE receivables SET paid_amount = paid_amount + ? WHERE id = ?', [amount, rid]);
        await txn.update('receivable_payments', {'status': 'diajukan'}, where: 'id = ?', whereArgs: [p['id']]);
      }
      return;
    }
    final pp = await txn.query('payable_payments', where: 'tx_id = ?', whereArgs: [txId]);
    if (pp.isNotEmpty) {
      final p = pp.first;
      final pid = p['payable_id'] as String;
      final cur = p['status'] as String;
      if (to == 'disetujui') {
        await txn.update('payable_payments', {'status': 'disetujui'}, where: 'id = ?', whereArgs: [p['id']]);
      } else if (to == 'ditolak' || to == 'dibatalkan') {
        if (cur != 'ditolak' && cur != 'dibatalkan') {
          await txn.rawUpdate('UPDATE payables SET paid_amount = paid_amount - ? WHERE id = ?', [amount, pid]);
        }
        await txn.update('payable_payments', {'status': to}, where: 'id = ?', whereArgs: [p['id']]);
      } else if (to == 'diajukan' && cur == 'ditolak') {
        await txn.rawUpdate('UPDATE payables SET paid_amount = paid_amount + ? WHERE id = ?', [amount, pid]);
        await txn.update('payable_payments', {'status': 'diajukan'}, where: 'id = ?', whereArgs: [p['id']]);
      }
    }
  }

  Receivable _rcvFromRow(Map<String, Object?> r) => Receivable(
        id: r['id'] as String, party: r['party'] as String, category: r['category'] as String,
        unit: r['unit'] as String, totalAmount: (r['total_amount'] as num).toInt(),
        paidAmount: (r['paid_amount'] as num).toInt(), dueDate: r['due_date'] as String,
        date: r['date'] as String, description: r['description'] as String?,
        isSeed: (r['is_seed'] as num).toInt());

  Payable _payFromRow(Map<String, Object?> r) => Payable(
        id: r['id'] as String, party: r['party'] as String, category: r['category'] as String,
        unit: r['unit'] as String, totalAmount: (r['total_amount'] as num).toInt(),
        paidAmount: (r['paid_amount'] as num).toInt(), dueDate: r['due_date'] as String,
        date: r['date'] as String, description: r['description'] as String?,
        isSeed: (r['is_seed'] as num).toInt());

  Future<List<Receivable>> listReceivables() async {
    final d = await db;
    final rows = await d.query('receivables', orderBy: 'due_date ASC');
    return rows.map(_rcvFromRow).toList();
  }

  Future<Receivable?> getReceivable(String id) async {
    final d = await db;
    final rows = await d.query('receivables', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _rcvFromRow(rows.first);
  }

  Future<void> addReceivable(Receivable r, AppUser by) async {
    final d = await db;
    await d.insert('receivables', {
      'id': _id('rcv'), 'party': r.party, 'category': r.category, 'unit': r.unit,
      'total_amount': r.totalAmount, 'paid_amount': 0, 'due_date': r.dueDate,
      'date': r.date, 'description': r.description, 'is_seed': 0,
      'created_by': by.id, 'created_by_name': by.name, 'created_at': _now(),
    });
    await audit(by.id, by.name, 'Buat piutang ${r.party} (${r.category}) ${formatRp(r.totalAmount)}, jatuh tempo ${r.dueDate}', 'Piutang');
  }

  Future<List<ReceivablePayment>> listReceivablePayments(String receivableId) async {
    final d = await db;
    final rows = await d.query('receivable_payments', where: 'receivable_id = ?', whereArgs: [receivableId], orderBy: 'date DESC, created_at DESC');
    return rows.map((r) => ReceivablePayment(
      id: r['id'] as String, receivableId: r['receivable_id'] as String,
      amount: (r['amount'] as num).toInt(), date: r['date'] as String,
      paymentMethod: r['payment_method'] as String, accountId: r['account_id'] as String,
      accountName: r['account_name'] as String, txId: r['tx_id'] as String?,
      status: r['status'] as String, createdByName: r['created_by_name'] as String)).toList();
  }

  /// Catat pembayaran piutang. Mengembalikan nomor transaksi pemasukan yang
  /// dibuat (status Diajukan — menunggu persetujuan Ketua).
  Future<String> recordReceivablePayment(String receivableId, int amount, String date, String method, String accountId, AppUser by) async {
    final d = await db;
    final rcv = await getReceivable(receivableId);
    if (rcv == null) throw StateError('Piutang tidak ditemukan.');
    if (amount <= 0) throw StateError('Jumlah pembayaran harus lebih dari Rp 0.');
    if (amount > rcv.remaining) throw StateError('Pembayaran melebihi sisa piutang (${formatRp(rcv.remaining)}).');
    final accs = await d.query('cash_bank_accounts', where: 'id = ?', whereArgs: [accountId]);
    // v1.0.9: dialog bayar tidak lagi menanyakan rekening — accountId kosong
    // berarti pakai rekening default (diutamakan 'Kas Tunai').
    final acc = accountId.isEmpty
        ? await defaultAccount()
        : (accs.isEmpty ? throw StateError('Rekening tidak ditemukan.') : (id: accs.first['id'] as String, name: accs.first['name'] as String));
    final accountIdResolved = acc.id;
    final accName = acc.name;
    var number = '';
    await d.transaction((txn) async {
      final payId = _id('rcp');
      final txId = _id('trx');
      number = await _nextTxNumberTxn(txn);
      await txn.insert('receivable_payments', {
        'id': payId, 'receivable_id': receivableId, 'amount': amount, 'date': date,
        'payment_method': method, 'account_id': accountIdResolved, 'account_name': accName,
        'tx_id': txId, 'status': 'diajukan',
        'created_by': by.id, 'created_by_name': by.name, 'created_at': _now(),
      });
      await txn.rawUpdate('UPDATE receivables SET paid_amount = paid_amount + ? WHERE id = ?', [amount, receivableId]);
      await txn.insert('transactions', {
        'id': txId, 'number': number, 'type': 'pemasukan', 'category': 'Pembayaran Piutang',
        'party': rcv.party, 'unit': rcv.unit, 'amount': amount,
        'payment_method': method, 'account_id': accountIdResolved, 'account_name': accName,
        'date': date,
        'description': 'Pembayaran piutang ${rcv.category} — ${rcv.party} (sisa setelah ini: ${formatRp(rcv.remaining - amount)})',
        'status': 'diajukan', 'created_by': by.id, 'created_by_name': by.name,
        'is_seed': 0, 'created_at': _now(), 'updated_at': _now(),
      });
      await txn.insert('approvals', {
        'id': _id('apr'), 'tx_id': txId, 'tx_number': number,
        'approver_id': by.id, 'approver_name': by.name,
        'decision': 'diajukan', 'note': null, 'prev_status': 'draft', 'new_status': 'diajukan', 'created_at': _now(),
      });
      await txn.insert('audit_logs', {
        'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
        'action': 'Bayar piutang ${rcv.party} ${formatRp(amount)} -> $number (menunggu persetujuan Ketua)',
        'module': 'Piutang', 'record_id': receivableId, 'detail': null, 'created_at': _now(),
      });
    });
    await notify('Pembayaran piutang diajukan: $number', '${by.name} mencatat pembayaran piutang ${rcv.party} ${formatRp(amount)}.', txId: null);
    return number;
  }

  Future<List<Payable>> listPayables() async {
    final d = await db;
    final rows = await d.query('payables', orderBy: 'due_date ASC');
    return rows.map(_payFromRow).toList();
  }

  Future<Payable?> getPayable(String id) async {
    final d = await db;
    final rows = await d.query('payables', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _payFromRow(rows.first);
  }

  Future<void> addPayable(Payable p, AppUser by) async {
    final d = await db;
    await d.insert('payables', {
      'id': _id('pyb'), 'party': p.party, 'category': p.category, 'unit': p.unit,
      'total_amount': p.totalAmount, 'paid_amount': 0, 'due_date': p.dueDate,
      'date': p.date, 'description': p.description, 'is_seed': 0,
      'created_by': by.id, 'created_by_name': by.name, 'created_at': _now(),
    });
    await audit(by.id, by.name, 'Buat utang ${p.party} (${p.category}) ${formatRp(p.totalAmount)}, jatuh tempo ${p.dueDate}', 'Utang');
  }

  Future<List<PayablePayment>> listPayablePayments(String payableId) async {
    final d = await db;
    final rows = await d.query('payable_payments', where: 'payable_id = ?', whereArgs: [payableId], orderBy: 'date DESC, created_at DESC');
    return rows.map((r) => PayablePayment(
      id: r['id'] as String, payableId: r['payable_id'] as String,
      amount: (r['amount'] as num).toInt(), date: r['date'] as String,
      paymentMethod: r['payment_method'] as String, accountId: r['account_id'] as String,
      accountName: r['account_name'] as String, txId: r['tx_id'] as String?,
      status: r['status'] as String, createdByName: r['created_by_name'] as String)).toList();
  }

  /// Catat pembayaran utang. Mengembalikan nomor transaksi pengeluaran yang
  /// dibuat (status Diajukan — menunggu persetujuan Ketua).
  Future<String> recordPayablePayment(String payableId, int amount, String date, String method, String accountId, AppUser by) async {
    final d = await db;
    final pbl = await getPayable(payableId);
    if (pbl == null) throw StateError('Utang tidak ditemukan.');
    if (amount <= 0) throw StateError('Jumlah pembayaran harus lebih dari Rp 0.');
    if (amount > pbl.remaining) throw StateError('Pembayaran melebihi sisa utang (${formatRp(pbl.remaining)}).');
    // v1.0.9: dialog bayar tidak lagi menanyakan rekening — accountId kosong
    // berarti pakai rekening default (diutamakan 'Kas Tunai').
    final String accountIdResolved;
    final String accName;
    final int accBalance;
    if (accountId.isEmpty) {
      final def = await defaultAccount();
      final row = (await d.query('cash_bank_accounts', where: 'id = ?', whereArgs: [def.id])).first;
      accountIdResolved = def.id;
      accName = def.name;
      accBalance = (row['current_balance'] as num).toInt();
    } else {
      final rows = await d.query('cash_bank_accounts', where: 'id = ?', whereArgs: [accountId]);
      if (rows.isEmpty) throw StateError('Rekening tidak ditemukan.');
      accountIdResolved = accountId;
      accName = rows.first['name'] as String;
      accBalance = (rows.first['current_balance'] as num).toInt();
    }
    if (accBalance < amount) throw StateError('Saldo $accName tidak mencukupi untuk pembayaran ini.');
    // Disiplin anggaran (v1.0.9): pembayaran utang adalah pengeluaran unit —
    // saldo unit yang bersangkutan harus mencukupi, untuk SEMUA peran.
    final unitBal = await _unitBalance(d, pbl.unit);
    if (amount > unitBal) {
      throw StateError('Saldo unit ${pbl.unit} tidak mencukupi: tersedia ${formatRp(unitBal)}, dibutuhkan ${formatRp(amount)}. Catat pemasukan untuk unit ini dulu, atau kurangi jumlahnya.');
    }
    var number = '';
    await d.transaction((txn) async {
      final payId = _id('pyp');
      final txId = _id('trx');
      number = await _nextTxNumberTxn(txn);
      await txn.insert('payable_payments', {
        'id': payId, 'payable_id': payableId, 'amount': amount, 'date': date,
        'payment_method': method, 'account_id': accountIdResolved, 'account_name': accName,
        'tx_id': txId, 'status': 'diajukan',
        'created_by': by.id, 'created_by_name': by.name, 'created_at': _now(),
      });
      await txn.rawUpdate('UPDATE payables SET paid_amount = paid_amount + ? WHERE id = ?', [amount, payableId]);
      await txn.insert('transactions', {
        'id': txId, 'number': number, 'type': 'pengeluaran', 'category': 'Pembayaran Utang',
        'party': pbl.party, 'unit': pbl.unit, 'amount': amount,
        'payment_method': method, 'account_id': accountIdResolved, 'account_name': accName,
        'date': date,
        'description': 'Pembayaran utang ${pbl.category} — ${pbl.party} (sisa setelah ini: ${formatRp(pbl.remaining - amount)})',
        'status': 'diajukan', 'created_by': by.id, 'created_by_name': by.name,
        'is_seed': 0, 'created_at': _now(), 'updated_at': _now(),
      });
      await txn.insert('approvals', {
        'id': _id('apr'), 'tx_id': txId, 'tx_number': number,
        'approver_id': by.id, 'approver_name': by.name,
        'decision': 'diajukan', 'note': null, 'prev_status': 'draft', 'new_status': 'diajukan', 'created_at': _now(),
      });
      await txn.insert('audit_logs', {
        'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
        'action': 'Bayar utang ${pbl.party} ${formatRp(amount)} -> $number (menunggu persetujuan Ketua)',
        'module': 'Utang', 'record_id': payableId, 'detail': null, 'created_at': _now(),
      });
    });
    await notify('Pembayaran utang diajukan: $number', '${by.name} mencatat pembayaran utang ${pbl.party} ${formatRp(amount)}.', txId: null);
    return number;
  }

  // ================= REKONSILIASI (v1.0.3, Phase 5) =================
  // Rekonsiliasi HANYA mencatat selisih — TIDAK PERNAH mengubah saldo.
  // Perbaikan saldo hanya lewat transaksi koreksi yang disetujui.
  Future<List<Reconciliation>> listReconciliations({String? accountId, int limit = 50}) async {
    final d = await db;
    final rows = await d.query('reconciliations',
        where: accountId == null ? null : 'account_id = ?', whereArgs: accountId == null ? null : [accountId],
        orderBy: 'date DESC, created_at DESC', limit: limit);
    return rows.map((r) => Reconciliation(
      id: r['id'] as String, accountId: r['account_id'] as String, accountName: r['account_name'] as String,
      appBalance: (r['app_balance'] as num).toInt(), actualBalance: (r['actual_balance'] as num).toInt(),
      difference: (r['difference'] as num).toInt(), date: r['date'] as String,
      note: r['note'] as String?, createdByName: r['created_by_name'] as String)).toList();
  }

  Future<Reconciliation?> latestReconciliation(String accountId) async {
    final list = await listReconciliations(accountId: accountId, limit: 1);
    return list.isEmpty ? null : list.first;
  }

  Future<void> recordReconciliation(String accountId, int actualBalance, String date, String? note, AppUser by) async {
    final d = await db;
    final accs = await d.query('cash_bank_accounts', where: 'id = ?', whereArgs: [accountId]);
    if (accs.isEmpty) throw StateError('Rekening tidak ditemukan.');
    final appBalance = (accs.first['current_balance'] as num).toInt();
    final accName = accs.first['name'] as String;
    await d.insert('reconciliations', {
      'id': _id('rec'), 'account_id': accountId, 'account_name': accName,
      'app_balance': appBalance, 'actual_balance': actualBalance,
      'difference': actualBalance - appBalance, 'date': date, 'note': note,
      'created_by': by.id, 'created_by_name': by.name, 'created_at': _now(),
    });
    await audit(by.id, by.name,
      'Rekonsiliasi $accName $date: aplikasi ${formatRp(appBalance)} vs nyata ${formatRp(actualBalance)} (selisih ${formatRp(actualBalance - appBalance)})',
      'Kas & Bank', recordId: accountId);
  }

  // ================= RINGKASAN PIUTANG/UTANG + LAPORAN (v1.0.3) =================
  Future<({int receivable, int payable, int dueSoon})> summaryExtra() async {
    final d = await db;
    final r = await d.rawQuery('SELECT COALESCE(SUM(total_amount - paid_amount),0) AS t FROM receivables');
    final p = await d.rawQuery('SELECT COALESCE(SUM(total_amount - paid_amount),0) AS t FROM payables');
    final due = await d.rawQuery(
      "SELECT COUNT(*) AS c FROM (SELECT due_date FROM receivables WHERE total_amount > paid_amount "
      "UNION ALL SELECT due_date FROM payables WHERE total_amount > paid_amount) "
      "WHERE due_date <= date('now', '+7 days')");
    return (
      receivable: (r.first['t'] as num).toInt(),
      payable: (p.first['t'] as num).toInt(),
      dueSoon: (due.first['c'] as num).toInt(),
    );
  }

  /// Buku Besar: semua baris jurnal dari transaksi yang disetujui,
  /// diurutkan tanggal (saldo berjalan dihitung di UI per akun).
  Future<List<({String date, String number, String description, String account, int debit, int credit})>> ledgerLines() async {
    final d = await db;
    final rows = await d.rawQuery(
      'SELECT je.date AS date, je.number AS number, je.description AS description, '
      'jl.account AS account, jl.debit AS debit, jl.credit AS credit '
      'FROM journal_lines jl JOIN journal_entries je ON je.id = jl.journal_id '
      'ORDER BY je.date ASC, je.number ASC, jl.debit DESC');
    return rows.map((r) => (
      date: r['date'] as String, number: r['number'] as String,
      description: (r['description'] as String?) ?? '',
      account: r['account'] as String,
      debit: (r['debit'] as num).toInt(), credit: (r['credit'] as num).toInt())).toList();
  }

  /// Trial Balance: total debit & kredit per akun dari jurnal.
  Future<List<({String account, int debit, int credit})>> trialBalance() async {
    final d = await db;
    final rows = await d.rawQuery(
      'SELECT account, COALESCE(SUM(debit),0) AS debit, COALESCE(SUM(credit),0) AS credit '
      'FROM journal_lines GROUP BY account ORDER BY account ASC');
    return rows.map((r) => (
      account: r['account'] as String,
      debit: (r['debit'] as num).toInt(), credit: (r['credit'] as num).toInt())).toList();
  }

  /// Neraca: Aset (Kas & Bank + sisa Piutang) = Kewajiban (sisa Utang) + Aset Neto.
  Future<({int cash, int receivable, int payable, int netAssets})> balanceSheet() async {
    final d = await db;
    final c = await d.rawQuery('SELECT COALESCE(SUM(current_balance),0) AS t FROM cash_bank_accounts WHERE active=1');
    final r = await d.rawQuery('SELECT COALESCE(SUM(total_amount - paid_amount),0) AS t FROM receivables');
    final p = await d.rawQuery('SELECT COALESCE(SUM(total_amount - paid_amount),0) AS t FROM payables');
    final cash = (c.first['t'] as num).toInt();
    final receivable = (r.first['t'] as num).toInt();
    final payable = (p.first['t'] as num).toInt();
    return (cash: cash, receivable: receivable, payable: payable, netAssets: cash + receivable - payable);
  }

  /// Laporan Arus Kas formal (v1.0.6): dihitung dari transaksi DISETUJUI
  /// pada rentang [start, end) (tanggal YYYY-MM-DD).
  /// - Pindah Saldo antar unit DIKECUALIKAN (v1.0.9): bukan arus kas masuk/
  ///   keluar yayasan — kalau dihitung, arus operasi membengkak padahal
  ///   bersihnya nol.
  /// - Klasifikasi per kategori (contains, tak peduli huruf besar/kecil):
  ///   didahulukan Pendanaan (Pinjaman / Hibah Modal) lalu Investasi
  ///   (Aset / Peralatan / Investasi), sisanya Operasi. Kategori
  ///   'Reversal ...' ikut klasifikasi asalnya (membalikkan arus asal).
  /// - Pembayaran piutang/utang TIDAK dihitung ganda: pembayarannya sudah
  ///   menjadi transaksi (Diajukan → Disetujui) dan masuk lewat sini.
  /// - Transfer internal tidak mengubah total kas (pindah antar rekening).
  /// - Saldo awal dihitung MANDIRI (saldo awal rekening + arus bersih
  ///   transaksi disetujui SEBELUM periode), bukan dari saldo akhir,
  ///   sehingga `check` benar-benar menguji rekonsiliasi: saldo akhir
  ///   harus = saldo awal + arus bersih periode.
  Future<({
    int opening, int closing, int netChange, int check,
    List<({String label, int amount})> operatingIn,
    List<({String label, int amount})> operatingOut,
    List<({String label, int amount})> investingIn,
    List<({String label, int amount})> investingOut,
    List<({String label, int amount})> financingIn,
    List<({String label, int amount})> financingOut,
  })> cashFlow(String start, String end) async {
    final d = await db;
    final rows = await d.rawQuery(
      "SELECT type, category, COALESCE(SUM(amount),0) AS t FROM transactions "
      "WHERE status='disetujui' AND date >= ? AND date < ? "
      "AND category NOT IN ('Pindah Saldo', 'Reversal Pindah Saldo') GROUP BY type, category",
      [start, end]);
    final opIn = {'SPP': 0, 'Donasi': 0, 'Infaq': 0, 'Hibah': 0, 'Lainnya': 0};
    final opOut = {'Gaji & Honorarium': 0, 'Operasional': 0, 'Pendidikan': 0, 'Pembangunan': 0, 'Lainnya': 0};
    var invIn = 0, invOut = 0, finIn = 0, finOut = 0, net = 0;
    for (final r in rows) {
      final cat = (r['category'] as String).toLowerCase();
      final amt = (r['t'] as num).toInt();
      final income = r['type'] == 'pemasukan';
      net += income ? amt : -amt;
      if (cat.contains('pinjaman') || cat.contains('hibah modal')) {
        if (income) { finIn += amt; } else { finOut += amt; }
      } else if (cat.contains('aset') || cat.contains('peralatan') || cat.contains('investasi')) {
        if (income) { invIn += amt; } else { invOut += amt; }
      } else if (income) {
        if (cat.contains('spp')) { opIn['SPP'] = opIn['SPP']! + amt; }
        else if (cat.contains('donasi')) { opIn['Donasi'] = opIn['Donasi']! + amt; }
        else if (cat.contains('infaq') || cat.contains('shadaqah') || cat.contains('zakat')) { opIn['Infaq'] = opIn['Infaq']! + amt; }
        else if (cat.contains('hibah')) { opIn['Hibah'] = opIn['Hibah']! + amt; }
        else { opIn['Lainnya'] = opIn['Lainnya']! + amt; }
      } else {
        if (cat.contains('gaji') || cat.contains('honor')) { opOut['Gaji & Honorarium'] = opOut['Gaji & Honorarium']! + amt; }
        else if (cat.contains('operasional')) { opOut['Operasional'] = opOut['Operasional']! + amt; }
        else if (cat.contains('pendidikan') || cat.contains('atk') || cat.contains('buku') || cat.contains('pengadaan')) { opOut['Pendidikan'] = opOut['Pendidikan']! + amt; }
        else if (cat.contains('pembangunan') || cat.contains('renovasi')) { opOut['Pembangunan'] = opOut['Pembangunan']! + amt; }
        else { opOut['Lainnya'] = opOut['Lainnya']! + amt; }
      }
    }
    final openBal = await d.rawQuery('SELECT COALESCE(SUM(opening_balance),0) AS t FROM cash_bank_accounts WHERE active=1');
    final before = await d.rawQuery(
      "SELECT COALESCE(SUM(CASE WHEN type='pemasukan' THEN amount ELSE -amount END),0) AS t "
      "FROM transactions WHERE status='disetujui' AND date < ? "
      "AND category NOT IN ('Pindah Saldo', 'Reversal Pindah Saldo')", [start]);
    final opening = (openBal.first['t'] as num).toInt() + (before.first['t'] as num).toInt();
    final bal = await d.rawQuery('SELECT COALESCE(SUM(current_balance),0) AS t FROM cash_bank_accounts WHERE active=1');
    final closing = (bal.first['t'] as num).toInt();
    return (
      opening: opening, closing: closing, netChange: net,
      check: closing - (opening + net),
      operatingIn: opIn.entries.map((e) => (label: e.key, amount: e.value)).toList(),
      operatingOut: opOut.entries.map((e) => (label: e.key, amount: e.value)).toList(),
      investingIn: [(label: 'Penjualan Aset', amount: invIn)],
      investingOut: [(label: 'Pembelian Aset / Peralatan', amount: invOut)],
      financingIn: [(label: 'Penerimaan Pinjaman / Hibah Modal', amount: finIn)],
      financingOut: [(label: 'Pembayaran Pinjaman', amount: finOut)],
    );
  }

  /// Reversal: transaksi yang sudah disetujui TIDAK dihapus/diedit diam-diam.
  /// Dibuat transaksi reversal berlawanan + jurnal pembalik, saldo dikembalikan.
  Future<void> reverseTx(String txId, AppUser by, {String? note}) async {
    final d = await db;
    final tx = await getTx(txId);
    if (tx == null || tx.status != 'disetujui') throw StateError('Hanya transaksi Disetujui yang bisa direversal.');
    if (tx.reversedBy != null) throw StateError('Transaksi ini sudah pernah direversal.');
    // Pasangan kaki transfer (bila ini kaki Pindah Saldo): reversal juga
    // berpasangan — membalik satu kaki saja akan menggelembungkan saldo
    // global sebesar jumlah transfer.
    Tx? sibling;
    final pairCode = transferPairCodeOf(tx.description);
    if (tx.category == 'Pindah Saldo' && pairCode != null) {
      final rows = await d.query('transactions',
          where: "category = 'Pindah Saldo' AND description LIKE ? AND id != ?",
          whereArgs: ['%[$pairCode]%', txId]);
      if (rows.isNotEmpty) sibling = _txFromRow(rows.first);
    }
    if (sibling != null) {
      if (sibling.status != 'disetujui') throw StateError('Pasangan pindah saldo berstatus ${sibling.status} — reversal harus dari pasangan yang sudah disetujui.');
      if (sibling.reversedBy != null) throw StateError('Pasangan pindah saldo sudah pernah direversal.');
    }
    await d.transaction((txn) async {
      await _reverseOne(txn, tx, by, note: note);
      if (sibling != null) await _reverseOne(txn, sibling, by, note: note);
    });
  }

  /// Balik SATU transaksi yang sudah disetujui (dipanggil reverseTx; untuk
  /// kaki transfer dipanggil dua kali: transaksi + pasangan).
  /// Reversal adalah koreksi kesalahan pencatatan — TIDAK dikenai validasi
  /// saldo unit (koreksi harus tetap bisa dilakukan walau saldo unit saat
  /// ini lebih kecil dari jumlah yang dibalik; saldo negatif yang timbul
  /// mencerminkan kesalahan pencatatan asal, bukan pengeluaran baru).
  Future<void> _reverseOne(Transaction txn, Tx tx, AppUser by, {String? note}) async {
      final revId = _id('trx');
      final revNumber = await _nextTxNumberTxn(txn);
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
      await txn.update('transactions', {'status': 'dibatalkan', 'reversed_by': revId, 'updated_at': _now()}, where: 'id = ?', whereArgs: [tx.id]);
      // Bila transaksi asal adalah pembayaran piutang/utang, sisa dikembalikan.
      await _syncPaymentLink(txn, tx.id, tx.amount, 'dibatalkan');
      await txn.insert('audit_logs', {
        'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
        'action': 'Reversal ${tx.number} -> $revNumber (saldo dikembalikan ${formatRp(tx.amount)})',
        'module': 'Transaksi', 'record_id': tx.id, 'detail': note, 'created_at': _now(),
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

  /// Unit/Lembaga aktif dari Master Data (v1.0.7). Fallback ke tabel legacy
  /// bila master_units masih kosong (seharusnya tidak pernah terjadi).
  Future<List<String>> listUnits() async {
    final d = await db;
    final rows = await d.query('master_units', where: 'active = 1', orderBy: 'sort_order ASC, name ASC');
    if (rows.isNotEmpty) return rows.map((r) => r['name'] as String).toList();
    final legacy = await d.query('organizational_units', orderBy: 'name ASC');
    return legacy.map((r) => r['name'] as String).toList();
  }

  Future<String> orgName() async {
    final d = await db;
    final rows = await d.query('organizations', limit: 1);
    return rows.isEmpty ? 'Yayasan' : rows.first['name'] as String;
  }

  Future<OrgProfile> orgProfile() async {
    final d = await db;
    final rows = await d.query('organizations', limit: 1);
    if (rows.isEmpty) return const OrgProfile(name: 'Yayasan', address: '', phone: '', email: '', periodYear: 2025);
    final r = rows.first;
    return OrgProfile(
      name: r['name'] as String,
      address: (r['address'] as String?) ?? '',
      phone: (r['phone'] as String?) ?? '',
      email: (r['email'] as String?) ?? '',
      periodYear: (r['period_year'] as num?)?.toInt() ?? 2025,
    );
  }

  Future<void> updateOrgProfile(OrgProfile p, AppUser by) async {
    final d = await db;
    await d.update('organizations',
        {'name': p.name.trim(), 'address': p.address.trim(), 'phone': p.phone.trim(),
         'email': p.email.trim(), 'period_year': p.periodYear},
        where: "id = 'org-1'");
    await audit(by.id, by.name, 'Ubah Profil Yayasan: ${p.name}', 'Pengaturan');
  }

  /// Nama pengguna aktif pertama dengan peran tertentu (untuk tanda tangan
  /// laporan: Bendahara Umum & Ketua Yayasan). Null bila tidak ada.
  Future<String?> nameByRole(String role) async {
    final d = await db;
    final rows = await d.query('users', where: 'role = ? AND active = 1', whereArgs: [role], orderBy: 'created_at ASC', limit: 1);
    return rows.isEmpty ? null : rows.first['name'] as String;
  }

  // ================= MASTER DATA (v1.0.7) =================
  // Diatur admin (Super Admin / Ketua). Kategori & unit dipakai form
  // transaksi lewat pilih/auto-suggest; nonaktifkan (bukan hapus) supaya
  // transaksi lama yang memakai nama itu tetap utuh.
  MasterCategory _catFromRow(Map<String, Object?> r) => MasterCategory(
        id: r['id'] as String, type: r['type'] as String, name: r['name'] as String,
        active: (r['active'] as num).toInt() == 1);

  Future<List<MasterCategory>> listCategories(String type) async {
    final d = await db;
    final rows = await d.query('master_categories', where: 'type = ?', whereArgs: [type], orderBy: 'sort_order ASC, name ASC');
    return rows.map(_catFromRow).toList();
  }

  Future<List<String>> listActiveCategoryNames(String type) async {
    final cats = await listCategories(type);
    return cats.where((c) => c.active).map((c) => c.name).toList();
  }

  Future<void> addCategory(String type, String name, AppUser by) async {
    final d = await db;
    final clean = name.trim();
    if (clean.isEmpty) throw StateError('Nama kategori tidak boleh kosong.');
    final dup = await d.query('master_categories', where: 'type = ? AND LOWER(name) = ?', whereArgs: [type, clean.toLowerCase()]);
    if (dup.isNotEmpty) throw StateError('Kategori "$clean" sudah ada.');
    await d.insert('master_categories', {'id': _id('cat'), 'type': type, 'name': clean, 'active': 1, 'sort_order': 999, 'created_at': _now()});
    await audit(by.id, by.name, 'Tambah kategori ${type == 'pemasukan' ? 'pemasukan' : 'pengeluaran'}: $clean', 'Master Data');
  }

  Future<void> updateCategory(String id, String name, AppUser by) async {
    final d = await db;
    final clean = name.trim();
    if (clean.isEmpty) throw StateError('Nama kategori tidak boleh kosong.');
    final cur = await d.query('master_categories', where: 'id = ?', whereArgs: [id]);
    if (cur.isEmpty) throw StateError('Kategori tidak ditemukan.');
    final dup = await d.query('master_categories', where: 'type = ? AND LOWER(name) = ? AND id != ?', whereArgs: [cur.first['type'], clean.toLowerCase(), id]);
    if (dup.isNotEmpty) throw StateError('Kategori "$clean" sudah ada.');
    await d.update('master_categories', {'name': clean}, where: 'id = ?', whereArgs: [id]);
    await audit(by.id, by.name, 'Ubah kategori ${cur.first['name']} → $clean', 'Master Data');
  }

  Future<void> setCategoryActive(String id, bool active, AppUser by) async {
    final d = await db;
    final cur = await d.query('master_categories', where: 'id = ?', whereArgs: [id]);
    if (cur.isEmpty) throw StateError('Kategori tidak ditemukan.');
    await d.update('master_categories', {'active': active ? 1 : 0}, where: 'id = ?', whereArgs: [id]);
    await audit(by.id, by.name, '${active ? 'Aktifkan' : 'Nonaktifkan'} kategori ${cur.first['name']}', 'Master Data');
  }

  MasterUnit _unitFromRow(Map<String, Object?> r) => MasterUnit(
        id: r['id'] as String, name: r['name'] as String,
        active: (r['active'] as num).toInt() == 1);

  Future<List<MasterUnit>> listMasterUnits() async {
    final d = await db;
    final rows = await d.query('master_units', orderBy: 'sort_order ASC, name ASC');
    return rows.map(_unitFromRow).toList();
  }

  Future<void> addUnit(String name, AppUser by) async {
    final d = await db;
    final clean = name.trim();
    if (clean.isEmpty) throw StateError('Nama unit tidak boleh kosong.');
    final dup = await d.query('master_units', where: 'LOWER(name) = ?', whereArgs: [clean.toLowerCase()]);
    if (dup.isNotEmpty) throw StateError('Unit "$clean" sudah ada.');
    await d.insert('master_units', {'id': _id('mu'), 'name': clean, 'active': 1, 'sort_order': 999, 'created_at': _now()});
    await audit(by.id, by.name, 'Tambah unit/lembaga: $clean', 'Master Data');
  }

  Future<void> updateUnit(String id, String name, AppUser by) async {
    final d = await db;
    final clean = name.trim();
    if (clean.isEmpty) throw StateError('Nama unit tidak boleh kosong.');
    final cur = await d.query('master_units', where: 'id = ?', whereArgs: [id]);
    if (cur.isEmpty) throw StateError('Unit tidak ditemukan.');
    final dup = await d.query('master_units', where: 'LOWER(name) = ? AND id != ?', whereArgs: [clean.toLowerCase(), id]);
    if (dup.isNotEmpty) throw StateError('Unit "$clean" sudah ada.');
    await d.update('master_units', {'name': clean}, where: 'id = ?', whereArgs: [id]);
    await audit(by.id, by.name, 'Ubah unit ${cur.first['name']} → $clean', 'Master Data');
  }

  Future<void> setUnitActive(String id, bool active, AppUser by) async {
    final d = await db;
    final cur = await d.query('master_units', where: 'id = ?', whereArgs: [id]);
    if (cur.isEmpty) throw StateError('Unit tidak ditemukan.');
    await d.update('master_units', {'active': active ? 1 : 0}, where: 'id = ?', whereArgs: [id]);
    await audit(by.id, by.name, '${active ? 'Aktifkan' : 'Nonaktifkan'} unit ${cur.first['name']}', 'Master Data');
  }

  // ---- Rekening Kas & Bank (Master Data) ----
  Future<List<CashBankAccount>> listActiveAccounts() async {
    final d = await db;
    final rows = await d.query('cash_bank_accounts', where: 'active = 1', orderBy: 'name ASC');
    return rows.map((r) => CashBankAccount(
      id: r['id'] as String, name: r['name'] as String, type: r['type'] as String,
      accountNumber: r['account_number'] as String?,
      openingBalance: (r['opening_balance'] as num).toInt(),
      currentBalance: (r['current_balance'] as num).toInt(),
      active: true)).toList();
  }

  Future<void> addAccount(String name, String type, String? number, int openingBalance, AppUser by) async {
    final d = await db;
    final clean = name.trim();
    if (clean.isEmpty) throw StateError('Nama rekening tidak boleh kosong.');
    if (openingBalance < 0) throw StateError('Saldo awal tidak boleh negatif.');
    final dup = await d.query('cash_bank_accounts', where: 'LOWER(name) = ?', whereArgs: [clean.toLowerCase()]);
    if (dup.isNotEmpty) throw StateError('Rekening "$clean" sudah ada.');
    await d.insert('cash_bank_accounts', {
      'id': _id('acc'), 'name': clean, 'type': type,
      'account_number': (number ?? '').trim().isEmpty ? null : number!.trim(),
      'opening_balance': openingBalance, 'current_balance': openingBalance,
      'active': 1, 'created_at': _now(),
    });
    await audit(by.id, by.name, 'Tambah rekening $clean (saldo awal ${formatRp(openingBalance)})', 'Master Data');
  }

  Future<void> setAccountActive(String id, bool active, AppUser by) async {
    final d = await db;
    final cur = await d.query('cash_bank_accounts', where: 'id = ?', whereArgs: [id]);
    if (cur.isEmpty) throw StateError('Rekening tidak ditemukan.');
    await d.update('cash_bank_accounts', {'active': active ? 1 : 0}, where: 'id = ?', whereArgs: [id]);
    await audit(by.id, by.name, '${active ? 'Aktifkan' : 'Nonaktifkan'} rekening ${cur.first['name']}', 'Master Data');
  }

  /// Hapus SEMUA data contoh (seed). Data transaksi asli pengguna tidak tersentuh.
  Future<int> clearSeedData(AppUser by) async {
    final d = await db;
    var removed = 0;
    await d.transaction((txn) async {
      removed = await txn.delete('transactions', where: 'is_seed = 1');
      await txn.delete('receivable_payments', where: 'receivable_id IN (SELECT id FROM receivables WHERE is_seed = 1)');
      await txn.delete('receivables', where: 'is_seed = 1');
      await txn.delete('payable_payments', where: 'payable_id IN (SELECT id FROM payables WHERE is_seed = 1)');
      await txn.delete('payables', where: 'is_seed = 1');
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
    'receivables', 'receivable_payments', 'payables', 'payable_payments',
    'reconciliations',
    'master_categories', 'master_units',
  ];

  Future<Map<String, Object?>> exportBackup() async {
    final d = await db;
    final tables = <String, Object?>{};
    for (final t in _backupTables) {
      tables[t] = await d.query(t);
    }
    return {
      'app': 'yayasan-finance',
      'formatVersion': 3,
      'exportedAt': _now(),
      'tables': tables,
    };
  }

  /// Pulihkan dari file backup. MENGGANTI semua data saat ini dengan isi
  /// backup (bukan digabung) — UI wajib meminta konfirmasi dulu.
  /// Mengembalikan jumlah transaksi yang dipulihkan.
  Future<int> importBackup(Map<String, Object?> data, AppUser by) async {
    if (data['app'] != 'yayasan-finance') {
      throw StateError('File ini bukan backup YaFi.');
    }
    final tables = data['tables'];
    if (tables is! Map) throw StateError('Isi file backup tidak valid (tabel tidak ditemukan).');
    final d = await db;
    var txCount = 0;
    await d.transaction((txn) async {
      // Hapus data lama (anak dulu, baru induk) lalu isi dari backup.
      for (final t in ['journal_lines', 'journal_entries', 'approvals', 'attachments', 'transactions', 'budgets', 'cash_bank_accounts', 'notifications', 'audit_logs', 'organizational_units', 'organizations', 'receivable_payments', 'receivables', 'payable_payments', 'payables', 'reconciliations', 'master_categories', 'master_units']) {
        await txn.delete(t);
      }
      const order = ['organizations', 'organizational_units', 'cash_bank_accounts', 'budgets', 'transactions', 'journal_entries', 'journal_lines', 'approvals', 'attachments', 'notifications', 'audit_logs', 'receivables', 'receivable_payments', 'payables', 'payable_payments', 'reconciliations', 'master_categories', 'master_units'];
      for (final t in order) {
        final rows = tables[t];
        if (rows is! List) continue;
        for (final row in rows) {
          if (row is! Map) continue;
          await txn.insert(t, Map<String, Object?>.from(row), conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
      txCount = tables['transactions'] is List ? (tables['transactions'] as List).length : 0;
      // Backup lama (format v2, dari v1.0.6 ke bawah) tidak berisi Master Data
      // dan masih bernama contoh Al-Muttaqin. Bila tabel master
      // kosong setelah pulihkan, isi ulang dari seed default supaya aplikasi
      // tidak kehilangan kategori/unit/aturan; bila backup format lama,
      // migrasikan nama yayasan ke Darul Fiqhi Abadi (alamat & telepon resmi).
      final mc = await txn.rawQuery('SELECT COUNT(*) AS c FROM master_categories');
      if ((mc.first['c'] as num).toInt() == 0) await _seedMasterData(txn);
      if (data['formatVersion'] != 3) await _migrateOrgToDarulFiqhi(txn);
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
    // Yayasan Darul Fiqhi Abadi (v1.0.7). Alamat & telepon resmi dari user
    // (2026-12-08); bisa diubah admin di Pengaturan → Profil Yayasan.
    await d.insert('organizations', {'id': 'org-1', 'name': 'Yayasan Darul Fiqhi Abadi', 'address': 'Dusun Ngepung, Desa Rejosari, Kecamatan Deket, Kabupaten Lamongan, Kode Pos 62991', 'phone': '(0322) 317328', 'email': '', 'npwp': '', 'period_year': 2025, 'created_at': now});
    for (var i = 0; i < darulFiqhiUnits.length; i++) {
      await d.insert('organizational_units', {'id': 'unit-${i + 1}', 'org_id': 'org-1', 'name': darulFiqhiUnits[i], 'created_at': now});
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
