import 'dart:async';
import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../core/theme.dart';
import '../models/models.dart';
import 'local_notifications.dart';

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

/// SQL migrasi v1.3.3 (DB versi 8): kolom foto profil per pengguna.
/// Dipakai `AppDb._migrateToV8`; diekspos sebagai konstanta supaya test
/// bisa menegaskan isi SQL-nya tanpa membuka database SQLite.
const String photoPathMigrationSql = 'ALTER TABLE users ADD COLUMN photo_path TEXT';

/// Cek kolom dari hasil `PRAGMA table_info(...)` — dipakai migrasi v8
/// (dan bisa dipakai migrasi berikutnya): true bila kolom `name` ada.
bool hasColumn(List<Map<String, Object?>> columns, String name) =>
    columns.any((c) => c['name'] == name);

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
    return openDatabase(path, version: 8, onCreate: (d, v) async {
      await _createV1Tables(d);
      await _createV2Tables(d);
      await _createV3Tables(d);
      await _createV5Tables(d);
      await _seed(d);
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
      if (oldV < 4) {
        // v1.1.0: alur persetujuan dihapus — semua transaksi jadi Tercatat.
        await _migrateToV4(d);
      }
      if (oldV < 5) {
        // v1.2.0: login username + permintaan perubahan transaksi.
        await _migrateToV5(d);
      }
      if (oldV < 6) {
        // v1.2.4: saldo awal per unit (kolom master_units.opening_balance).
        await _migrateToV6(d);
      }
      if (oldV < 7) {
        // v1.3.0: status keterhubungan Supabase Auth per pengguna.
        await _migrateToV7(d);
      }
      if (oldV < 8) {
        // v1.3.3: path foto profil per pengguna (kolom users.photo_path).
        await _migrateToV8(d);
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
        username TEXT NOT NULL DEFAULT '', password_hash TEXT NOT NULL, salt TEXT NOT NULL, role TEXT NOT NULL,
        unit TEXT, active INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL,
        auth_status TEXT NOT NULL DEFAULT 'unregistered', auth_uid TEXT, photo_path TEXT)''');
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
      opening_balance INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL)''');
  }

  /// Migrasi v1.2.4 (DB versi 6): tambah kolom saldo awal per unit.
  /// Cek PRAGMA dulu supaya migrasi aman dijalankan ulang; unit lama
  /// mendapat saldo awal 0 (DEFAULT) — saldo mereka tidak berubah.
  Future<void> _migrateToV6(DatabaseExecutor d) async {
    final cols = await d.rawQuery("PRAGMA table_info(master_units)");
    final hasOpening = cols.any((c) => c['name'] == 'opening_balance');
    if (!hasOpening) {
      await d.execute('ALTER TABLE master_units ADD COLUMN opening_balance INTEGER NOT NULL DEFAULT 0');
    }
  }

  /// Migrasi v1.3.0 (DB versi 7): status keterhubungan Supabase Auth
  /// per pengguna (kolom users.auth_status + auth_uid). Cek PRAGMA dulu
  /// supaya migrasi aman dijalankan ulang; pengguna lama mendapat
  /// 'unregistered' (DEFAULT) — akun Auth mereka dibuat otomatis saat
  /// login online pertama kali setelah v1.3.0 (lihat
  /// lib/data/supabase_auth.dart).
  Future<void> _migrateToV7(DatabaseExecutor d) async {
    final cols = await d.rawQuery("PRAGMA table_info(users)");
    final hasStatus = cols.any((c) => c['name'] == 'auth_status');
    if (!hasStatus) {
      await d.execute("ALTER TABLE users ADD COLUMN auth_status TEXT NOT NULL DEFAULT 'unregistered'");
    }
    final hasUid = cols.any((c) => c['name'] == 'auth_uid');
    if (!hasUid) {
      await d.execute('ALTER TABLE users ADD COLUMN auth_uid TEXT');
    }
  }

  /// Migrasi v1.3.3 (DB versi 8): path foto profil per pengguna (kolom
  /// users.photo_path). Cek PRAGMA dulu supaya migrasi aman dijalankan
  /// ulang; pengguna lama mendapat NULL (belum ada foto → avatar tetap
  /// inisial nama). Foto LOKAL SAJA — tidak disinkronkan ke Supabase.
  Future<void> _migrateToV8(DatabaseExecutor d) async {
    final cols = await d.rawQuery("PRAGMA table_info(users)");
    if (!hasColumn(cols, 'photo_path')) {
      await d.execute(photoPathMigrationSql);
    }
  }

  /// Atur/hapus path foto profil pengguna (v1.3.3, DB v8). `null` = hapus
  /// foto (kembali ke inisial). File fotonya sendiri dikelola
  /// lib/data/profile_photo.dart; di sini hanya path-nya yang disimpan.
  Future<void> setPhotoPath(String userId, String? photoPath, AppUser by) async {
    final d = await db;
    await d.update('users', {'photo_path': photoPath}, where: 'id = ?', whereArgs: [userId]);
    await audit(by.id, by.name, photoPath == null ? 'Hapus foto profil' : 'Ubah foto profil', 'Profil');
  }

  /// Status keterhubungan Supabase Auth satu pengguna (v1.3.0).
  Future<({String status, String? uid})> authState(String userId) async {    final d = await db;
    final rows = await d.query('users',
        columns: ['auth_status', 'auth_uid'],
        where: 'id = ?', whereArgs: [userId]);
    if (rows.isEmpty) return (status: 'unregistered', uid: null);
    return (
      status: (rows.first['auth_status'] as String?) ?? 'unregistered',
      uid: rows.first['auth_uid'] as String?,
    );
  }

  /// Atur status keterhubungan Supabase Auth satu pengguna (v1.3.0).
  /// `uid` null = hapus id Auth (dipakai saat status kembali
  /// 'unregistered'); bila `uid` tidak diberikan, id Auth lama
  /// dipertahankan.
  Future<void> setAuthState(String userId,
      {required String status, String? uid, bool clearUid = false}) async {
    final d = await db;
    final values = <String, Object?>{'auth_status': status};
    if (clearUid) {
      values['auth_uid'] = null;
    } else if (uid != null) {
      values['auth_uid'] = uid;
    }
    await d.update('users', values, where: 'id = ?', whereArgs: [userId]);
  }

  /// Tabel v1.2.0 (DB versi 5): permintaan perubahan transaksi.
  /// Bendahara tidak bisa langsung edit/hapus transaksi tercatat — ia
  /// mengajukan permintaan; Admin menyetujui/menolak. Pencatatan BARU tetap
  /// langsung Tercatat tanpa persetujuan (keputusan user 2026-12-09).
  /// new_values_json: nilai baru untuk aksi 'edit'
  /// {type, category, unit, date, description, amount, party}; null untuk 'hapus'.
  Future<void> _createV5Tables(DatabaseExecutor d) async {
    await d.execute('''CREATE TABLE IF NOT EXISTS change_requests(
      id TEXT PRIMARY KEY, tx_id TEXT NOT NULL, tx_number TEXT NOT NULL,
      action TEXT NOT NULL, requested_by TEXT NOT NULL, requested_by_name TEXT NOT NULL,
      reason TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'menunggu',
      decided_by TEXT, decided_by_name TEXT, decided_at TEXT,
      new_values_json TEXT, created_at TEXT NOT NULL)''');
    await d.execute('CREATE INDEX IF NOT EXISTS idx_cr_status ON change_requests(status)');
    await d.execute('CREATE INDEX IF NOT EXISTS idx_cr_tx ON change_requests(tx_id)');
  }

  /// Migrasi v1.2.0 (DB versi 5):
  /// - Tambah kolom username (bila belum ada) dan isi dari email / nama demo.
  ///   Akun demo: bendahara, ketua, auditor, admin. Pengguna lain: bagian
  ///   sebelum '@' pada email, dibersihkan ke huruf/angka/titik/dash.
  /// - Buat tabel change_requests.
  Future<void> _migrateToV5(DatabaseExecutor d) async {
    final cols = await d.rawQuery("PRAGMA table_info(users)");
    final hasUsername = cols.any((c) => c['name'] == 'username');
    if (!hasUsername) {
      await d.execute("ALTER TABLE users ADD COLUMN username TEXT NOT NULL DEFAULT ''");
    }
    final rows = await d.query('users');
    final taken = <String>{};
    for (final r in rows) {
      final cur = (r['username'] as String?) ?? '';
      if (cur.isNotEmpty) {
        taken.add(cur.toLowerCase());
        continue;
      }
      final email = (r['email'] as String?) ?? '';
      var base = email.split('@').first.toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]'), '');
      if (base.isEmpty || base.length < 3) base = 'user';
      var uname = switch (r['id']) {
        'u-bendahara' => 'bendahara',
        'u-ketua' => 'ketua',
        'u-auditor' => 'auditor',
        'u-admin' => 'admin',
        _ => base,
      };
      var candidate = uname;
      var i = 2;
      while (taken.contains(candidate)) {
        candidate = '$uname$i';
        i++;
      }
      taken.add(candidate);
      await d.update('users', {'username': candidate}, where: 'id = ?', whereArgs: [r['id']]);
    }
    await _createV5Tables(d);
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
        await d.insert('master_units', {'id': 'mu-${i + 1}', 'name': darulFiqhiUnits[i], 'active': 1, 'sort_order': i + 1, 'opening_balance': 0, 'created_at': now});
      }
    }
    // Akun demo Super Admin (baru di v1.0.7).
    await d.insert('users',
        {'id': 'u-admin', 'name': 'Administrator', 'email': 'admin@yayasan.or.id',
         'username': 'admin',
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

  /// Migrasi v1.1.0 (DB versi 4): alur persetujuan DIHAPUS — semua transaksi
  /// yang sudah masuk menjadi TERCATAT.
  /// - 'disetujui' -> 'tercatat' (kas sudah bergerak, jurnal sudah ada).
  /// - 'draft'/'diajukan' -> 'tercatat' + jurnal & pergerakan kas DITERAPKAN
  ///   (dulu kas baru bergerak saat disetujui; sekarang transaksi langsung
  ///   tercatat saat disimpan). Tanpa validasi saldo unit di migrasi —
  ///   dana itu sudah benar-benar masuk/keluar.
  /// - 'ditolak' DIBIARKAN (historis: kas tidak pernah bergerak; tidak
  ///   dihitung di mana pun karena semua hitungan memakai status='tercatat').
  /// - Pembayaran piutang/utang 'diajukan'/'disetujui' -> 'tercatat'.
  Future<void> _migrateToV4(DatabaseExecutor d) async {
    final pending = await d.query('transactions', where: "status IN ('draft', 'diajukan')");
    for (final r in pending) {
      final tx = _txFromRow(r);
      final hasJournal = await d.query('journal_entries', where: 'tx_id = ?', whereArgs: [tx.id], limit: 1);
      if (hasJournal.isEmpty) {
        final lines = journalFor(tx);
        final jid = _id('jrn');
        await d.insert('journal_entries', {
          'id': jid, 'tx_id': tx.id, 'number': 'JRN-${tx.number.substring(4)}',
          'date': tx.date, 'description': '${tx.category} — ${tx.party ?? ''}', 'created_at': _now(),
        });
        for (final l in lines) {
          await d.insert('journal_lines', {'id': _id('jln'), 'journal_id': jid, 'account': l.account, 'debit': l.debit, 'credit': l.credit});
        }
        final delta = tx.isIncome ? tx.amount : -tx.amount;
        await d.rawUpdate('UPDATE cash_bank_accounts SET current_balance = current_balance + ? WHERE id = ?', [delta, tx.accountId]);
      }
    }
    await d.rawUpdate("UPDATE transactions SET status = 'tercatat' WHERE status IN ('draft', 'diajukan', 'disetujui')");
    await d.rawUpdate("UPDATE receivable_payments SET status = 'tercatat' WHERE status IN ('diajukan', 'disetujui')");
    await d.rawUpdate("UPDATE payable_payments SET status = 'tercatat' WHERE status IN ('diajukan', 'disetujui')");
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
      await d.insert('receivable_payments', {'id': id, 'receivable_id': rcvId, 'amount': amount, 'date': date, 'payment_method': method, 'account_id': accId, 'account_name': accName, 'tx_id': null, 'status': 'tercatat', 'created_by': by, 'created_by_name': byName, 'created_at': now});
    }
    Future<void> pay(String id, String party, String cat, String unit, int total, int paid, String due, String date, String desc) async {
      await d.insert('payables', {'id': id, 'party': party, 'category': cat, 'unit': unit, 'total_amount': total, 'paid_amount': paid, 'due_date': due, 'date': date, 'description': desc, 'is_seed': 1, 'created_by': by, 'created_by_name': byName, 'created_at': now});
    }
    Future<void> payPay(String id, String payId, int amount, String date, String method, String accId, String accName) async {
      await d.insert('payable_payments', {'id': id, 'payable_id': payId, 'amount': amount, 'date': date, 'payment_method': method, 'account_id': accId, 'account_name': accName, 'tx_id': null, 'status': 'tercatat', 'created_by': by, 'created_by_name': byName, 'created_at': now});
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
  /// Login v1.2.0: memakai USERNAME (bukan email). Username dibuat/diatur
  /// admin; email hanya data kontak. Akun nonaktif tidak bisa login.
  Future<AppUser?> login(String username, String password) async {
    final d = await db;
    final rows = await d.query('users', where: 'LOWER(username) = ? AND active = 1', whereArgs: [username.trim().toLowerCase()]);
    if (rows.isEmpty) return null;
    final r = rows.first;
    if (hashPassword(password, r['salt'] as String) != r['password_hash']) return null;
    return _userFromRow(r);
  }

  AppUser _userFromRow(Map<String, Object?> r) => AppUser(
        id: r['id'] as String,
        name: r['name'] as String,
        email: r['email'] as String,
        username: (r['username'] as String?) ?? '',
        role: r['role'] as String,
        unit: r['unit'] as String?,
        active: (r['active'] as num?)?.toInt() == 1,
        authStatus: (r['auth_status'] as String?) ?? 'unregistered',
        authUid: r['auth_uid'] as String?,
        photoPath: r['photo_path'] as String?,
      );

  Future<List<AppUser>> listUsers() async {
    final d = await db;
    final rows = await d.query('users', orderBy: 'name ASC');
    return rows.map(_userFromRow).toList();
  }

  Future<AppUser?> getUserById(String id) async {
    final d = await db;
    final rows = await d.query('users', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _userFromRow(rows.first);
  }

  /// Buat pengguna baru (hanya Super Admin). Username unik, password kuat.
  Future<String> createUser({
    required String name,
    required String username,
    required String email,
    required String password,
    required String role,
    String? unit,
    required AppUser by,
  }) async {
    final cleanName = name.trim();
    final cleanUsername = username.trim().toLowerCase();
    final cleanEmail = email.trim().toLowerCase();
    if (cleanName.isEmpty) throw StateError('Nama tidak boleh kosong.');
    if (!isValidUsername(cleanUsername)) throw StateError('Username harus 3–30 karakter: huruf kecil, angka, titik, underscore, atau dash.');
    if (!isStrongPassword(password)) throw StateError('Password minimal 8 karakter dan mengandung huruf + angka.');
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) throw StateError('Email tidak valid.');
    const roles = {'bendahara', 'ketua', 'auditor', 'unit_admin', 'super_admin'};
    if (!roles.contains(role)) throw StateError('Peran tidak dikenal.');
    final d = await db;
    final dupUser = await d.query('users', where: 'LOWER(username) = ?', whereArgs: [cleanUsername]);
    if (dupUser.isNotEmpty) throw StateError('Username "$cleanUsername" sudah dipakai.');
    final dupEmail = await d.query('users', where: 'LOWER(email) = ?', whereArgs: [cleanEmail]);
    if (dupEmail.isNotEmpty) throw StateError('Email "$cleanEmail" sudah dipakai.');
    final id = _id('u');
    await d.insert('users', {
      'id': id, 'name': cleanName, 'email': cleanEmail, 'username': cleanUsername,
      'password_hash': hashPassword(password, id), 'salt': id,
      'role': role, 'unit': unit, 'active': 1, 'created_at': _now(),
    });
    await audit(by.id, by.name, 'Buat pengguna $cleanName (@$cleanUsername, $role)', 'Pengguna', recordId: id);
    return id;
  }

  /// Ubah profil pengguna (hanya Super Admin): nama, username, email, peran,
  /// unit, aktif/nonaktif. Username & email harus tetap unik.
  Future<void> updateUser({
    required String id,
    required String name,
    required String username,
    required String email,
    required String role,
    String? unit,
    required bool active,
    required AppUser by,
  }) async {
    final cleanName = name.trim();
    final cleanUsername = username.trim().toLowerCase();
    final cleanEmail = email.trim().toLowerCase();
    if (cleanName.isEmpty) throw StateError('Nama tidak boleh kosong.');
    if (!isValidUsername(cleanUsername)) throw StateError('Username harus 3–30 karakter: huruf kecil, angka, titik, underscore, atau dash.');
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) throw StateError('Email tidak valid.');
    final d = await db;
    final cur = await d.query('users', where: 'id = ?', whereArgs: [id]);
    if (cur.isEmpty) throw StateError('Pengguna tidak ditemukan.');
    final dupUser = await d.query('users', where: 'LOWER(username) = ? AND id != ?', whereArgs: [cleanUsername, id]);
    if (dupUser.isNotEmpty) throw StateError('Username "$cleanUsername" sudah dipakai.');
    final dupEmail = await d.query('users', where: 'LOWER(email) = ? AND id != ?', whereArgs: [cleanEmail, id]);
    if (dupEmail.isNotEmpty) throw StateError('Email "$cleanEmail" sudah dipakai.');
    await d.update('users', {
      'name': cleanName, 'username': cleanUsername, 'email': cleanEmail,
      'role': role, 'unit': unit, 'active': active ? 1 : 0,
    }, where: 'id = ?', whereArgs: [id]);
    // v1.3.0: username berubah → email sintetis Auth ikut berubah
    // (akun Auth lama terikat username lama), jadi keterhubungan Auth
    // direset — pengguna didaftarkan ulang otomatis saat login online
    // berikutnya dengan username baru.
    final oldUsername = (cur.first['username'] as String?) ?? '';
    if (oldUsername.toLowerCase() != cleanUsername) {
      await setAuthState(id, status: 'unregistered', clearUid: true);
    }
    await audit(by.id, by.name, 'Ubah pengguna $cleanName (@$cleanUsername, $role)', 'Pengguna', recordId: id);
  }

  /// Ubah nama sendiri (profil). Username hanya bisa diubah admin.
  Future<void> updateOwnName(String userId, String name, AppUser by) async {
    final clean = name.trim();
    if (clean.isEmpty) throw StateError('Nama tidak boleh kosong.');
    final d = await db;
    await d.update('users', {'name': clean}, where: 'id = ?', whereArgs: [userId]);
    await audit(by.id, by.name, 'Ubah nama profil menjadi $clean', 'Profil');
  }

  /// Ubah password sendiri: password lama harus benar, password baru kuat.
  /// v1.3.0: bila akun Auth pengguna ini sudah terdaftar, kata sandi Auth
  /// (yang lama) kini berbeda dengan kata sandi lokal → status menjadi
  /// 'out_of_sync'; UI (Ubah Password) mencoba menghubungkan ulang
  /// langsung dengan kata sandi lama, atau pengguna menghubungkan ulang
  /// di login berikutnya.
  Future<void> changePassword(String userId, String oldPassword, String newPassword) async {
    if (!isStrongPassword(newPassword)) throw StateError('Password baru minimal 8 karakter dan mengandung huruf + angka.');
    final d = await db;
    final rows = await d.query('users', where: 'id = ?', whereArgs: [userId]);
    if (rows.isEmpty) throw StateError('Pengguna tidak ditemukan.');
    final r = rows.first;
    if (hashPassword(oldPassword, r['salt'] as String) != r['password_hash']) {
      throw StateError('Password lama salah.');
    }
    await d.update('users', {'password_hash': hashPassword(newPassword, r['salt'] as String)}, where: 'id = ?', whereArgs: [userId]);
    if ((r['auth_status'] as String?) == 'registered') {
      await setAuthState(userId, status: 'out_of_sync');
    }
    await audit(userId, r['name'] as String, 'Ubah password sendiri', 'Profil', recordId: userId);
  }

  /// Reset password pengguna (hanya Super Admin). Password baru kuat.
  /// v1.3.0: bila akun Auth pengguna ini sudah terdaftar, status menjadi
  /// 'out_of_sync' (aplikasi tanpa service_role TIDAK BISA mengubah kata
  /// sandi Auth pengguna lain) — pengguna menghubungkan ulang di login
  /// berikutnya dengan kata sandi sinkronisasi lama. Bila belum
  /// terdaftar, UI (Kelola Pengguna) mencoba mendaftarkan dengan kata
  /// sandi baru saat online.
  Future<void> resetPassword(String userId, String newPassword, AppUser by) async {
    if (!isStrongPassword(newPassword)) throw StateError('Password baru minimal 8 karakter dan mengandung huruf + angka.');
    final d = await db;
    final rows = await d.query('users', where: 'id = ?', whereArgs: [userId]);
    if (rows.isEmpty) throw StateError('Pengguna tidak ditemukan.');
    await d.update('users', {'password_hash': hashPassword(newPassword, rows.first['salt'] as String)}, where: 'id = ?', whereArgs: [userId]);
    if ((rows.first['auth_status'] as String?) == 'registered') {
      await setAuthState(userId, status: 'out_of_sync');
    }
    await audit(by.id, by.name, 'Reset password pengguna ${rows.first['name']}', 'Pengguna', recordId: userId);
  }

  // ================= DASHBOARD (dihitung dari data nyata) =================
  // Pindah Saldo antar unit DIKECUALIKAN dari total pemasukan/pengeluaran
  // (v1.0.9): itu bukan uang masuk/keluar yayasan, hanya pindah antar unit —
  // kalau dihitung, total pemasukan & pengeluaran membengkak padahal saldo
  // global tidak berubah. Saldo per unit TETAP menghitungnya (lihat
  // unitBalances): kaki keluar mengurangi unit asal, kaki masuk menambah
  // unit tujuan.
  Future<({int income, int expense, int balance})> summary() async {
    final d = await db;
    Future<int> sum(String type) async {
      final r = await d.rawQuery(
          "SELECT COALESCE(SUM(amount),0) AS t FROM transactions WHERE type=? AND status='tercatat' "
          "AND category NOT IN ('Pindah Saldo', 'Reversal Pindah Saldo')", [type]);
      return (r.first['t'] as num).toInt();
    }
    final income = await sum('pemasukan');
    final expense = await sum('pengeluaran');
    final bal = await d.rawQuery('SELECT COALESCE(SUM(current_balance),0) AS t FROM cash_bank_accounts WHERE active=1');
    // v1.2.4: saldo global = saldo rekening + saldo awal unit. Saldo awal
    // unit adalah dana yang sudah dimiliki unit sebelum pencatatan di
    // aplikasi (belum tercermin di saldo rekening) — tanpa ini, Saldo
    // Dashboard tidak sama dengan Global di halaman Unit/Lembaga begitu saldo
    // awal unit diisi. JANGAN mencatat dana yang sama juga sebagai saldo
    // awal rekening (akan terhitung ganda).
    final unitOpen = await d.rawQuery('SELECT COALESCE(SUM(opening_balance),0) AS t FROM master_units WHERE active=1');
    return (income: income, expense: expense, balance: (bal.first['t'] as num).toInt() + (unitOpen.first['t'] as num).toInt());
  }

  Future<List<({String label, int income, int expense})>> monthly(int year) async {
    final d = await db;
    final rows = await d.rawQuery(
      "SELECT strftime('%m', date) AS m, type, COALESCE(SUM(amount),0) AS t "
      "FROM transactions WHERE status='tercatat' AND strftime('%Y', date)=? "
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
  /// Daftar transaksi dengan filter terpusat (v1.2.0). Semua layar
  /// (Transaksi, Grafik, Analisis Kategori, Laporan) memakai filter yang
  /// sama supaya hasilnya konsisten. Tanggal 'yyyy-MM-dd' dibanding string.
  Future<List<Tx>> listTransactionsFiltered(TxFilter f) async {
    final d = await db;
    final where = <String>[];
    final args = <Object?>[];
    if (f.type != 'semua') { where.add('type = ?'); args.add(f.type); }
    if (f.unit != 'Semua') { where.add('unit = ?'); args.add(f.unit); }
    if (f.category != 'Semua') { where.add('category = ?'); args.add(f.category); }
    final r = f.dateRange;
    if (r != null) {
      where.add('date >= ? AND date <= ?');
      args.addAll([r.start, r.end]);
    }
    if (f.query.trim().isNotEmpty) {
      where.add('(number LIKE ? OR category LIKE ? OR party LIKE ? OR description LIKE ?)');
      final q = '%${f.query.trim()}%';
      args.addAll([q, q, q, q]);
    }
    final rows = await d.query('transactions',
        where: where.isEmpty ? null : where.join(' AND '), whereArgs: args.isEmpty ? null : args,
        orderBy: 'date DESC, created_at DESC');
    return rows.map(_txFromRow).toList();
  }

  /// Total hasil filter (pemasukan, pengeluaran, jumlah transaksi) —
  /// ditampilkan di atas daftar supaya Bendahara langsung tahu totalnya.
  Future<({int income, int expense, int count})> filteredTotals(TxFilter f) async {
    final list = await listTransactionsFiltered(f);
    var income = 0, expense = 0;
    for (final t in list) {
      if (isInternalTransfer(t.category)) continue;
      if (t.isIncome) { income += t.amount; } else { expense += t.amount; }
    }
    return (income: income, expense: expense, count: list.length);
  }

  Future<List<Tx>> listTransactions({String filter = 'semua', String query = '', String unit = 'Semua'}) async {
    return listTransactionsFiltered(TxFilter(type: filter, query: query, unit: unit));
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

  /// Saldo unit = saldo awal unit + pemasukan − pengeluaran TERCATAT
  /// untuk unit itu (v1.2.4: saldo awal ditambahkan).
  /// Dipakai validasi (pengeluaran tidak boleh melebihi saldo unit) dan
  /// tampilan sisa saldo di form — karena memakai fungsi ini, validasi
  /// otomatis mengizinkan pengeluaran sampai sebesar saldo awal unit.
  /// Bila [exec] diisi, query berjalan di DALAM transaksi DB itu (dipakai
  /// saat pencatatan, supaya cek & posting atomik).
  /// Kaki Pindah Saldo ikut dihitung (keluar mengurangi asal, masuk menambah
  /// tujuan), begitu pula reversal — jadi saldo unit selalu konsisten dengan
  /// transaksi yang sudah tercatat.
  /// Unit yang tidak ada di Master Data (nama lama di transaksi) dihitung
  /// dengan saldo awal 0.
  Future<int> _unitBalance(DatabaseExecutor exec, String unit) async {
    final r = await exec.rawQuery(
      "SELECT COALESCE(SUM(CASE WHEN type='pemasukan' THEN amount ELSE -amount END),0) AS t "
      "FROM transactions WHERE status='tercatat' AND unit=?", [unit]);
    final net = (r.first['t'] as num).toInt();
    final o = await exec.query('master_units',
        columns: ['opening_balance'], where: 'name = ?', whereArgs: [unit], limit: 1);
    final opening = o.isEmpty ? 0 : (o.first['opening_balance'] as num?)?.toInt() ?? 0;
    return opening + net;
  }

  /// Saldo unit saat ini (saldo awal unit + transaksi yang sudah tercatat).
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

  /// Saldo per unit untuk Dashboard & Laporan (v1.0.9, saldo awal v1.2.4).
  /// - [units]: saldo semua unit aktif dari Master Data (termasuk yang 0),
  ///   plus unit lain yang muncul di transaksi (nama unit lama pada data
  ///   contoh) supaya totalnya = saldo global.
  /// - Satu baris unit: saldo_awal_unit + pemasukan_tercatat − pengeluaran_tercatat.
  /// - [total]: jumlah saldo semua unit (SUDAH termasuk saldo awal unit).
  /// - [opening]: total saldo awal rekening aktif.
  /// - [global]: total + opening.
  /// IDENTITAS SALDO GLOBAL (v1.2.4) — rumus pastinya:
  ///   global = Σ_unit (saldo_awal_unit + pemasukan_tercatat − pengeluaran_tercatat)
  ///          + Σ_rekening_aktif (saldo_awal_rekening)
  ///        = total + opening.
  /// CATATAN: karena total kini mencakup saldo awal unit, global SAMA
  /// dengan `summary().balance` (Σ current_balance rekening aktif +
  /// Σ saldo awal unit aktif). Saldo awal unit adalah dana yang sudah
  /// dimiliki unit sebelum pencatatan di aplikasi dan belum tercermin di
  /// saldo rekening; JANGAN mencatat dana yang sama juga sebagai saldo
  /// awal rekening (akan terhitung ganda di global).
  Future<({
    List<UnitBalance> units, int total, int opening, int global,
  })> unitBalances() async {
    final d = await db;
    final masterUnits = await listMasterUnits();
    final units = masterUnits.where((u) => u.active).map((u) => u.name).toList();
    final openings = {for (final u in masterUnits) u.name: u.openingBalance};
    final rows = await d.rawQuery(
      "SELECT unit, type, COALESCE(SUM(amount),0) AS t FROM transactions "
      "WHERE status='tercatat' GROUP BY unit, type");
    final balances = unitBalancesFromRows(
      rows.map((r) => (unit: r['unit'] as String, type: r['type'] as String, amount: (r['t'] as num).toInt())).toList(),
      units,
      openingBalances: openings);
    final total = balances.fold<int>(0, (a, b) => a + b.balance);
    final open = await d.rawQuery('SELECT COALESCE(SUM(opening_balance),0) AS t FROM cash_bank_accounts WHERE active=1');
    final opening = (open.first['t'] as num).toInt();
    return (units: balances, total: total, opening: opening, global: total + opening);
  }

  /// Simpan transaksi BARU — langsung TERCATAT (v1.1.0): tidak ada lagi
  /// Draft/Diajukan/Disetujui. Jurnal double-entry + pergerakan kas
  /// diposting SEKALIGUS dalam satu transaksi DB (atomik) supaya saldo
  /// selalu konsisten dengan transaksi yang tercatat.
  Future<String> insertTx(Tx tx, AppUser by) async {
    final d = await db;
    // Rekening default bila pemanggil tidak mengisi (form v1.0.9 tidak lagi
    // menanyakan rekening) — jurnal & saldo tetap berjalan seperti biasa.
    final acc = tx.accountId.isEmpty ? await defaultAccount() : (id: tx.accountId, name: tx.accountName);
    final id = _id('trx');
    final number = await nextTxNumber();
    final now = _now();
    await d.transaction((txn) async {
      // Disiplin anggaran (v1.0.9): pengeluaran TIDAK BOLEH melebihi saldo unit
      // — berlaku untuk SEMUA peran, tanpa pengecualian. Cek di DALAM
      // transaksi DB supaya cek & posting atomik.
      if (tx.type == 'pengeluaran') {
        final bal = await _unitBalance(txn, tx.unit);
        if (tx.amount > bal) {
          throw StateError('Saldo unit ${tx.unit} tidak mencukupi: tersedia ${formatRp(bal)}, dibutuhkan ${formatRp(tx.amount)}. Catat pemasukan untuk unit ini dulu, atau kurangi jumlahnya.');
        }
      }
      final t = Tx(id: id, number: number, type: tx.type, category: tx.category,
          party: tx.party, unit: tx.unit, amount: tx.amount,
          paymentMethod: tx.paymentMethod, accountId: acc.id, accountName: acc.name,
          date: tx.date, description: tx.description,
          attachmentPath: tx.attachmentPath, attachmentName: tx.attachmentName,
          status: 'tercatat', createdBy: by.id, createdByName: by.name, isSeed: 0);
      await txn.insert('transactions', {
        'id': id, 'number': number, 'type': tx.type, 'category': tx.category,
        'party': tx.party, 'unit': tx.unit, 'amount': tx.amount,
        'payment_method': tx.paymentMethod, 'account_id': acc.id,
        'account_name': acc.name, 'date': tx.date, 'description': tx.description,
        'attachment_path': tx.attachmentPath, 'attachment_name': tx.attachmentName,
        'status': 'tercatat', 'created_by': by.id, 'created_by_name': by.name,
        'is_seed': 0, 'created_at': now, 'updated_at': now,
      });
      await _postJournalAndCash(txn, t);
    });
    await audit(by.id, by.name, 'Catat transaksi $number (${tx.type} ${formatRp(tx.amount)})', 'Transaksi', recordId: id);
    await notify('Transaksi tercatat: $number', '${by.name} mencatat ${tx.type} ${tx.category} ${formatRp(tx.amount)} (${tx.unit}).', txId: id);
    return id;
  }

  /// Posting jurnal double-entry + update saldo kas/bank untuk satu
  /// transaksi TERCATAT. Dipanggil di DALAM transaksi DB (insertTx,
  /// transferBetweenUnits, pembayaran piutang/utang).
  Future<void> _postJournalAndCash(Transaction txn, Tx tx) async {
    final lines = journalFor(tx);
    if (!isJournalBalanced(lines.map((l) => (debit: l.debit, credit: l.credit)).toList())) {
      throw StateError('Jurnal tidak seimbang — pencatatan dibatalkan.');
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
  /// keduanya seimbang; (3) kedua kaki langsung TERCATAT bersamaan (v1.1.0).
  /// Konsekuensi yang disadari:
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
        'status': 'tercatat', 'created_by': by.id, 'created_by_name': by.name,
        'is_seed': 0, 'created_at': now, 'updated_at': now,
      });
      final inNumber = await _nextTxNumberTxn(txn);
      await txn.insert('transactions', {
        'id': inId, 'number': inNumber, 'type': 'pemasukan', 'category': 'Pindah Saldo',
        'party': null, 'unit': to, 'amount': amount,
        'payment_method': 'Tunai', 'account_id': acc.id, 'account_name': acc.name,
        'date': date, 'description': desc,
        'attachment_path': attachmentPath, 'attachment_name': attachmentName,
        'status': 'tercatat', 'created_by': by.id, 'created_by_name': by.name,
        'is_seed': 0, 'created_at': now, 'updated_at': now,
      });
      // Kedua kaki langsung TERCATAT: jurnal + kas diposting di sini juga
      // (rekening default yang sama — saldo rekening bersih nol).
      final outTx = Tx(id: outId, number: outNumber, type: 'pengeluaran', category: 'Pindah Saldo',
          party: null, unit: from, amount: amount, paymentMethod: 'Tunai',
          accountId: acc.id, accountName: acc.name, date: date, description: desc,
          status: 'tercatat', createdBy: by.id, createdByName: by.name);
      final inTx = Tx(id: inId, number: inNumber, type: 'pemasukan', category: 'Pindah Saldo',
          party: null, unit: to, amount: amount, paymentMethod: 'Tunai',
          accountId: acc.id, accountName: acc.name, date: date, description: desc,
          status: 'tercatat', createdBy: by.id, createdByName: by.name);
      await _postJournalAndCash(txn, outTx);
      await _postJournalAndCash(txn, inTx);
      await txn.insert('audit_logs', {
        'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
        'action': 'Buat pindah saldo $pairCode: $from → $to ${formatRp(amount)}',
        'module': 'Transaksi', 'record_id': outId, 'detail': note, 'created_at': now,
      });
    });
    return (pairCode: pairCode, outId: outId, inId: inId);
  }

  // ================= PIUTANG & UTANG (v1.0.3, Phase 5) =================
  // Aturan: piutang/utang yang BELUM dibayar TIDAK dihitung sebagai kas.
  // Pembayaran langsung TERCATAT (v1.1.0): kas bergerak saat dibayar.
  // Sisa berkurang saat pembayaran DICATAT, dan dikembalikan bila transaksi
  // pembayaran dibatalkan lewat reversal (lihat _restorePaymentLink).

  Future<String> _nextTxNumberTxn(Transaction txn) async {
    final y = DateTime.now().year;
    final r = await txn.rawQuery('SELECT COUNT(*) AS c FROM transactions WHERE number LIKE ?', ['TRX-$y-%']);
    final n = (r.first['c'] as num).toInt() + 1;
    return 'TRX-$y-${n.toString().padLeft(4, '0')}';
  }

  /// Kembalikan sisa piutang/utang bila transaksi pembayaran dibatalkan
  /// lewat reversal. Dipanggil di DALAM transaksi DB (reverseTx).
  /// Hanya berlaku bila pembayaran masih berstatus 'tercatat'.
  Future<void> _restorePaymentLink(Transaction txn, String txId, int amount) async {
    final rp = await txn.query('receivable_payments', where: 'tx_id = ?', whereArgs: [txId]);
    if (rp.isNotEmpty) {
      final p = rp.first;
      if ((p['status'] as String) == 'tercatat') {
        await txn.rawUpdate('UPDATE receivables SET paid_amount = paid_amount - ? WHERE id = ?', [amount, p['receivable_id']]);
        await txn.update('receivable_payments', {'status': 'dibatalkan'}, where: 'id = ?', whereArgs: [p['id']]);
      }
      return;
    }
    final pp = await txn.query('payable_payments', where: 'tx_id = ?', whereArgs: [txId]);
    if (pp.isNotEmpty) {
      final p = pp.first;
      if ((p['status'] as String) == 'tercatat') {
        await txn.rawUpdate('UPDATE payables SET paid_amount = paid_amount - ? WHERE id = ?', [amount, p['payable_id']]);
        await txn.update('payable_payments', {'status': 'dibatalkan'}, where: 'id = ?', whereArgs: [p['id']]);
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
  /// dibuat — langsung TERCATAT (v1.1.0): kas masuk saat itu juga.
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
        'tx_id': txId, 'status': 'tercatat',
        'created_by': by.id, 'created_by_name': by.name, 'created_at': _now(),
      });
      await txn.rawUpdate('UPDATE receivables SET paid_amount = paid_amount + ? WHERE id = ?', [amount, receivableId]);
      await txn.insert('transactions', {
        'id': txId, 'number': number, 'type': 'pemasukan', 'category': 'Pembayaran Piutang',
        'party': rcv.party, 'unit': rcv.unit, 'amount': amount,
        'payment_method': method, 'account_id': accountIdResolved, 'account_name': accName,
        'date': date,
        'description': 'Pembayaran piutang ${rcv.category} — ${rcv.party} (sisa setelah ini: ${formatRp(rcv.remaining - amount)})',
        'status': 'tercatat', 'created_by': by.id, 'created_by_name': by.name,
        'is_seed': 0, 'created_at': _now(), 'updated_at': _now(),
      });
      // Kas langsung bergerak: jurnal + saldo rekening diposting di sini.
      final payTx = Tx(id: txId, number: number, type: 'pemasukan', category: 'Pembayaran Piutang',
          party: rcv.party, unit: rcv.unit, amount: amount, paymentMethod: method,
          accountId: accountIdResolved, accountName: accName, date: date,
          description: 'Pembayaran piutang ${rcv.category} — ${rcv.party} (sisa setelah ini: ${formatRp(rcv.remaining - amount)})',
          status: 'tercatat', createdBy: by.id, createdByName: by.name);
      await _postJournalAndCash(txn, payTx);
      await txn.insert('audit_logs', {
        'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
        'action': 'Bayar piutang ${rcv.party} ${formatRp(amount)} -> $number (Tercatat)',
        'module': 'Piutang', 'record_id': receivableId, 'detail': null, 'created_at': _now(),
      });
    });
    await notify('Pembayaran piutang tercatat: $number', '${by.name} mencatat pembayaran piutang ${rcv.party} ${formatRp(amount)}.', txId: null);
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
  /// dibuat — langsung TERCATAT (v1.1.0): kas keluar saat itu juga.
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
        'tx_id': txId, 'status': 'tercatat',
        'created_by': by.id, 'created_by_name': by.name, 'created_at': _now(),
      });
      await txn.rawUpdate('UPDATE payables SET paid_amount = paid_amount + ? WHERE id = ?', [amount, payableId]);
      await txn.insert('transactions', {
        'id': txId, 'number': number, 'type': 'pengeluaran', 'category': 'Pembayaran Utang',
        'party': pbl.party, 'unit': pbl.unit, 'amount': amount,
        'payment_method': method, 'account_id': accountIdResolved, 'account_name': accName,
        'date': date,
        'description': 'Pembayaran utang ${pbl.category} — ${pbl.party} (sisa setelah ini: ${formatRp(pbl.remaining - amount)})',
        'status': 'tercatat', 'created_by': by.id, 'created_by_name': by.name,
        'is_seed': 0, 'created_at': _now(), 'updated_at': _now(),
      });
      // Kas langsung bergerak: jurnal + saldo rekening diposting di sini.
      final payTx = Tx(id: txId, number: number, type: 'pengeluaran', category: 'Pembayaran Utang',
          party: pbl.party, unit: pbl.unit, amount: amount, paymentMethod: method,
          accountId: accountIdResolved, accountName: accName, date: date,
          description: 'Pembayaran utang ${pbl.category} — ${pbl.party} (sisa setelah ini: ${formatRp(pbl.remaining - amount)})',
          status: 'tercatat', createdBy: by.id, createdByName: by.name);
      await _postJournalAndCash(txn, payTx);
      await txn.insert('audit_logs', {
        'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
        'action': 'Bayar utang ${pbl.party} ${formatRp(amount)} -> $number (Tercatat)',
        'module': 'Utang', 'record_id': payableId, 'detail': null, 'created_at': _now(),
      });
    });
    await notify('Pembayaran utang tercatat: $number', '${by.name} mencatat pembayaran utang ${pbl.party} ${formatRp(amount)}.', txId: null);
    return number;
  }

  // ================= REKONSILIASI (v1.0.3, Phase 5) =================
  // Rekonsiliasi HANYA mencatat selisih — TIDAK PERNAH mengubah saldo.
  // Perbaikan saldo hanya lewat transaksi koreksi yang tercatat.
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

  /// Laporan Arus Kas formal (v1.0.6): dihitung dari transaksi TERCATAT
  /// pada rentang [start, end) (tanggal YYYY-MM-DD).
  /// v1.1.0: Laporan TIDAK lagi menampilkan Arus Kas — metode ini dipertahankan
  /// karena `opening` (saldo awal periode) dipakai Rincian Transaksi.
  /// Perhitungan lengkapnya tetap benar bila suatu saat dibutuhkan lagi.
  /// - Pindah Saldo antar unit DIKECUALIKAN (v1.0.9): bukan arus kas masuk/
  ///   keluar yayasan — kalau dihitung, arus operasi membengkak padahal
  ///   bersihnya nol.
  /// - Klasifikasi per kategori (contains, tak peduli huruf besar/kecil):
  ///   didahulukan Pendanaan (Pinjaman / Hibah Modal) lalu Investasi
  ///   (Aset / Peralatan / Investasi), sisanya Operasi. Kategori
  ///   'Reversal ...' ikut klasifikasi asalnya (membalikkan arus asal).
  /// - Pembayaran piutang/utang TIDAK dihitung ganda: pembayarannya sudah
  ///   menjadi transaksi (langsung Tercatat) dan masuk lewat sini.
  /// - Transfer internal tidak mengubah total kas (pindah antar rekening).
  /// - Saldo awal dihitung MANDIRI (saldo awal rekening + arus bersih
  ///   transaksi tercatat SEBELUM periode), bukan dari saldo akhir,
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
      "WHERE status='tercatat' AND date >= ? AND date < ? "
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
      "FROM transactions WHERE status='tercatat' AND date < ? "
      "AND category NOT IN ('Pindah Saldo', 'Reversal Pindah Saldo')", [start]);
    // v1.2.4: saldo awal periode juga mencakup saldo awal unit (aktif),
    // supaya Saldo Awal + arus bersih = Saldo Akhir yang sama dengan
    // summary().balance, dan `check` tetap menguji rekonsiliasi.
    final unitOpen = await d.rawQuery('SELECT COALESCE(SUM(opening_balance),0) AS t FROM master_units WHERE active=1');
    final opening = (openBal.first['t'] as num).toInt() + (before.first['t'] as num).toInt() + (unitOpen.first['t'] as num).toInt();
    final bal = await d.rawQuery('SELECT COALESCE(SUM(current_balance),0) AS t FROM cash_bank_accounts WHERE active=1');
    final closing = (bal.first['t'] as num).toInt() + (unitOpen.first['t'] as num).toInt();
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

  /// Reversal: transaksi yang sudah tercatat TIDAK dihapus/diedit diam-diam.
  /// Dibuat transaksi reversal berlawanan + jurnal pembalik, saldo dikembalikan.
  /// v1.2.0: reversal adalah koreksi ADMIN — hanya Super Admin yang boleh
  /// memanggilnya langsung; Bendahara mengajukan permintaan perubahan.
  Future<void> reverseTx(String txId, AppUser by, {String? note}) async {
    final d = await db;
    await d.transaction((txn) async {
      await _reverseInTxn(txn, txId, by, note: note);
    });
  }

  /// Reversal di DALAM transaksi DB (dipakai reverseTx & persetujuan hapus
  /// permintaan perubahan — supaya reversal + keputusan tercatat atomik).
  Future<void> _reverseInTxn(Transaction txn, String txId, AppUser by, {String? note}) async {
    final rows = await txn.query('transactions', where: 'id = ?', whereArgs: [txId]);
    if (rows.isEmpty) throw StateError('Transaksi tidak ditemukan.');
    final tx = _txFromRow(rows.first);
    if (tx.status != 'tercatat') throw StateError('Hanya transaksi Tercatat yang bisa direversal.');
    if (tx.reversedBy != null) throw StateError('Transaksi ini sudah pernah direversal.');
    // Pasangan kaki transfer (bila ini kaki Pindah Saldo): reversal juga
    // berpasangan — membalik satu kaki saja akan menggelembungkan saldo
    // global sebesar jumlah transfer.
    Tx? sibling;
    final pairCode = transferPairCodeOf(tx.description);
    if (tx.category == 'Pindah Saldo' && pairCode != null) {
      final srows = await txn.query('transactions',
          where: "category = 'Pindah Saldo' AND description LIKE ? AND id != ?",
          whereArgs: ['%[$pairCode]%', txId]);
      if (srows.isNotEmpty) sibling = _txFromRow(srows.first);
    }
    if (sibling != null) {
      if (sibling.status != 'tercatat') throw StateError('Pasangan pindah saldo berstatus ${sibling.status} — reversal harus dari pasangan yang sudah tercatat.');
      if (sibling.reversedBy != null) throw StateError('Pasangan pindah saldo sudah pernah direversal.');
    }
    await _reverseOne(txn, tx, by, note: note);
    if (sibling != null) await _reverseOne(txn, sibling, by, note: note);
  }

  /// Balik SATU transaksi yang sudah tercatat (dipanggil reverseTx; untuk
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
        'status': 'tercatat', 'created_by': by.id, 'created_by_name': by.name,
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
      await _restorePaymentLink(txn, tx.id, tx.amount);
      await txn.insert('audit_logs', {
        'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
        'action': 'Reversal ${tx.number} -> $revNumber (saldo dikembalikan ${formatRp(tx.amount)})',
        'module': 'Transaksi', 'record_id': tx.id, 'detail': note, 'created_at': _now(),
      });
  }

  // ================= PERMINTAAN PERUBAHAN (v1.2.0) =================
  // Bendahara TIDAK bisa langsung edit/hapus transaksi tercatat — ia
  // mengajukan permintaan (dengan alasan); Admin/Super Admin menyetujui
  // atau menolak. Pencatatan BARU tetap langsung Tercatat tanpa
  // persetujuan — yang butuh admin hanyalah PERUBAHAN/PENGHAPUSAN.
  // Audit trail: siapa mengajukan, siapa menyetujui/menolak, kapan.

  ChangeRequest _crFromRow(Map<String, Object?> r) => ChangeRequest(
        id: r['id'] as String, txId: r['tx_id'] as String, txNumber: r['tx_number'] as String,
        action: r['action'] as String, requestedBy: r['requested_by'] as String,
        requestedByName: r['requested_by_name'] as String, reason: r['reason'] as String,
        status: r['status'] as String, decidedBy: r['decided_by'] as String?,
        decidedByName: r['decided_by_name'] as String?, decidedAt: r['decided_at'] as String?,
        newValuesJson: r['new_values_json'] as String?, createdAt: r['created_at'] as String);

  /// Ajukan permintaan ubah/hapus transaksi tercatat.
  /// [newValues] untuk aksi 'edit': {type, category, unit, date, description,
  /// amount, party} — nilai baru yang diminta. Untuk 'hapus' diisi null.
  Future<String> submitChangeRequest({
    required String txId,
    required String action,
    required String reason,
    Map<String, Object?>? newValues,
    required AppUser by,
  }) async {
    if (action != 'edit' && action != 'hapus') throw StateError('Aksi permintaan tidak dikenal.');
    final cleanReason = reason.trim();
    if (cleanReason.isEmpty) throw StateError('Alasan permintaan wajib diisi.');
    final d = await db;
    final tx = await getTx(txId);
    if (tx == null) throw StateError('Transaksi tidak ditemukan.');
    if (tx.status != 'tercatat') throw StateError('Hanya transaksi Tercatat yang bisa diajukan perubahannya.');
    if (tx.category == 'Pindah Saldo') {
      throw StateError('Pindah saldo tidak bisa diedit/dihapus lewat permintaan — minta Admin melakukan reversal.');
    }
    // Pembayaran piutang/utang terkait (ada tautan pembayaran) tidak bisa
    // diedit — mengubahnya akan merusak sisa piutang/utang.
    final rp = await d.query('receivable_payments', where: 'tx_id = ?', whereArgs: [txId], limit: 1);
    final pp = await d.query('payable_payments', where: 'tx_id = ?', whereArgs: [txId], limit: 1);
    if (rp.isNotEmpty || pp.isNotEmpty) {
      throw StateError('Transaksi ini adalah pembayaran piutang/utang — tidak bisa diedit/dihapus lewat permintaan.');
    }
    final pending = await d.query('change_requests', where: 'tx_id = ? AND status = ?', whereArgs: [txId, 'menunggu']);
    if (pending.isNotEmpty) throw StateError('Transaksi ini sudah punya permintaan perubahan yang masih menunggu keputusan Admin.');
    if (action == 'edit') {
      if (newValues == null) throw StateError('Nilai baru untuk pengubahan wajib diisi.');
      final amount = newValues['amount'];
      if (amount is! int || amount <= 0) throw StateError('Jumlah baru harus lebih dari Rp 0.');
      final cat = (newValues['category'] as String?) ?? '';
      final unit = (newValues['unit'] as String?) ?? '';
      if (cat.isEmpty || unit.isEmpty) throw StateError('Kategori dan unit baru wajib diisi.');
    }
    final id = _id('crq');
    await d.insert('change_requests', {
      'id': id, 'tx_id': txId, 'tx_number': tx.number, 'action': action,
      'requested_by': by.id, 'requested_by_name': by.name, 'reason': cleanReason,
      'status': 'menunggu', 'new_values_json': newValues == null ? null : jsonEncode(newValues),
      'created_at': _now(),
    });
    await audit(by.id, by.name,
        'Ajukan ${action == 'edit' ? 'perubahan' : 'penghapusan'} transaksi ${tx.number} (alasan: $cleanReason)',
        'Permintaan Perubahan', recordId: id, detail: txId);
    await notify('Permintaan ${action == 'edit' ? 'perubahan' : 'penghapusan'} ${tx.number}',
        '${by.name} mengajukan ${action == 'edit' ? 'perubahan' : 'penghapusan'} transaksi ${tx.number}. Alasan: $cleanReason', txId: txId);
    // v1.3.4: notifikasi SISTEM juga (muncul di bilah status; diam bila
    // izin belum diberikan). Fire-and-forget, tidak pernah throw.
    unawaited(LocalNotifications.showChangeRequestSubmitted(
      action: action,
      txNumber: tx.number,
      byName: by.name,
      reason: cleanReason,
    ));
    return id;
  }

  Future<List<ChangeRequest>> listChangeRequests({String? status}) async {
    final d = await db;
    final rows = await d.query('change_requests',
        where: status == null ? null : 'status = ?', whereArgs: status == null ? null : [status],
        orderBy: 'created_at DESC');
    return rows.map(_crFromRow).toList();
  }

  Future<int> pendingChangeRequestCount() async {
    final d = await db;
    final r = await d.rawQuery("SELECT COUNT(*) AS c FROM change_requests WHERE status = 'menunggu'");
    return (r.first['c'] as num).toInt();
  }

  /// Admin memutuskan permintaan. Menyetujui 'hapus' = reversal transaksi
  /// (transaksi TIDAK dihapus fisik — dibatalkan lewat reversal, seperti
  /// koreksi lainnya). Menyetujui 'edit' = terapkan nilai baru ke transaksi
  /// yang sama (jurnal lama dihapus, jurnal baru dibuat, saldo kas & unit
  /// disesuaikan) — semua dalam satu transaksi DB supaya atomik.
  Future<void> decideChangeRequest(String id, bool approve, AppUser by, {String? note}) async {
    final d = await db;
    final req = (await d.query('change_requests', where: 'id = ?', whereArgs: [id])).firstOrNull;
    if (req == null) throw StateError('Permintaan tidak ditemukan.');
    if ((req['status'] as String) != 'menunggu') throw StateError('Permintaan ini sudah diputuskan sebelumnya.');
    final cr = _crFromRow(req);
    final now = _now();
    await d.transaction((txn) async {
      if (approve && cr.action == 'hapus') {
        await _reverseInTxn(txn, cr.txId, by, note: 'Disetujui dari permintaan perubahan (${cr.reason})${note == null ? '' : ' — $note'}');
      } else if (approve && cr.action == 'edit') {
        await _applyEditInTxn(txn, cr, by);
      }
      await txn.update('change_requests', {
        'status': approve ? 'disetujui' : 'ditolak',
        'decided_by': by.id, 'decided_by_name': by.name, 'decided_at': now,
      }, where: 'id = ?', whereArgs: [id]);
      await txn.insert('audit_logs', {
        'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
        'action': '${approve ? 'Setujui' : 'Tolak'} permintaan ${cr.action == 'edit' ? 'perubahan' : 'penghapusan'} transaksi ${cr.txNumber} (diajukan ${cr.requestedByName}: ${cr.reason})${note == null ? '' : ' — Catatan: $note'}',
        'module': 'Permintaan Perubahan', 'record_id': id, 'detail': cr.txId, 'created_at': now,
      });
    });
    await notify('Permintaan ${cr.action == 'edit' ? 'perubahan' : 'penghapusan'} ${cr.txNumber} ${approve ? 'disetujui' : 'ditolak'}',
        'Admin ${by.name} ${approve ? 'menyetujui' : 'menolak'} permintaan ${cr.action == 'edit' ? 'perubahan' : 'penghapusan'} transaksi ${cr.txNumber} dari ${cr.requestedByName}.',
        txId: cr.txId);
    // v1.3.4: notifikasi SISTEM juga (muncul di bilah status; diam bila
    // izin belum diberikan). Fire-and-forget, tidak pernah throw.
    unawaited(LocalNotifications.showChangeRequestDecided(
      action: cr.action,
      txNumber: cr.txNumber,
      approved: approve,
      decidedByName: by.name,
      requestedByName: cr.requestedByName,
    ));
  }

  /// Terapkan nilai baru dari permintaan edit yang disetujui (di DALAM
  /// transaksi DB). Jurnal lama dihapus, baris transaksi diperbarui, jurnal
  /// baru + saldo kas diposting. Validasi saldo unit: bila jenis baru
  /// pengeluaran, jumlah baru tidak boleh melebihi saldo unit TANPA
  /// transaksi ini (saldo setelah efek transaksi lama dicabut).
  Future<void> _applyEditInTxn(Transaction txn, ChangeRequest cr, AppUser by) async {
    final rows = await txn.query('transactions', where: 'id = ?', whereArgs: [cr.txId]);
    if (rows.isEmpty) throw StateError('Transaksi tidak ditemukan.');
    final old = _txFromRow(rows.first);
    if (old.status != 'tercatat') throw StateError('Transaksi sudah tidak tercatat — tidak bisa diubah.');
    final vals = jsonDecode(cr.newValuesJson ?? '{}') as Map<String, dynamic>;
    final newType = (vals['type'] as String?) ?? old.type;
    final newCategory = (vals['category'] as String?) ?? old.category;
    final newUnit = (vals['unit'] as String?) ?? old.unit;
    final newDate = (vals['date'] as String?) ?? old.date;
    final newDesc = vals['description'] as String?;
    final newAmount = (vals['amount'] as num?)?.toInt() ?? old.amount;
    final newParty = vals['party'] as String?;
    if (newType != 'pemasukan' && newType != 'pengeluaran') throw StateError('Jenis transaksi baru tidak valid.');
    if (newAmount <= 0) throw StateError('Jumlah baru harus lebih dari Rp 0.');
    if (newCategory.isEmpty || newUnit.isEmpty) throw StateError('Kategori dan unit baru wajib diisi.');
    // Saldo unit tanpa transaksi ini (efek lama dicabut dulu).
    final oldSigned = old.isIncome ? old.amount : -old.amount;
    final unitBal = await _unitBalance(txn, newUnit);
    final balanceWithout = newUnit == old.unit ? unitBal - oldSigned : unitBal;
    if (newType == 'pengeluaran' && newAmount > balanceWithout) {
      throw StateError('Saldo unit $newUnit tidak mencukupi untuk jumlah baru: tersedia ${formatRp(balanceWithout)}, diminta ${formatRp(newAmount)}.');
    }
    // Cabut efek lama: hapus jurnal lama + kembalikan kas.
    await txn.delete('journal_lines', where: 'journal_id IN (SELECT id FROM journal_entries WHERE tx_id = ?)', whereArgs: [old.id]);
    await txn.delete('journal_entries', where: 'tx_id = ?', whereArgs: [old.id]);
    final oldDelta = old.isIncome ? old.amount : -old.amount;
    await txn.rawUpdate('UPDATE cash_bank_accounts SET current_balance = current_balance - ? WHERE id = ?', [oldDelta, old.accountId]);
    // Perbarui baris transaksi (nomor & id TETAP — ini edit, bukan transaksi baru).
    await txn.update('transactions', {
      'type': newType, 'category': newCategory, 'unit': newUnit, 'amount': newAmount,
      'date': newDate, 'description': newDesc, 'party': newParty, 'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [old.id]);
    final newTx = Tx(id: old.id, number: old.number, type: newType, category: newCategory,
        party: newParty, unit: newUnit, amount: newAmount, paymentMethod: old.paymentMethod,
        accountId: old.accountId, accountName: old.accountName, date: newDate,
        description: newDesc, status: 'tercatat', createdBy: old.createdBy, createdByName: old.createdByName);
    await _postJournalAndCash(txn, newTx);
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
      // Realisasi = total pengeluaran TERCATAT pada cakupan anggaran.
      // Cakupan 'Semua' (yayasan) mencakup semua unit; selain itu per unit.
      final q = unit == 'Semua'
          ? await d.rawQuery("SELECT COALESCE(SUM(amount),0) AS t FROM transactions WHERE type='pengeluaran' AND status='tercatat' AND strftime('%Y', date)=?", [year.toString()])
          : await d.rawQuery("SELECT COALESCE(SUM(amount),0) AS t FROM transactions WHERE type='pengeluaran' AND status='tercatat' AND unit=? AND strftime('%Y', date)=?", [unit, year.toString()]);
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
        active: (r['active'] as num).toInt() == 1,
        // `?? 0`: baris dari backup lama (sebelum v1.2.4) tidak punya kunci ini.
        openingBalance: (r['opening_balance'] as num?)?.toInt() ?? 0);

  Future<List<MasterUnit>> listMasterUnits() async {
    final d = await db;
    final rows = await d.query('master_units', orderBy: 'sort_order ASC, name ASC');
    return rows.map(_unitFromRow).toList();
  }

  /// Tambah unit/lembaga baru, dengan saldo awal (v1.2.4, default Rp 0).
  /// Saldo awal tidak boleh negatif — sama seperti saldo awal rekening.
  Future<void> addUnit(String name, AppUser by, {int openingBalance = 0}) async {
    final d = await db;
    final clean = name.trim();
    if (clean.isEmpty) throw StateError('Nama unit tidak boleh kosong.');
    if (openingBalance < 0) throw StateError('Saldo awal tidak boleh negatif.');
    final dup = await d.query('master_units', where: 'LOWER(name) = ?', whereArgs: [clean.toLowerCase()]);
    if (dup.isNotEmpty) throw StateError('Unit "$clean" sudah ada.');
    await d.insert('master_units', {'id': _id('mu'), 'name': clean, 'active': 1, 'sort_order': 999, 'opening_balance': openingBalance, 'created_at': _now()});
    await audit(by.id, by.name,
        openingBalance > 0
            ? 'Tambah unit/lembaga: $clean (saldo awal ${formatRp(openingBalance)})'
            : 'Tambah unit/lembaga: $clean',
        'Master Data');
  }

  /// Ubah nama unit dan/atau saldo awalnya (v1.2.4).
  /// [openingBalance] null = saldo awal TIDAK diubah (hanya nama).
  /// Perubahan saldo awal dicatat di audit log — saldo awal memengaruhi
  /// saldo unit & validasi pengeluaran, jadi perubahannya harus terlacak.
  Future<void> updateUnit(String id, String name, AppUser by, {int? openingBalance}) async {
    final d = await db;
    final clean = name.trim();
    if (clean.isEmpty) throw StateError('Nama unit tidak boleh kosong.');
    if (openingBalance != null && openingBalance < 0) throw StateError('Saldo awal tidak boleh negatif.');
    final cur = await d.query('master_units', where: 'id = ?', whereArgs: [id]);
    if (cur.isEmpty) throw StateError('Unit tidak ditemukan.');
    final dup = await d.query('master_units', where: 'LOWER(name) = ? AND id != ?', whereArgs: [clean.toLowerCase(), id]);
    if (dup.isNotEmpty) throw StateError('Unit "$clean" sudah ada.');
    final oldName = cur.first['name'] as String;
    final oldOpening = (cur.first['opening_balance'] as num?)?.toInt() ?? 0;
    final values = <String, Object?>{'name': clean};
    if (openingBalance != null) values['opening_balance'] = openingBalance;
    await d.update('master_units', values, where: 'id = ?', whereArgs: [id]);
    final changes = <String>[];
    if (clean != oldName) changes.add('Ubah unit $oldName → $clean');
    if (openingBalance != null && openingBalance != oldOpening) {
      changes.add('Ubah saldo awal unit $clean: ${formatRp(oldOpening)} → ${formatRp(openingBalance)}');
    }
    if (changes.isNotEmpty) {
      await audit(by.id, by.name, changes.join('; '), 'Master Data', recordId: id);
    }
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
  /// JAMINAN: yang dihapus HANYA baris bertanda is_seed=1 (transaksi,
  /// piutang, utang) + baris turunan yang menunjuk ke baris seed itu
  /// (pembayaran piutang/utang seed, jurnal dari transaksi seed).
  /// - Jurnal dihapus lewat "yatim" (tx_id sudah tidak ada di transactions),
  ///   BUKAN lewat pola deskripsi: baris lama `description LIKE 'Reversal%'`
  ///   DIHAPUS karena ikut menghapus jurnal reversal MILIK PENGGUNA
  ///   (deskripsi jurnal reversal adalah 'Reversal TRX-...'), padahal data
  ///   contoh tidak punya reversal sama sekali.
  /// - Lampiran (attachments): transaksi contoh tidak punya lampiran, dan
  ///   tabel attachments TIDAK punya penanda is_seed — yang dibersihkan
  ///   hanya lampiran YATIM (tx_id sudah tidak ada), jadi lampiran
  ///   transaksi asli tidak pernah tersentuh.
  /// - Anggaran contoh (bdg-1, Rp 300.000.000): SENGAJA TIDAK DIHAPUS.
  ///   Tabel budgets TIDAK punya kolom is_seed, jadi anggaran contoh tidak
  ///   bisa dibedakan dari anggaran buatan pengguna — menghapus lewat id
  ///   hardcode ('bdg-1') rapuh (id bisa muncul lagi dari backup lama).
  ///   Anggaran hanya angka rencana (tidak memengaruhi saldo), jadi
  ///   membiarkannya adalah pilihan yang aman; admin bisa menimpa/mengubah
  ///   anggarannya dari layar Anggaran. Sejak v1.2.4 instalasi baru sudah
  ///   tidak lagi men-seed anggaran contoh.
  /// - Saldo kas/bank TIDAK direset ke 0: dihitung ulang dari saldo awal
  ///   rekening + transaksi TERCATAT yang tersisa, supaya transaksi asli
  ///   pengguna tetap memengaruhi saldo dengan benar.
  Future<int> clearSeedData(AppUser by) async {
    final d = await db;
    var removed = 0;
    await d.transaction((txn) async {
      removed = await txn.delete('transactions', where: 'is_seed = 1');
      await txn.delete('receivable_payments', where: 'receivable_id IN (SELECT id FROM receivables WHERE is_seed = 1)');
      await txn.delete('receivables', where: 'is_seed = 1');
      await txn.delete('payable_payments', where: 'payable_id IN (SELECT id FROM payables WHERE is_seed = 1)');
      await txn.delete('payables', where: 'is_seed = 1');
      await txn.delete('journal_entries', where: "tx_id NOT IN (SELECT id FROM transactions)");
      await txn.delete('journal_lines', where: "journal_id NOT IN (SELECT id FROM journal_entries)");
      await txn.delete('attachments', where: "tx_id NOT IN (SELECT id FROM transactions)");
      // Hitung ulang saldo dari transaksi TERCATAT yang tersisa (bukan reset 0),
      // supaya transaksi asli pengguna tetap memengaruhi saldo dengan benar.
      await txn.rawUpdate('''UPDATE cash_bank_accounts SET current_balance = opening_balance +
        COALESCE((SELECT SUM(CASE WHEN type='pemasukan' THEN amount ELSE -amount END)
                  FROM transactions WHERE account_id = cash_bank_accounts.id AND status='tercatat'), 0)''');
      await txn.insert('audit_logs', {
        'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
        'action': 'Hapus data contoh ($removed transaksi) — saldo kas/bank dihitung ulang',
        'module': 'Pengaturan', 'record_id': null, 'detail': null, 'created_at': _now(),
      });
    });
    return removed;
  }

  // ================= SUPABASE SYNC (v1.2.5) =================
  // Dipakai SqliteSyncStore (lib/data/supabase_sync.dart) — mesin
  // sinkronisasi membaca/menulis tabel lewat tiga method generik ini.
  // upsertRows memakai INSERT ... ON CONFLICT(id) DO UPDATE SET
  // col=excluded.col — SENGAJA bukan INSERT OR REPLACE: REPLACE menghapus
  // baris lalu menyisipkan ulang, sehingga bisa menghapus baris lain
  // lewat UNIQUE lain (mis. transactions.number). Daftar kolom diambil
  // dari PRAGMA table_info saat upsert (dinamis, bukan hardcode).
  // Nama tabel divalidasi (huruf/angka/underscore) karena disisipkan ke SQL.

  static final RegExp _syncTableName = RegExp(r'^[A-Za-z0-9_]+$');

  void _checkSyncTable(String table) {
    if (!_syncTableName.hasMatch(table)) {
      throw ArgumentError('Nama tabel tidak valid: $table');
    }
  }

  /// Semua baris satu tabel (untuk push).
  Future<List<Map<String, Object?>>> dumpTable(String table) async {
    _checkSyncTable(table);
    final d = await db;
    final rows = await d.query(table);
    return rows.map((r) => Map<String, Object?>.from(r)).toList();
  }

  /// Satu baris berdasarkan id, atau null bila belum ada (untuk
  /// perbandingan konflik saat pull).
  Future<Map<String, Object?>?> getRowById(String table, String id) async {
    _checkSyncTable(table);
    final d = await db;
    final rows = await d.query(table, where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Map<String, Object?>.from(rows.first);
  }

  /// Sisipkan / timpa baris-baris berdasarkan id. Hanya kolom yang ada di
  /// tabel (PRAGMA) dan ada di baris yang ditulis; baris tanpa id dilewati.
  Future<void> upsertRows(String table, List<Map<String, Object?>> rows) async {
    _checkSyncTable(table);
    if (rows.isEmpty) return;
    final d = await db;
    final colsInfo = await d.rawQuery('PRAGMA table_info("$table")');
    final cols = colsInfo.map((c) => c['name'] as String).toSet();
    await d.transaction((txn) async {
      for (final row in rows) {
        final usable = <String, Object?>{};
        for (final c in cols) {
          if (row.containsKey(c)) usable[c] = row[c];
        }
        if (!usable.containsKey('id')) continue;
        final names = usable.keys.toList();
        final placeholders = List.filled(names.length, '?').join(', ');
        final columnList = names.map((c) => '"$c"').join(', ');
        final values = names.map((c) => usable[c]).toList();
        if (names.length == 1) {
          // Hanya id: tidak ada kolom untuk di-update.
          await txn.rawInsert(
              'INSERT INTO "$table" ($columnList) VALUES ($placeholders) '
              'ON CONFLICT(id) DO NOTHING',
              values);
        } else {
          final setClause = names
              .where((c) => c != 'id')
              .map((c) => '"$c"=excluded."$c"')
              .join(', ');
          await txn.rawInsert(
              'INSERT INTO "$table" ($columnList) VALUES ($placeholders) '
              'ON CONFLICT(id) DO UPDATE SET $setClause',
              values);
        }
      }
    });
  }

  // ================= BACKUP & PULIHKAN (v1.0.1) =================
  // Backup = satu file JSON berisi SEMUA data keuangan (transaksi, jurnal,
  // kas/bank, anggaran, audit log, notifikasi). Dipakai sebelum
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
    'change_requests',
  ];

  Future<Map<String, Object?>> exportBackup() async {
    final d = await db;
    final tables = <String, Object?>{};
    for (final t in _backupTables) {
      tables[t] = await d.query(t);
    }
    return {
      'app': 'yayasan-finance',
      'formatVersion': 4,
      'exportedAt': _now(),
      'tables': tables,
    };
  }

  /// Pulihkan dari file backup. MENGGANTI semua data saat ini dengan isi
  /// backup (bukan digabung) — UI wajib meminta konfirmasi dulu.
  /// Mengembalikan jumlah transaksi yang dipulihkan.
  Future<int> importBackup(Map<String, Object?> data, AppUser by) async {
    if (data['app'] != 'yayasan-finance') {
      throw StateError('File ini bukan backup DaFin.');
    }
    final tables = data['tables'];
    if (tables is! Map) throw StateError('Isi file backup tidak valid (tabel tidak ditemukan).');
    final d = await db;
    var txCount = 0;
    await d.transaction((txn) async {
      // Hapus data lama (anak dulu, baru induk) lalu isi dari backup.
      for (final t in ['journal_lines', 'journal_entries', 'approvals', 'attachments', 'transactions', 'budgets', 'cash_bank_accounts', 'notifications', 'audit_logs', 'organizational_units', 'organizations', 'receivable_payments', 'receivables', 'payable_payments', 'payables', 'reconciliations', 'master_categories', 'master_units', 'change_requests']) {
        await txn.delete(t);
      }
      const order = ['organizations', 'organizational_units', 'cash_bank_accounts', 'budgets', 'transactions', 'journal_entries', 'journal_lines', 'approvals', 'attachments', 'notifications', 'audit_logs', 'receivables', 'receivable_payments', 'payables', 'payable_payments', 'reconciliations', 'master_categories', 'master_units', 'change_requests'];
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
      final fv = data['formatVersion'];
      if (fv == null || (fv is num && fv < 3)) await _migrateOrgToDarulFiqhi(txn);
      // Backup lama (format v2/v3) masih berisi status lama (Draft/Diajukan/
      // Disetujui) — samakan ke Tercatat + posting jurnal/kas yang belum
      // bergerak, sama seperti migrasi v1.1.0, supaya data pulihan konsisten.
      await _migrateToV4(txn);
      // Hitung ulang saldo dari saldo awal + transaksi TERCATAT yang dipulihkan,
      // supaya saldo selalu konsisten dengan transaksi (bukan sekadar angka tersimpan).
      await txn.rawUpdate('''UPDATE cash_bank_accounts SET current_balance = opening_balance +
        COALESCE((SELECT SUM(CASE WHEN type='pemasukan' THEN amount ELSE -amount END)
                  FROM transactions WHERE account_id = cash_bank_accounts.id AND status='tercatat'), 0)''');
      await txn.insert('audit_logs', {
        'id': _id('aud'), 'user_id': by.id, 'user_name': by.name,
        'action': 'Pulihkan data dari backup ($txCount transaksi) — data lama diganti',
        'module': 'Pengaturan', 'record_id': null, 'detail': null, 'created_at': _now(),
      });
    });
    return txCount;
  }

  // ================= SEED (instalasi baru, v1.2.4: TANPA data contoh) =================
  // Hanya data dasar: organisasi, unit legacy, akun demo, rekening, CoA.
  // Transaksi/piutang/utang/anggaran contoh TIDAK lagi di-seed (dihapus
  // v1.2.4) — instalasi baru mulai kosong. Master Data (kategori + 10 unit
  // Darul Fiqhi + akun Super Admin) di-seed terpisah di _seedMasterData.
  Future<void> _seed(Database d) async {
    final now = _now();
    // Yayasan Darul Fiqhi Abadi (v1.0.7). Alamat & telepon resmi dari user
    // (2026-12-08); bisa diubah admin di Pengaturan → Profil Yayasan.
    await d.insert('organizations', {'id': 'org-1', 'name': 'Yayasan Darul Fiqhi Abadi', 'address': 'Dusun Ngepung, Desa Rejosari, Kecamatan Deket, Kabupaten Lamongan, Kode Pos 62991', 'phone': '(0322) 317328', 'email': '', 'npwp': '', 'period_year': 2025, 'created_at': now});
    for (var i = 0; i < darulFiqhiUnits.length; i++) {
      await d.insert('organizational_units', {'id': 'unit-${i + 1}', 'org_id': 'org-1', 'name': darulFiqhiUnits[i], 'created_at': now});
    }
    // Akun demo (password sementara — ganti setelah login pertama).
    // v1.2.0: login memakai USERNAME (bukan email).
    final users = [
      ('u-bendahara', 'Ahmad Fauzi', 'bendahara@yayasan.or.id', 'bendahara', 'bendahara123', 'bendahara', null),
      ('u-ketua', 'H. Mahmud Yunus', 'ketua@yayasan.or.id', 'ketua', 'ketua123', 'ketua', null),
      ('u-auditor', 'Siti Rahma', 'auditor@yayasan.or.id', 'auditor', 'auditor123', 'auditor', null),
    ];
    for (final u in users) {
      await d.insert('users', {'id': u.$1, 'name': u.$2, 'email': u.$3, 'username': u.$4, 'password_hash': hashPassword(u.$5, u.$1), 'salt': u.$1, 'role': u.$6, 'unit': u.$7, 'active': 1, 'created_at': now});
    }
    // Rekening kas & bank — saldo awal 0; saldo berjalan berasal dari transaksi tercatat.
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
    // v1.2.4: instalasi baru TIDAK LAGI dimuat dengan transaksi contoh,
    // anggaran contoh, atau piutang/utang contoh — database baru mulai
    // KOSONG (tanpa transaksi) supaya Bendahara langsung mencatat dana
    // nyata. Yang TETAP di-seed: organisasi, 10 unit Darul Fiqhi
    // (organizational_units + master_units lewat _seedMasterData), 4 akun
    // demo (bendahara/ketua/auditor di sini + super_admin di
    // _seedMasterData), rekening kas/bank (saldo awal 0), dan CoA.
    // Hapus data contoh di instalasi LAMA tetap tersedia lewat
    // Pengaturan → Data Contoh (clearSeedData, hanya baris is_seed=1).
    await d.insert('audit_logs', {'id': 'aud-seed', 'user_id': 'system', 'user_name': 'Sistem', 'action': 'Database dibuat (instalasi baru — tanpa transaksi contoh)', 'module': 'Sistem', 'record_id': null, 'detail': null, 'created_at': now});
  }
}
