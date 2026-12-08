import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';
import 'dart:io';
import 'dart:typed_data';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  String _period = 'Bulanan';
  int _year = 2025;
  int _month = 6;
  bool _exporting = false;

  static const _bulan = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

  Future<List<Tx>> _loadTx() async {
    final all = await context.read<AppState>().repo.listTransactions();
    return all.where((t) => t.status == 'disetujui').toList();
  }

  String _csv(List<Tx> txs, int income, int expense) {
    final buf = StringBuffer();
    buf.writeln('Laporan Keuangan Yayasan Pendidikan Al-Muttaqin');
    buf.writeln('Periode;$_period ${_period == 'Bulanan' ? '${_bulan[_month - 1]} $_year' : _year}');
    buf.writeln('Total Pemasukan;$income');
    buf.writeln('Total Pengeluaran;$expense');
    buf.writeln('Saldo Akhir;${income - expense}');
    buf.writeln('');
    buf.writeln('Nomor;Tanggal;Jenis;Kategori;Pihak;Unit;Jumlah;Metode;Rekening;Status');
    for (final t in txs) {
      buf.writeln('${t.number};${t.date};${t.type};${t.category};${t.party ?? ''};${t.unit};${t.amount};${t.paymentMethod};${t.accountName};${t.status}');
    }
    return buf.toString();
  }

  Future<void> _exportCsv() async {
    setState(() => _exporting = true);
    try {
      final all = await _loadTx();
      // Export mengikuti periode yang dipilih (sama seperti donat & ringkasan).
      final txs = (_period == 'Bulanan'
          ? all.where((t) => t.date.startsWith('$_year-${_month.toString().padLeft(2, '0')}'))
          : all.where((t) => t.date.startsWith('$_year'))).toList();
      final income = txs.where((t) => t.isIncome).fold<int>(0, (a, t) => a + t.amount);
      final expense = txs.where((t) => !t.isIncome).fold<int>(0, (a, t) => a + t.amount);
      final csv = _csv(txs, income, expense);
      final fileName = 'laporan-keuangan-${_year}-${_period == 'Bulanan' ? _month.toString().padLeft(2, '0') : 'tahun'}.csv';
      // Simpan lewat pemilih file sistem (SAF) — file CSV nyata diunduh/disimpan pengguna.
      final saved = await FilePicker.platform.saveFile(fileName: fileName, type: FileType.custom, allowedExtensions: ['csv'], bytes: Uint8List.fromList(csv.codeUnits));
      if (saved != null) {
        if (mounted) showSnack(context, 'Laporan CSV tersimpan: $saved');
        return;
      }
      // Fallback: bagikan file lewat share sheet.
      final tmp = File('${Directory.systemTemp.path}/$fileName');
      await tmp.writeAsString(csv);
      await Share.shareXFiles([XFile(tmp.path)], text: 'Laporan Keuangan Yayasan Finance');
    } catch (e) {
      if (mounted) showSnack(context, 'Export gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.read<AppState>().repo;
    return Scaffold(
      appBar: AppBar(title: const Text('Laporan Keuangan')),
      body: FutureBuilder(
      future: Future.wait([repo.listBudgets(_year), repo.summary(), _loadTx()]),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snap.hasError) return Center(child: Text('Gagal memuat laporan: ${snap.error}'));
        final budgets = snap.data![0] as List<Budget>;
        final s = snap.data![1] as ({int income, int expense, int balance, int pending});
        final txs = snap.data![2] as List<Tx>;
        final budget = budgets.isEmpty ? null : budgets.first;
        final anggaranTahunan = budget?.amount ?? 0;
        // v1.0.1 — donat MENGIKUTI periode yang dipilih (sebelumnya selalu tahunan
        // sementara Ringkasan di bawahnya bulanan, sehingga tidak nyambung):
        // Bulanan: anggaran bulanan = anggaran tahunan / 12, realisasi =
        //   pengeluaran DISETUJUI di bulan itu.
        // Tahunan/Kustom: anggaran tahunan penuh, realisasi = pengeluaran
        //   DISETUJUI di tahun itu. Persen tidak pernah di-hardcode.
        final inPeriod = _period == 'Bulanan'
            ? txs.where((t) => t.date.startsWith('$_year-${_month.toString().padLeft(2, '0')}'))
            : txs.where((t) => t.date.startsWith('$_year'));
        final inMonth = inPeriod.where((t) => t.isIncome).fold<int>(0, (a, t) => a + t.amount);
        final exMonth = inPeriod.where((t) => !t.isIncome).fold<int>(0, (a, t) => a + t.amount);
        final anggaran = _period == 'Bulanan' ? anggaranTahunan ~/ 12 : anggaranTahunan;
        final realized = exMonth;
        final percent = anggaran > 0 ? realized / anggaran * 100 : 0.0;
        final periodLabel = _period == 'Bulanan' ? '${_bulan[_month - 1]} $_year' : 'Tahun $_year';
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              for (final p in ['Bulanan', 'Tahunan', 'Kustom'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(p),
                    selected: _period == p,
                    selectedColor: AppColors.primary,
                    labelStyle: TextStyle(color: _period == p ? Colors.white : AppColors.ink),
                    onSelected: (_) {
                      setState(() => _period = p);
                      if (p == 'Kustom') showSnack(context, 'Rentang kustom: gunakan filter tanggal di daftar transaksi. Periode laporan mengikuti tahun berjalan.');
                    },
                  ),
                ),
            ]),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  if (_period == 'Bulanan')
                    DropdownButtonFormField<int>(
                      value: _month,
                      decoration: const InputDecoration(labelText: 'Periode'),
                      items: List.generate(12, (i) => DropdownMenuItem(value: i + 1, child: Text('${_bulan[i]} $_year'))),
                      onChanged: (v) => setState(() => _month = v ?? 6),
                    )
                  else
                    InputDecorator(
                      decoration: const InputDecoration(labelText: 'Periode'),
                      child: Text('Tahun $_year', style: const TextStyle(fontSize: 15)),
                    ),
                  const SizedBox(height: 12),
                  Text('Realisasi Anggaran — $periodLabel', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  DonutWidget(percent: percent),
                  const SizedBox(height: 14),
                  _moneyRow('Anggaran', anggaran, AppColors.primary),
                  _moneyRow('Realisasi', realized, AppColors.teal),
                  _moneyRow('Sisa', anggaran - realized, AppColors.green),
                  if (percent >= 90)
                    Container(
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: AppColors.error.withOpacity(.1), borderRadius: BorderRadius.circular(10)),
                      child: const Text('Peringatan: realisasi anggaran sudah ≥ 90%.', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w700)),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            const Text('Ringkasan Laporan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  _moneyRow('Pemasukan', inMonth, AppColors.teal, icon: Icons.add_circle_outline),
                  _moneyRow('Pengeluaran', exMonth, AppColors.error, icon: Icons.remove_circle_outline),
                  const Divider(),
                  _moneyRow('Saldo Akhir (keseluruhan)', s.balance, AppColors.navy, icon: Icons.account_balance_wallet_outlined),
                  const SizedBox(height: 6),
                  const Text('Dihitung dari transaksi berstatus Disetujui di database lokal.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _exporting ? null : _exportCsv,
                icon: const Icon(Icons.download_outlined),
                label: Text(_exporting ? 'Menyiapkan file...' : 'Export CSV'),
              ),
            ),
            const SizedBox(height: 8),
            const Text('Export PDF/Excel belum tersedia di Phase 1 — Export CSV di atas adalah file nyata yang tersimpan di HP. PDF menyusul di Phase 6.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 16),
          ]),
        );
      },
    ),
    );
  }

  Widget _moneyRow(String label, int value, Color color, {IconData? icon}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          if (icon != null) ...[Icon(icon, size: 18, color: color), const SizedBox(width: 8)]
          else ...[Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)), const SizedBox(width: 8)],
          Text(label, style: const TextStyle(fontSize: 14)),
          const Spacer(),
          Text(formatRp(value), style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );
}
