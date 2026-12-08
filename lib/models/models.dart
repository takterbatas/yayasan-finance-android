import 'package:yayasan_finance/core/theme.dart';
/// Model domain Yayasan Finance (Phase 1, SQLite lokal).
/// Nilai uang memakai int (rupiah, tanpa desimal) — TIDAK memakai double
/// untuk uang, sesuai aturan: NUMERIC di DB, int di Dart.

class AppUser {
  final String id;
  final String name;
  final String email;
  final String role; // bendahara | ketua | auditor | unit_admin | super_admin
  final String? unit;
  const AppUser({required this.id, required this.name, required this.email, required this.role, this.unit});

  bool get isAuditor => role == 'auditor';
  bool get canInput => role == 'bendahara' || role == 'unit_admin' || role == 'super_admin';
  bool get canApprove => role == 'ketua' || role == 'super_admin';
  bool get canManageUsers => role == 'super_admin';
  /// Kelola Master Data (kategori, unit, rekening):
  /// Super Admin dan Ketua. Bendahara/Auditor hanya lihat.
  bool get canManageMaster => role == 'super_admin' || role == 'ketua';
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
  final String status; // draft | diajukan | disetujui | ditolak | dibatalkan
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
  const MasterUnit({required this.id, required this.name, this.active = true});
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
  final int realized; // dihitung: total pengeluaran DISETUJUI pada cakupan anggaran
  const Budget({required this.id, required this.unit, required this.category, required this.year, required this.amount, this.realized = 0});
  int get remaining => amount - realized;
  double get percent => amount <= 0 ? 0 : realized / amount * 100;
  bool get over90 => percent >= 90;
}

class Approval {
  final String id;
  final String txId;
  final String txNumber;
  final String approverId;
  final String approverName;
  final String decision; // disetujui | ditolak
  final String? note;
  final String prevStatus;
  final String newStatus;
  final String createdAt;
  const Approval({required this.id, required this.txId, required this.txNumber, required this.approverId, required this.approverName, required this.decision, this.note, required this.prevStatus, required this.newStatus, required this.createdAt});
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
/// UI dan test (single source of truth, seperti canTransition).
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
  final String? txId; // transaksi pemasukan terkait (status Diajukan s.d. Disetujui)
  final String status; // diajukan | disetujui | ditolak | dibatalkan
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
  final String? txId; // transaksi pengeluaran terkait
  final String status;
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

/// Aturan transisi status transaksi (single source of truth, dipakai UI + test).
/// Draft -> diajukan -> disetujui/ditolak. Disetujui -> dibatalkan HANYA via reversal.
bool canTransition(String from, String to) {
  return switch ((from, to)) {
    ('draft', 'diajukan') => true,
    ('draft', 'dibatalkan') => true,
    ('diajukan', 'disetujui') => true,
    ('diajukan', 'ditolak') => true,
    ('ditolak', 'diajukan') => true,
    ('disetujui', 'dibatalkan') => true, // hanya lewat reversal (dicatat di audit log)
    _ => false,
  };
}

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

/// Jurnal untuk satu transaksi yang disetujui.
/// Pemasukan: Debit Kas/Bank, Kredit Pendapatan.
/// Pengeluaran: Debit Beban, Kredit Kas/Bank.
List<({String account, int debit, int credit})> journalFor(Tx tx) {
  if (tx.isIncome) {
    return [(account: 'Kas/Bank: ${tx.accountName}', debit: tx.amount, credit: 0), (account: 'Pendapatan: ${tx.category}', debit: 0, credit: tx.amount)];
  }
  return [(account: 'Beban: ${tx.category}', debit: tx.amount, credit: 0), (account: 'Kas/Bank: ${tx.accountName}', debit: 0, credit: tx.amount)];
}
