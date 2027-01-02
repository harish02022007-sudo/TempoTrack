import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'api_client.dart';

class AppUpdateInfo {
  final String latestVersion;
  final String minVersion;
  final String downloadUrl;
  final String releaseNotes;
  final bool isForceUpdate;

  const AppUpdateInfo({
    required this.latestVersion,
    required this.minVersion,
    required this.downloadUrl,
    required this.releaseNotes,
    required this.isForceUpdate,
  });
}

/// Checks GET /api/v1/app/version (backed by GitHub Releases) once per launch
/// and shows a bilingual in-app update dialog when a newer APK is available.
class AppUpdateService {
  AppUpdateService._();

  static const String currentVersion = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '1.0.0',
  );
  static const MethodChannel _channel = MethodChannel('in.tempotrack/updater');
  static bool _checkedThisLaunch = false;

  /// Returns true when [remote] is strictly newer than [local] (e.g. 1.1.0 > 1.0.0).
  static bool isVersionNewer(String remote, String local) {
    final r = _parseParts(remote);
    final l = _parseParts(local);
    final maxLen = r.length > l.length ? r.length : l.length;
    for (var i = 0; i < maxLen; i++) {
      final rv = i < r.length ? r[i] : 0;
      final lv = i < l.length ? l[i] : 0;
      if (rv > lv) return true;
      if (rv < lv) return false;
    }
    return false;
  }

  static List<int> _parseParts(String version) {
    final cleaned = version.trim().replaceFirst(RegExp(r'^[vV]'), '').split('+').first;
    return cleaned
        .split('.')
        .map((p) => int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
  }

  static Future<AppUpdateInfo?> checkForUpdate({bool forceCheck = false}) async {
    if (!ApiClient.isConfigured) return null;
    if (_checkedThisLaunch && !forceCheck) return null;
    _checkedThisLaunch = true;

    try {
      final dio = Dio(
        BaseOptions(
          baseUrl: ApiClient.baseUrl,
          connectTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 12),
        ),
      );
      final res = await dio.get<Map<String, dynamic>>('/api/v1/app/version');
      final data = res.data;
      if (data == null) return null;

      final latest = (data['latest_version'] as String?)?.trim() ?? '';
      final minVer = (data['min_version'] as String?)?.trim() ?? '1.0.0';
      final url = (data['download_url'] as String?)?.trim() ?? '';
      final notes = (data['release_notes'] as String?)?.trim() ?? '';
      if (latest.isEmpty || url.isEmpty) return null;

      if (!isVersionNewer(latest, currentVersion)) return null;
      return AppUpdateInfo(
        latestVersion: latest,
        minVersion: minVer,
        downloadUrl: url,
        releaseNotes: notes,
        isForceUpdate: isVersionNewer(minVer, currentVersion),
      );
    } catch (_) {
      // Never disturb drivers when offline or backend is sleeping.
      return null;
    }
  }

  static Future<bool> openDownloadUrl(String url) async {
    try {
      final ok = await _channel.invokeMethod<bool>('openUrl', {'url': url});
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> maybeShowUpdateDialog(
    BuildContext context, {
    required bool isTamil,
  }) async {
    final info = await checkForUpdate();
    if (info == null || !context.mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: !info.isForceUpdate,
      builder: (ctx) => PopScope(
        canPop: !info.isForceUpdate,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              const Icon(Icons.system_update_rounded, color: Color(0xFF2563EB)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isTamil
                      ? 'புதிய புதுப்பிப்பு (${info.latestVersion})'
                      : 'Update Available (v${info.latestVersion})',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isTamil
                    ? 'தற்போதைய பதிப்பு: v$currentVersion → புதிய பதிப்பு: v${info.latestVersion}'
                    : 'Installed: v$currentVersion → Latest: v${info.latestVersion}',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              if (info.releaseNotes.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(info.releaseNotes, style: const TextStyle(fontSize: 13.5)),
              ],
              const SizedBox(height: 10),
              Text(
                isTamil
                    ? 'புதிய APK-ஐ பதிவிறக்கி நிறுவ "பதிவிறக்கு" என்பதைத் தொடவும்.'
                    : 'Tap "Download Update" to get the latest APK and install it directly on your phone.',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          actions: [
            if (!info.isForceUpdate)
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(isTamil ? 'பின்னர்' : 'Later'),
              ),
            ElevatedButton.icon(
              onPressed: () async {
                final opened = await openDownloadUrl(info.downloadUrl);
                if (!ctx.mounted) return;
                if (!opened) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text(info.downloadUrl)),
                  );
                } else if (!info.isForceUpdate) {
                  Navigator.of(ctx).pop();
                }
              },
              icon: const Icon(Icons.download_rounded, size: 18),
              label: Text(isTamil ? 'பதிவிறக்கு' : 'Download Update'),
            ),
          ],
        ),
      ),
    );
  }
}
