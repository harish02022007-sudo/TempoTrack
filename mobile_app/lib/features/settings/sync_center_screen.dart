import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import '../../core/database/app_store.dart';
import '../../core/localization/app_strings.dart';
import '../../core/theme/app_theme.dart';

class SyncCenterScreen extends StatelessWidget {
  const SyncCenterScreen({super.key});

  Future<void> _showBackupSheet(BuildContext context, AppStore store, bool isTamil) async {
    final jsonBackup = store.exportSnapshotJson();
    final sizeKb = (jsonBackup.length / 1024).toStringAsFixed(1);

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isTamil ? 'தரவு காப்புப்பிரதி (JSON)' : 'Local Data Backup (JSON)',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Trips: ${store.trips.length}  •  Payments: ${store.payments.length}  •  '
              'Fuel: ${store.fuelRecords.length}\n'
              'Expenses: ${store.expenses.length}  •  Companies: ${store.companies.length}  •  '
              'Customers: ${store.customers.length}\n'
              'Pending Outbox: ${store.pendingSyncCount}  •  Size: $sizeKb KB',
              style: const TextStyle(fontSize: 13, height: 1.5, color: AppColors.secondaryText),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: jsonBackup));
                if (!ctx.mounted) return;
                Navigator.of(ctx).pop();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: AppColors.success,
                    content: Text(
                      isTamil
                          ? 'காப்புப்பிரதி JSON நகலெடுக்கப்பட்டது ($sizeKb KB). பாதுகாப்பாக சேமித்து வைக்கவும்.'
                          : 'Backup JSON copied to clipboard ($sizeKb KB). Paste it into a safe note or file.',
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.copy_rounded),
              label: Text(isTamil ? 'காப்புப்பிரதி JSON நகலெடு' : 'Copy Backup JSON'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppStringsScope.of(context);
    final s = scope.strings;
    final store = scope.store;

    return AnimatedBuilder(
      animation: store,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text(s.syncCenter)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: SwitchListTile(
                secondary: Icon(
                  store.isOnline ? Icons.wifi_rounded : Icons.wifi_off_rounded,
                  color: store.isOnline ? AppColors.success : AppColors.warning,
                ),
                title: Text(
                  store.isOnline ? 'Online Mode' : 'Offline Mode (Simulated)',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text('${store.pendingSyncCount} item(s) waiting in Outbox queue'),
                value: store.isOnline,
                onChanged: (_) => store.toggleOnlineStatus(),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: store.isSyncing
                  ? null
                  : () async {
                      final synced = await store.syncNow();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            synced > 0
                                ? 'Synced $synced record(s) — local copies preserved.'
                                : (store.isOnline
                                    ? 'Everything is already up to date.'
                                    : 'Device is offline — sync paused safely.'),
                          ),
                        ),
                      );
                    },
              icon: store.isSyncing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.sync_rounded),
              label: Text(store.isSyncing ? 'Syncing...' : 'Sync Now'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _showBackupSheet(context, store, s.isTamil),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.backup_rounded),
              label: Text(s.isTamil ? 'காப்புப்பிரதி (JSON) எடு' : 'Export Backup (JSON)'),
            ),
            const SizedBox(height: 20),
            Text('Pending Outbox Queue (${store.outbox.length})',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (store.outbox.isEmpty)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.check_circle_rounded, color: AppColors.success),
                  title: Text('All local records are synchronized!'),
                ),
              )
            else
              ...store.outbox.map(
                (item) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const Icon(Icons.schedule_send_rounded, color: AppColors.warning),
                    title: Text(item.summary, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${item.entityType} • ${item.operation} • retry ${item.retryCount}'),
                        if (item.lastError != null && item.lastError!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            item.lastError!,
                            style: const TextStyle(fontSize: 11.5, color: AppColors.danger),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 20),
            const Text('Sync Logs', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            ...store.syncLogs.take(10).map(
              (log) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(
                    log.isError ? Icons.error_outline_rounded : Icons.info_outline_rounded,
                    color: log.isError ? AppColors.danger : AppColors.cyanAccent,
                  ),
                  title: Text(log.message, style: const TextStyle(fontSize: 13)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
