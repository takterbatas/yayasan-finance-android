import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../data/notification_permission.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/common.dart';

class AuditLogScreen extends StatelessWidget {
  const AuditLogScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Audit Log')),
      body: FutureBuilder<List<AuditLog>>(
        future: context.read<AppState>().repo.listAuditLogs(),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          final logs = snap.data!;
          if (logs.isEmpty) return const EmptyState(icon: Icons.history_outlined, title: 'Belum ada aktivitas', subtitle: 'Aktivitas login, transaksi, dan pencatatan tercatat di sini.');
          return ListView.builder(
            padding: scrollBottomPadding(context, horizontal: 12, top: 12, base: 12),
            itemCount: logs.length,
            itemBuilder: (c, i) {
              final l = logs[i];
              return Card(
                child: ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFFEFF6FF), child: Icon(Icons.history, color: AppColors.primary)),
                  title: Text(l.action, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: Text('${l.userName} • ${l.module}\n${l.createdAt.replaceFirst('T', ' ').substring(0, 19)}'),
                  isThreeLine: true,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  /// Status izin notifikasi sistem (v1.2.6).
  NotificationPermissionStatus? _permStatus;
  bool _permBusy = false;

  @override
  void initState() {
    super.initState();
    context.read<AppState>().repo.markNotificationsRead();
    _loadPermStatus();
  }

  Future<void> _loadPermStatus() async {
    final status = await NotificationPermission.status();
    if (mounted) setState(() => _permStatus = status);
  }

  /// Minta izin notifikasi — HANYA dari tombol di kartu ini (dengan
  /// penjelasan). Tidak pernah diminta otomatis / di splash.
  Future<void> _requestPerm() async {
    if (_permBusy) return;
    setState(() => _permBusy = true);
    final status = await NotificationPermission.request();
    if (!mounted) return;
    setState(() {
      _permStatus = status;
      _permBusy = false;
    });
    if (status == NotificationPermissionStatus.granted) {
      showSnack(context, 'Notifikasi sistem diaktifkan.');
    } else if (status == NotificationPermissionStatus.permanentlyDenied) {
      showSnack(
          context,
          'Izin notifikasi dimatikan. Aktifkan lewat Pengaturan HP bila berubah pikiran.',
          error: true);
    }
  }

  /// Buka Pengaturan aplikasi di HP (izin ditolak permanen), lalu muat
  /// ulang status saat kembali.
  Future<void> _openSettings() async {
    await NotificationPermission.openSettings();
    await _loadPermStatus();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifikasi')),
      body: Column(children: [
        // Kartu izin notifikasi sistem (v1.2.6) — disembunyikan bila
        // plugin tidak tersedia (notApplicable).
        if (_permStatus != null &&
            _permStatus != NotificationPermissionStatus.notApplicable)
          _permissionCard(),
        Expanded(
          child: FutureBuilder<List<AppNotification>>(
            future: context.read<AppState>().repo.listNotifications(),
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              final list = snap.data!;
              if (list.isEmpty) {
                return const EmptyState(icon: Icons.notifications_outlined, title: 'Belum ada notifikasi', subtitle: 'Pencatatan, reversal, dan aktivitas lainnya akan muncul di sini.');
              }
              return ListView.builder(
                padding: scrollBottomPadding(context, horizontal: 12, top: 12, base: 12),
                itemCount: list.length,
                itemBuilder: (c, i) {
                  final n = list[i];
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(backgroundColor: n.isRead == 1 ? AppColors.border : AppColors.primary.withOpacity(.12), child: const Icon(Icons.notifications_outlined, color: AppColors.primary)),
                      title: Text(n.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      subtitle: Text('${n.body}\n${n.createdAt.replaceFirst('T', ' ').substring(0, 19)}'),
                      isThreeLine: true,
                      onTap: n.txId == null ? null : () => Navigator.pushNamed(context, '/transaction-detail', arguments: n.txId),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }

  /// Kartu status + permintaan izin notifikasi sistem (v1.2.6).
  /// Penolakan ditangani: notifikasi dalam aplikasi tetap jalan, tidak
  /// ada permintaan ulang otomatis — hanya tombol di kartu ini.
  Widget _permissionCard() {
    final status = _permStatus!;
    final granted = status == NotificationPermissionStatus.granted;
    final permanent = status == NotificationPermissionStatus.permanentlyDenied;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(
                granted
                    ? Icons.notifications_active_outlined
                    : Icons.notifications_off_outlined,
                color: granted ? AppColors.success : AppColors.primary,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Notifikasi sistem',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ]),
            const SizedBox(height: 6),
            Text(
              granted
                  ? 'Aktif — hasil sinkronisasi dan pengingat penting akan muncul sebagai notifikasi di luar aplikasi.'
                  : permanent
                      ? 'Izin notifikasi dimatikan untuk DaFin. Notifikasi dalam aplikasi tetap jalan. Aktifkan lewat Pengaturan HP bila berubah pikiran.'
                      : 'Aktifkan supaya hasil sinkronisasi dan pengingat penting muncul sebagai notifikasi di luar aplikasi. Notifikasi dalam aplikasi tetap jalan tanpa izin ini.',
              style: const TextStyle(fontSize: 14, color: AppColors.muted),
            ),
            if (!granted) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _permBusy
                      ? null
                      : permanent
                          ? _openSettings
                          : _requestPerm,
                  icon: Icon(permanent
                      ? Icons.settings_outlined
                      : Icons.notifications_active_outlined),
                  label: Text(_permBusy
                      ? 'Memproses...'
                      : permanent
                          ? 'Buka Pengaturan HP'
                          : 'Aktifkan notifikasi'),
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
