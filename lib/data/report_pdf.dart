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

/// Rangkum transaksi DISETUJUI per kategori (murni - bisa diuji).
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

/// Hitung saldo berjalan dari transaksi DISETUJUI yang sudah diurut tanggal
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

/// Data yang dibutuhkan laporan resmi (sudah dihitung dari DB oleh pemanggil).
class PdfReportData {
  final String orgName;
  final String orgAddress;
  final String orgPhone;
  final Uint8List? logoBytes;
  final String periodLabel;
  final String reportTitle; // mis. 'LAPORAN KEUANGAN BULANAN'
  final PdfPageFormat pageFormat; // A4 (default) atau F4/Folio
  final String reportDate; // mis. '8 Desember 2026'
  final int income;
  final int expense;
  final int balance;
  final int budgetAmount;
  final int budgetRealized;
  final int cash;
  final int receivable;
  final int payable;
  final int netAssets;
  final List<({String account, int debit, int credit})> trialRows;
  final int totalDebit;
  final int totalCredit;
  // Grafik batang pemasukan vs pengeluaran per bulan.
  final List<MonthlyBar> monthlyBars;
  // Rincian transaksi periode (hanya Disetujui, urut tanggal menaik).
  final int openingBalance;
  final List<DetailRow> detailRows;
  // Kesimpulan per kategori (nominal + %).
  final List<CategoryRow> incomeByCategory;
  final List<CategoryRow> expenseByCategory;
  // Tanda tangan.
  final String? bendaharaName;
  final String? ketuaName;
  // Laporan Arus Kas formal (v1.0.6) - sudah dihitung dari DB oleh pemanggil.
  final ({
    int opening, int closing, int netChange, int check,
    List<({String label, int amount})> operatingIn,
    List<({String label, int amount})> operatingOut,
    List<({String label, int amount})> investingIn,
    List<({String label, int amount})> investingOut,
    List<({String label, int amount})> financingIn,
    List<({String label, int amount})> financingOut,
  }) cashFlow;
  const PdfReportData({
    required this.orgName,
    this.orgAddress = '',
    this.orgPhone = '',
    this.logoBytes,
    required this.periodLabel,
    this.reportTitle = 'LAPORAN KEUANGAN BULANAN',
    this.pageFormat = PdfPageFormat.a4,
    required this.reportDate,
    required this.income,
    required this.expense,
    required this.balance,
    required this.budgetAmount,
    required this.budgetRealized,
    required this.cash,
    required this.receivable,
    required this.payable,
    required this.netAssets,
    required this.trialRows,
    required this.totalDebit,
    required this.totalCredit,
    this.monthlyBars = const [],
    required this.openingBalance,
    required this.detailRows,
    required this.incomeByCategory,
    required this.expenseByCategory,
    this.bendaharaName,
    this.ketuaName,
    required this.cashFlow,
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

/// Bangun file PDF laporan resmi: kop berlogo di tiap halaman, urutan
/// Grafik → Kesimpulan → Rincian → Neraca → Trial Balance → Arus Kas → TTD.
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
  final headerStyle = pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900);
  final sectionStyle = pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900);
  final subStyle = pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold);
  final cellStyle = pw.TextStyle(fontSize: 10);
  final cellSmall = pw.TextStyle(fontSize: 9);
  final cellBold = pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold);

  /// Bungkus bagian pendek agar judul + isi pindah utuh ke halaman berikut
  /// bila tidak muat (lihat _KeepTogether di atas).
  pw.Widget keepTogether(List<pw.Widget> children) => _KeepTogether(
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: children),
      );

  pw.Widget moneyTable(List<List<String>> rows) => pw.Table.fromTextArray(
        headers: const ['Uraian', 'Jumlah'],
        data: rows,
        headerStyle: cellBold,
        cellStyle: cellStyle,
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
        cellAlignment: pw.Alignment.centerLeft,
        cellAlignments: {1: pw.Alignment.centerRight},
      );

  // Kalimat kesimpulan otomatis (dari data, bukan karangan).
  String conclusionText() {
    if (d.detailRows.isEmpty && d.income == 0 && d.expense == 0) {
      return 'Belum ada transaksi yang disetujui pada periode ini, sehingga tidak ada pemasukan maupun pengeluaran yang dapat disimpulkan.';
    }
    final parts = <String>[];
    if (d.incomeByCategory.isNotEmpty) {
      final top = d.incomeByCategory.first;
      parts.add('Pemasukan terbesar berasal dari ${top.category} sebesar ${formatRp(top.amount)} (${top.percent.toStringAsFixed(1)}% dari total pemasukan).');
    }
    if (d.expenseByCategory.isNotEmpty) {
      final top = d.expenseByCategory.first;
      parts.add('Pengeluaran terbesar adalah ${top.category} sebesar ${formatRp(top.amount)} (${top.percent.toStringAsFixed(1)}% dari total pengeluaran).');
    }
    final surplus = d.income - d.expense;
    if (surplus >= 0) {
      parts.add('Periode ini surplus ${formatRp(surplus)} (pemasukan ${formatRp(d.income)} - pengeluaran ${formatRp(d.expense)}); saldo akhir kas & bank ${formatRp(d.balance)}.');
    } else {
      parts.add('Periode ini defisit ${formatRp(-surplus)} (pengeluaran ${formatRp(d.expense)} melebihi pemasukan ${formatRp(d.income)}); saldo akhir kas & bank ${formatRp(d.balance)}.');
    }
    return parts.join(' ');
  }

  /// Grafik batang Pemasukan vs Pengeluaran per bulan - digambar dengan
  /// widget pdf (Container), bukan gambar. Lebar batang sebanding dengan
  /// nilai (flex terhadap nilai terbesar).
  pw.Widget barChartBlock() {
    final bars = d.monthlyBars;
    if (bars.isEmpty || bars.every((b) => b.income == 0 && b.expense == 0)) {
      return pw.Text('Belum ada data grafik pada periode ini.', style: cellStyle);
    }
    final maxV = bars.fold<int>(1, (m, b) => [m, b.income, b.expense].reduce((a, c) => a > c ? a : c));
    pw.Widget barRow(int value, PdfColor color) {
      if (value <= 0) {
        return pw.Row(children: [
          pw.Expanded(child: pw.Container(height: 9)),
          pw.SizedBox(width: 62, child: pw.Text(formatCompact(0), textAlign: pw.TextAlign.right, style: cellSmall)),
        ]);
      }
      return pw.Row(children: [
        pw.Expanded(
          child: pw.Row(children: [
            pw.Expanded(flex: value, child: pw.Container(height: 9, color: color)),
            pw.Expanded(flex: maxV - value, child: pw.Container(height: 9)),
          ]),
        ),
        pw.SizedBox(width: 62, child: pw.Text(formatCompact(value), textAlign: pw.TextAlign.right, style: cellSmall)),
      ]);
    }

    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
        pw.Container(width: 10, height: 10, color: PdfColors.teal700),
        pw.SizedBox(width: 5),
        pw.Text('Pemasukan', style: cellSmall),
        pw.SizedBox(width: 16),
        pw.Container(width: 10, height: 10, color: PdfColors.blue700),
        pw.SizedBox(width: 5),
        pw.Text('Pengeluaran', style: cellSmall),
      ]),
      pw.SizedBox(height: 8),
      ...bars.map((b) => pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 6),
            child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.SizedBox(width: 44, child: pw.Text(b.label, style: cellSmall)),
              pw.Expanded(
                child: pw.Column(children: [
                  barRow(b.income, PdfColors.teal700),
                  pw.SizedBox(height: 2),
                  barRow(b.expense, PdfColors.blue700),
                ]),
              ),
            ]),
          )),
    ]);
  }

  /// Donat per kategori (Chart PieGrid bawaan paket pdf) + legenda manual.
  pw.Widget donutBlock(String title, List<CategoryRow> rows, int total) {
    final top = topCategories(rows);
    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text(title, style: subStyle),
      pw.SizedBox(height: 6),
      if (top.isEmpty)
        pw.Text('Tidak ada data pada periode ini.', style: cellStyle)
      else ...[
        pw.Center(
          child: pw.SizedBox(
            width: 140,
            height: 140,
            child: pw.Chart(
              grid: pw.PieGrid(),
              datasets: [
                for (var i = 0; i < top.length; i++)
                  pw.PieDataSet(
                    value: top[i].amount.toDouble(),
                    color: _pdfPalette[i % _pdfPalette.length],
                    innerRadius: 42,
                  ),
              ],
            ),
          ),
        ),
        pw.SizedBox(height: 6),
        ...top.asMap().entries.map((e) => pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 3),
              child: pw.Row(children: [
                pw.Container(width: 9, height: 9, color: _pdfPalette[e.key % _pdfPalette.length]),
                pw.SizedBox(width: 5),
                pw.Expanded(child: pw.Text(e.value.category, style: cellSmall)),
                pw.Text('${e.value.percent.toStringAsFixed(1)}%', style: cellSmall),
              ]),
            )),
      ],
    ]);
  }

  pw.Widget categoryTable(String title, List<CategoryRow> rows, int total) {
    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text(title, style: subStyle),
      pw.SizedBox(height: 4),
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
    ]);
  }

  pw.Widget signatureBlock(String roleTitle, String roleName, String? name) => pw.Column(
        children: [
          pw.Text(roleTitle, style: const pw.TextStyle(fontSize: 11)),
          pw.Text(roleName, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 56), // ruang tanda tangan basah
          pw.Container(
            width: 150,
            decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(width: 1))),
            child: pw.Center(
              child: pw.Text(name ?? '(............................)', style: const pw.TextStyle(fontSize: 11)),
            ),
          ),
        ],
      );

  pw.Widget cell(String text, {bool bold = false, pw.TextAlign align = pw.TextAlign.left, double size = 9, PdfColor? color}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.all(4),
        child: pw.Text(text,
            textAlign: align,
            style: pw.TextStyle(fontSize: size, color: color, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
      );

  /// Tabel Rincian Transaksi - satu pw.Table yang BOLEH terpotong antar
  /// halaman, dengan baris judul + baris header kolom yang berulang
  /// (repeat: true) di tiap halaman lanjutan.
  pw.Widget detailTable() {
    String trunc(String s, int n) => s.length > n ? '${s.substring(0, n)}...' : s;
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
      columnWidths: const {
        0: pw.FixedColumnWidth(50),
        1: pw.FixedColumnWidth(72),
        2: pw.FlexColumnWidth(2),
        3: pw.FlexColumnWidth(1),
        4: pw.FixedColumnWidth(70),
        5: pw.FixedColumnWidth(70),
        6: pw.FixedColumnWidth(74),
      },
      children: [
        // Baris judul bagian - berulang di tiap halaman lanjutan.
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: PdfColors.blue900),
          children: [
            cell('', size: 10),
            cell('', size: 10),
            cell('RINCIAN TRANSAKSI', bold: true, size: 10, color: PdfColors.white),
            cell('', size: 10),
            cell('', size: 10),
            cell('', size: 10),
            cell('', size: 10),
          ],
        ),
        // Baris header kolom - berulang di tiap halaman lanjutan.
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            cell('Tanggal', bold: true, align: pw.TextAlign.center),
            cell('Nomor', bold: true, align: pw.TextAlign.center),
            cell('Uraian', bold: true),
            cell('Unit', bold: true),
            cell('Debet', bold: true, align: pw.TextAlign.right),
            cell('Kredit', bold: true, align: pw.TextAlign.right),
            cell('Saldo', bold: true, align: pw.TextAlign.right),
          ],
        ),
        pw.TableRow(children: [
          cell('', size: 9),
          cell('', size: 9),
          cell('Saldo Awal', bold: true),
          cell('', size: 9),
          cell('', size: 9),
          cell('', size: 9),
          cell(formatRp(d.openingBalance), bold: true, align: pw.TextAlign.right),
        ]),
        ...d.detailRows.map((r) => pw.TableRow(children: [
              cell(r.date, align: pw.TextAlign.center, size: 8),
              cell(r.number, align: pw.TextAlign.center, size: 8),
              cell(trunc(r.description, 42)),
              cell(r.unit, size: 8),
              cell(r.debit > 0 ? formatRp(r.debit) : '-', align: pw.TextAlign.right),
              cell(r.credit > 0 ? formatRp(r.credit) : '-', align: pw.TextAlign.right),
              cell(formatRp(r.balance), align: pw.TextAlign.right),
            ])),
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            cell('', size: 9),
            cell('', size: 9),
            cell('Saldo Akhir', bold: true),
            cell('', size: 9),
            cell(formatRp(d.detailRows.fold<int>(0, (a, r) => a + r.debit)), bold: true, align: pw.TextAlign.right),
            cell(formatRp(d.detailRows.fold<int>(0, (a, r) => a + r.credit)), bold: true, align: pw.TextAlign.right),
            cell(formatRp(d.balance), bold: true, align: pw.TextAlign.right),
          ],
        ),
      ],
    );
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: d.pageFormat,
      margin: const pw.EdgeInsets.all(32),
      // Kop resmi di SETIAP halaman: logo + nama + alamat + telepon,
      // garis ganda, judul laporan + periode.
      header: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
            if (d.logoBytes != null) pw.Image(pw.MemoryImage(d.logoBytes!), width: 52, height: 52),
            if (d.logoBytes != null) pw.SizedBox(width: 10),
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(d.orgName.toUpperCase(), style: headerStyle),
                if (d.orgAddress.isNotEmpty)
                  pw.Text(d.orgAddress, style: pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700)),
                if (d.orgPhone.isNotEmpty)
                  pw.Text('Telp ${d.orgPhone}', style: pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700)),
              ]),
            ),
          ]),
          pw.SizedBox(height: 4),
          pw.Divider(color: PdfColors.blue900, thickness: 2),
          pw.SizedBox(height: 1),
          pw.Divider(color: PdfColors.blue900, thickness: 0.5),
          pw.SizedBox(height: 6),
          pw.Center(child: pw.Text(d.reportTitle, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900))),
          pw.Center(child: pw.Text('Periode ${d.periodLabel}', style: const pw.TextStyle(fontSize: 11))),
          pw.SizedBox(height: 8),
        ],
      ),
      footer: (ctx) => pw.Column(children: [
        pw.Divider(),
        pw.Text('${d.orgName} - ${d.reportTitle} | Halaman ${ctx.pageNumber} dari ${ctx.pagesCount}.',
            style: pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
      ]),
      build: (ctx) => [
        // 1) GRAFIK - judul + isi pindah utuh bila tidak muat.
        keepTogether([
          pw.Text('Grafik', style: sectionStyle),
          pw.SizedBox(height: 6),
          pw.Text('Pemasukan vs Pengeluaran per Bulan', style: subStyle),
          pw.SizedBox(height: 6),
          barChartBlock(),
        ]),
        pw.SizedBox(height: 12),
        keepTogether([
          pw.Text('Per Kategori', style: subStyle),
          pw.SizedBox(height: 6),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Expanded(child: donutBlock('Pemasukan per Kategori', d.incomeByCategory, d.income)),
            pw.SizedBox(width: 16),
            pw.Expanded(child: donutBlock('Pengeluaran per Kategori', d.expenseByCategory, d.expense)),
          ]),
        ]),
        pw.SizedBox(height: 16),
        // 2) KESIMPULAN - tabel kategori pindah utuh, kalimat + ringkasan utuh.
        keepTogether([
          pw.Text('Kesimpulan', style: sectionStyle),
          pw.SizedBox(height: 6),
          categoryTable('Pemasukan', d.incomeByCategory, d.income),
          pw.SizedBox(height: 8),
          categoryTable('Pengeluaran', d.expenseByCategory, d.expense),
        ]),
        pw.SizedBox(height: 12),
        keepTogether([
          pw.Text('Kesimpulan', style: subStyle),
          pw.SizedBox(height: 4),
          pw.Text(conclusionText(), style: cellStyle),
          pw.SizedBox(height: 10),
          pw.Text('Ringkasan', style: subStyle),
          pw.SizedBox(height: 4),
          moneyTable([
            ['Total Pemasukan', formatRp(d.income)],
            ['Total Pengeluaran', formatRp(d.expense)],
            ['Surplus / (Defisit)', formatRp(d.income - d.expense)],
            ['Saldo Akhir (Kas & Bank)', formatRp(d.balance)],
            ['Anggaran', formatRp(d.budgetAmount)],
            ['Realisasi Anggaran', formatRp(d.budgetRealized)],
          ]),
        ]),
        pw.SizedBox(height: 16),
        // 3) RINCIAN - tabel boleh terpotong antar halaman; judul + header
        //    kolom berulang di tiap halaman lanjutan (di dalam tabel).
        if (d.detailRows.isEmpty)
          keepTogether([
            pw.Text('Rincian Transaksi', style: sectionStyle),
            pw.SizedBox(height: 6),
            pw.Text('Belum ada transaksi yang disetujui pada periode ini.', style: cellStyle),
          ])
        else
          detailTable(),
        pw.SizedBox(height: 16),
        // 4) NERACA
        keepTogether([
          pw.Text('Neraca (Posisi Keuangan)', style: sectionStyle),
          pw.SizedBox(height: 6),
          moneyTable([
            ['Aset - Kas & Bank', formatRp(d.cash)],
            ['Aset - Piutang (sisa)', formatRp(d.receivable)],
            ['Total Aset', formatRp(d.cash + d.receivable)],
            ['Kewajiban - Utang (sisa)', formatRp(d.payable)],
            ['Aset Neto (Aset - Kewajiban)', formatRp(d.netAssets)],
          ]),
        ]),
        pw.SizedBox(height: 16),
        // 5) TRIAL BALANCE
        keepTogether([
          pw.Text('Trial Balance (Neraca Saldo)', style: sectionStyle),
          pw.SizedBox(height: 6),
          pw.Table.fromTextArray(
            headers: const ['Akun', 'Debit', 'Kredit'],
            data: [
              ...d.trialRows.map((r) => [r.account, formatRp(r.debit), formatRp(r.credit)]),
              ['TOTAL', formatRp(d.totalDebit), formatRp(d.totalCredit)],
            ],
            headerStyle: cellBold,
            cellStyle: cellStyle,
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            cellAlignment: pw.Alignment.centerLeft,
            cellAlignments: {1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight},
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            d.totalDebit == d.totalCredit
                ? 'Total debit = total kredit - jurnal seimbang.'
                : 'PERINGATAN: total debit TIDAK sama dengan total kredit - periksa jurnal.',
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold,
                color: d.totalDebit == d.totalCredit ? PdfColors.green800 : PdfColors.red800),
          ),
          pw.SizedBox(height: 8),
          pw.Text('Catatan: semua angka dihitung dari transaksi berstatus Disetujui di database lokal. Piutang/utang yang belum dibayar tidak dihitung sebagai kas.',
              style: pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
        ]),
        pw.SizedBox(height: 16),
        // 6) ARUS KAS
        keepTogether([
          pw.Text('Laporan Arus Kas', style: sectionStyle),
          pw.SizedBox(height: 6),
          moneyTable([
            ['Saldo Awal Kas & Bank', formatRp(d.cashFlow.opening)],
            ['A. Arus Kas dari Aktivitas Operasi', ''],
            ...d.cashFlow.operatingIn.map((r) => ['  Arus masuk - ${r.label}', formatRp(r.amount)]),
            ['  Jumlah Arus Masuk Operasi', formatRp(d.cashFlow.operatingIn.fold<int>(0, (a, r) => a + r.amount))],
            ...d.cashFlow.operatingOut.map((r) => ['  Arus keluar - ${r.label}', formatRp(r.amount)]),
            ['  Jumlah Arus Keluar Operasi', formatRp(d.cashFlow.operatingOut.fold<int>(0, (a, r) => a + r.amount))],
            ['  Arus Kas Bersih dari Operasi', formatRp(d.cashFlow.operatingIn.fold<int>(0, (a, r) => a + r.amount) - d.cashFlow.operatingOut.fold<int>(0, (a, r) => a + r.amount))],
            ['B. Arus Kas dari Aktivitas Investasi', ''],
            ...d.cashFlow.investingIn.map((r) => ['  ${r.label}', formatRp(r.amount)]),
            ...d.cashFlow.investingOut.map((r) => ['  ${r.label}', formatRp(r.amount)]),
            ['  Arus Kas Bersih dari Investasi', formatRp(d.cashFlow.investingIn.fold<int>(0, (a, r) => a + r.amount) - d.cashFlow.investingOut.fold<int>(0, (a, r) => a + r.amount))],
            ['C. Arus Kas dari Aktivitas Pendanaan', ''],
            ...d.cashFlow.financingIn.map((r) => ['  ${r.label}', formatRp(r.amount)]),
            ...d.cashFlow.financingOut.map((r) => ['  ${r.label}', formatRp(r.amount)]),
            ['  Arus Kas Bersih dari Pendanaan', formatRp(d.cashFlow.financingIn.fold<int>(0, (a, r) => a + r.amount) - d.cashFlow.financingOut.fold<int>(0, (a, r) => a + r.amount))],
            ['Kenaikan (Penurunan) Kas Bersih', formatRp(d.cashFlow.netChange)],
            ['Saldo Akhir Kas & Bank', formatRp(d.cashFlow.closing)],
          ]),
          pw.SizedBox(height: 8),
          pw.Text(
            d.cashFlow.check == 0
                ? 'Saldo akhir cocok dengan total saldo rekening Kas & Bank (selisih Rp 0).'
                : 'PERINGATAN: saldo akhir TIDAK cocok dengan rekening (selisih ${formatRp(d.cashFlow.check)}) - periksa transaksi/saldo.',
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold,
                color: d.cashFlow.check == 0 ? PdfColors.green800 : PdfColors.red800),
          ),
        ]),
        pw.SizedBox(height: 24),
        // TANDA TANGAN - blok pindah utuh, tidak pernah terbelah.
        keepTogether([
          pw.Text('Tanggal laporan: ${d.reportDate}', style: cellStyle),
          pw.SizedBox(height: 12),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(child: signatureBlock('Dibuat oleh,', 'Bendahara Umum', d.bendaharaName)),
              pw.Expanded(child: signatureBlock('Mengetahui,', 'Ketua Yayasan', d.ketuaName)),
            ],
          ),
        ]),
      ],
    ),
  );
  return doc.save();
}
