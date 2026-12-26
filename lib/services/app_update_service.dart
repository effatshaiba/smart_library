import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class AppUpdateService {
  // Keep this in sync with `version:` in pubspec.yaml (without the +buildNumber)
  static const String currentVersion = '1.0.9';

  static const String _latestReleaseWeb =
      'https://github.com/effatshaiba/smart_library/releases/latest';
  static const String _latestReleaseApi =
      'https://api.github.com/repos/effatshaiba/smart_library/releases/latest';
  static const String _fallbackDownloadUrl =
      'https://github.com/effatshaiba/smart_library/releases/latest/download/app-release.apk';

  static const MethodChannel _channel = MethodChannel('smart_library/updater');

  static const String _prefSkippedVersion = 'app_update_skipped_version';
  static const String _prefLastPromptMs = 'app_update_last_prompt_ms';
  static const String _prefLastPromptVersion = 'app_update_last_prompt_version';

  static bool _checkedThisSession = false;
  static bool _isChecking = false;

  /// Checks GitHub Releases once per app session and shows an Update dialog
  /// if a newer version tag (e.g. v1.0.8 > 1.0.7) is published.
  static Future<void> checkForUpdate(
    BuildContext context, {
    bool force = false,
  }) async {
    if (_isChecking) return;
    if (!force && _checkedThisSession) return;
    _isChecking = true;

    try {
      String latestVersion = '';
      String downloadUrl = _fallbackDownloadUrl;
      String releaseNotes = '';

      // 1. Primary: Check GitHub releases/latest redirect (no 60/hr API rate limit)
      final webResult = await _fetchLatestFromWebRedirect();
      if (webResult != null) {
        latestVersion = webResult['version'] ?? '';
        downloadUrl = webResult['downloadUrl'] ?? _fallbackDownloadUrl;
      }

      // 2. Fallback: GitHub REST API (gives release notes when not rate-limited)
      if (latestVersion.isEmpty) {
        final apiResult = await _fetchLatestFromApi();
        if (apiResult != null) {
          latestVersion = apiResult['version'] ?? '';
          downloadUrl = apiResult['downloadUrl'] ?? _fallbackDownloadUrl;
          releaseNotes = apiResult['notes'] ?? '';
        }
      }

      if (latestVersion.isEmpty || !_isNewerVersion(latestVersion, currentVersion)) {
        _checkedThisSession = true;
        if (force && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('You are already on the latest version (v$currentVersion).'),
              backgroundColor: Colors.green,
            ),
          );
        }
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      if (!force && prefs.getString(_prefSkippedVersion) == latestVersion) {
        _checkedThisSession = true;
        return;
      }

      final lastPromptVer = prefs.getString(_prefLastPromptVersion);
      final lastPromptMs = prefs.getInt(_prefLastPromptMs) ?? 0;
      if (!force && lastPromptVer == latestVersion) {
        final elapsed = DateTime.now().millisecondsSinceEpoch - lastPromptMs;
        if (elapsed < const Duration(hours: 24).inMilliseconds) {
          _checkedThisSession = true;
          return;
        }
      }

      if (!context.mounted) return;
      _checkedThisSession = true;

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
              onPressed: () async {
                await prefs.setString(_prefLastPromptVersion, latestVersion);
                await prefs.setInt(
                  _prefLastPromptMs,
                  DateTime.now().millisecondsSinceEpoch,
                );
                if (dialogContext.mounted) Navigator.pop(dialogContext);
              },
              child: const Text('Later'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue.shade700,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(dialogContext);
                _downloadAndInstall(context, downloadUrl, latestVersion);
              },
              icon: const Icon(Icons.download, size: 18),
              label: const Text('Update Now'),
            ),
          ],
        ),
      );
    } catch (e) {
      debugPrint('AppUpdateService check skipped: $e');
    } finally {
      _isChecking = false;
    }
  }

  static Future<void> _downloadAndInstall(
    BuildContext context,
    String downloadUrl,
    String version,
  ) async {
    if (!Platform.isAndroid) {
      await launchUrl(Uri.parse(downloadUrl), mode: LaunchMode.externalApplication);
      return;
    }

    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DownloadUpdateDialog(
        downloadUrl: downloadUrl,
        version: version,
        channel: _channel,
      ),
    );
  }

  static Future<Map<String, String>?> _fetchLatestFromWebRedirect() async {
    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
      final request = await client
          .getUrl(Uri.parse(_latestReleaseWeb))
          .timeout(const Duration(seconds: 12));
      request.followRedirects = false;
      request.headers.set('User-Agent', 'SmartLibraryApp');

      final response = await request.close().timeout(const Duration(seconds: 12));
      await response.drain<void>();
      final location = (response.headers.value('location') ?? '').trim();
      final match = RegExp(r'/releases/tag/([vV]?[0-9]+(?:\.[0-9]+)*)').firstMatch(location);
      if (match == null) return null;

      final rawTag = match.group(1)!;
      final version = rawTag.replaceFirst(RegExp(r'^[vV]'), '');
      if (version.isEmpty) return null;

      return {
        'version': version,
        'downloadUrl':
            'https://github.com/effatshaiba/smart_library/releases/download/$rawTag/app-release.apk',
      };
    } catch (_) {
      return null;
    } finally {
      client?.close();
    }
  }

  static Future<Map<String, String>?> _fetchLatestFromApi() async {
    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
      final request = await client
          .getUrl(Uri.parse(_latestReleaseApi))
          .timeout(const Duration(seconds: 12));
      request.headers.set('Accept', 'application/vnd.github+json');
      request.headers.set('User-Agent', 'SmartLibraryApp');

      final response = await request.close().timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;

      final bodyText = await response.transform(utf8.decoder).join();
      final Map<String, dynamic> data = jsonDecode(bodyText);
      final rawTag = (data['tag_name'] ?? '').toString().trim();
      final version = rawTag.replaceFirst(RegExp(r'^[vV]'), '');
      if (version.isEmpty) return null;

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

      return {
        'version': version,
        'downloadUrl': downloadUrl,
        'notes': (data['body'] ?? '').toString().trim(),
      };
    } catch (_) {
      return null;
    } finally {
      client?.close();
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

class _DownloadUpdateDialog extends StatefulWidget {
  final String downloadUrl;
  final String version;
  final MethodChannel channel;

  const _DownloadUpdateDialog({
    required this.downloadUrl,
    required this.version,
    required this.channel,
  });

  @override
  State<_DownloadUpdateDialog> createState() => _DownloadUpdateDialogState();
}

class _DownloadUpdateDialogState extends State<_DownloadUpdateDialog> {
  double? _progress;
  String _statusText = 'Connecting...';
  bool _cancelled = false;
  HttpClient? _client;

  @override
  void initState() {
    super.initState();
    _startDownload();
  }

  @override
  void dispose() {
    _cancelled = true;
    _client?.close(force: true);
    super.dispose();
  }

  Future<void> _startDownload() async {
    try {
      final cacheDir = await widget.channel.invokeMethod<String>('getCacheDir');
      if (cacheDir == null || cacheDir.isEmpty) {
        throw Exception('Cache directory unavailable');
      }

      final filePath = '$cacheDir/smart_library_update.apk';
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }

      final client = HttpClient();
      _client = client;
      final request = await client.getUrl(Uri.parse(widget.downloadUrl));
      request.headers.set('User-Agent', 'SmartLibraryApp');
      final response = await request.close();

      if (response.statusCode != 200) {
        throw Exception('Download failed (${response.statusCode})');
      }

      final totalBytes = response.contentLength;
      int receivedBytes = 0;
      final sink = file.openWrite();

      await for (final chunk in response) {
        if (_cancelled) {
          await sink.close();
          return;
        }
        sink.add(chunk);
        receivedBytes += chunk.length;
        if (mounted) {
          setState(() {
            if (totalBytes > 0) {
              _progress = (receivedBytes / totalBytes).clamp(0.0, 1.0);
              final mbDone = (receivedBytes / (1024 * 1024)).toStringAsFixed(1);
              final mbTotal = (totalBytes / (1024 * 1024)).toStringAsFixed(1);
              _statusText = 'Downloading v${widget.version}: $mbDone / $mbTotal MB';
            } else {
              final mbDone = (receivedBytes / (1024 * 1024)).toStringAsFixed(1);
              _statusText = 'Downloading v${widget.version}: $mbDone MB';
            }
          });
        }
      }

      await sink.flush();
      await sink.close();
      client.close();

      if (_cancelled || !mounted) return;
      setState(() {
        _progress = 1.0;
        _statusText = 'Opening installer...';
      });

      await widget.channel.invokeMethod('installApk', {'path': filePath});
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (_cancelled || !mounted) return;
      Navigator.pop(context);
      // Fallback to browser download if direct install fails
      await launchUrl(Uri.parse(widget.downloadUrl), mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pct = _progress != null ? '${(_progress! * 100).round()}%' : '';
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('Updating to v${widget.version}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinearProgressIndicator(value: _progress),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  _statusText,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              if (pct.isNotEmpty)
                Text(
                  pct,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue.shade700,
                  ),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            _cancelled = true;
            Navigator.pop(context);
          },
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
