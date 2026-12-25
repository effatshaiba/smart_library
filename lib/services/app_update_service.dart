import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class AppUpdateService {
  // Keep this in sync with `version:` in pubspec.yaml (without the +buildNumber)
  static const String currentVersion = '1.0.3';

  static const String _latestReleaseApi =
      'https://api.github.com/repos/effatshaiba/smart_library/releases/latest';
  static const String _fallbackDownloadUrl =
      'https://github.com/effatshaiba/smart_library/releases/latest/download/app-release.apk';

  static const String _prefSkippedVersion = 'app_update_skipped_version';
  static const String _prefLastPromptMs = 'app_update_last_prompt_ms';
  static const String _prefLastPromptVersion = 'app_update_last_prompt_version';

  static bool _checkedThisSession = false;

  /// Checks GitHub Releases once per app session and shows an Update dialog
  /// if a newer version tag (e.g. v1.0.3 > 1.0.2) is published, respecting
  /// skipped versions and a 24-hour snooze so users are never annoyed.
  static Future<void> checkForUpdate(BuildContext context) async {
    if (_checkedThisSession) return;
    _checkedThisSession = true;

    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 5);
      final request = await client
          .getUrl(Uri.parse(_latestReleaseApi))
          .timeout(const Duration(seconds: 5));
      request.headers.set('Accept', 'application/vnd.github+json');
      request.headers.set('User-Agent', 'SmartLibraryApp');

      final response = await request.close().timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) {
        client.close();
        return;
      }

      final bodyText = await response.transform(utf8.decoder).join();
      client.close();

      final Map<String, dynamic> data = jsonDecode(bodyText);
      final rawTag = (data['tag_name'] ?? '').toString().trim();
      final latestVersion = rawTag.replaceFirst(RegExp(r'^[vV]'), '');
      if (latestVersion.isEmpty || !_isNewerVersion(latestVersion, currentVersion)) {
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_prefSkippedVersion) == latestVersion) {
        return;
      }

      final lastPromptVer = prefs.getString(_prefLastPromptVersion);
      final lastPromptMs = prefs.getInt(_prefLastPromptMs) ?? 0;
      if (lastPromptVer == latestVersion) {
        final elapsed = DateTime.now().millisecondsSinceEpoch - lastPromptMs;
        if (elapsed < const Duration(hours: 24).inMilliseconds) {
          return;
        }
      }

      String downloadUrl = _fallbackDownloadUrl;
      final assets = data['assets'];
      if (assets is List) {
        for (final asset in assets) {
          if (asset is Map) {
            final name = (asset['name'] ?? '').toString().toLowerCase();
            final url = (asset['browser_download_url'] ?? '').toString().trim();
            if (name.endsWith('.apk') && url.isNotEmpty) {
              downloadUrl = url;
              break;
            }
          }
        }
      }

      final releaseNotes = (data['body'] ?? '').toString().trim();
      if (!context.mounted) return;

      await prefs.setString(_prefLastPromptVersion, latestVersion);
      await prefs.setInt(_prefLastPromptMs, DateTime.now().millisecondsSinceEpoch);

      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(Icons.system_update, color: Colors.blue.shade700),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Update Available',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'New Version: v$latestVersion (Current: v$currentVersion)',
                  style: TextStyle(
                    color: Colors.blue.shade800,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'A new version of Smart Library is available with the latest features and improvements.',
                style: TextStyle(fontSize: 13),
              ),
              if (releaseNotes.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  releaseNotes,
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await prefs.setString(_prefSkippedVersion, latestVersion);
                if (dialogContext.mounted) Navigator.pop(dialogContext);
              },
              child: Text(
                'Skip',
                style: TextStyle(color: Colors.grey.shade600),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Later'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue.shade700,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                Navigator.pop(dialogContext);
                final uri = Uri.parse(downloadUrl);
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              },
              icon: const Icon(Icons.download, size: 18),
              label: const Text('Update Now'),
            ),
          ],
        ),
      );
    } catch (e) {
      debugPrint('AppUpdateService check skipped: $e');
    }
  }

  static bool _isNewerVersion(String latest, String current) {
    final latestParts = latest
        .split('+')[0]
        .split('.')
        .map((p) => int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
    final currentParts = current
        .split('+')[0]
        .split('.')
        .map((p) => int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();

    final maxLen =
        latestParts.length > currentParts.length ? latestParts.length : currentParts.length;
    for (int i = 0; i < maxLen; i++) {
      final l = i < latestParts.length ? latestParts[i] : 0;
      final c = i < currentParts.length ? currentParts[i] : 0;
      if (l > c) return true;
      if (l < c) return false;
    }
    return false;
  }
}
