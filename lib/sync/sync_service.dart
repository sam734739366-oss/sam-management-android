import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../db/inventory_db.dart';

/// معرف عميل ويب Google من بيئة البناء:
/// `flutter build apk --dart-define=GOOGLE_WEB_CLIENT_ID=xxxx.apps.googleusercontent.com`
/// بدونه تبقى مزامنة Drive معطلة برسالة واضحة، ويعمل التصدير/الاستيراد المحلي.
const String googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

const String _syncFileName = 'sam.db';
const String _driveScope = 'https://www.googleapis.com/auth/drive.appdata';

/// إعدادات المزامنة التلقائية المحفوظة على الجهاز.
abstract final class AutoSyncPrefs {
  static const String enabledKey = 'auto_sync_enabled';
  static const String intervalKey = 'auto_sync_interval_minutes';

  static Future<({bool enabled, int intervalMinutes})> load() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      enabled: prefs.getBool(enabledKey) ?? false,
      intervalMinutes: prefs.getInt(intervalKey) ?? 60,
    );
  }

  static Future<void> save({
    required bool enabled,
    required int intervalMinutes,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(enabledKey, enabled);
    await prefs.setInt(intervalKey, intervalMinutes);
  }
}

/// مزامنة ملف sam.db كاملاً مع Google Drive الخاص بكل مستخدم.
///
/// لا يوجد مجلد مشترك: كل حساب Google يرى ملفه وحده داخل appDataFolder.
/// المقارنة بالتاريخ: النسخة الأحدث (محلياً أو على Drive) هي التي تبقى،
/// ثم تُرفع النسخة الموحدة. هذا يحافظ على كل الجداول بلا تحويل أو فقدان.
class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  bool get driveConfigured => googleWebClientId.trim().isNotEmpty;

  /// معرف عميل Google المحفوظ على الجهاز (يُدخل من الإعدادات بلا إعادة بناء)،
  /// أو القيمة المضمّنة وقت البناء.
  static const String clientIdKey = 'google_web_client_id';

  Future<String> clientId() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(clientIdKey)?.trim() ?? '';
    if (stored.isNotEmpty) return stored;
    return googleWebClientId.trim();
  }

  Future<bool> isDriveConfigured() async => (await clientId()).isNotEmpty;

  /// حفظ معرف العميل من داخل التطبيق حتى لا يحتاج المستخدم إعادة بناء APK.
  Future<void> saveClientId(String value) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      await prefs.remove(clientIdKey);
    } else {
      await prefs.setString(clientIdKey, trimmed);
    }
  }

  /// حساب Google المسجل حالياً للمزامنة، لعرضه في الشاشة.
  String? get signedInEmail {
    final cached = _cachedEmail;
    return cached == null || cached.isEmpty ? null : cached;
  }

  static String? _cachedEmail;

  /// قراءة الحساب المحفوظ من آخر مزامنة ناجحة.
  Future<void> loadCachedAccount() async {
    final prefs = await SharedPreferences.getInstance();
    _cachedEmail = prefs.getString('google_account_email');
  }

  Future<void> _cacheAccount(String email) async {
    _cachedEmail = email;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('google_account_email', email);
  }

  static const String notConfiguredMessage =
      'مزامنة Google Drive غير مهيأة بعد. يلزم إعداد مشروع Google Cloud: '
      'تفعيل Drive API، وإنشاء بيانات دخول أندرويد (بحزمة التطبيق وبصمة SHA-1 '
      'الموقعة)، وبيانات دخول ويب تُوضع قيمتها في GOOGLE_WEB_CLIENT_ID عند '
      'بناء APK. حتى ذلك يمكنك تصدير نسخة sam.db وحفظها في Google Drive يدوياً '
      'واستيرادها في أي جهاز.';

  Future<Uint8List> exportBytes() => InventoryDb.instance.exportDatabaseBytes();

  Future<File> writeExportFile() async {
    final bytes = await exportBytes();
    final dir = await getApplicationDocumentsDirectory();
    final stamp = DateTime.now()
        .toIso8601String()
        .substring(0, 10)
        .replaceAll('-', '');
    final file = File('${dir.path}/sam-$stamp.db');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// حفظ نسخة sam.db عبر منتقي الملفات في المكان الذي يختاره المستخدم.
  Future<bool> exportViaSaveDialog() async {
    final bytes = await exportBytes();
    final stamp = DateTime.now()
        .toIso8601String()
        .substring(0, 10)
        .replaceAll('-', '');
    final uri = await FilePicker.saveFile(
      fileName: 'sam-$stamp.db',
      bytes: bytes,
      mimeType: 'application/octet-stream',
      dialogTitle: 'حفظ نسخة sam.db',
    );
    return uri != null;
  }

  /// استيراد نسخة sam.db كاملة (تستبدل قاعدة البيانات الحالية بعد نسخة أمان).
  Future<bool> pickAndImportSamDb() async {
    final picked = await FilePicker.pickFile(
      type: FileType.any,
      dialogTitle: 'اختر ملف sam.db من الكمبيوتر',
    );
    if (picked == null) return false;
    final bytes = await picked.readAsBytes();
    await InventoryDb.instance.replaceDatabase(bytes);
    return true;
  }

  Future<Map<String, int>> databaseCounts() async {
    final db = await InventoryDb.instance.database;
    Future<int> count(String table) async {
      final rows = await db.rawQuery('SELECT COUNT(*) AS n FROM $table');
      return (rows.first['n'] as num).toInt();
    }

    return {
      'items': await count('items'),
      'warehouses': await count('warehouses'),
      'parties': await count('parties'),
      'documents': await count('documents'),
      'moves': await count('stock_moves'),
    };
  }

  Future<void> signOutDrive() async {
    if (!await isDriveConfigured()) return;
    await GoogleSignIn.instance.signOut();
    _cachedEmail = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('google_account_email');
  }

  /// مزامنة كاملة: الأحدث تاريخاً يفوز، ثم يُرفع الملف الموحد.
  /// عند interactive=false (المزامنة التلقائية) لا تظهر أي واجهة دخول.
  Future<String> syncWithDrive({bool interactive = true}) async {
    final clientIdValue = await clientId();
    if (clientIdValue.isEmpty) {
      throw const FormatException(notConfiguredMessage);
    }
    final signIn = GoogleSignIn.instance;
    await signIn.initialize(serverClientId: clientIdValue);
    final GoogleSignInAccount account;
    if (interactive) {
      account = await signIn.authenticate();
    } else {
      final lightweight = await signIn.attemptLightweightAuthentication();
      if (lightweight == null) {
        throw const FormatException(
          'لا يوجد حساب Google مسجل للمزامنة التلقائية.',
        );
      }
      account = lightweight;
    }
    final GoogleSignInClientAuthorization? authorization;
    if (interactive) {
      authorization = await account.authorizationClient.authorizeScopes(const [
        _driveScope,
      ]);
    } else {
      authorization = await account.authorizationClient.authorizationForScopes(
        const [_driveScope],
      );
    }
    if (authorization == null) {
      throw const FormatException('لم تُمنح إذن Drive بعد لهذا الحساب.');
    }
    await _cacheAccount(account.email);
    final token = authorization.accessToken;
    if (token.isEmpty) {
      throw const FormatException(
        'تعذر الحصول على إذن الوصول إلى Google Drive.',
      );
    }
    final headers = {
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
    };

    final listUri = Uri.parse(
      'https://www.googleapis.com/drive/v3/files'
      "?spaces=appDataFolder&q=name='$_syncFileName'"
      '&fields=files(id,name,modifiedTime,size)&orderBy=modifiedTime desc',
    );
    final listRes = await http.get(listUri, headers: headers);
    if (listRes.statusCode != 200) {
      throw FormatException(
        'فشل الاتصال بـ Google Drive (${listRes.statusCode}).',
      );
    }
    final files =
        (jsonDecode(listRes.body) as Map<String, dynamic>)['files'] as List? ??
        const [];
    final remote = files.isEmpty ? null : files.first as Map<String, dynamic>;
    final remoteId = remote?['id'] as String?;
    final remoteModified = remote == null
        ? null
        : DateTime.tryParse('${remote['modifiedTime']}')?.toLocal();

    final localPath = await InventoryDb.instance.databasePath;
    final localModified = (await File(localPath).stat()).modified;
    var note = '';

    if (remoteId != null && remoteModified != null) {
      if (remoteModified.isAfter(
        localModified.add(const Duration(seconds: 3)),
      )) {
        final downloadRes = await http.get(
          Uri.parse(
            'https://www.googleapis.com/drive/v3/files/$remoteId?alt=media',
          ),
          headers: headers,
        );
        if (downloadRes.statusCode == 200 && downloadRes.bodyBytes.isNotEmpty) {
          await InventoryDb.instance.replaceDatabase(downloadRes.bodyBytes);
          final counts = await databaseCounts();
          return 'تم تنزيل نسخة Drive الأحدث (${counts['documents']} مستند، '
              '${counts['items']} صنف، ${counts['moves']} حركة).';
        }
        throw FormatException(
          'تعذر تنزيل نسخة Drive (${downloadRes.statusCode}).',
        );
      }
      note = 'نسخة هذا الجهاز أحدث — تم رفعها.';
    } else {
      note = 'تم إنشاء ملف sam.db في Drive لأول مرة.';
    }

    final payload = await exportBytes();
    if (remoteId == null) {
      final createRes = await http.post(
        Uri.parse('https://www.googleapis.com/drive/v3/files'),
        headers: {...headers, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'name': _syncFileName,
          'parents': ['appDataFolder'],
        }),
      );
      if (createRes.statusCode != 200) {
        throw FormatException(
          'تعذر إنشاء ملف المزامنة في Drive (${createRes.statusCode}).',
        );
      }
      final createdId =
          (jsonDecode(createRes.body) as Map<String, dynamic>)['id'] as String?;
      if (createdId == null) {
        throw const FormatException('تعذر تحديد ملف المزامنة في Drive.');
      }
      await _upload(headers, createdId, payload);
    } else {
      await _upload(headers, remoteId, payload);
    }
    final counts = await databaseCounts();
    return 'اكتملت مزامنة Google Drive. $note '
        '(${counts['documents']} مستند، ${counts['items']} صنف، '
        '${counts['moves']} حركة).';
  }

  Future<void> _upload(
    Map<String, String> headers,
    String fileId,
    Uint8List payload,
  ) async {
    final uploadRes = await http.patch(
      Uri.parse(
        'https://www.googleapis.com/upload/drive/v3/files/$fileId?uploadType=media',
      ),
      headers: {...headers, 'Content-Type': 'application/octet-stream'},
      body: payload,
    );
    if (uploadRes.statusCode != 200) {
      throw FormatException(
        'فشل رفع نسخة sam.db إلى Drive (${uploadRes.statusCode}).',
      );
    }
  }
}
