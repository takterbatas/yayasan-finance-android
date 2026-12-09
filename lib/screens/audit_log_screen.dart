import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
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
  @override
  void initState() {
    super.initState();
    context.read<AppState>().repo.markNotificationsRead();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifikasi')),
      body: FutureBuilder<List<AppNotification>>(
        future: context.read<AppState>().repo.listNotifications(),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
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
    );
  }
}
