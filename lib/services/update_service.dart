import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

/// بيانات إصدار جديد متاح على GitHub.
class UpdateInfo {
  const UpdateInfo({
    required this.tag,
    required this.version,
    required this.notes,
    required this.apkUrl,
    required this.apkName,
    required this.apkSize,
    required this.publishedAt,
  });

  final String tag;
  final String version;
  final String notes;
  final String apkUrl;
  final String apkName;
  final int apkSize;
  final String publishedAt;
}

/// فحص وتنزيل تحديثات التطبيق مباشرة من صفحة الإصدارات على GitHub.
/// لا يحتوي أي مفتاح أو سر: قراءة عامة فقط.
abstract final class UpdateService {
  static const String owner = 'sam734739366-oss';
  static const String repo = 'sam-management-android';

  static String get releasesPage => 'https://github.com/$owner/$repo/releases';

  /// يقارن الإصدار الحالي بأحدث إصدار منشور. يعيد null إذا كان التطبيق محدثاً.
  static Future<UpdateInfo?> checkForUpdate() async {
    final info = await PackageInfo.fromPlatform();
    final current = _parseVersion(info.version);
    final res = await http
        .get(
          Uri.parse(
            'https://api.github.com/repos/$owner/$repo/releases/latest',
          ),
          headers: const {
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'SAM-Management-Android',
          },
        )
        .timeout(const Duration(seconds: 25));
    if (res.statusCode != 200) {
      throw FormatException(
        'تعذر الوصول إلى صفحة الإصدارات (${res.statusCode}). تحقق من الاتصال.',
      );
    }
    final body = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final tag = '${body['tag_name'] ?? ''}';
    final remote = _parseVersion(tag);
    final assets = (body['assets'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .where((a) => '${a['name'] ?? ''}'.toLowerCase().endsWith('.apk'))
        .toList();
    if (assets.isEmpty) {
      throw const FormatException('لا يوجد ملف APK في أحدث إصدار.');
    }
    assets.sort(
      (a, b) => ((b['size'] as num?) ?? 0).compareTo((a['size'] as num?) ?? 0),
    );
    final asset = assets.first;
    if (_compare(remote, current) <= 0) return null;
    return UpdateInfo(
      tag: tag,
      version: remote.join('.'),
      notes: '${body['body'] ?? ''}'.trim(),
      apkUrl: '${asset['browser_download_url']}',
      apkName: '${asset['name'] ?? 'sam-management.apk'}',
      apkSize: ((asset['size'] as num?) ?? 0).toInt(),
      publishedAt: '${body['published_at'] ?? ''}'.split('T').first,
    );
  }

  /// ينزّل الـ APK إلى مجلد التطبيق ويعيد مساره، مع نسبة التقدم 0..1.
  static Future<File> download(
    UpdateInfo update, {
    void Function(double progress, int received, int total)? onProgress,
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final updates = Directory('${dir.path}/updates');
    if (!await updates.exists()) await updates.create(recursive: true);
    final target = File('${updates.path}/${update.apkName}');
    if (await target.exists()) await target.delete();

    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(update.apkUrl));
      request.headers['User-Agent'] = 'SAM-Management-Android';
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw FormatException('فشل التنزيل (${response.statusCode}).');
      }
      final total = response.contentLength ?? update.apkSize;
      final sink = target.openWrite();
      var received = 0;
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress?.call(received / total, received, total);
      }
      await sink.flush();
      await sink.close();
      if (received == 0) {
        throw const FormatException('الملف المنزل فارغ.');
      }
      return target;
    } finally {
      client.close();
    }
  }

  /// يفتح مثبّت أندرويد على الملف المنزل.
  static Future<String?> install(File apk) async {
    final result = await OpenFilex.open(
      apk.path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type == ResultType.done) return null;
    return result.message.isEmpty
        ? 'لم يتم فتح مثبّت التطبيقات. اسمح للتطبيق بتثبيت التطبيقات من الإعدادات.'
        : result.message;
  }

  static List<int> _parseVersion(String raw) {
    final match = RegExp(r'(\d+)\.(\d+)\.(\d+)').firstMatch(raw);
    if (match == null) return const [0, 0, 0];
    return [
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    ];
  }

  static int _compare(List<int> a, List<int> b) {
    for (var i = 0; i < 3; i++) {
      final diff = a[i] - b[i];
      if (diff != 0) return diff;
    }
    return 0;
  }

  /// للاختبارات: هل الإصدار البعيد أحدث من المحلي؟
  static bool isNewer(String remoteTag, String localVersion) =>
      _compare(_parseVersion(remoteTag), _parseVersion(localVersion)) > 0;

  /// تحويل حجم البايت إلى نص مقروء.
  static String formatBytes(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} م.ب';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} ك.ب';
    return '$bytes بايت';
  }
}
