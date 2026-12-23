import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart' as shorebird;

enum UpdateStatus {
  patchAvailable,
  restartRequired,
  updateAvailable,
  upToDate,
  noReleasesFound,
  error,
}

class UpdateCheckResult {
  final UpdateStatus status;
  final String currentVersion;
  final int? currentPatchNumber;
  final int? nextPatchNumber;
  final String? latestVersion;
  final String? releaseName;
  final String? releaseNotes;
  final String? downloadUrl;
  final String? releasePageUrl;
  final String? apkAssetName;
  final String? errorMessage;

  const UpdateCheckResult({
    required this.status,
    required this.currentVersion,
    this.currentPatchNumber,
    this.nextPatchNumber,
    this.latestVersion,
    this.releaseName,
    this.releaseNotes,
    this.downloadUrl,
    this.releasePageUrl,
    this.apkAssetName,
    this.errorMessage,
  });

  bool get hasDirectApk => apkAssetName != null && downloadUrl != null;
}

class UpdateHttpResponse {
  final int statusCode;
  final String body;

  const UpdateHttpResponse({required this.statusCode, required this.body});
}

typedef UpdateHttpFetcher = Future<UpdateHttpResponse> Function(Uri uri);
typedef CurrentVersionReader = Future<String> Function();
typedef AppRestarter = Future<void> Function();
typedef ProcessExiter = void Function(int code);
typedef DelayFn = Future<void> Function(Duration duration);

class UpdateService {
  static const String repoOwner = 'YukiTachi-prod';
  static const String repoName = 'TASKo';
  static const MethodChannel _restartChannel = MethodChannel(
    'com.example.tasker/app_restart',
  );
  static const Duration defaultPatchPollInterval = Duration(seconds: 1);
  static const int defaultMaxPatchPollAttempts = 30;

  static Uri get latestReleaseUri => Uri.https(
    'api.github.com',
    '/repos/$repoOwner/$repoName/releases/latest',
  );

  final UpdateHttpFetcher _httpFetcher;
  final CurrentVersionReader _versionReader;
  final shorebird.ShorebirdUpdater _shorebirdUpdater;
  final AppRestarter? _customAppRestarter;
  final ProcessExiter _processExit;
  final bool _isAndroid;
  final Duration _patchPollInterval;
  final int _maxPatchPollAttempts;
  final DelayFn _delay;

  UpdateService({
    UpdateHttpFetcher? httpFetcher,
    CurrentVersionReader? versionReader,
    shorebird.ShorebirdUpdater? shorebirdUpdater,
    AppRestarter? appRestarter,
    ProcessExiter? processExit,
    bool? isAndroid,
    Duration? patchPollInterval,
    int? maxPatchPollAttempts,
    DelayFn? delay,
  }) : _httpFetcher = httpFetcher ?? _defaultHttpFetch,
       _versionReader = versionReader ?? _defaultReadVersion,
       _shorebirdUpdater = shorebirdUpdater ?? shorebird.ShorebirdUpdater(),
       _customAppRestarter = appRestarter,
       _processExit = processExit ?? exit,
       _isAndroid = isAndroid ?? Platform.isAndroid,
       _patchPollInterval = patchPollInterval ?? defaultPatchPollInterval,
       _maxPatchPollAttempts =
           maxPatchPollAttempts ?? defaultMaxPatchPollAttempts,
       _delay = delay ?? Future<void>.delayed;

  Future<void> _defaultRestartApp() async {
    try {
      await _restartChannel.invokeMethod<void>('restartApp');
      return;
    } on MissingPluginException {
      // The v1.1.1 base APK doesn't include a native MainActivity restart
      // MethodChannel, and Shorebird cannot patch Kotlin. Fall through to
      // terminate the OS process so reopening performs a cold start and loads
      // the downloaded patch.
    } catch (_) {
      // Fall through to terminate the OS process cleanly.
    }

    try {
      await SystemNavigator.pop().timeout(
        const Duration(milliseconds: 300),
        onTimeout: () {},
      );
    } catch (_) {}

    // On Android, SystemNavigator.pop() only calls Activity.finish() and leaves
    // the Linux process alive in memory, so Shorebird never reloads the patch
    // on reopen. Terminating the process ensures the next launch is a cold start.
    if (_isAndroid) {
      _processExit(0);
    }
  }

  /// Restarts the app process so a downloaded Shorebird patch takes effect.
  Future<void> restartApp() => _customAppRestarter != null
      ? _customAppRestarter()
      : _defaultRestartApp();

  static Future<String> _defaultReadVersion() async {
    final info = await PackageInfo.fromPlatform();
    final build = info.buildNumber.trim();
    return build.isNotEmpty ? '${info.version}+$build' : info.version;
  }

  static Future<UpdateHttpResponse> _defaultHttpFetch(Uri uri) async {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 12);
    try {
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 12));
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/vnd.github+json',
      );
      request.headers.set(HttpHeaders.userAgentHeader, 'BudgetKo-App');
      final response = await request.close().timeout(
        const Duration(seconds: 12),
      );
      final body = await response.transform(utf8.decoder).join();
      return UpdateHttpResponse(statusCode: response.statusCode, body: body);
    } finally {
      client.close(force: true);
    }
  }

  Future<String> getCurrentVersion() => _versionReader();

  Future<int?> getCurrentPatchNumber() async {
    if (!_shorebirdUpdater.isAvailable) return null;
    try {
      final patch = await _shorebirdUpdater.readCurrentPatch();
      return patch?.number;
    } catch (_) {
      return null;
    }
  }

  Future<int?> getNextPatchNumber() async {
    if (!_shorebirdUpdater.isAvailable) return null;
    try {
      final patch = await _shorebirdUpdater.readNextPatch();
      return patch?.number;
    } catch (_) {
      return null;
    }
  }

  /// Lightweight startup check that only queries Shorebird for OTA diff patches
  /// (avoids hitting GitHub Releases API rate limits on every app launch).
  Future<UpdateCheckResult> checkForPatchOnly() async {
    String currentVersion = '0.0.0';
    try {
      currentVersion = await _versionReader();
    } catch (_) {}
    final currentPatch = await getCurrentPatchNumber();

    if (!_shorebirdUpdater.isAvailable) {
      return UpdateCheckResult(
        status: UpdateStatus.upToDate,
        currentVersion: currentVersion,
        currentPatchNumber: currentPatch,
      );
    }

    try {
      final patchStatus = await _shorebirdUpdater.checkForUpdate();
      if (patchStatus == shorebird.UpdateStatus.restartRequired) {
        final nextPatch = await getNextPatchNumber();
        return UpdateCheckResult(
          status: UpdateStatus.restartRequired,
          currentVersion: currentVersion,
          currentPatchNumber: currentPatch,
          nextPatchNumber: nextPatch,
        );
      }
      if (patchStatus == shorebird.UpdateStatus.outdated) {
        return UpdateCheckResult(
          status: UpdateStatus.patchAvailable,
          currentVersion: currentVersion,
          currentPatchNumber: currentPatch,
        );
      }
    } catch (_) {}

    return UpdateCheckResult(
      status: UpdateStatus.upToDate,
      currentVersion: currentVersion,
      currentPatchNumber: currentPatch,
    );
  }

  Future<UpdateCheckResult> downloadPatch() async {
    String currentVersion = '0.0.0';
    try {
      currentVersion = await _versionReader();
    } catch (_) {}
    final currentPatch = await getCurrentPatchNumber();

    if (!_shorebirdUpdater.isAvailable) {
      return UpdateCheckResult(
        status: UpdateStatus.error,
        currentVersion: currentVersion,
        currentPatchNumber: currentPatch,
        errorMessage: 'Patch updates are unavailable in this build.',
      );
    }

    try {
      for (var attempt = 0; attempt < _maxPatchPollAttempts; attempt++) {
        await _shorebirdUpdater.update();

        // Verify that a patch actually landed on disk. With Shorebird's
        // background auto_update enabled, update() can return immediately with
        // SHOREBIRD_UPDATE_IN_PROGRESS without throwing while the background
        // download is still running, or SHOREBIRD_NO_UPDATE if already current.
        final nextPatch = await getNextPatchNumber();
        if (nextPatch != currentPatch) {
          return UpdateCheckResult(
            status: UpdateStatus.restartRequired,
            currentVersion: currentVersion,
            currentPatchNumber: currentPatch,
            nextPatchNumber: nextPatch,
          );
        }

        final status = await _shorebirdUpdater.checkForUpdate();
        if (status == shorebird.UpdateStatus.restartRequired) {
          final verifiedNextPatch = await getNextPatchNumber();
          return UpdateCheckResult(
            status: UpdateStatus.restartRequired,
            currentVersion: currentVersion,
            currentPatchNumber: currentPatch,
            nextPatchNumber: verifiedNextPatch,
          );
        }

        if (status == shorebird.UpdateStatus.upToDate) {
          return UpdateCheckResult(
            status: UpdateStatus.upToDate,
            currentVersion: currentVersion,
            currentPatchNumber: currentPatch,
            nextPatchNumber: nextPatch,
          );
        }

        if (status != shorebird.UpdateStatus.outdated ||
            attempt + 1 >= _maxPatchPollAttempts) {
          break;
        }

        await _delay(_patchPollInterval);
      }

      return UpdateCheckResult(
        status: UpdateStatus.error,
        currentVersion: currentVersion,
        currentPatchNumber: currentPatch,
        errorMessage:
            'Patch download did not finish yet. Please check your connection and tap Retry.',
      );
    } on shorebird.UpdateException catch (e) {
      return UpdateCheckResult(
        status: UpdateStatus.error,
        currentVersion: currentVersion,
        currentPatchNumber: currentPatch,
        errorMessage: 'Failed to download patch: ${e.message}',
      );
    } catch (e) {
      return UpdateCheckResult(
        status: UpdateStatus.error,
        currentVersion: currentVersion,
        currentPatchNumber: currentPatch,
        errorMessage: 'Failed to download patch: $e',
      );
    }
  }

  Future<UpdateCheckResult> checkForUpdates() async {
    String currentVersion = '0.0.0';
    try {
      currentVersion = await _versionReader();
    } catch (_) {}
    final currentPatch = await getCurrentPatchNumber();

    // 1. Check Shorebird OTA diff patch first when available
    if (_shorebirdUpdater.isAvailable) {
      try {
        final patchStatus = await _shorebirdUpdater.checkForUpdate();
        if (patchStatus == shorebird.UpdateStatus.restartRequired) {
          final nextPatch = await getNextPatchNumber();
          return UpdateCheckResult(
            status: UpdateStatus.restartRequired,
            currentVersion: currentVersion,
            currentPatchNumber: currentPatch,
            nextPatchNumber: nextPatch,
          );
        }
        if (patchStatus == shorebird.UpdateStatus.outdated) {
          return UpdateCheckResult(
            status: UpdateStatus.patchAvailable,
            currentVersion: currentVersion,
            currentPatchNumber: currentPatch,
          );
        }
      } catch (_) {
        // Fall through to GitHub Releases check if Shorebird check fails
      }
    }

    // 2. Check GitHub Releases for a newer full APK version
    try {
      final response = await _httpFetcher(latestReleaseUri);

      if (response.statusCode == 404) {
        return UpdateCheckResult(
          status: UpdateStatus.noReleasesFound,
          currentVersion: currentVersion,
          currentPatchNumber: currentPatch,
          errorMessage: 'No published releases found on GitHub yet.',
        );
      }

      if (response.statusCode == 403) {
        return UpdateCheckResult(
          status: UpdateStatus.error,
          currentVersion: currentVersion,
          currentPatchNumber: currentPatch,
          errorMessage:
              'GitHub API rate limit reached. Please try again in a few minutes.',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return UpdateCheckResult(
          status: UpdateStatus.error,
          currentVersion: currentVersion,
          currentPatchNumber: currentPatch,
          errorMessage:
              'Failed to check for updates (HTTP ${response.statusCode}).',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return UpdateCheckResult(
          status: UpdateStatus.error,
          currentVersion: currentVersion,
          currentPatchNumber: currentPatch,
          errorMessage: 'Unexpected response from GitHub Releases.',
        );
      }

      final tagName = decoded['tag_name']?.toString().trim() ?? '';
      if (tagName.isEmpty) {
        return UpdateCheckResult(
          status: UpdateStatus.noReleasesFound,
          currentVersion: currentVersion,
          currentPatchNumber: currentPatch,
          errorMessage: 'Latest GitHub release has no version tag.',
        );
      }

      final releaseName = decoded['name']?.toString().trim();
      final releaseNotes = decoded['body']?.toString().trim();
      final htmlUrl = decoded['html_url']?.toString().trim();
      final assets = (decoded['assets'] as List?) ?? const [];
      final pickedApk = pickApkAsset(assets);

      final downloadUrl = pickedApk['url'] ?? htmlUrl;
      final hasUpdate = isNewerVersion(tagName, currentVersion);

      return UpdateCheckResult(
        status: hasUpdate
            ? UpdateStatus.updateAvailable
            : UpdateStatus.upToDate,
        currentVersion: currentVersion,
        currentPatchNumber: currentPatch,
        latestVersion: tagName,
        releaseName: (releaseName != null && releaseName.isNotEmpty)
            ? releaseName
            : tagName,
        releaseNotes: (releaseNotes != null && releaseNotes.isNotEmpty)
            ? releaseNotes
            : null,
        downloadUrl: downloadUrl,
        releasePageUrl: htmlUrl,
        apkAssetName: pickedApk['name'],
      );
    } on TimeoutException {
      return UpdateCheckResult(
        status: UpdateStatus.error,
        currentVersion: currentVersion,
        currentPatchNumber: currentPatch,
        errorMessage: 'Connection timed out while checking GitHub.',
      );
    } on SocketException {
      return UpdateCheckResult(
        status: UpdateStatus.error,
        currentVersion: currentVersion,
        currentPatchNumber: currentPatch,
        errorMessage: 'No internet connection. Please check your network.',
      );
    } catch (e) {
      return UpdateCheckResult(
        status: UpdateStatus.error,
        currentVersion: currentVersion,
        currentPatchNumber: currentPatch,
        errorMessage: 'Could not check for updates: $e',
      );
    }
  }

  /// Selects the best APK asset from a GitHub Release's `assets` list.
  /// Prefers `app-release.apk` or a universal APK when multiple APKs exist.
  static Map<String, String?> pickApkAsset(List<dynamic> assets) {
    final apkAssets = <Map<String, String>>[];
    for (final item in assets) {
      if (item is! Map) continue;
      final name = item['name']?.toString().trim() ?? '';
      final url = item['browser_download_url']?.toString().trim() ?? '';
      if (name.toLowerCase().endsWith('.apk') && url.isNotEmpty) {
        apkAssets.add({'name': name, 'url': url});
      }
    }

    if (apkAssets.isEmpty) {
      return {'name': null, 'url': null};
    }

    for (final asset in apkAssets) {
      final lower = asset['name']!.toLowerCase();
      if (lower == 'app-release.apk' || lower.contains('universal')) {
        return asset;
      }
    }

    return apkAssets.first;
  }

  /// Returns true if [latestTag] represents a newer version than [currentVersion].
  /// Supports `v1.2.0`, `1.2.0`, and optional `+build` numbers like `1.2.0+3`.
  static bool isNewerVersion(String latestTag, String currentVersion) {
    final latest = _parseVersion(latestTag);
    final current = _parseVersion(currentVersion);

    for (var i = 0; i < 3; i++) {
      if (latest.parts[i] != current.parts[i]) {
        return latest.parts[i] > current.parts[i];
      }
    }

    if (latest.build != null && current.build != null) {
      return latest.build! > current.build!;
    }
    return false;
  }

  static ({List<int> parts, int? build}) _parseVersion(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1);
    }

    int? build;
    final plusIdx = cleaned.indexOf('+');
    if (plusIdx != -1) {
      build = int.tryParse(cleaned.substring(plusIdx + 1).trim());
      cleaned = cleaned.substring(0, plusIdx);
    }

    // Strip any pre-release tag (e.g. -beta.1)
    final dashIdx = cleaned.indexOf('-');
    if (dashIdx != -1) {
      cleaned = cleaned.substring(0, dashIdx);
    }

    final rawParts = cleaned.split('.');
    final parts = List<int>.generate(3, (i) {
      if (i >= rawParts.length) return 0;
      return int.tryParse(rawParts[i].trim()) ?? 0;
    });

    return (parts: parts, build: build);
  }
}
