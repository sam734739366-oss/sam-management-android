import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../db/inventory_db.dart';

/// معرف عميل ويب Google من بيئة البناء:
/// `flutter build apk --dart-define=GOOGLE_WEB_CLIENT_ID=xxxx.apps.googleusercontent.com`
/// بدونه تبقى مزامنة Drive معطلة برسالة واضحة، ويعمل التصدير/الاستيراد المحلي.
const String googleWebClientId =
    String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

const String _syncFileName = 'sam-sync.json';
const String _driveScope = 'https://www.googleapis.com/auth/drive.appdata';

/// خدمة المزامنة:
/// 1) ملف JSON واحد (الأصناف والمخازن والحركات بالمعرفات uuid) يُصدَّر ويُستورد
///    مع الدمج حسب uuid والأحدث updated_at، فلا تتكرر الحركات عند التكرار.
/// 2) Google Drive بنفس ملف JSON داخل مجلد التطبيق الخاص appDataFolder
///    عند إعداد GOOGLE_WEB_CLIENT_ID وتسجيل دخول أندرويد في Google Cloud.
/// إعدادات المزامنة التلقائية المحفوظة على الجهاز.
abstract final class AutoSyncPrefs {
  static const String enabledKey = 'auto_sync_enabled';
  static const String intervalKey = 'auto_sync_interval_minutes';

  static Future<({bool enabled, int intervalMinutes})>
      load() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      enabled: prefs.getBool(enabledKey) ?? false,
      intervalMinutes: prefs.getInt(intervalKey) ?? 60,
    );
  }

  static Future<void> save({required bool enabled, required int intervalMinutes}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(enabledKey, enabled);
    await prefs.setInt(intervalKey, intervalMinutes);
  }
}

class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  bool get driveConfigured => googleWebClientId.trim().isNotEmpty;

  static const String notConfiguredMessage =
      'مزامنة Google Drive غير مهيأة بعد. يلزم إعداد مشروع Google Cloud: '
      'تفعيل Drive API، وإنشاء بيانات دخول أندرويد (بحزمة التطبيق وبصمة SHA-1 '
      'الموقعة)، وبيانات دخول ويب تُوضع قيمتها في GOOGLE_WEB_CLIENT_ID عند '
      'بناء APK. حتى ذلك يمكنك تصدير ملف المزامنة وحفظه في Google Drive يدوياً '
      'واستيراده في أي جهاز.';

  // ---------- التصدير المحلي ----------

  Future<String> exportJson() async {
    final raw = await InventoryDb.instance.exportRawData();
    final warehouses = (raw['warehouses'] as List).map((row) {
      final m = Map<String, Object?>.from(row as Map);
      return {
        'uuid': m['uuid'],
        'code': m['code'],
        'name': m['name'],
        'kind': m['kind'],
        'location': m['location'],
        'note': m['note'],
        'is_active': m['is_active'],
        'created_at': m['created_at'],
        'updated_at': m['updated_at'],
      };
    }).toList();
    final items = (raw['items'] as List).map((row) {
      final m = Map<String, Object?>.from(row as Map);
      return {
        'uuid': m['uuid'],
        'code': m['code'],
        'name': m['name'],
        'base_unit': m['unit'],
        'category': m['category'],
        'pieces_per_carton': m['pieces_per_carton'],
        'pieces_per_bag': m['pieces_per_bag'],
        'is_active': m['is_active'],
        'created_at': m['created_at'],
        'updated_at': m['updated_at'],
      };
    }).toList();
    final itemUuidById = <int, String>{};
    for (final row in raw['items'] as List) {
      final m = row as Map;
      itemUuidById[(m['id'] as num).toInt()] = (m['uuid'] as String?) ?? '';
    }
    final warehouseUuidById = <int, String>{};
    for (final row in raw['warehouses'] as List) {
      final m = row as Map;
      warehouseUuidById[(m['id'] as num).toInt()] = (m['uuid'] as String?) ?? '';
    }
    final movements = (raw['movements'] as List).map((row) {
      final m = Map<String, Object?>.from(row as Map);
      final qty = (m['quantity'] as num).toDouble();
      final signed = m['type'] == 'out' ? -qty : qty;
      return {
        'uuid': m['uuid'],
        'item_uuid': itemUuidById[(m['item_id'] as num).toInt()],
        'warehouse_uuid': warehouseUuidById[(m['warehouse_id'] as num).toInt()],
        'type': m['type'],
        'bucket': m['bucket'] ?? 'good',
        'quantity': qty,
        'piece_delta': signed,
        'carton_qty': m['carton_qty'],
        'bag_qty': m['bag_qty'],
        'note': m['note'],
        'date': m['date'],
        'created_at': m['created_at'],
        'updated_at': m['updated_at'],
      };
    }).toList();

    return const JsonEncoder.withIndent('  ').convert({
      'app': 'sam-inventory',
      'version': 2,
      'exported_at': exportedNowString(),
      'warehouses': warehouses,
      'items': items,
      'stock_moves': movements,
    });
  }

  // ملاحظة: دالة صغيرة منفصلة حتى يبقى التصدير قابلاً للاختبار بالقراءة.
  static String exportedNowString() => DateTime.now().toIso8601String();

  Future<File> writeExportFile() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$_syncFileName');
    await file.writeAsString(await exportJson(), flush: true);
    return file;
  }

  Future<({int warehouses, int items, int movements})> pickAndImport() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (picked == null) {
      throw const FormatException('لم يتم اختيار ملف.');
    }
    final bytes = await picked.readAsBytes();
    return importJson(utf8.decode(bytes));
  }

  // ---------- الاستيراد والدمج ----------

  /// دمج آمن حسب uuid: الحركات تُضاف مرة واحدة، والأصناف والمخازن
  /// يُحدَّث الأحدث منها حسب updated_at.
  Future<({int warehouses, int items, int movements})> importJson(
      String content) async {
    final decoded = jsonDecode(content);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('ملف المزامنة غير صالح.');
    }
    if (decoded['app'] != 'sam-inventory') {
      throw const FormatException('هذا الملف ليس ملف مزامنة مخزون SAM صالحاً.');
    }
    final db = await InventoryDb.instance.database;
    var addedWarehouses = 0;
    var addedItems = 0;
    var addedMovements = 0;

    await db.transaction((txn) async {
      Future<int> upsertByUuid({
        required String table,
        required Map<String, Object?> incoming,
        required Map<String, Object?> Function(Map<String, dynamic>) toRow,
        List<String> matchColumns = const ['uuid'],
      }) async {
        final uuid = (incoming['uuid'] as String?)?.trim() ?? '';
        Map<String, Object?>? existing;
        if (uuid.isNotEmpty) {
          final byUuid = await txn.query(table,
              where: 'uuid = ?', whereArgs: [uuid], limit: 1);
          if (byUuid.isNotEmpty) existing = byUuid.first;
        }
        if (existing == null) {
          for (final col in matchColumns) {
            final value = incoming[col];
            if (value == null || (value is String && value.trim().isEmpty)) {
              continue;
            }
            final byCol = await txn.query(table,
                where: '$col = ?', whereArgs: [value], limit: 1);
            if (byCol.isNotEmpty) {
              existing = byCol.first;
              break;
            }
          }
        }
        final row = toRow(incoming.cast<String, dynamic>());
        if (existing == null) {
          return txn.insert(table, row);
        }
        final existingUpdated = (existing['updated_at'] as String?) ?? '';
        final incomingUpdated = (row['updated_at'] as String?) ?? '';
        if (incomingUpdated.compareTo(existingUpdated) >= 0) {
          await txn.update(table, row,
              where: 'id = ?', whereArgs: [existing['id']]);
        }
        return (existing['id'] as num).toInt();
      }

      String str(dynamic v, [String fallback = '']) =>
          v == null ? fallback : v.toString();
      int integer(dynamic v, [int fallback = 0]) =>
          v is num ? v.toInt() : (int.tryParse('${v ?? ''}') ?? fallback);
      double dbl(dynamic v, [double fallback = 0]) =>
          v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? fallback);

      final warehouseIdByUuid = <String, int>{};
      for (final rawWh in (decoded['warehouses'] as List? ?? const [])) {
        if (rawWh is! Map) continue;
        final incoming = (rawWh).cast<String, dynamic>();
        final uuid = str(incoming['uuid']);
        final now = DateTime.now().toIso8601String();
        final id = await upsertByUuid(
          table: 'warehouses',
          incoming: incoming,
          matchColumns: ['code'],
          toRow: (m) => {
            'uuid': uuid.isEmpty ? InventoryDb.newUuid() : uuid,
            'code': str(m['code'], 'WH-${now.hashCode.abs() % 100000}'),
            'name': str(m['name'], 'مخزن'),
            'kind': str(m['kind'], 'main') == 'sub' ? 'sub' : 'main',
            'location': str(m['location']),
            'note': str(m['note']),
            'is_active': integer(m['is_active'], 1),
            'created_at': str(m['created_at'], now),
            'updated_at': str(m['updated_at'], now),
          },
        );
        if (uuid.isNotEmpty) warehouseIdByUuid[uuid] = id;
        addedWarehouses++;
      }

      final itemIdByUuid = <String, int>{};
      for (final rawItem in (decoded['items'] as List? ?? const [])) {
        if (rawItem is! Map) continue;
        final incoming = (rawItem).cast<String, dynamic>();
        final uuid = str(incoming['uuid']);
        final now = DateTime.now().toIso8601String();
        final id = await upsertByUuid(
          table: 'items',
          incoming: incoming,
          matchColumns: ['code'],
          toRow: (m) => {
            'uuid': uuid.isEmpty ? InventoryDb.newUuid() : uuid,
            'code': str(m['code'], 'ITM-${now.hashCode.abs() % 1000000}'),
            'name': str(m['name'], 'صنف'),
            'unit': str(m['unit'] ?? m['base_unit'], 'قطعة'),
            'category': str(m['category']),
            'pieces_per_carton': integer(m['pieces_per_carton']),
            'pieces_per_bag': integer(m['pieces_per_bag']),
            'is_active': integer(m['is_active'], 1),
            'created_at': str(m['created_at'], now),
            'updated_at': str(m['updated_at'], now),
          },
        );
        if (uuid.isNotEmpty) itemIdByUuid[uuid] = id;
        addedItems++;
      }

      int? defaultWarehouseId = warehouseIdByUuid.values.isEmpty
          ? null
          : warehouseIdByUuid.values.first;
      if (defaultWarehouseId == null) {
        final rows = await txn.query('warehouses', columns: ['id'], limit: 1);
        if (rows.isNotEmpty) {
          defaultWarehouseId = (rows.first['id'] as num).toInt();
        }
      }

      for (final rawMove in (decoded['stock_moves'] as List? ?? const [])) {
        if (rawMove is! Map) continue;
        final m = (rawMove).cast<String, dynamic>();
        final uuid = str(m['uuid']);
        if (uuid.isNotEmpty) {
          final exists = await txn.query('movements',
              columns: ['id'], where: 'uuid = ?', whereArgs: [uuid], limit: 1);
          if (exists.isNotEmpty) continue;
        }
        final itemId = itemIdByUuid[str(m['item_uuid'])] ??
            integer(m['item_id'], -1);
        final warehouseId = warehouseIdByUuid[str(m['warehouse_uuid'])] ??
            integer(m['warehouse_id'], -1);
        if (itemId <= 0 || warehouseId <= 0 || defaultWarehouseId == null) {
          // حركة بلا صنف أو مخزن معروف محلياً: تُتخطى بدل إفساد الرصيد.
          if (itemId <= 0) continue;
        }
        final pieceDelta = dbl(m['piece_delta'], 0);
        final quantity = dbl(m['quantity'], pieceDelta.abs());
        final type = str(m['type'] ?? m['doc_type'],
            pieceDelta < 0 ? 'out' : 'in');
        final now = DateTime.now().toIso8601String();
        await txn.insert('movements', {
          'uuid': uuid.isEmpty ? InventoryDb.newUuid() : uuid,
          'item_id': itemId,
          'warehouse_id': warehouseId > 0 ? warehouseId : defaultWarehouseId,
          'type': type == 'out' ? 'out' : 'in',
          'bucket': str(m['bucket'], 'good') == 'defect' ? 'defect' : 'good',
          'quantity': quantity == 0 ? 1.0 : quantity.abs(),
          'carton_qty': dbl(m['carton_qty']),
          'bag_qty': dbl(m['bag_qty']),
          'note': str(m['note']),
          'date': str(m['date'], now.substring(0, 10)),
          'created_at': str(m['created_at'], now),
          'updated_at': str(m['updated_at'], now),
        });
        addedMovements++;
      }
    });

    return (
      warehouses: addedWarehouses,
      items: addedItems,
      movements: addedMovements
    );
  }

  // ---------- Google Drive ----------

  Future<void> signOutDrive() async {
    if (!driveConfigured) return;
    await GoogleSignIn.instance.signOut();
  }

  /// مزامنة كاملة: تنزيل ملف Drive ودمجه، ثم رفع النسخة الحالية.
  /// تُرجع رسالة عربية مختصرة عن النتيجة.
  /// عند interactive=false (المزامنة التلقائية) لا تظهر أي واجهة دخول:
  /// تستخدم الحساب المسجل مسبقاً فقط، وتفشل بصمت نسبياً عند غيابه.
  Future<String> syncWithDrive({bool interactive = true}) async {
    if (!driveConfigured) {
      throw const FormatException(notConfiguredMessage);
    }
    final signIn = GoogleSignIn.instance;
    await signIn.initialize(serverClientId: googleWebClientId);
    final GoogleSignInAccount account;
    if (interactive) {
      account = await signIn.authenticate();
    } else {
      final lightweight =
          await signIn.attemptLightweightAuthentication();
      if (lightweight == null) {
        throw const FormatException(
            'لا يوجد حساب Google مسجل للمزامنة التلقائية.');
      }
      account = lightweight;
    }
    final GoogleSignInClientAuthorization? authorization;
    if (interactive) {
      authorization = await account.authorizationClient
          .authorizeScopes(const [_driveScope]);
    } else {
      authorization = await account.authorizationClient
          .authorizationForScopes(const [_driveScope]);
    }
    if (authorization == null) {
      throw const FormatException('لم تُمنح إذن Drive بعد لهذا الحساب.');
    }
    final token = authorization.accessToken;
    if (token.isEmpty) {
      throw const FormatException('تعذر الحصول على إذن الوصول إلى Google Drive.');
    }
    final headers = {
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
    };

    final listUri = Uri.parse(
      'https://www.googleapis.com/drive/v3/files'
      "?spaces=appDataFolder&q=name='$_syncFileName'"
      '&fields=files(id,name,modifiedTime)&orderBy=modifiedTime desc',
    );
    final listRes = await http.get(listUri, headers: headers);
    if (listRes.statusCode != 200) {
      throw FormatException(
          'فشل الاتصال بـ Google Drive (${listRes.statusCode}).');
    }
    final files = (jsonDecode(listRes.body) as Map<String, dynamic>)['files']
        as List? ??
        const [];
    String? remoteId = files.isEmpty
        ? null
        : (files.first as Map<String, dynamic>)['id'] as String?;

    var mergedNote = 'لا يوجد ملف مزامنة سابق في Drive.';
    if (remoteId != null) {
      final downloadRes = await http.get(
        Uri.parse(
            'https://www.googleapis.com/drive/v3/files/$remoteId?alt=media'),
        headers: headers,
      );
      if (downloadRes.statusCode == 200 && downloadRes.body.isNotEmpty) {
        final counts = await importJson(downloadRes.body);
        mergedNote =
            'تم دمج ملف Drive (${counts.items} صنف، ${counts.warehouses} مخزن، ${counts.movements} حركة جديدة).';
      }
    }

    final payload = await exportJson();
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
            'تعذر إنشاء ملف المزامنة في Drive (${createRes.statusCode}).');
      }
      remoteId =
          (jsonDecode(createRes.body) as Map<String, dynamic>)['id'] as String?;
    }
    if (remoteId == null) {
      throw const FormatException('تعذر تحديد ملف المزامنة في Drive.');
    }
    final uploadRes = await http.patch(
      Uri.parse(
          'https://www.googleapis.com/upload/drive/v3/files/$remoteId?uploadType=media'),
      headers: {...headers, 'Content-Type': 'application/json'},
      body: payload,
    );
    if (uploadRes.statusCode != 200) {
      throw FormatException(
          'فشل رفع ملف المزامنة إلى Drive (${uploadRes.statusCode}).');
    }
    return 'اكتملت مزامنة Google Drive. $mergedNote';
  }
}
