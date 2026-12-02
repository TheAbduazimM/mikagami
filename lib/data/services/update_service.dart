import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_version.dart';

enum UpdatePlatform { windows, android, other }

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseTitle,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.releasePageUrl,
  });

  final String currentVersion;
  final String latestVersion;
  final String releaseTitle;
  final String releaseNotes;
  final String downloadUrl;
  final String releasePageUrl;
}

/// Сервис проверки обновлений через GitHub Releases (для Windows и Android без магазинов).
class UpdateService {
  UpdateService({
    http.Client? httpClient,
    this.currentVersion = AppVersion.current,
    UpdatePlatform? platform,
  })  : _httpClient = httpClient ?? http.Client(),
        _platform = platform ?? _detectPlatform();

  final http.Client _httpClient;
  final String currentVersion;
  final UpdatePlatform _platform;

  static UpdatePlatform _detectPlatform() {
    if (Platform.isWindows) return UpdatePlatform.windows;
    if (Platform.isAndroid) return UpdatePlatform.android;
    return UpdatePlatform.other;
  }

  /// Проверяет наличие новой версии. Возвращает `null`, если установлена актуальная версия
  /// или если не удалось связаться с GitHub (офлайн).
  Future<AppUpdateInfo?> checkForUpdate({bool rethrowOnError = false}) async {
    try {
      final response = await _httpClient
          .get(
            Uri.parse(AppVersion.latestReleaseApiUrl),
            headers: const {
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'Mikagami-App/${AppVersion.current}',
            },
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        if (rethrowOnError) {
          throw HttpException(
            'GitHub вернул статус ${response.statusCode}',
          );
        }
        return null;
      }

      final jsonMap = jsonDecode(response.body) as Map<String, dynamic>;
      return parseReleaseJson(
        jsonMap,
        currentVersion: currentVersion,
        platform: _platform,
      );
    } catch (_) {
      if (rethrowOnError) rethrow;
      return null;
    }
  }

  /// Открывает ссылку на скачивание установщика (.exe для Windows / .apk для Android).
  Future<bool> launchDownload(AppUpdateInfo info) async {
    final target = Uri.tryParse(info.downloadUrl) ??
        Uri.tryParse(info.releasePageUrl);
    if (target == null) return false;
    return launchUrl(target, mode: LaunchMode.externalApplication);
  }

  /// Разбирает JSON-ответ GitHub Releases API и возвращает [AppUpdateInfo],
  /// только если версия релиза строго новее [currentVersion].
  static AppUpdateInfo? parseReleaseJson(
    Map<String, dynamic> json, {
    required String currentVersion,
    required UpdatePlatform platform,
  }) {
    final rawTag = (json['tag_name'] as String?)?.trim() ?? '';
    if (rawTag.isEmpty) return null;

    final latestVersion = normalizeVersion(rawTag);
    if (!isNewerVersion(latestVersion, currentVersion)) {
      return null;
    }

    final releasePageUrl =
        (json['html_url'] as String?) ?? AppVersion.releasesPageUrl;
    final releaseTitle =
        ((json['name'] as String?)?.trim().isNotEmpty ?? false)
            ? (json['name'] as String).trim()
            : 'Mikagami v$latestVersion';
    final releaseNotes = (json['body'] as String?)?.trim() ?? '';

    final assets = (json['assets'] as List<dynamic>?) ?? const [];
    final downloadUrl = _pickAssetUrl(
          assets,
          platform: platform,
        ) ??
        releasePageUrl;

    return AppUpdateInfo(
      currentVersion: normalizeVersion(currentVersion),
      latestVersion: latestVersion,
      releaseTitle: releaseTitle,
      releaseNotes: releaseNotes,
      downloadUrl: downloadUrl,
      releasePageUrl: releasePageUrl,
    );
  }

  static String? _pickAssetUrl(
    List<dynamic> assets, {
    required UpdatePlatform platform,
  }) {
    final preferredExtension = switch (platform) {
      UpdatePlatform.windows => '.exe',
      UpdatePlatform.android => '.apk',
      UpdatePlatform.other => null,
    };
    if (preferredExtension == null) return null;

    for (final rawAsset in assets) {
      if (rawAsset is! Map<String, dynamic>) continue;
      final name = ((rawAsset['name'] as String?) ?? '').toLowerCase();
      final url = rawAsset['browser_download_url'] as String?;
      if (url != null && name.endsWith(preferredExtension)) {
        return url;
      }
    }
    return null;
  }

  static String normalizeVersion(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1);
    }
    final plusIndex = cleaned.indexOf('+');
    if (plusIndex != -1) {
      cleaned = cleaned.substring(0, plusIndex);
    }
    final dashIndex = cleaned.indexOf('-');
    if (dashIndex != -1) {
      cleaned = cleaned.substring(0, dashIndex);
    }
    return cleaned.trim();
  }

  /// Возвращает true, если [candidate] новее [current] по SemVer (major.minor.patch).
  static bool isNewerVersion(String candidate, String current) {
    final cParts = normalizeVersion(candidate)
        .split('.')
        .map((p) => int.tryParse(p) ?? 0)
        .toList();
    final curParts = normalizeVersion(current)
        .split('.')
        .map((p) => int.tryParse(p) ?? 0)
        .toList();

    final maxLen = cParts.length > curParts.length
        ? cParts.length
        : curParts.length;

    for (var i = 0; i < maxLen; i++) {
      final a = i < cParts.length ? cParts[i] : 0;
      final b = i < curParts.length ? curParts[i] : 0;
      if (a > b) return true;
      if (a < b) return false;
    }
    return false;
  }
}
