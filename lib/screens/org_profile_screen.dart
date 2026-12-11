import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

/// Profil Yayasan (v1.0.7) — nama, alamat, telepon, email, tahun periode.
/// Diubah admin (Super Admin / Ketua); peran lain hanya lihat.
/// Dipakai di Dashboard, kop PDF, dan kop laporan.
class OrgProfileScreen extends StatefulWidget {
  const OrgProfileScreen({super.key});
  @override
  State<OrgProfileScreen> createState() => _OrgProfileScreenState();
}

class _OrgProfileScreenState extends State<OrgProfileScreen> {
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  int _year = 2025;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final p = await context.read<AppState>().repo.orgProfile();
    _name.text = p.name;
    _address.text = p.address;
    _phone.text = p.phone;
    _email.text = p.email;
    _year = p.periodYear;
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) { showSnack(context, 'Nama yayasan wajib diisi.', error: true); return; }
    final user = context.read<AppState>().user!;
    setState(() => _saving = true);
    try {
      await context.read<AppState>().repo.updateOrgProfile(
        OrgProfile(name: _name.text.trim(), address: _address.text.trim(), phone: _phone.text.trim(), email: _email.text.trim(), periodYear: _year),
        user,
      );
      if (mounted) {
        showSnack(context, 'Profil yayasan disimpan.');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) showSnack(context, 'Gagal menyimpan: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user!;
    final canEdit = user.canManageMaster;
    return Scaffold(
      appBar: AppBar(title: const Text('Profil Yayasan')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: scrollBottomPadding(context),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _label('Nama Yayasan *'),
                TextField(controller: _name, enabled: canEdit, decoration: const InputDecoration(hintText: 'Yayasan Darul Fiqhi Abadi')),
                const SizedBox(height: 12),
                _label('Alamat'),
                TextField(controller: _address, enabled: canEdit, maxLines: 3, decoration: const InputDecoration(hintText: 'Dusun, Desa, Kecamatan, Kabupaten, Kode Pos')),
                const SizedBox(height: 12),
                _label('No. Telepon'),
                TextField(controller: _phone, enabled: canEdit, keyboardType: TextInputType.phone, decoration: const InputDecoration(hintText: '(0322) 317328')),
                const SizedBox(height: 12),
                _label('Email'),
                TextField(controller: _email, enabled: canEdit, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(hintText: 'info@yayasan.or.id')),
                const SizedBox(height: 12),
                _label('Tahun Periode'),
                DropdownButtonFormField<int>(
                  value: _year,
                  items: [for (var y = 2024; y <= 2030; y++) DropdownMenuItem(value: y, child: Text('$y'))],
                  onChanged: canEdit ? (v) => setState(() => _year = v ?? _year) : null,
                  decoration: const InputDecoration(),
                ),
                const SizedBox(height: 8),
                const Text('Nama dan alamat tampil di kop Laporan Bulanan (PDF). Alamat & telepon di atas adalah data resmi yayasan — ubah hanya bila ada perubahan resmi.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                const SizedBox(height: 20),
                if (!canEdit)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: AppColors.warning.withOpacity(.12), borderRadius: BorderRadius.circular(10)),
                    child: Text('Peran ${user.roleLabel} hanya bisa melihat profil yayasan. Pengubahan hanya oleh Super Admin / Ketua Yayasan.', style: const TextStyle(fontSize: 13)),
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Menyimpan...' : 'Simpan Profil Yayasan'),
                    ),
                  ),
                const SizedBox(height: 16),
              ]),
            ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
      );
}
