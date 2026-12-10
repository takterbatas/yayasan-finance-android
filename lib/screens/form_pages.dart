import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/logo.dart';
import '../core/theme.dart';
import '../data/supabase_auth.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

/// HALAMAN FORM (v1.2.1, aturan user "kalo Android sebaiknya Halaman
/// semua" — 2026-12-10): SEMUA form, detail, dan input panjang adalah
/// HALAMAN penuh dengan AppBar + tombol kembali — BUKAN dialog/popup.
/// Dialog HANYA untuk konfirmasi singkat Ya/Tidak (confirmDialog) dan
/// pilihan singkat (format export) serta dialog sistem (pemilih tanggal).
///
/// Pola label halaman ini: label di ATAS field (bukan floating label),
/// supaya tidak ada teks yang tertembus garis border — cacat yang
/// dilaporkan user di dialog "Ubah Administrator" (2026-12-10).
/// Field di halaman ini memakai hintText saja, tanpa labelText.

/// Label kecil di atas sebuah field.
class _LabeledField extends StatelessWidget {
  final String label;
  final Widget child;
  const _LabeledField({required this.label, required this.child});
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.navy)),
          const SizedBox(height: 6),
          child,
          const SizedBox(height: 14),
        ],
      );
}

/// Kerangka halaman form: AppBar + konten gulir + tombol simpan yang
/// menempel di bawah (SafeArea — tidak tertutup navigation bar sistem).
class _FormPageScaffold extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final String saveLabel;
  final VoidCallback? onSave;
  final bool saving;
  const _FormPageScaffold({
    required this.title,
    required this.children,
    required this.saveLabel,
    required this.onSave,
    this.saving = false,
  });
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Column(children: [
          Expanded(
            child: SingleChildScrollView(
              padding: scrollBottomPadding(context),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: saving ? null : onSave,
                child: Text(saving ? 'Menyimpan...' : saveLabel),
              ),
            ),
          ),
        ]),
      );
}

/// Field tanggal (ketuk → pemilih tanggal sistem).
class _DateField extends StatelessWidget {
  final String label;
  final DateTime date;
  final ValueChanged<DateTime> onPick;
  const _DateField({required this.label, required this.date, required this.onPick});
  @override
  Widget build(BuildContext context) => _LabeledField(
        label: label,
        child: InkWell(
          onTap: () async {
            final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime(2035));
            if (d != null) onPick(d);
          },
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(children: [
              const Icon(Icons.calendar_today_outlined, size: 20, color: AppColors.muted),
              const SizedBox(width: 10),
              Text(formatTanggal(date), style: const TextStyle(fontSize: 16)),
            ]),
          ),
        ),
      );
}

/// Dropdown dengan label di atas (bukan floating label) — dipakai di semua
/// halaman form. Memakai DropdownButton (bukan DropdownButtonFormField)
/// supaya nilai terkontrol penuh lewat `value` tanpa peringatan deprecated.
class _LabeledDropdown<T> extends StatelessWidget {
  final String label;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final String hint;
  const _LabeledDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.hint = 'Pilih',
  });
  @override
  Widget build(BuildContext context) => _LabeledField(
        label: label,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: DropdownButton<T>(
            value: value,
            hint: Text(hint, style: const TextStyle(color: AppColors.muted)),
            items: items,
            onChanged: onChanged,
            isExpanded: true,
            underline: const SizedBox.shrink(),
            icon: const Icon(Icons.arrow_drop_down, color: AppColors.muted),
          ),
        ),
      );
}

/// Halaman input SATU field (pengganti dialog input satu field).
/// Mengembalikan teks yang dimasukkan (trim) atau null bila dibatalkan.
/// Dipakai untuk: alasan pengajuan, catatan reversal, reset password,
/// nama kategori/unit, nominal saldo awal.
class TextInputPage extends StatefulWidget {
  final String title;
  final String label;
  final String? hint;
  final String? initial;
  final String buttonLabel;
  final bool required;
  final bool obscureText;
  final TextInputType keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final String? prefixText;
  final String? helperText;
  final int maxLines;
  const TextInputPage({
    super.key,
    required this.title,
    required this.label,
    this.hint,
    this.initial,
    this.buttonLabel = 'Simpan',
    this.required = false,
    this.obscureText = false,
    this.keyboardType = TextInputType.text,
    this.inputFormatters,
    this.prefixText,
    this.helperText,
    this.maxLines = 1,
  });
  @override
  State<TextInputPage> createState() => _TextInputPageState();
}

class _TextInputPageState extends State<TextInputPage> {
  late final TextEditingController _c = TextEditingController(text: widget.initial ?? '');
  String? _error;

  void _save() {
    final v = _c.text.trim();
    if (widget.required && v.isEmpty) {
      setState(() => _error = '${widget.label} wajib diisi.');
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) => _FormPageScaffold(
        title: widget.title,
        saveLabel: widget.buttonLabel,
        onSave: _save,
        children: [
          _LabeledField(
            label: widget.label,
            child: TextField(
              controller: _c,
              autofocus: true,
              obscureText: widget.obscureText,
              keyboardType: widget.keyboardType,
              inputFormatters: widget.inputFormatters,
              maxLines: widget.maxLines,
              decoration: InputDecoration(
                hintText: widget.hint,
                prefixText: widget.prefixText,
                helperText: widget.helperText,
                errorText: _error,
              ),
            ),
          ),
          if (widget.helperText == null)
            const Text(
              'Ketuk tombol kembali di atas untuk membatalkan.',
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
        ],
      );
}

/// Halaman atur PIN (pengganti dialog PIN di layar Keamanan).
/// Mengembalikan PIN baru (4–6 digit) atau null bila dibatalkan.
class PinSetupPage extends StatefulWidget {
  final bool isChange;
  const PinSetupPage({super.key, required this.isChange});
  @override
  State<PinSetupPage> createState() => _PinSetupPageState();
}

class _PinSetupPageState extends State<PinSetupPage> {
  final _c1 = TextEditingController();
  final _c2 = TextEditingController();
  String? _error;

  void _save() {
    final pin = _c1.text.trim();
    if (pin.length < 4 || pin.length > 6 || int.tryParse(pin) == null) {
      setState(() => _error = 'PIN harus 4–6 digit angka.');
      return;
    }
    if (pin != _c2.text.trim()) {
      setState(() => _error = 'PIN tidak sama.');
      return;
    }
    Navigator.pop(context, pin);
  }

  @override
  Widget build(BuildContext context) => _FormPageScaffold(
        title: widget.isChange ? 'Ubah PIN' : 'Buat PIN',
        saveLabel: 'Simpan PIN',
        onSave: _save,
        children: [
          _LabeledField(
            label: 'PIN (4–6 digit angka)',
            child: TextField(
              controller: _c1,
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              obscureText: true,
              decoration: const InputDecoration(counterText: ''),
            ),
          ),
          _LabeledField(
            label: 'Ulangi PIN',
            child: TextField(
              controller: _c2,
              keyboardType: TextInputType.number,
              maxLength: 6,
              obscureText: true,
              decoration: const InputDecoration(counterText: ''),
            ),
          ),
          if (_error != null)
            Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 14)),
          const Text(
            'PIN dipakai untuk masuk cepat saat aplikasi dibuka lagi. PIN salah 5 kali mengunci layar kunci sementara 5 menit.',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      );
}

/// Halaman Tentang Aplikasi (pengganti dialog "Tentang Aplikasi").
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Tentang Aplikasi')),
        body: SingleChildScrollView(
          padding: scrollBottomPadding(context),
          child: const Column(children: [
            const SizedBox(height: 24),
            const YayasanLogo(size: 96),
            const SizedBox(height: 16),
            const Text('DaFin', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 22, color: AppColors.navy)),
            const Text('v1.3.8 (build 27)', style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 16),
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Sistem Informasi Manajemen Keuangan\nYayasan Darul Fiqhi Abadi\nTransparan • Akuntabel • Profesional\n\nSQLite lokal + sinkronisasi Supabase.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ]),
        ),
      );
}

/// Pilihan peran pengguna (dipakai halaman form pengguna).
const userRoleOptions = [
  ('bendahara', 'Bendahara'),
  ('ketua', 'Ketua Yayasan'),
  ('auditor', 'Auditor'),
  ('unit_admin', 'Admin Unit'),
  ('super_admin', 'Super Admin'),
];

/// Halaman tambah/ubah pengguna (pengganti dialog "Ubah Administrator" /
/// "Tambah Pengguna" di Kelola Pengguna). Mengembalikan true bila tersimpan.
class UserFormPage extends StatefulWidget {
  final AppUser? user; // null = tambah baru
  const UserFormPage({super.key, this.user});
  @override
  State<UserFormPage> createState() => _UserFormPageState();
}

class _UserFormPageState extends State<UserFormPage> {
  late final _name = TextEditingController(text: widget.user?.name ?? '');
  late final _username = TextEditingController(text: widget.user?.username ?? '');
  late final _email = TextEditingController(text: widget.user?.email ?? '');
  final _pass = TextEditingController();
  late String _role = widget.user?.role ?? 'bendahara';
  late bool _active = widget.user?.active ?? true;
  bool _saving = false;

  bool get _isEdit => widget.user != null;

  Future<void> _save() async {
    final me = context.read<AppState>().user!;
    if (_name.text.trim().isEmpty || _username.text.trim().isEmpty || _email.text.trim().isEmpty) {
      showSnack(context, 'Nama, username, dan email wajib diisi.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      if (_isEdit) {
        await context.read<AppState>().repo.updateUser(
              id: widget.user!.id,
              name: _name.text.trim(),
              username: _username.text.trim(),
              email: _email.text.trim(),
              role: _role,
              unit: widget.user!.unit,
              active: _active,
              by: me,
            );
      } else {
        final repo = context.read<AppState>().repo;
        await repo.createUser(
              name: _name.text.trim(),
              username: _username.text.trim(),
              email: _email.text.trim(),
              password: _pass.text,
              role: _role,
              unit: null,
              by: me,
            );
        // v1.3.0: daftarkan akun Supabase Auth pengguna baru dengan kata
        // sandi ini (online). Bila offline → status 'pending', akun
        // didaftarkan otomatis saat pengguna login online pertama kali.
        AppUser? created;
        for (final u in await repo.listUsers()) {
          if (u.username == _username.text.trim().toLowerCase()) {
            created = u;
            break;
          }
        }
        if (created != null) {
          final link = await SupabaseAuthLink()
              .registerUser(user: created, password: _pass.text);
          if (mounted && !link.isLinked) {
            showSnack(context, 'Pengguna baru ditambahkan. ${link.message}');
          }
        }
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => _FormPageScaffold(
        title: _isEdit ? 'Ubah ${widget.user!.name}' : 'Tambah Pengguna',
        saveLabel: 'Simpan',
        saving: _saving,
        onSave: _save,
        children: [
          _LabeledField(
            label: 'Nama lengkap',
            child: TextField(controller: _name, textInputAction: TextInputAction.next, decoration: const InputDecoration(hintText: 'Nama lengkap')),
          ),
          _LabeledField(
            label: 'Username (login)',
            child: TextField(controller: _username, textInputAction: TextInputAction.next, decoration: const InputDecoration(hintText: 'huruf kecil, angka, . _ -')),
          ),
          _LabeledField(
            label: 'Email (kontak)',
            child: TextField(controller: _email, keyboardType: TextInputType.emailAddress, textInputAction: TextInputAction.next, decoration: const InputDecoration(hintText: 'email@contoh.id')),
          ),
          if (!_isEdit)
            _LabeledField(
              label: 'Password awal',
              child: TextField(controller: _pass, obscureText: true, decoration: const InputDecoration(hintText: 'Min. 8 karakter, huruf + angka')),
            ),
          _LabeledDropdown<String>(
            label: 'Peran',
            value: _role,
            hint: 'Pilih peran',
            items: userRoleOptions.map((r) => DropdownMenuItem(value: r.$1, child: Text(r.$2))).toList(),
            onChanged: (v) => setState(() => _role = v ?? _role),
          ),
          if (_isEdit)
            SwitchListTile(
              value: _active,
              onChanged: (v) => setState(() => _active = v),
              title: const Text('Akun aktif'),
              contentPadding: EdgeInsets.zero,
            ),
        ],
      );
}

/// Halaman tambah rekening (pengganti alur dialog Tambah Rekening di
/// Master Data: nama → jenis → saldo awal). Mengembalikan true bila tersimpan.
class AccountFormPage extends StatefulWidget {
  const AccountFormPage({super.key});
  @override
  State<AccountFormPage> createState() => _AccountFormPageState();
}

class _AccountFormPageState extends State<AccountFormPage> {
  final _name = TextEditingController();
  final _opening = TextEditingController();
  String _type = 'kas';
  bool _saving = false;

  Future<void> _save() async {
    final user = context.read<AppState>().user!;
    if (_name.text.trim().isEmpty) {
      showSnack(context, 'Nama rekening wajib diisi.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<AppState>().repo.addAccount(_name.text.trim(), _type, null, parseRupiah(_opening.text), user);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => _FormPageScaffold(
        title: 'Tambah Rekening',
        saveLabel: 'Simpan',
        saving: _saving,
        onSave: _save,
        children: [
          _LabeledField(
            label: 'Nama rekening',
            child: TextField(controller: _name, autofocus: true, decoration: const InputDecoration(hintText: 'Mis. BCA / Kas Tunai')),
          ),
          _LabeledDropdown<String>(
            label: 'Jenis rekening',
            value: _type,
            hint: 'Pilih jenis',
            items: const [
              DropdownMenuItem(value: 'kas', child: Text('Kas Tunai')),
              DropdownMenuItem(value: 'bank', child: Text('Bank')),
            ],
            onChanged: (v) => setState(() => _type = v ?? _type),
          ),
          _LabeledField(
            label: 'Saldo awal (Rp)',
            child: TextField(
              controller: _opening,
              keyboardType: TextInputType.number,
              inputFormatters: [RupiahInputFormatter()],
              decoration: const InputDecoration(hintText: '0', prefixText: 'Rp '),
            ),
          ),
        ],
      );
}

/// Halaman tambah/ubah unit/lembaga (v1.2.4, pengganti input satu field
/// "Ubah Unit / Lembaga" di Master Data — aturan "Halaman semua").
/// Selain nama, admin mengatur SALDO AWAL unit: dana yang sudah dimiliki
/// unit sebelum pencatatan di aplikasi. Saldo awal dihitung dalam saldo
/// unit (saldo awal + pemasukan − pengeluaran) dan memengaruhi validasi
/// pengeluaran (pengeluaran tidak boleh melebihi saldo unit).
/// Mengembalikan true bila tersimpan.
class UnitFormPage extends StatefulWidget {
  final MasterUnit? unit; // null = tambah baru
  const UnitFormPage({super.key, this.unit});
  @override
  State<UnitFormPage> createState() => _UnitFormPageState();
}

class _UnitFormPageState extends State<UnitFormPage> {
  late final _name = TextEditingController(text: widget.unit?.name ?? '');
  late final _opening = TextEditingController(
      text: widget.unit == null || widget.unit!.openingBalance == 0
          ? ''
          : widget.unit!.openingBalance.toString());
  bool _saving = false;

  bool get _isEdit => widget.unit != null;

  Future<void> _save() async {
    final user = context.read<AppState>().user!;
    if (_name.text.trim().isEmpty) {
      showSnack(context, 'Nama unit tidak boleh kosong.', error: true);
      return;
    }
    final opening = parseRupiah(_opening.text);
    setState(() => _saving = true);
    try {
      if (_isEdit) {
        await context.read<AppState>().repo.updateUnit(
              widget.unit!.id,
              _name.text.trim(),
              user,
              openingBalance: opening,
            );
      } else {
        await context.read<AppState>().repo.addUnit(
              _name.text.trim(),
              user,
              openingBalance: opening,
            );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => _FormPageScaffold(
        title: _isEdit ? 'Ubah Unit / Lembaga' : 'Tambah Unit / Lembaga',
        saveLabel: 'Simpan',
        saving: _saving,
        onSave: _save,
        children: [
          _LabeledField(
            label: 'Nama unit / lembaga',
            child: TextField(controller: _name, autofocus: true, decoration: const InputDecoration(hintText: 'Mis. MTs Al-Ihsan')),
          ),
          _LabeledField(
            label: 'Saldo awal (Rp)',
            child: TextField(
              controller: _opening,
              keyboardType: TextInputType.number,
              inputFormatters: [RupiahInputFormatter()],
              decoration: const InputDecoration(hintText: '0', prefixText: 'Rp '),
            ),
          ),
          const Text(
            'Saldo awal adalah dana yang sudah dimiliki unit ini sebelum dicatat di aplikasi (mis. sisa kas dari pembukuan lama). Saldo unit = saldo awal + pemasukan − pengeluaran. Jangan isi dana yang sama juga sebagai saldo awal rekening — dana itu akan terhitung ganda di saldo global.',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      );
}

/// Halaman tambah anggaran (pengganti dialog "Tambah Anggaran" di layar
/// Anggaran). Mengembalikan true bila tersimpan.
class BudgetFormPage extends StatefulWidget {
  const BudgetFormPage({super.key});
  @override
  State<BudgetFormPage> createState() => _BudgetFormPageState();
}

class _BudgetFormPageState extends State<BudgetFormPage> {
  List<String> _units = [];
  String _unit = 'Semua';
  final _amount = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    context.read<AppState>().repo.listUnits().then((u) {
      if (mounted) setState(() => _units = u);
    });
  }

  Future<void> _save() async {
    final user = context.read<AppState>().user!;
    final amount = parseRupiah(_amount.text);
    if (amount <= 0) {
      showSnack(context, 'Jumlah anggaran harus lebih dari Rp 0.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<AppState>().repo.addBudget(_unit, 'Semua Kategori', 2025, amount, user);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => _FormPageScaffold(
        title: 'Tambah Anggaran 2025',
        saveLabel: 'Simpan',
        saving: _saving,
        onSave: _save,
        children: [
          _LabeledDropdown<String>(
            label: 'Unit',
            value: _unit,
            hint: 'Pilih unit',
            items: ['Semua', ..._units].map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
            onChanged: (v) => setState(() => _unit = v ?? _unit),
          ),
          _LabeledField(
            label: 'Jumlah Anggaran (Rp)',
            child: TextField(
              controller: _amount,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [RupiahInputFormatter()],
              decoration: const InputDecoration(hintText: '0', prefixText: 'Rp '),
            ),
          ),
          const Text(
            'Realisasi = total pengeluaran TERCATAT pada cakupan anggaran.',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      );
}

/// Halaman transfer internal antar rekening (pengganti dialog "Transfer
/// Internal" di layar Kas & Bank). Mengembalikan true bila tersimpan.
class TransferPage extends StatefulWidget {
  final List<CashBankAccount> accounts;
  const TransferPage({super.key, required this.accounts});
  @override
  State<TransferPage> createState() => _TransferPageState();
}

class _TransferPageState extends State<TransferPage> {
  late String _from = widget.accounts.first.id;
  late String _to = widget.accounts.length > 1 ? widget.accounts[1].id : widget.accounts.first.id;
  final _amount = TextEditingController();
  final _note = TextEditingController(text: 'Transfer internal');
  bool _saving = false;

  Future<void> _save() async {
    final user = context.read<AppState>().user!;
    final amount = parseRupiah(_amount.text);
    if (amount <= 0) {
      showSnack(context, 'Jumlah transfer harus lebih dari Rp 0.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<AppState>().repo.transfer(_from, _to, amount, user, _note.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => _FormPageScaffold(
        title: 'Transfer Internal',
        saveLabel: 'Transfer',
        saving: _saving,
        onSave: _save,
        children: [
          _LabeledDropdown<String>(
            label: 'Dari rekening',
            value: _from,
            hint: 'Pilih rekening asal',
            items: widget.accounts.map((a) => DropdownMenuItem(value: a.id, child: Text('${a.name} — ${formatRp(a.currentBalance)}'))).toList(),
            onChanged: (v) => setState(() => _from = v ?? _from),
          ),
          _LabeledDropdown<String>(
            label: 'Ke rekening',
            value: _to,
            hint: 'Pilih rekening tujuan',
            items: widget.accounts.map((a) => DropdownMenuItem(value: a.id, child: Text(a.name))).toList(),
            onChanged: (v) => setState(() => _to = v ?? _to),
          ),
          _LabeledField(
            label: 'Jumlah (Rp)',
            child: TextField(
              controller: _amount,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [RupiahInputFormatter()],
              decoration: const InputDecoration(hintText: '0', prefixText: 'Rp '),
            ),
          ),
          _LabeledField(
            label: 'Catatan',
            child: TextField(controller: _note, decoration: const InputDecoration(hintText: 'Catatan transfer')),
          ),
          const Text(
            'Transfer internal memindahkan saldo antar rekening dan TIDAK dicatat sebagai pemasukan/pengeluaran.',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      );
}

/// Halaman rekonsiliasi kas/bank (pengganti dialog "Rekonsiliasi").
/// Selisih (nyata − aplikasi) dihitung langsung saat mengetik.
/// Mengembalikan true bila tersimpan.
class ReconciliationPage extends StatefulWidget {
  final CashBankAccount account;
  const ReconciliationPage({super.key, required this.account});
  @override
  State<ReconciliationPage> createState() => _ReconciliationPageState();
}

class _ReconciliationPageState extends State<ReconciliationPage> {
  late final _actual = TextEditingController(text: widget.account.currentBalance.toString());
  final _note = TextEditingController();
  bool _saving = false;

  int get _diff => parseRupiah(_actual.text) - widget.account.currentBalance;

  Future<void> _save() async {
    final user = context.read<AppState>().user!;
    setState(() => _saving = true);
    try {
      await context.read<AppState>().repo.recordReconciliation(
            widget.account.id,
            parseRupiah(_actual.text),
            DateTime.now().toIso8601String().substring(0, 10),
            _note.text.trim().isEmpty ? null : _note.text.trim(),
            user,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, 'Gagal menyimpan: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _recRow(String k, String v) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [Text(k), Text(v, style: const TextStyle(fontWeight: FontWeight.w700))],
      );

  @override
  Widget build(BuildContext context) => _FormPageScaffold(
        title: 'Rekonsiliasi — ${widget.account.name}',
        saveLabel: 'Simpan Rekonsiliasi',
        saving: _saving,
        onSave: _save,
        children: [
          _recRow('Saldo aplikasi', formatRp(widget.account.currentBalance)),
          const SizedBox(height: 14),
          _LabeledField(
            label: 'Saldo Nyata (Rp) *',
            child: TextField(
              controller: _actual,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [RupiahInputFormatter()],
              decoration: const InputDecoration(hintText: '0', prefixText: 'Rp ', helperText: 'Dari buku bank / hitung kas fisik'),
              onChanged: (_) => setState(() {}),
            ),
          ),
          _recRow('Selisih (nyata − aplikasi)', formatRp(_diff)),
          const SizedBox(height: 14),
          _LabeledField(
            label: 'Catatan (Opsional)',
            child: TextField(controller: _note, decoration: const InputDecoration(hintText: 'Catatan rekonsiliasi')),
          ),
          const Text(
            'Rekonsiliasi HANYA mencatat selisih — saldo aplikasi TIDAK diubah. Perbaikan saldo hanya lewat transaksi koreksi yang tercatat (reversal).',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      );
}

/// Halaman tambah piutang/utang (pengganti dialog "Tambah Piutang" /
/// "Tambah Utang"). [kind] = 'piutang' atau 'utang'.
/// Mengembalikan true bila tersimpan.
class DebtFormPage extends StatefulWidget {
  final String kind; // piutang | utang
  final List<String> categories;
  final String partyLabel;
  final String partyHint;
  const DebtFormPage({
    super.key,
    required this.kind,
    required this.categories,
    required this.partyLabel,
    required this.partyHint,
  });
  @override
  State<DebtFormPage> createState() => _DebtFormPageState();
}

class _DebtFormPageState extends State<DebtFormPage> {
  List<String> _units = [];
  late String _category = widget.categories.first;
  String _unit = '';
  DateTime _due = DateTime.now().add(const Duration(days: 14));
  final _party = TextEditingController();
  final _amount = TextEditingController();
  final _desc = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    context.read<AppState>().repo.listUnits().then((u) {
      if (mounted) setState(() { _units = u; if (_unit.isEmpty && u.isNotEmpty) _unit = u.first; });
    });
  }

  Future<void> _save() async {
    final user = context.read<AppState>().user!;
    final amount = parseRupiah(_amount.text);
    if (_party.text.trim().isEmpty || amount <= 0) {
      showSnack(context, 'Nama pihak dan jumlah wajib diisi.', error: true);
      return;
    }
    final dueStr = _due.toIso8601String().substring(0, 10);
    final today = DateTime.now().toIso8601String().substring(0, 10);
    setState(() => _saving = true);
    try {
      if (widget.kind == 'piutang') {
        await context.read<AppState>().repo.addReceivable(
              Receivable(
                id: '',
                party: _party.text.trim(),
                category: _category,
                unit: _unit.isEmpty ? 'Pendidikan' : _unit,
                totalAmount: amount,
                paidAmount: 0,
                dueDate: dueStr,
                date: today,
                description: _desc.text.trim().isEmpty ? null : _desc.text.trim(),
              ),
              user,
            );
      } else {
        await context.read<AppState>().repo.addPayable(
              Payable(
                id: '',
                party: _party.text.trim(),
                category: _category,
                unit: _unit.isEmpty ? 'Pendidikan' : _unit,
                totalAmount: amount,
                paidAmount: 0,
                dueDate: dueStr,
                date: today,
                description: _desc.text.trim().isEmpty ? null : _desc.text.trim(),
              ),
              user,
            );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, 'Gagal menyimpan: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPiutang = widget.kind == 'piutang';
    return _FormPageScaffold(
      title: isPiutang ? 'Tambah Piutang' : 'Tambah Utang',
      saveLabel: 'Simpan',
      saving: _saving,
      onSave: _save,
      children: [
        _LabeledField(
          label: '${widget.partyLabel} *',
          child: TextField(controller: _party, autofocus: true, decoration: InputDecoration(hintText: widget.partyHint)),
        ),
        _LabeledDropdown<String>(
          label: 'Kategori',
          value: _category,
          hint: 'Pilih kategori',
          items: widget.categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
          onChanged: (v) => setState(() => _category = v ?? _category),
        ),
        _LabeledDropdown<String>(
          label: 'Unit',
          value: _units.contains(_unit) ? _unit : null,
          hint: 'Pilih unit',
          items: _units.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
          onChanged: (v) => setState(() => _unit = v ?? _unit),
        ),
        _LabeledField(
          label: 'Jumlah Total (Rp) *',
          child: TextField(
            controller: _amount,
            keyboardType: TextInputType.number,
            inputFormatters: [RupiahInputFormatter()],
            decoration: const InputDecoration(hintText: '0', prefixText: 'Rp '),
          ),
        ),
        _DateField(label: 'Jatuh Tempo *', date: _due, onPick: (d) => setState(() => _due = d)),
        _LabeledField(
          label: 'Keterangan (Opsional)',
          child: TextField(controller: _desc, decoration: const InputDecoration(hintText: 'Keterangan')),
        ),
      ],
    );
  }
}

/// Halaman catat pembayaran piutang/utang (pengganti dialog "Bayar ...").
/// Mengembalikan true bila pembayaran tercatat.
class DebtPaymentPage extends StatefulWidget {
  final String kind; // piutang | utang
  final String debtId;
  final String party;
  final int remaining;
  const DebtPaymentPage({
    super.key,
    required this.kind,
    required this.debtId,
    required this.party,
    required this.remaining,
  });
  @override
  State<DebtPaymentPage> createState() => _DebtPaymentPageState();
}

class _DebtPaymentPageState extends State<DebtPaymentPage> {
  String _method = 'Transfer Bank';
  DateTime _date = DateTime.now();
  final _amount = TextEditingController();
  bool _saving = false;

  Future<void> _save() async {
    final user = context.read<AppState>().user!;
    final amount = parseRupiah(_amount.text);
    if (amount <= 0) {
      showSnack(context, 'Jumlah bayar harus lebih dari Rp 0.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final dateStr = _date.toIso8601String().substring(0, 10);
      late final String number;
      if (widget.kind == 'piutang') {
        number = await context.read<AppState>().repo.recordReceivablePayment(widget.debtId, amount, dateStr, _method, '', user);
      } else {
        number = await context.read<AppState>().repo.recordPayablePayment(widget.debtId, amount, dateStr, _method, '', user);
      }
      if (!mounted) return;
      showSnack(context, 'Pembayaran tercatat: $number.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, 'Gagal mencatat pembayaran: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPiutang = widget.kind == 'piutang';
    return _FormPageScaffold(
      title: 'Bayar ${isPiutang ? 'Piutang' : 'Utang'} — ${widget.party}',
      saveLabel: 'Catat Pembayaran',
      saving: _saving,
      onSave: _save,
      children: [
        Text('Sisa ${isPiutang ? 'piutang' : 'utang'}: ${formatRp(widget.remaining)}', style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 14),
        _LabeledField(
          label: 'Jumlah Bayar (Rp) *',
          child: TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [RupiahInputFormatter()],
            decoration: const InputDecoration(hintText: '0', prefixText: 'Rp '),
          ),
        ),
        _DateField(label: 'Tanggal Bayar', date: _date, onPick: (d) => setState(() => _date = d)),
        _LabeledDropdown<String>(
          label: 'Metode Pembayaran',
          value: _method,
          hint: 'Pilih metode',
          items: ['Tunai', 'Transfer Bank', 'QRIS', 'Cek/Giro'].map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
          onChanged: (v) => setState(() => _method = v ?? _method),
        ),
        Text(
          isPiutang
              ? 'Pembayaran langsung tercatat sebagai transaksi pemasukan — kas masuk saat itu juga. Bila pembayaran dibatalkan lewat reversal, sisa piutang dikembalikan.'
              : 'Pembayaran langsung tercatat sebagai transaksi pengeluaran — kas keluar saat itu juga. Bila pembayaran dibatalkan lewat reversal, sisa utang dikembalikan.',
          style: const TextStyle(fontSize: 12, color: AppColors.muted),
        ),
      ],
    );
  }
}

/// Halaman detail piutang/utang + riwayat pembayaran (pengganti dialog
/// detail di layar Piutang/Utang). Tombol "Bayar" membuka halaman
/// pembayaran; kembali dari sana memuat ulang halaman ini.
class DebtDetailPage extends StatefulWidget {
  final String kind; // piutang | utang
  final String debtId;
  const DebtDetailPage({super.key, required this.kind, required this.debtId});
  @override
  State<DebtDetailPage> createState() => _DebtDetailPageState();
}

class _DebtDetailPageState extends State<DebtDetailPage> {
  Receivable? _receivable;
  Payable? _payable;
  List<({String date, String method, String accountName, int amount, String status})> _payments = [];
  bool _loading = true;

  bool get _isPiutang => widget.kind == 'piutang';
  String get _party => _isPiutang ? _receivable!.party : _payable!.party;
  String get _category => _isPiutang ? _receivable!.category : _payable!.category;
  String get _unit => _isPiutang ? _receivable!.unit : _payable!.unit;
  int get _total => _isPiutang ? _receivable!.totalAmount : _payable!.totalAmount;
  int get _paid => _isPiutang ? _receivable!.paidAmount : _payable!.paidAmount;
  int get _remaining => _total - _paid;
  String get _dueDate => _isPiutang ? _receivable!.dueDate : _payable!.dueDate;
  String? get _description => _isPiutang ? _receivable!.description : _payable!.description;
  String get _status => _isPiutang ? _receivable!.status : _payable!.status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = context.read<AppState>().repo;
    if (_isPiutang) {
      final list = await repo.listReceivables();
      final r = list.where((x) => x.id == widget.debtId).toList();
      final pays = await repo.listReceivablePayments(widget.debtId);
      if (mounted) {
        setState(() {
          _receivable = r.isEmpty ? null : r.first;
          _payments = pays.map((p) => (date: p.date, method: p.paymentMethod, accountName: p.accountName, amount: p.amount, status: p.status)).toList();
          _loading = false;
        });
      }
    } else {
      final list = await repo.listPayables();
      final p = list.where((x) => x.id == widget.debtId).toList();
      final pays = await repo.listPayablePayments(widget.debtId);
      if (mounted) {
        setState(() {
          _payable = p.isEmpty ? null : p.first;
          _payments = pays.map((p) => (date: p.date, method: p.paymentMethod, accountName: p.accountName, amount: p.amount, status: p.status)).toList();
          _loading = false;
        });
      }
    }
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(k),
          Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user!;
    if (_loading) {
      return Scaffold(appBar: AppBar(title: Text(_isPiutang ? 'Detail Piutang' : 'Detail Utang')), body: const Center(child: CircularProgressIndicator()));
    }
    if ((_isPiutang && _receivable == null) || (!_isPiutang && _payable == null)) {
      return Scaffold(appBar: AppBar(title: const Text('Detail')), body: const Center(child: Text('Data tidak ditemukan.')));
    }
    return Scaffold(
      appBar: AppBar(title: Text(_party)),
      body: Column(children: [
        Expanded(
          child: SingleChildScrollView(
            padding: scrollBottomPadding(context),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$_category • $_unit', style: const TextStyle(color: AppColors.muted)),
              const SizedBox(height: 12),
              _row('Total', formatRp(_total)),
              _row('Sudah Dibayar', formatRp(_paid)),
              _row('Sisa', formatRp(_remaining)),
              _row('Jatuh Tempo', formatTanggal(DateTime.parse(_dueDate))),
              _row('Status', _status),
              if (_description != null) ...[
                const SizedBox(height: 6),
                Text(_description!, style: const TextStyle(fontSize: 13)),
              ],
              const SizedBox(height: 16),
              const Text('Riwayat Pembayaran', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              if (_payments.isEmpty)
                const Text('Belum ada pembayaran.', style: TextStyle(color: AppColors.muted)),
              ..._payments.map((p) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      Expanded(child: Text('${formatTanggal(DateTime.parse(p.date))} • ${p.method} • ${p.accountName}')),
                      Text(formatRp(p.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(width: 6),
                      StatusChip(p.status == 'dibatalkan' ? 'dibatalkan' : (p.status == 'ditolak' ? 'ditolak' : 'tercatat')),
                    ]),
                  )),
            ]),
          ),
        ),
        if (_remaining > 0 && user.canInput)
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  final saved = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DebtPaymentPage(kind: widget.kind, debtId: widget.debtId, party: _party, remaining: _remaining),
                    ),
                  );
                  if (saved == true) _load();
                },
                child: const Text('Bayar'),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Halaman ajukan perubahan transaksi (pengganti dialog "Ajukan Perubahan"
/// di detail transaksi). Mengembalikan nilai baru yang diajukan
/// (Map amount/category/unit/description/date) atau null bila dibatalkan.
/// Alasan tetap ditanyakan di halaman berikutnya (TextInputPage).
class ChangeRequestEditPage extends StatefulWidget {
  final Tx tx;
  final List<MasterCategory> categories;
  final List<String> units;
  const ChangeRequestEditPage({super.key, required this.tx, required this.categories, required this.units});
  @override
  State<ChangeRequestEditPage> createState() => _ChangeRequestEditPageState();
}

class _ChangeRequestEditPageState extends State<ChangeRequestEditPage> {
  late final _amount = TextEditingController(text: widget.tx.amount.toString());
  late String _category = widget.tx.category;
  late String _unit = widget.tx.unit;
  late DateTime _date = DateTime.parse(widget.tx.date);
  late final _desc = TextEditingController(text: widget.tx.description ?? '');

  void _save() {
    final amount = int.tryParse(_amount.text.replaceAll(RegExp(r'[^0-9]'), ''));
    if (amount == null || amount <= 0) {
      showSnack(context, 'Jumlah harus lebih dari 0.', error: true);
      return;
    }
    Navigator.pop(context, {
      'amount': amount,
      'category': _category,
      'unit': _unit,
      'description': _desc.text.trim(),
      'date': '${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}',
    });
  }

  @override
  Widget build(BuildContext context) => _FormPageScaffold(
        title: 'Ajukan Perubahan',
        saveLabel: 'Lanjut',
        onSave: _save,
        children: [
          const Text(
            'Nilai baru yang diajukan — berlaku hanya bila Admin menyetujui.',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 14),
          _LabeledField(
            label: 'Jumlah (Rp)',
            child: TextField(
              controller: _amount,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(hintText: '0', prefixText: 'Rp '),
            ),
          ),
          _LabeledDropdown<String>(
            label: 'Kategori',
            value: widget.categories.any((c) => c.name == _category) ? _category : null,
            hint: 'Pilih kategori',
            items: widget.categories.map((c) => DropdownMenuItem(value: c.name, child: Text(c.name))).toList(),
            onChanged: (v) => setState(() => _category = v ?? _category),
          ),
          _LabeledDropdown<String>(
            label: 'Unit',
            value: widget.units.contains(_unit) ? _unit : null,
            hint: 'Pilih unit',
            items: widget.units.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
            onChanged: (v) => setState(() => _unit = v ?? _unit),
          ),
          _DateField(label: 'Tanggal', date: _date, onPick: (d) => setState(() => _date = d)),
          _LabeledField(
            label: 'Keterangan',
            child: TextField(controller: _desc, decoration: const InputDecoration(hintText: 'Keterangan')),
          ),
        ],
      );
}
