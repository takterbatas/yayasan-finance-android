import 'package:yayasan_finance/core/theme.dart';
/// Model domain Yayasan Finance (Phase 1, SQLite lokal).
/// Nilai uang memakai int (rupiah, tanpa desimal) — TIDAK memakai double
/// untuk uang, sesuai aturan: NUMERIC di DB, int di Dart.

class AppUser {
  final String id;
  final String name;
  final String email;
  /// Username untuk login (v1.2.0): login memakai username, BUKAN email.
  /// Username dibuat/diatur admin; email tetap disimpan sebagai kontak.
  final String username;
  final String role; // bendahara | ketua | auditor | unit_admin | super_admin
  final String? unit;
  final bool active;
  /// Status keterhubungan Supabase Auth (v1.3.0, DB v7, kolom
  /// `auth_status`): 'unregistered' | 'registered' | 'out_of_sync' |
  /// 'pending'. Lihat lib/data/supabase_auth.dart.
  final String authStatus;
  /// Id Supabase Auth user bila sudah terdaftar (kolom `auth_uid`).
  final String? authUid;
  /// Path file foto profil di HP (v1.3.3, DB v8, kolom `photo_path`).
  /// LOKAL SAJA — tidak disinkronkan. Null = belum ada foto → avatar
  /// menampilkan inisial nama.
  final String? photoPath;
  const AppUser({required this.id, required this.name, required this.email, this.username = '', required this.role, this.unit, this.active = true, this.authStatus = 'unregistered', this.authUid, this.photoPath});

  /// Akun Auth terdaftar & sesi sinkronisasi bisa dipakai.
  bool get isAuthRegistered => authStatus == 'registered';
  /// Kata sandi Auth tidak cocok dengan kata sandi lokal (mis. setelah
  /// reset oleh Admin) — perlu hubungkan ulang dengan kata sandi lama.
  bool get needsAuthRelink => authStatus == 'out_of_sync';

  bool get isAuditor => role == 'auditor';
  bool get canInput => role == 'bendahara' || role == 'unit_admin' || role == 'super_admin';
  bool get canManageUsers => role == 'super_admin';
  /// Kelola Master Data (kategori, unit, rekening):
  /// Super Admin dan Ketua. Bendahara/Auditor hanya lihat.
  bool get canManageMaster => role == 'super_admin' || role == 'ketua';
  /// Admin (Super Admin) — satu-satunya yang menyetujui/menolak permintaan
  /// perubahan transaksi dan melakukan reversal koreksi (v1.2.0).
  bool get isAdmin => role == 'super_admin';
  String get roleLabel => switch (role) {
        'bendahara' => 'Bendahara',
        'ketua' => 'Ketua Yayasan',
        'auditor' => 'Auditor',
        'unit_admin' => 'Admin Unit',
        'super_admin' => 'Super Admin',
        _ => role,
      };
}

class CashBankAccount {
  final String id;
  final String name;
  final String type; // kas | bank
  final String? accountNumber;
  final int openingBalance;
  final int currentBalance;
  final bool active;
  const CashBankAccount({required this.id, required this.name, required this.type, this.accountNumber, required this.openingBalance, required this.currentBalance, this.active = true});
}

class Tx {
  final String id;
  final String number; // contoh: TRX-2025-0001
  final String type; // pemasukan | pengeluaran
  final String category;
  final String? party; // nama donatur / penerima / vendor
  final String unit;
  final int amount; // rupiah, selalu positif; arah ditentukan type
  final String paymentMethod;
  final String accountId;
  final String accountName;
  final String date; // yyyy-MM-dd
  final String? description;
  final String? attachmentPath;
  final String? attachmentName;
  final String status; // tercatat | ditolak (data lama) | dibatalkan (reversal)
  final String createdBy;
  final String createdByName;
  final int isSeed; // 1 = data contoh (bisa dihapus dari Pengaturan)
  final String? reversedBy; // id transaksi reversal, bila ada
  const Tx({
    required this.id, required this.number, required this.type, required this.category,
    this.party, required this.unit, required this.amount, required this.paymentMethod,
    required this.accountId, required this.accountName, required this.date,
    this.description, this.attachmentPath, this.attachmentName, required this.status,
    required this.createdBy, required this.createdByName, this.isSeed = 0, this.reversedBy,
  });
  bool get isIncome => type == 'pemasukan';
  String get signedAmount => isIncome ? '+${formatRp(amount)}' : '-${formatRp(amount)}';
}

/// Master Data (v1.0.7) — diatur admin (Super Admin / Ketua), dipakai
/// Bendahara lewat pilih/auto-suggest di form transaksi.
class MasterCategory {
  final String id;
  final String type; // pemasukan | pengeluaran
  final String name;
  final bool active;
  const MasterCategory({required this.id, required this.type, required this.name, this.active = true});
}

class MasterUnit {
  final String id;
  final String name;
  final bool active;
  /// Saldo awal unit (v1.2.4, rupiah): dana yang sudah dimiliki unit
  /// sebelum pencatatan di aplikasi — dihitung dalam saldo unit
  /// (lihat `unitBalancesFromRows` + `AppDb.unitBalance`).
  /// Default 0: unit lama / unit tanpa saldo awal tetap bersaldo 0.
  final int openingBalance;
  const MasterUnit({required this.id, required this.name, this.active = true, this.openingBalance = 0});
}

/// Profil yayasan (diubah di Pengaturan → Profil Yayasan).
class OrgProfile {
  final String name;
  final String address;
  final String phone;
  final String email;
  final int periodYear;
  const OrgProfile({required this.name, required this.address, required this.phone, required this.email, required this.periodYear});
}

class Budget {
  final String id;
  final String unit;
  final String category;
  final int year;
  final int amount;
  final int realized; // dihitung: total pengeluaran TERCATAT pada cakupan anggaran
  const Budget({required this.id, required this.unit, required this.category, required this.year, required this.amount, this.realized = 0});
  int get remaining => amount - realized;
  double get percent => amount <= 0 ? 0 : realized / amount * 100;
  bool get over90 => percent >= 90;
}

class AuditLog {
  final String id;
  final String userId;
  final String userName;
  final String action;
  final String module;
  final String? recordId;
  final String? detail;
  final String createdAt;
  const AuditLog({required this.id, required this.userId, required this.userName, required this.action, required this.module, this.recordId, this.detail, required this.createdAt});
}

class AppNotification {
  final String id;
  final String userId; // '' = semua
  final String title;
  final String body;
  final String? txId;
  final int isRead;
  final String createdAt;
  const AppNotification({required this.id, required this.userId, required this.title, required this.body, this.txId, this.isRead = 0, required this.createdAt});
}

/// Status piutang/utang — dihitung murni dari angka + tanggal, dipakai
/// UI dan test (single source of truth).
/// Lunas bila sisa 0; Jatuh Tempo bila lewat tanggal dan masih ada sisa;
/// Sebagian bila sudah ada pembayaran tapi belum lunas; selain itu Belum Lunas.
String debtStatus(int total, int paid, String dueDate, {DateTime? today}) {
  final remaining = total - paid;
  if (remaining <= 0) return 'Lunas';
  final now = today ?? DateTime.now();
  final due = DateTime.tryParse(dueDate);
  if (due != null && due.isBefore(DateTime(now.year, now.month, now.day))) return 'Jatuh Tempo';
  if (paid > 0) return 'Sebagian';
  return 'Belum Lunas';
}

bool debtDueSoon(int total, int paid, String dueDate, {DateTime? today}) {
  if (total - paid <= 0) return false;
  final due = DateTime.tryParse(dueDate);
  if (due == null) return false;
  final now = today ?? DateTime.now();
  final start = DateTime(now.year, now.month, now.day);
  return !due.isBefore(start) && due.difference(start).inDays <= 7;
}

class Receivable {
  final String id;
  final String party;
  final String category; // SPP | Donasi dijanjikan | Infaq | Lainnya
  final String unit;
  final int totalAmount;
  final int paidAmount;
  final String dueDate; // yyyy-MM-dd
  final String date; // yyyy-MM-dd (tanggal dicatat)
  final String? description;
  final int isSeed;
  const Receivable({required this.id, required this.party, required this.category, required this.unit, required this.totalAmount, required this.paidAmount, required this.dueDate, required this.date, this.description, this.isSeed = 0});
  int get remaining => totalAmount - paidAmount;
  String get status => debtStatus(totalAmount, paidAmount, dueDate);
  bool get isDueSoon => debtDueSoon(totalAmount, paidAmount, dueDate);
}

class ReceivablePayment {
  final String id;
  final String receivableId;
  final int amount;
  final String date;
  final String paymentMethod;
  final String accountId;
  final String accountName;
  final String? txId; // transaksi pemasukan terkait (langsung Tercatat)
  final String status; // tercatat | ditolak (data lama) | dibatalkan
  final String createdByName;
  const ReceivablePayment({required this.id, required this.receivableId, required this.amount, required this.date, required this.paymentMethod, required this.accountId, required this.accountName, this.txId, required this.status, required this.createdByName});
}

class Payable {
  final String id;
  final String party; // nama vendor / pihak
  final String category; // Listrik & Air | Pengadaan | Operasional | Gaji | Lainnya
  final String unit;
  final int totalAmount;
  final int paidAmount;
  final String dueDate;
  final String date;
  final String? description;
  final int isSeed;
  const Payable({required this.id, required this.party, required this.category, required this.unit, required this.totalAmount, required this.paidAmount, required this.dueDate, required this.date, this.description, this.isSeed = 0});
  int get remaining => totalAmount - paidAmount;
  String get status => debtStatus(totalAmount, paidAmount, dueDate);
  bool get isDueSoon => debtDueSoon(totalAmount, paidAmount, dueDate);
}

class PayablePayment {
  final String id;
  final String payableId;
  final int amount;
  final String date;
  final String paymentMethod;
  final String accountId;
  final String accountName;
  final String? txId; // transaksi pengeluaran terkait (langsung Tercatat)
  final String status; // tercatat | ditolak (data lama) | dibatalkan
  final String createdByName;
  const PayablePayment({required this.id, required this.payableId, required this.amount, required this.date, required this.paymentMethod, required this.accountId, required this.accountName, this.txId, required this.status, required this.createdByName});
}

class Reconciliation {
  final String id;
  final String accountId;
  final String accountName;
  final int appBalance;
  final int actualBalance;
  final int difference; // actual - app
  final String date;
  final String? note;
  final String createdByName;
  const Reconciliation({required this.id, required this.accountId, required this.accountName, required this.appBalance, required this.actualBalance, required this.difference, required this.date, this.note, required this.createdByName});
}

/// Kategori transfer internal antar unit (v1.0.9): BUKAN pemasukan/
/// pengeluaran nyata — hanya memindahkan saldo dari satu unit ke unit lain.
/// Karena itu kategori ini DIKECUALIKAN dari total pemasukan/pengeluaran,
/// grafik bulanan, kesimpulan per kategori, dan arus kas (arus bersihnya
/// nol), tapi TETAP dihitung di saldo per unit (asal berkurang, tujuan
/// bertambah) dan tetap muncul di rincian debet/kredit.
bool isInternalTransfer(String category) =>
    category == 'Pindah Saldo' || category == 'Reversal Pindah Saldo';

/// Kode pasangan pindah saldo antar unit (v1.0.9). Ditulis di deskripsi
/// kedua kaki transfer, mis. '[PS-2026-0001] Pindah saldo: MTs Al-Ihsan
/// → MA Al-Ihsan'. Kedua kaki memakai kode yang sama supaya pencatatan dan
/// reversal selalu berlaku untuk PASANGAN (atomik) — tanpa menambah kolom
/// skema database.
String transferPairCode(String txNumber) => 'PS-${txNumber.substring(4)}';

/// Ambil kode pasangan dari deskripsi transaksi (null bila bukan kaki transfer).
String? transferPairCodeOf(String? description) {
  if (description == null) return null;
  final m = RegExp(r'\[(PS-\d{4}-\d{4})\]').firstMatch(description);
  return m?.group(1);
}

/// Ambil unit asal & tujuan dari deskripsi kaki transfer
/// (null bila format deskripsi bukan transfer).
({String from, String to})? transferPairUnitsOf(String? description) {
  if (description == null) return null;
  final m = RegExp(r'Pindah saldo: (.+?) → (.+?)( — |$)').firstMatch(description);
  if (m == null) return null;
  return (from: m.group(1)!, to: m.group(2)!);
}

/// Satu baris saldo per unit (murni - bisa diuji).
typedef UnitBalance = ({String unit, int income, int expense, int balance});

/// Hitung saldo per unit dari transaksi TERCATAT (murni - bisa diuji).
/// - [units] = unit aktif dari Master Data: SELALU tampil, walau saldonya 0.
/// - Unit lain yang muncul di transaksi tapi tidak ada di Master Data
///   (mis. nama unit lama pada data contoh: 'Pendidikan', 'Sosial',
///   'Operasional') ikut ditampilkan supaya jumlah semua baris = saldo
///   global — tidak ada uang yang hilang dari daftar.
/// - Pindah Saldo antar unit TETAP dihitung (kaki keluar mengurangi unit
///   asal, kaki masuk menambah unit tujuan; bersih global nol), begitu pula
///   reversal-nya. Jadi total semua baris = pemasukan − pengeluaran yang
///   tercatat = saldo global (bila saldo awal rekening 0; bila ada saldo
///   awal, selisihnya = total saldo awal — lihat `unitBalances` di database).
/// - [openingBalances] (v1.2.4): saldo awal per unit (nama unit → rupiah).
///   Saldo satu unit = saldo_awal_unit + pemasukan − pengeluaran.
///   Unit tanpa saldo awal (tidak ada di map) dihitung 0, seperti dulu.
List<UnitBalance> unitBalancesFromRows(
    List<({String unit, String type, int amount})> rows, List<String> units,
    {Map<String, int> openingBalances = const {}}) {
  final income = <String, int>{};
  final expense = <String, int>{};
  final seen = <String>{};
  for (final r in rows) {
    seen.add(r.unit);
    if (r.type == 'pemasukan') {
      income[r.unit] = (income[r.unit] ?? 0) + r.amount;
    } else {
      expense[r.unit] = (expense[r.unit] ?? 0) + r.amount;
    }
  }
  UnitBalance row(String unit) {
    final i = income[unit] ?? 0;
    final e = expense[unit] ?? 0;
    final o = openingBalances[unit] ?? 0;
    return (unit: unit, income: i, expense: e, balance: o + i - e);
  }

  final out = <UnitBalance>[];
  for (final u in units) {
    out.add(row(u));
  }
  // Unit lama di luar Master Data (data contoh / transaksi lama).
  final extra = seen.difference(units.toSet()).toList()..sort();
  for (final u in extra) {
    out.add(row(u));
  }
  return out;
}

/// Urutkan saldo per unit dari TERBESAR ke terkecil (v1.3.3, tampilan
/// halaman "Unit / Lembaga" — dulu "Saldo per Unit" di Beranda sampai
/// v1.3.4): unit bersaldo 0 ke bawah. Mengembalikan
/// salinan baru — daftar asal tidak diubah.
List<UnitBalance> sortUnitsByBalanceDesc(List<UnitBalance> units) {
  final sorted = [...units];
  sorted.sort((a, b) => b.balance.compareTo(a.balance));
  return sorted;
}

/// Pangsa saldo satu unit terhadap Saldo Global (v1.3.3), 0.0–1.0.
/// Dipakai panjang bar + persentase tiap baris unit — keduanya SELARAS
/// (bar sepanjang pangsa, persen menampilkan pangsa yang sama).
/// - Saldo Global <= 0 → 0.0 (tidak ada pembagian nol; bila global
///   negatif, pangsa tidak bermakna).
/// - Saldo unit <= 0 → 0.0 (bar kosong; persen tampil 0,0% — konsisten
///   dengan bar, tidak menampilkan persen negatif yang membingungkan).
/// - Selain itu saldo/global, dijepit maks 1.0 (bila unit lain negatif,
///   satu unit bisa melebihi global).
double unitShare(int unitBalance, int globalBalance) {
  if (globalBalance <= 0 || unitBalance <= 0) return 0.0;
  return (unitBalance / globalBalance).clamp(0.0, 1.0);
}

/// Label persentase pangsa (v1.3.3): 0.70747 → "70,7%" (koma desimal
/// Indonesia, 1 angka desimal).
String formatSharePercent(double share) =>
    '${(share * 100).toStringAsFixed(1).replaceAll('.', ',')}%';

/// Validasi jurnal double-entry: total debit HARUS sama dengan total kredit.
bool isJournalBalanced(List<({int debit, int credit})> lines) {
  var d = 0, c = 0;
  for (final l in lines) {
    if (l.debit < 0 || l.credit < 0) return false;
    d += l.debit;
    c += l.credit;
  }
  return d > 0 && d == c;
}

/// Jurnal untuk satu transaksi yang tercatat.
/// Pemasukan: Debit Kas/Bank, Kredit Pendapatan.
/// Pengeluaran: Debit Beban, Kredit Kas/Bank.
List<({String account, int debit, int credit})> journalFor(Tx tx) {
  if (tx.isIncome) {
    return [(account: 'Kas/Bank: ${tx.accountName}', debit: tx.amount, credit: 0), (account: 'Pendapatan: ${tx.category}', debit: 0, credit: tx.amount)];
  }
  return [(account: 'Beban: ${tx.category}', debit: tx.amount, credit: 0), (account: 'Kas/Bank: ${tx.accountName}', debit: 0, credit: tx.amount)];
}

/// ============ v1.2.0 — Filter transaksi terpusat ============
/// Satu parameter filter dipakai di Transaksi, Grafik, Analisis Kategori,
/// dan Laporan — supaya hasil perhitungan tidak berbeda antar layar
/// (REQUIREMENTS_SPEC.md § Catatan pengembangan).
/// Tanggal disimpan sebagai 'yyyy-MM-dd' (sama seperti kolom `date` di DB),
/// jadi perbandingan string sudah benar secara kronologis.
class TxFilter {
  /// Mode tanggal: 'semua' | 'tanggal' | 'rentang' | 'bulan' | 'rentang-bulan' | 'tahun'
  final String dateMode;
  final String? date; // satu tanggal 'yyyy-MM-dd'
  final String? start; // rentang mulai 'yyyy-MM-dd'
  final String? end; // rentang akhir 'yyyy-MM-dd' (inklusif)
  final int? year;
  final int? month; // 1..12 (mode 'bulan')
  final int? startMonth; // 1..12 (mode 'rentang-bulan')
  final int? endMonth; // 1..12 (mode 'rentang-bulan')
  /// Jenis: 'semua' | 'pemasukan' | 'pengeluaran'
  final String type;
  /// 'Semua' = semua unit; selain itu nama unit persis.
  final String unit;
  /// 'Semua' = semua kategori; selain itu nama kategori persis.
  final String category;
  final String query;
  const TxFilter({
    this.dateMode = 'semua',
    this.date,
    this.start,
    this.end,
    this.year,
    this.month,
    this.startMonth,
    this.endMonth,
    this.type = 'semua',
    this.unit = 'Semua',
    this.category = 'Semua',
    this.query = '',
  });

  bool get hasDate => dateMode != 'semua';
  bool get hasFilter =>
      hasDate || type != 'semua' || unit != 'Semua' || category != 'Semua' || query.trim().isNotEmpty;

  TxFilter copyWith({
    String? dateMode, String? date, String? start, String? end,
    int? year, int? month, int? startMonth, int? endMonth,
    String? type, String? unit, String? category, String? query,
  }) => TxFilter(
        dateMode: dateMode ?? this.dateMode,
        date: date ?? this.date,
        start: start ?? this.start,
        end: end ?? this.end,
        year: year ?? this.year,
        month: month ?? this.month,
        startMonth: startMonth ?? this.startMonth,
        endMonth: endMonth ?? this.endMonth,
        type: type ?? this.type,
        unit: unit ?? this.unit,
        category: category ?? this.category,
        query: query ?? this.query,
      );

  /// Rentang tanggal efektif (inklusif) untuk mode tanggal yang aktif.
  /// Null bila mode 'semua'. Dipakai query SQL & perhitungan saldo awal.
  ({String start, String end})? get dateRange {
    switch (dateMode) {
      case 'tanggal':
        if (date == null) return null;
        return (start: date!, end: date!);
      case 'rentang':
        if (start == null || end == null) return null;
        return (start: start!, end: end!);
      case 'bulan':
        if (year == null || month == null) return null;
        final s = '${year!}-${month!.toString().padLeft(2, '0')}-01';
        final e = month == 12
            ? '${year! + 1}-01-01'
            : '${year!}-${(month! + 1).toString().padLeft(2, '0')}-01';
        return (start: s, end: _dayBefore(e));
      case 'rentang-bulan':
        if (year == null || startMonth == null || endMonth == null) return null;
        final s = '${year!}-${startMonth!.toString().padLeft(2, '0')}-01';
        final e = endMonth == 12
            ? '${year! + 1}-01-01'
            : '${year!}-${(endMonth! + 1).toString().padLeft(2, '0')}-01';
        return (start: s, end: _dayBefore(e));
      case 'tahun':
        if (year == null) return null;
        return (start: '${year!}-01-01', end: '${year!}-12-31');
      default:
        return null;
    }
  }

  static String _dayBefore(String ymd) {
    final d = DateTime.parse(ymd).subtract(const Duration(days: 1));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  /// Uji satu transaksi terhadap filter ini (murni - bisa diuji).
  /// Dipakai test & penyaringan di memori; query SQL di database.dart
  /// memakai aturan yang sama.
  bool matches(Tx t) {
    if (type != 'semua' && t.type != type) return false;
    if (unit != 'Semua' && t.unit != unit) return false;
    if (category != 'Semua' && t.category != category) return false;
    final r = dateRange;
    if (r != null && (t.date.compareTo(r.start) < 0 || t.date.compareTo(r.end) > 0)) return false;
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty) {
      final hay = '${t.number} ${t.category} ${t.party ?? ''} ${t.description ?? ''}'.toLowerCase();
      if (!hay.contains(q)) return false;
    }
    return true;
  }

  /// Label filter untuk judul file & isi laporan (spec: export harus
  /// mencantumkan filter yang dipakai).
  String label() {
    const bulan = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];
    final parts = <String>[];
    final r = dateRange;
    if (r != null) {
      if (dateMode == 'tanggal') {
        parts.add('Tanggal ${r.start}');
      } else if (dateMode == 'bulan' && year != null && month != null) {
        parts.add('${bulan[month! - 1]} $year');
      } else if (dateMode == 'rentang-bulan' && year != null && startMonth != null && endMonth != null) {
        parts.add('${bulan[startMonth! - 1]}–${bulan[endMonth! - 1]} $year');
      } else if (dateMode == 'tahun' && year != null) {
        parts.add('Tahun $year');
      } else {
        parts.add('${r.start} s.d. ${r.end}');
      }
    }
    if (type != 'semua') parts.add(type == 'pemasukan' ? 'Pemasukan' : 'Pengeluaran');
    if (unit != 'Semua') parts.add('Unit: $unit');
    if (category != 'Semua') parts.add('Kategori: $category');
    if (query.trim().isNotEmpty) parts.add('Cari: "${query.trim()}"');
    return parts.isEmpty ? 'Semua transaksi' : parts.join(' • ');
  }
}

/// ============ v1.2.0 — Permintaan perubahan transaksi ============
/// Bendahara TIDAK bisa langsung edit/hapus transaksi tercatat.
/// Ia mengajukan permintaan (dengan alasan); Admin/Super Admin menyetujui
/// atau menolak. Pencatatan BARU tetap langsung Tercatat tanpa persetujuan
/// (keputusan user 2026-12-09) — yang butuh persetujuan admin hanyalah
/// PERUBAHAN/PENGHAPUSAN transaksi yang sudah tercatat.
/// Audit trail: siapa mengajukan, siapa menyetujui/menolak, kapan.
class ChangeRequest {
  final String id;
  final String txId;
  final String txNumber;
  /// 'edit' | 'hapus'
  final String action;
  final String requestedBy;
  final String requestedByName;
  final String reason;
  /// 'menunggu' | 'disetujui' | 'ditolak'
  final String status;
  final String? decidedBy;
  final String? decidedByName;
  final String? decidedAt;
  /// Edit: JSON nilai baru {type, category, unit, date, description, amount, party}.
  final String? newValuesJson;
  final String createdAt;
  const ChangeRequest({
    required this.id,
    required this.txId,
    required this.txNumber,
    required this.action,
    required this.requestedBy,
    required this.requestedByName,
    required this.reason,
    required this.status,
    this.decidedBy,
    this.decidedByName,
    this.decidedAt,
    this.newValuesJson,
    required this.createdAt,
  });
  bool get isPending => status == 'menunggu';
  String get actionLabel => action == 'edit' ? 'Ubah Transaksi' : 'Hapus Transaksi';
}

/// ============ v1.2.0 — Keamanan password ============
/// Standar minimum password (login username + ubah password + reset admin):
/// minimal 8 karakter, mengandung huruf dan angka.
bool isStrongPassword(String password) {
  if (password.length < 8) return false;
  final hasLetter = RegExp(r'[A-Za-z]').hasMatch(password);
  final hasDigit = RegExp(r'[0-9]').hasMatch(password);
  return hasLetter && hasDigit;
}

/// Username: 3–30 karakter, huruf kecil/angka/titik/underscore/dash.
bool isValidUsername(String username) =>
    RegExp(r'^[a-z0-9._-]{3,30}$').hasMatch(username);
