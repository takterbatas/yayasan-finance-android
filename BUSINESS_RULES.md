# BUSINESS_RULES — Yayasan Finance

Aturan bisnis yang ditegakkan di kode (bukan sekadar di dokumen).

## 1. Status transaksi & approval
- Alur: `Draft → Diajukan → Disetujui / Ditolak`. Ditolak bisa diajukan ulang.
- Hanya pembuat transaksi (atau Super Admin) yang boleh mengajukan draft.
- Hanya Ketua Yayasan (atau Super Admin) yang boleh menyetujui/menolak.
- **Pemisahan tugas:** pengguna tidak boleh menyetujui transaksi yang ia buat
  sendiri. Dicek di `AppDb.changeStatus`, bukan hanya di UI.
- Setiap keputusan persetujuan menyimpan: penyetuju, waktu, keputusan,
  catatan, status sebelum & sesudah (tabel `approvals`).

## 2. Saldo & posting
- **Hanya transaksi `Disetujui` yang mengubah saldo** kas/bank dan masuk
  laporan/dashboard. Draft/Diajukan/Ditolak tidak memengaruhi saldo.
- Persetujuan membuat jurnal double-entry seimbang dan mengupdate saldo
  dalam SATU transaksi database (atomik). Jurnal tidak seimbang → posting
  dibatalkan.
- Jurnal pemasukan: Debit Kas/Bank, Kredit Pendapatan.
  Jurnal pengeluaran: Debit Beban, Kredit Kas/Bank.

## 3. Koreksi transaksi yang sudah disetujui
- DILARANG edit/hapus diam-diam. Koreksi hanya lewat **reversal**: dibuat
  transaksi lawan + jurnal pembalik, saldo dikembalikan, transaksi asal
  berstatus `Dibatalkan` dengan tautan ke transaksi reversal, dan tercatat
  di audit log.

## 4. Transfer internal kas/bank
- Memindahkan saldo antar rekening. **Bukan** pemasukan dan **bukan**
  pengeluaran — tidak masuk laporan pemasukan/pengeluaran.
- Saldo asal tidak boleh kurang dari jumlah transfer; rekening asal dan
  tujuan harus berbeda.

## 5. Anggaran
- Anggaran tahunan per unit/kategori.
- Realisasi = total pengeluaran **Disetujui** pada cakupan anggaran.
- Sisa = Anggaran − Realisasi. Persentase = Realisasi / Anggaran × 100%.
- Peringatan tampil bila realisasi ≥ 90% (dan warna merah di donat).

## 6. Piutang & utang (rencana)
- Piutang/utang yang belum dibayar TIDAK dihitung sebagai kas masuk/keluar.
- Belum diimplementasikan di Phase 1 (lihat IMPLEMENTATION_STATUS.md).

## 7. Audit log
- Mencatat: login, buat/ubah/ajukan/setujui/tolak/reversal transaksi,
  transfer, buat anggaran, hapus data contoh.
- Audit log tidak bisa diubah/dihapus dari aplikasi.

## 8. Data contoh (seed)
- Data awal ditandai `is_seed = 1` dan bisa dihapus dari Pengaturan
  ("Hapus Data Contoh") — data asli pengguna tidak ikut terhapus.
- Angka seed: pemasukan Rp 245.750.000, pengeluaran Rp 189.420.000,
  saldo Rp 56.330.000 (sama dengan mockup), dihitung dari 40 transaksi
  contoh yang disetujui + 2 pengajuan menunggu persetujuan.
