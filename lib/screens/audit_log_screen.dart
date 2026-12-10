import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../data/local_notifications.dart';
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

  /// Pengaturan pengingat harian Bendahara (v1.3.4).
  bool _reminderEnabled = true;
  int _reminderHour = 8;
  int _reminderMinute = 0;
  bool _reminderLoaded = false;
  bool _reminderBusy = false;

  @override
  void initState() {
    super.initState();
    context.read<AppState>().repo.markNotificationsRead();
    _loadPermStatus();
    _loadReminderSettings();
  }

  /// Muat pengaturan pengingat harian (default: aktif, 08:00).
  Future<void> _loadReminderSettings() async {
    final s = await LocalNotifications.dailyReminderSettings();
    if (mounted) {
      setState(() {
        _reminderEnabled = s.enabled;
        _reminderHour = s.hour;
        _reminderMinute = s.minute;
        _reminderLoaded = true;
      });
    }
  }

  /// Nyalakan/matikan pengingat harian, lalu terapkan jadwalnya
  /// (atau batalkan bila dimatikan).
  Future<void> _toggleReminder(bool value) async {
    if (_reminderBusy) return;
    setState(() => _reminderBusy = true);
    await LocalNotifications.setDailyReminderEnabled(value);
    if (mounted) setState(() => _reminderEnabled = value);
    await LocalNotifications.scheduleDailyReminder(role: 'bendahara');
    if (mounted) setState(() => _reminderBusy = false);
  }

  /// Ubah jam pengingat harian, lalu jadwalkan ulang.
  Future<void> _pickReminderTime() async {
    if (_reminderBusy) return;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _reminderHour, minute: _reminderMinute),
    );
    if (picked == null) return;
    setState(() => _reminderBusy = true);
    await LocalNotifications.setDailyReminderTime(picked.hour, picked.minute);
    if (mounted) {
      setState(() {
        _reminderHour = picked.hour;
        _reminderMinute = picked.minute;
      });
    }
    await LocalNotifications.scheduleDailyReminder(role: 'bendahara');
    if (mounted) setState(() => _reminderBusy = false);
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
        // Kartu pengingat harian — hanya untuk Bendahara (v1.3.4).
        if (_reminderLoaded &&
            context.read<AppState>().user?.role == 'bendahara')
          _reminderCard(),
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

  /// Kartu pengingat harian Bendahara (v1.3.4): setiap hari mengingatkan
  /// mencatat transaksi. Hanya tampil bila pengguna yang login berperan
  /// Bendahara (diputuskan di build).
  Widget _reminderCard() {
    final timeLabel =
        '${_reminderHour.toString().padLeft(2, '0')}:${_reminderMinute.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.alarm_outlined, color: AppColors.primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Pengingat harian input transaksi',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              Switch(
                value: _reminderEnabled,
                onChanged: _reminderBusy ? null : _toggleReminder,
              ),
            ]),
            const SizedBox(height: 6),
            Text(
              _reminderEnabled
                  ? 'Setiap hari pukul $timeLabel, DaFin mengingatkanmu mencatat pemasukan dan pengeluaran yayasan.'
                  : 'Pengingat harian dimatikan. Nyalakan supaya tidak ada transaksi yang lupa dicatat.',
              style: const TextStyle(fontSize: 14, color: AppColors.muted),
            ),
            if (_permStatus != NotificationPermissionStatus.granted) ...[
              const SizedBox(height: 6),
              const Text(
                'Supaya pengingat muncul di luar aplikasi, aktifkan dulu notifikasi sistem di kartu atas.',
                style: TextStyle(fontSize: 13, color: AppColors.muted),
              ),
            ],
            if (_reminderEnabled) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _reminderBusy ? null : _pickReminderTime,
                  icon: const Icon(Icons.schedule_outlined),
                  label: Text('Ubah jam ($timeLabel)'),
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
