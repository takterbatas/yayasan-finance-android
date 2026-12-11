import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:vector_math/vector_math_64.dart';
import '../core/theme.dart';
import '../models/models.dart';

/// Satu baris rincian transaksi (saldo berjalan dihitung pemanggil).
typedef DetailRow = ({String date, String number, String description, String unit, int debit, int credit, int balance});

/// Satu baris kesimpulan per kategori (nominal + % dari total jenisnya).
typedef CategoryRow = ({String category, int amount, double percent});

/// Satu batang grafik bulanan (pemasukan vs pengeluaran).
typedef MonthlyBar = ({String label, int income, int expense});

/// Rangkum transaksi TERCATAT per kategori (murni - bisa diuji).
/// Mengembalikan pemasukan & pengeluaran per kategori (urut terbesar dulu)
/// beserta total masing-masing.
/// Pindah Saldo antar unit DIKECUALIKAN (bukan pemasukan/pengeluaran nyata).
({List<CategoryRow> income, List<CategoryRow> expense, int totalIncome, int totalExpense}) summarizeByCategory(List<Tx> txs) {
  int totalIncome = 0, totalExpense = 0;
  final inMap = <String, int>{};
  final exMap = <String, int>{};
  for (final t in txs) {
    if (isInternalTransfer(t.category)) continue;
    if (t.isIncome) {
      totalIncome += t.amount;
      inMap[t.category] = (inMap[t.category] ?? 0) + t.amount;
    } else {
      totalExpense += t.amount;
      exMap[t.category] = (exMap[t.category] ?? 0) + t.amount;
    }
  }
  List<CategoryRow> rows(Map<String, int> m, int total) {
    final out = m.entries
        .map((e) => (category: e.key, amount: e.value, percent: total > 0 ? e.value / total * 100 : 0.0))
        .toList();
    out.sort((a, b) => b.amount.compareTo(a.amount));
    return out;
  }

  return (income: rows(inMap, totalIncome), expense: rows(exMap, totalExpense), totalIncome: totalIncome, totalExpense: totalExpense);
}

/// Hitung saldo berjalan dari transaksi TERCATAT yang sudah diurut tanggal
/// menaik (murni - bisa diuji). Debet = pemasukan, Kredit = pengeluaran.
List<DetailRow> statementRows(List<Tx> txs, int opening) {
  var running = opening;
  final out = <DetailRow>[];
  for (final t in txs) {
    final debit = t.isIncome ? t.amount : 0;
    final credit = t.isIncome ? 0 : t.amount;
    running += debit - credit;
    final desc = t.party != null && t.party!.isNotEmpty ? '${t.category} - ${t.party}' : t.category;
    out.add((date: t.date, number: t.number, description: desc, unit: t.unit, debit: debit, credit: credit, balance: running));
  }
  return out;
}

/// Pilih bulan-bulan untuk grafik batang (murni - bisa diuji).
/// Bulanan = 6 bulan terakhir yang berakhir di bulan yang dipilih (bisa
/// menyeberang tahun, label bulan tahun lalu diberi akhiran '25 dsb.).
/// Semester = 6 bulan dalam semester itu. Tahunan/Kustom = 12 bulan tahun itu.
List<MonthlyBar> chartMonths({
  required List<MonthlyBar> thisYear,
  required List<MonthlyBar> prevYear,
  required int year,
  required int month,
  required String period,
  required int semester,
}) {
  MonthlyBar pick(int y, int m) {
    final src = y == year ? thisYear : prevYear;
    final base = (m >= 1 && m <= src.length)
        ? src[m - 1]
        : (label: '', income: 0, expense: 0);
    final label = y == year
        ? base.label
        : "${base.label} '${(y % 100).toString().padLeft(2, '0')}";
    return (label: label, income: base.income, expense: base.expense);
  }

  final out = <MonthlyBar>[];
  if (period == 'Bulanan') {
    for (var i = 5; i >= 0; i--) {
      final m = month - i;
      if (m <= 0) {
        out.add(pick(year - 1, m + 12));
      } else {
        out.add(pick(year, m));
      }
    }
  } else if (period == 'Semester') {
    final start = semester == 2 ? 7 : 1;
    for (var m = start; m < start + 6; m++) {
      out.add(pick(year, m));
    }
  } else {
    for (var m = 1; m <= 12; m++) {
      out.add(pick(year, m));
    }
  }
  return out;
}

/// Batasi donat ke kategori terbesar + gabungan "Lainnya" (murni - bisa diuji).
List<CategoryRow> topCategories(List<CategoryRow> rows, {int max = 5}) {
  if (rows.length <= max) return rows;
  final top = rows.take(max).toList();
  final rest = rows.skip(max).fold<int>(0, (a, r) => a + r.amount);
  final total = rows.fold<int>(0, (a, r) => a + r.amount);
  top.add((category: 'Lainnya', amount: rest, percent: total > 0 ? rest / total * 100 : 0.0));
  return top;
}

/// Jumlah transaksi per kategori (untuk legenda donat: "3 transaksi").
/// Kunci peta = nama kategori, nilai = jumlah transaksi jenis itu.
/// Pindah Saldo antar unit DIKECUALIKAN (bukan pemasukan/pengeluaran nyata).
({Map<String, int> income, Map<String, int> expense}) countByCategory(List<Tx> txs) {
  final inMap = <String, int>{};
  final exMap = <String, int>{};
  for (final t in txs) {
    if (isInternalTransfer(t.category)) continue;
    if (t.isIncome) {
      inMap[t.category] = (inMap[t.category] ?? 0) + 1;
    } else {
      exMap[t.category] = (exMap[t.category] ?? 0) + 1;
    }
  }
  return (income: inMap, expense: exMap);
}

/// Bulan terakhir yang punya transaksi (tanggal 'YYYY-MM-DD').
/// Dipakai layar Laporan untuk menyarankan periode berdata bila periode yang
/// dipilih kosong — supaya pengguna tidak melihat laporan kosong tanpa alasan.
({int year, int month})? latestDataMonth(List<Tx> txs) {
  String? latest;
  for (final t in txs) {
    if (latest == null || t.date.compareTo(latest) > 0) latest = t.date;
  }
  if (latest == null || latest.length < 7) return null;
  final year = int.tryParse(latest.substring(0, 4));
  final month = int.tryParse(latest.substring(5, 7));
  if (year == null || month == null || month < 1 || month > 12) return null;
  return (year: year, month: month);
}

/// Format rupiah ringkas untuk label grafik: Rp 47,1 jt / Rp 850 rb / Rp 1,2 M.
String formatCompact(int v) {
  if (v >= 1000000000) {
    return 'Rp ${(v / 1000000000).toStringAsFixed(1).replaceAll('.', ',')} M';
  }
  if (v >= 1000000) {
    return 'Rp ${(v / 1000000).toStringAsFixed(1).replaceAll('.', ',')} jt';
  }
  if (v >= 1000) {
    return 'Rp ${(v / 1000).toStringAsFixed(0)} rb';
  }
  return formatRp(v);
}

/// Agregasi seri grafik pemasukan vs pengeluaran (murni - bisa diuji).
/// [granularity]: 'harian' | 'mingguan' | 'bulanan' | 'tahunan'.
/// Rentang [start, end] tanggal 'yyyy-MM-dd' (inklusif). Pindah Saldo
/// antar unit DIKECUALIKAN (bukan uang masuk/keluar yayasan).
/// - harian: satu batang per hari dalam rentang (maks 366 hari).
/// - mingguan: satu batang per minggu (Senin–Minggu), label 'dd MMM'.
/// - bulanan: satu batang per bulan dalam rentang, label 'MMM yyyy'.
/// - tahunan: satu batang per tahun dalam rentang, label 'yyyy'.
List<MonthlyBar> aggregateSeries(List<Tx> txs, String granularity, String start, String end) {
  final s = DateTime.parse(start);
  final e = DateTime.parse(end);
  // v1.2.0: granularity 'rentang' memilih bucket otomatis dari panjang
  // rentang — ≤31 hari: harian; ≤370 hari: bulanan; selebihnya: tahunan.
  // (Sebelumnya 'rentang' jatuh ke bucket tahunan — menyesatkan untuk
  // rentang pendek seperti 7 hari.)
  final g = granularity == 'rentang'
      ? (e.difference(s).inDays <= 31
          ? 'harian'
          : e.difference(s).inDays <= 370
              ? 'bulanan'
              : 'tahunan')
      : granularity;
  final buckets = <String, ({String label, int income, int expense})>{};
  final order = <String>[];
  void ensure(String key, String label) {
    if (!buckets.containsKey(key)) {
      buckets[key] = (label: label, income: 0, expense: 0);
      order.add(key);
    }
  }

  const bulanSingkat = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
  switch (g) {
    case 'harian':
      for (var d = s; !d.isAfter(e); d = d.add(const Duration(days: 1))) {
        final k = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
        ensure(k, '${d.day} ${bulanSingkat[d.month - 1]}');
      }
    case 'mingguan':
      var d = s.subtract(Duration(days: s.weekday - 1)); // mundur ke Senin
      while (!d.isAfter(e)) {
        final k = 'w-${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
        ensure(k, '${d.day} ${bulanSingkat[d.month - 1]}');
        d = d.add(const Duration(days: 7));
      }
    case 'bulanan':
      var d = DateTime(s.year, s.month);
      while (!d.isAfter(DateTime(e.year, e.month))) {
        final k = '${d.year}-${d.month.toString().padLeft(2, '0')}';
        ensure(k, '${bulanSingkat[d.month - 1]} ${d.year}');
        d = DateTime(d.year, d.month + 1);
      }
    default: // tahunan
      for (var y = s.year; y <= e.year; y++) {
        ensure('$y', '$y');
      }
  }

  String keyOf(Tx t) {
    final d = DateTime.parse(t.date);
    switch (g) {
      case 'harian':
        return t.date;
      case 'mingguan':
        final monday = d.subtract(Duration(days: d.weekday - 1));
        return 'w-${monday.year}-${monday.month.toString().padLeft(2, '0')}-${monday.day.toString().padLeft(2, '0')}';
      case 'bulanan':
        return '${d.year}-${d.month.toString().padLeft(2, '0')}';
      default:
        return '${d.year}';
    }
  }

  for (final t in txs) {
    if (t.status != 'tercatat' || isInternalTransfer(t.category)) continue;
    if (t.date.compareTo(start) < 0 || t.date.compareTo(end) > 0) continue;
    final k = keyOf(t);
    final b = buckets[k];
    if (b == null) continue;
    buckets[k] = t.isIncome
        ? (label: b.label, income: b.income + t.amount, expense: b.expense)
        : (label: b.label, income: b.income, expense: b.expense + t.amount);
  }
  return order.map((k) => (label: buckets[k]!.label, income: buckets[k]!.income, expense: buckets[k]!.expense)).toList();
}

/// Data yang dibutuhkan laporan resmi (sudah dihitung dari DB oleh pemanggil).
class PdfReportData {
  final String orgName;
  final String orgAddress;
  final String orgPhone;
  final Uint8List? logoBytes;
  final String periodLabel;
  final String reportTitle; // mis. 'LAPORAN KEUANGAN BULANAN'
  /// v1.2.0: PDF SELALU A4 — pilihan F4 dihapus (koreksi user 2026-12-09).
  final String reportDate; // mis. '8 Desember 2026'
  final int income;
  final int expense;
  final int balance;
  // Grafik batang pemasukan vs pengeluaran per bulan.
  final List<MonthlyBar> monthlyBars;
  // Rincian transaksi periode (hanya Tercatat, urut tanggal menaik).
  final int openingBalance;
  final List<DetailRow> detailRows;
  // Kesimpulan per kategori (nominal + %).
  final List<CategoryRow> incomeByCategory;
  final List<CategoryRow> expenseByCategory;
  // Tanda tangan.
  final String? bendaharaName;
  final String? ketuaName;
  /// Label filter yang dipakai (v1.2.0): dicetak di bawah periode supaya
  /// jelas data apa yang masuk laporan ini. Kosong = tanpa filter khusus.
  final String filterLabel;
  /// Nama unit untuk laporan khusus unit; null berarti laporan keseluruhan yayasan.
  final String? unitName;
  /// Dampak bersih transfer internal pada saldo unit (masuk - keluar).
  final int transferNet;
  const PdfReportData({
    required this.orgName,
    this.orgAddress = '',
    this.orgPhone = '',
    this.logoBytes,
    required this.periodLabel,
    this.reportTitle = 'LAPORAN KEUANGAN BULANAN',
    required this.reportDate,
    required this.income,
    required this.expense,
    required this.balance,
    this.monthlyBars = const [],
    required this.openingBalance,
    required this.detailRows,
    required this.incomeByCategory,
    required this.expenseByCategory,
    this.bendaharaName,
    this.ketuaName,
    this.filterLabel = '',
    this.unitName,
    this.transferNet = 0,
  });
}

/// Palet warna kategori (PDF) - urutan tetap agar legenda konsisten.
const _pdfPalette = [
  PdfColors.teal700,
  PdfColors.blue700,
  PdfColors.orange700,
  PdfColors.purple700,
  PdfColors.green700,
  PdfColors.red700,
  PdfColors.amber700,
  PdfColors.pink700,
  PdfColors.cyan700,
  PdfColors.brown700,
];

/// Pembungkus "jangan pisahkan": me-layout anak sepenuhnya dan melaporkan
/// tingginya apa adanya.
///
/// PENTING: `pw.Container` TIDAK bisa dipakai untuk ini - di paket pdf,
/// `Container extends StatelessWidget`, dan `StatelessWidget` memakai mixin
/// `SpanningWidget`, sehingga isinya tetap bisa terpotong antar halaman
/// (terbukti: baris "Tanggal laporan" terpisah dari blok tanda tangan).
/// Widget ini extends `pw.Widget` langsung (tanpa SpanningWidget), jadi
/// MultiPage memindahkannya UTUH ke halaman berikut bila tidak muat di sisa
/// halaman - dan melempar error bila isinya lebih tinggi dari satu halaman
/// penuh (semua bagian di sini jauh lebih pendek dari itu).
class _KeepTogether extends pw.Widget {
  final pw.Widget child;
  _KeepTogether(this.child);

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    child.layout(context, constraints, parentUsesSize: parentUsesSize);
    box = child.box;
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    // PENTING: geser kanvas sejauh offset box sendiri (seperti
    // StatelessWidget.paint) - tanpa ini anak selalu tergambar di pojok
    // kiri atas halaman dan menimpa bagian lain.
    final mat = Matrix4.identity();
    mat.translate(box!.x, box!.y);
    context.canvas
      ..saveContext()
      ..setTransform(mat);
    child.paint(context);
    context.canvas.restoreContext();
  }
}

/// Bangun PDF laporan resmi sesuai format contoh: kesimpulan kategori
/// dengan batang persentase, saldo, rincian terkelompok, dan pengesahan.
/// Laporan yayasan dan laporan per unit memakai data yang sama dengan
/// aturan perlakuan transfer internal yang berbeda pada ringkasan saldo.
///
/// Kualitas tata letak (disengaja, bukan bawaan):
/// - Setiap bagian pendek dibungkus _KeepTogether (bukan SpanningWidget)
///   sehingga judul + isinya PINDAH UTUH ke halaman berikut bila tidak muat
///   di sisa halaman - judul tidak pernah yatim, grafik/kesimpulan/blok
///   tanda tangan tidak pernah terpotong di tengah.
/// - Tabel Rincian adalah satu pw.Table (SpanningWidget) yang boleh terpotong
///   antar halaman, dengan baris judul + baris header kolom `repeat: true`
///   sehingga keduanya berulang di tiap halaman lanjutan.
/// Mengembalikan byte PDF - pemanggil yang menyimpan/membagikannya.
/// Murni fungsi pembentuk dokumen (tanpa akses DB).
Future<Uint8List> buildReportPdf(PdfReportData d) async {
  final doc = pw.Document();
  final navy = PdfColor.fromHex('#174B9B');
  final teal = PdfColor.fromHex('#087F70');
  final grey = PdfColor.fromHex('#EEEEEE');
  final text = PdfColors.grey900;
  final small = pw.TextStyle(fontSize: 9, color: text);
  final normal = pw.TextStyle(fontSize: 10, color: text);
  final bold = pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: text);
  final title = pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: navy);
  final section = pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: navy);
  final unitReport = d.unitName != null && d.unitName!.trim().isNotEmpty;
  final reportHeading = unitReport
      ? 'LAPORAN KEUANGAN - ${d.unitName}'
      : 'LAPORAN KEUANGAN KESELURUHAN YAYASAN';
  final totalIncome = d.income;
  final totalExpense = d.expense;

  pw.Widget sectionTitle(String value) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 8, bottom: 5),
        child: pw.Text(value, style: section),
      );

  pw.Widget categoryBar(CategoryRow row, int total, PdfColor color) {
    final fraction = total <= 0 ? 0.0 : (row.amount / total).clamp(0.0, 1.0);
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 7),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Row(children: [
          pw.Expanded(child: pw.Text(row.category, style: normal)),
          pw.SizedBox(width: 115, child: pw.Text(formatRp(row.amount), style: bold, textAlign: pw.TextAlign.right)),
          pw.SizedBox(width: 48, child: pw.Text('${row.percent.toStringAsFixed(1).replaceAll('.', ',')}%', style: small, textAlign: pw.TextAlign.right)),
        ]),
        pw.SizedBox(height: 3),
        pw.Container(
          height: 8,
          decoration: pw.BoxDecoration(color: grey, borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5))),
          child: fraction <= 0 ? null : pw.Row(children: [
            pw.Expanded(flex: (fraction * 1000).round().clamp(1, 1000).toInt(), child: pw.Container(height: 8, decoration: pw.BoxDecoration(color: color, borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5))))),
            if (fraction < 1) pw.Expanded(flex: (1000 - (fraction * 1000).round()).clamp(1, 999).toInt(), child: pw.SizedBox(height: 8)),
          ]),
        ),
      ]),
    );
  }

  pw.Widget totalLine(String label, String value, {bool strong = false, bool negative = false}) =>
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 7),
        decoration: strong ? pw.BoxDecoration(color: navy, borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4))) : null,
        child: pw.Row(children: [
          pw.Expanded(child: pw.Text(label, style: pw.TextStyle(fontSize: 10, fontWeight: strong ? pw.FontWeight.bold : pw.FontWeight.normal, color: strong ? PdfColors.white : text))),
          pw.Text(value, style: pw.TextStyle(fontSize: 10, fontWeight: strong ? pw.FontWeight.bold : pw.FontWeight.normal, color: strong ? PdfColors.white : (negative ? PdfColors.red800 : text))),
        ]),
      );

  pw.Widget signatureBlock(String intro, String role, String? name) => pw.Column(children: [
        pw.Text(intro, style: normal),
        pw.Text(role, style: bold),
        pw.SizedBox(height: 58),
        pw.Container(
          width: 160,
          padding: const pw.EdgeInsets.only(bottom: 3),
          decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(width: 0.8))),
          child: pw.Center(child: pw.Text(name?.trim().isNotEmpty == true ? name! : '(............................)', style: normal)),
        ),
      ]);

  String categoryOf(DetailRow row) => row.description.split(' - ').first.trim();
  final tableRows = <pw.TableRow>[];
  void addRow(List<String> values, {bool header = false, bool category = false, bool total = false}) {
    final bg = header ? navy : (category || total ? PdfColors.grey200 : null);
    final style = pw.TextStyle(
      fontSize: 9,
      fontWeight: header || category || total ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: header ? PdfColors.white : text,
    );
    tableRows.add(pw.TableRow(
      repeat: header,
      decoration: bg == null ? null : pw.BoxDecoration(color: bg),
      children: values.asMap().entries.map((entry) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        child: pw.Text(entry.value, style: style, textAlign: entry.key == 0 ? pw.TextAlign.left : pw.TextAlign.right),
      )).toList(),
    ));
  }
  void addDetailGroups(List<CategoryRow> categories, {required bool income}) {
    final sorted = [...categories]..sort((a, b) => b.amount.compareTo(a.amount));
    for (final category in sorted) {
      final rows = d.detailRows.where((r) =>
          (income ? r.debit > 0 : r.credit > 0) && categoryOf(r) == category.category &&
          !isInternalTransfer(categoryOf(r))).toList();
      addRow(['', category.category, '${formatRp(category.amount)} (${category.percent.toStringAsFixed(1).replaceAll('.', ',')}%)'], category: true);
      for (final row in rows) {
        addRow([row.date, row.description, formatRp(income ? row.debit : row.credit)]);
      }
    }
  }
  addRow(['Tanggal', 'Uraian', 'Jumlah'], header: true);
  addRow(['', 'A. PEMASUKAN', ''], category: true);
  addDetailGroups(d.incomeByCategory, income: true);
  addRow(['', 'Total Pemasukan', formatRp(totalIncome)], total: true);
  addRow(['', 'B. PENGELUARAN', ''], category: true);
  addDetailGroups(d.expenseByCategory, income: false);
  addRow(['', 'Total Pengeluaran', formatRp(totalExpense)], total: true);

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(30, 24, 30, 34),
    header: (ctx) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
        if (d.logoBytes != null) pw.Image(pw.MemoryImage(d.logoBytes!), width: 48, height: 48),
        if (d.logoBytes != null) pw.SizedBox(width: 9),
        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(d.orgName.toUpperCase(), style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: navy)),
          if (d.orgAddress.isNotEmpty) pw.Text(d.orgAddress, style: small),
          if (d.orgPhone.isNotEmpty) pw.Text('Telp ${d.orgPhone}', style: small),
        ])),
      ]),
      pw.SizedBox(height: 5),
      pw.Divider(color: navy, thickness: 2),
      pw.SizedBox(height: 1),
      pw.Divider(color: navy, thickness: 0.6),
      pw.SizedBox(height: 7),
      pw.Center(child: pw.Text(reportHeading, style: title, textAlign: pw.TextAlign.center)),
      pw.Center(child: pw.Text('Periode ${d.periodLabel}', style: normal)),
      if (d.filterLabel.isNotEmpty) pw.Center(child: pw.Text('Filter: ${d.filterLabel}', style: small)),
      pw.SizedBox(height: 8),
    ]),
    footer: (ctx) => pw.Column(children: [
      pw.Divider(color: PdfColors.grey600, thickness: 0.6),
      pw.Text('DaFin | ${d.orgName} - $reportHeading | Halaman ${ctx.pageNumber} dari ${ctx.pagesCount}', style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
    ]),
    build: (ctx) => [
      sectionTitle('KESIMPULAN'),
      pw.Text('A. PEMASUKAN', style: section),
      pw.SizedBox(height: 5),
      if (d.incomeByCategory.isEmpty) pw.Text('Tidak ada pemasukan pada periode ini.', style: normal),
      ...d.incomeByCategory.map((r) => categoryBar(r, totalIncome, teal)),
      pw.Divider(color: PdfColors.grey400),
      totalLine('Total Pemasukan', formatRp(totalIncome), strong: true),
      pw.SizedBox(height: 9),
      pw.Text('B. PENGELUARAN', style: section),
      pw.SizedBox(height: 5),
      if (d.expenseByCategory.isEmpty) pw.Text('Tidak ada pengeluaran pada periode ini.', style: normal),
      ...d.expenseByCategory.map((r) => categoryBar(r, totalExpense, navy)),
      pw.Divider(color: PdfColors.grey400),
      totalLine('Total Pengeluaran', formatRp(totalExpense), strong: true),
      if (unitReport) ...[
        sectionTitle('C. SALDO'),
        totalLine('Saldo Awal', formatRp(d.openingBalance)),
        totalLine('Total Pemasukan', formatRp(totalIncome)),
        totalLine('Total Pengeluaran', '-${formatRp(totalExpense)}', negative: true),
        totalLine('Pindah Saldo antar Unit', '${d.transferNet < 0 ? '-' : ''}${formatRp(d.transferNet.abs())}'),
        totalLine('Saldo Akhir', formatRp(d.balance), strong: true),
      ],
      pw.NewPage(),
      if (!unitReport) ...[
        sectionTitle('C. SALDO'),
        totalLine('Saldo Awal', formatRp(d.openingBalance)),
        totalLine('Total Pemasukan', formatRp(totalIncome)),
        totalLine('Total Pengeluaran', '-${formatRp(totalExpense)}', negative: true),
        totalLine('Saldo Akhir', formatRp(d.balance), strong: true),
      ],
      sectionTitle('RINCIAN'),
      pw.Table(
        border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.45),
        columnWidths: const {0: pw.FixedColumnWidth(78), 1: pw.FlexColumnWidth(3), 2: pw.FixedColumnWidth(112)},
        children: tableRows,
      ),
      pw.NewPage(),
      pw.Text('PENGESAHAN', style: section),
      pw.SizedBox(height: 5),
      pw.Text('Tanggal laporan: ${d.reportDate}', style: normal),
      pw.SizedBox(height: 14),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(child: signatureBlock('Dibuat oleh,', 'Bendahara Umum', d.bendaharaName)),
        pw.Expanded(child: signatureBlock('Mengetahui,', 'Ketua Yayasan', d.ketuaName)),
      ]),
    ],
  ));
  return doc.save();
}

/// PDF Analisis Kategori (v1.2.0): daftar kategori dengan total + %,
/// diurutkan sesuai pilihan pengguna. Selalu A4.
Future<Uint8List> buildCategoryPdf({
  required String orgName,
  required String orgAddress,
  required String orgPhone,
  Uint8List? logoBytes,
  required String periodLabel,
  required String typeLabel, // 'Pemasukan' atau 'Pengeluaran'
  required List<CategoryRow> rows,
  required int total,
  required String filterLabel,
  required String reportDate,
  String? bendaharaName,
  String? ketuaName,
}) async {
  final doc = pw.Document();
  final headerStyle = pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900);
  final sectionStyle = pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900);
  final cellStyle = pw.TextStyle(fontSize: 10);
  final cellBold = pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold);
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      header: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
            if (logoBytes != null) pw.Image(pw.MemoryImage(logoBytes), width: 52, height: 52),
            if (logoBytes != null) pw.SizedBox(width: 10),
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(orgName.toUpperCase(), style: headerStyle),
                if (orgAddress.isNotEmpty)
                  pw.Text(orgAddress, style: pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700)),
                if (orgPhone.isNotEmpty)
                  pw.Text('Telp $orgPhone', style: pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700)),
              ]),
            ),
          ]),
          pw.SizedBox(height: 4),
          pw.Divider(color: PdfColors.blue900, thickness: 2),
          pw.SizedBox(height: 1),
          pw.Divider(color: PdfColors.blue900, thickness: 0.5),
          pw.SizedBox(height: 6),
          pw.Center(child: pw.Text('ANALISIS KATEGORI $typeLabel'.toUpperCase(), style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900))),
          pw.Center(child: pw.Text('Periode $periodLabel', style: const pw.TextStyle(fontSize: 11))),
          if (filterLabel.isNotEmpty)
            pw.Center(child: pw.Text('Filter: $filterLabel', style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700))),
          pw.SizedBox(height: 8),
        ],
      ),
      footer: (ctx) => pw.Column(children: [
        pw.Divider(),
        pw.Text('$orgName - Analisis Kategori | Halaman ${ctx.pageNumber} dari ${ctx.pagesCount}.',
            style: pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
      ]),
      build: (ctx) => [
        pw.Text('Kategori $typeLabel', style: sectionStyle),
        pw.SizedBox(height: 8),
        if (rows.isEmpty)
          pw.Text('Tidak ada data pada periode ini.', style: cellStyle)
        else
          pw.Table.fromTextArray(
            headers: const ['Kategori', 'Jumlah', '%'],
            data: [
              ...rows.map((r) => [r.category, formatRp(r.amount), '${r.percent.toStringAsFixed(1)}%']),
              ['TOTAL', formatRp(total), '100%'],
            ],
            headerStyle: cellBold,
            cellStyle: cellStyle,
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            cellAlignment: pw.Alignment.centerLeft,
            cellAlignments: {1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight},
          ),
        pw.SizedBox(height: 24),
        pw.Text('Tanggal laporan: $reportDate', style: cellStyle),
        pw.SizedBox(height: 12),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(child: pw.Column(children: [
              pw.Text('Dibuat oleh,', style: const pw.TextStyle(fontSize: 11)),
              pw.Text('Bendahara Umum', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 56),
              pw.Container(
                width: 150,
                decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(width: 1))),
                child: pw.Center(child: pw.Text(bendaharaName ?? '(............................)', style: const pw.TextStyle(fontSize: 11))),
              ),
            ])),
            pw.Expanded(child: pw.Column(children: [
              pw.Text('Mengetahui,', style: const pw.TextStyle(fontSize: 11)),
              pw.Text('Ketua Yayasan', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 56),
              pw.Container(
                width: 150,
                decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(width: 1))),
                child: pw.Center(child: pw.Text(ketuaName ?? '(............................)', style: const pw.TextStyle(fontSize: 11))),
              ),
            ])),
          ],
        ),
      ],
    ),
  );
  return doc.save();
}
