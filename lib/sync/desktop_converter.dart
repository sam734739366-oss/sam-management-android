import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../db/desktop_schema.dart';
import '../db/inventory_db.dart';

/// محول قاعدة أندرويد المحلية إلى ملف sam.db بجداول سطح المكتب والعكس.
///
/// عند التصدير إلى ملف موجود تُحدَّث المخازن والأصناف بالكود، ولا تُكرر
/// الحركات: معرفات حركات أندرويد المُصدَّرة تُحفظ داخل ملف سطح المكتب
/// نفسه في meta تحت android_exported_movement_uuids.
/// عند الاستيراد تُدمج حركات سطح المكتب بمعرفات ثابتة
/// `desktop-stockmove-<id>` فلا تتكرر عند إعادة الاستيراد من نفس الملف.
class DesktopConverter {
  DesktopConverter._();
  static final DesktopConverter instance = DesktopConverter._();

  static const String _exportedKey = 'android_exported_movement_uuids';

  /// تحويل نوع حركة أندرويد إلى doc_type في stock_moves.
  /// الحركات اليدوية العادية ليست مستندات بعد (مراحل المستندات لاحقة)،
  /// لذا الدخول اليدوي/الافتتاحي opening والخروج اليدوي adjustment.
  static String desktopDocTypeFor(String androidType) =>
      androidType == 'out' ? 'adjustment' : 'opening';

  static int pieceDeltaFor(String type, double quantity) =>
      (type == 'out' ? -quantity : quantity).round();

  static String androidTypeForDelta(int delta) => delta < 0 ? 'out' : 'in';

  Future<File> _desktopFileInDocs() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/sam.db');
  }

  /// كتابة/تحديث نسخة sam.db داخلياً وإرجاع ملفها بعد إغلاق القاعدة.
  Future<File> exportToDesktopFile({File? target}) async {
    final file = target ?? await _desktopFileInDocs();
    if (!file.parent.existsSync()) await file.parent.create(recursive: true);
    final desktop = await openDatabase(file.path);
    try {
      for (final ddl in desktopCoreDdl) {
        await desktop.execute(ddl);
      }
      final raw = await InventoryDb.instance.exportRawData();
      await desktop.transaction((txn) async {
        final warehouseIdByCode = <String, int>{};
        for (final row in raw['warehouses'] as List) {
          final m = Map<String, Object?>.from(row as Map);
          final code = (m['code'] as String?) ?? '';
          if (code.isEmpty) continue;
          final existing = await txn.query('warehouses',
              columns: ['id'], where: 'code = ?', whereArgs: [code], limit: 1);
          final values = {
            'code': code,
            'name': m['name'],
            'kind': m['kind'] == 'sub' ? 'sub' : 'main',
            'location': m['location'],
            'note': m['note'],
            'is_active': m['is_active'] ?? 1,
          };
          if (existing.isEmpty) {
            warehouseIdByCode[code] =
                await txn.insert('warehouses', values);
          } else {
            final id = (existing.first['id'] as num).toInt();
            warehouseIdByCode[code] = id;
            await txn.update('warehouses', values,
                where: 'id = ?', whereArgs: [id]);
          }
        }

        final itemIdByCode = <String, int>{};
        for (final row in raw['items'] as List) {
          final m = Map<String, Object?>.from(row as Map);
          final code = (m['code'] as String?) ?? '';
          if (code.isEmpty) continue;
          final existing = await txn.query('items',
              columns: ['id'], where: 'code = ?', whereArgs: [code], limit: 1);
          final values = {
            'code': code,
            'name': m['name'],
            'base_unit': m['unit'] ?? 'قطعة',
            'category': m['category'],
            'pieces_per_carton': m['pieces_per_carton'] ?? 0,
            'pieces_per_bag': m['pieces_per_bag'] ?? 0,
            'is_active': m['is_active'] ?? 1,
            'updated_at': m['updated_at'],
          };
          if (existing.isEmpty) {
            itemIdByCode[code] = await txn.insert('items', values);
          } else {
            final id = (existing.first['id'] as num).toInt();
            itemIdByCode[code] = id;
            await txn.update('items', values,
                where: 'id = ?', whereArgs: [id]);
          }
        }

        final alreadyMeta = await txn.query('meta',
            columns: ['value'], where: 'key = ?', whereArgs: [_exportedKey]);
        var exported = <String>{};
        if (alreadyMeta.isNotEmpty) {
          final decoded =
              jsonDecode((alreadyMeta.first['value'] as String?) ?? '[]');
          if (decoded is List) exported = decoded.map((e) => '$e').toSet();
        }

        final warehouseCodeById = <int, String>{};
        for (final row in raw['warehouses'] as List) {
          final m = row as Map;
          warehouseCodeById[(m['id'] as num).toInt()] =
              (m['code'] as String?) ?? '';
        }
        final itemCodeById = <int, String>{};
        for (final row in raw['items'] as List) {
          final m = row as Map;
          itemCodeById[(m['id'] as num).toInt()] = (m['code'] as String?) ?? '';
        }

        for (final row in raw['movements'] as List) {
          final m = Map<String, Object?>.from(row as Map);
          final uuid = (m['uuid'] as String?) ?? '';
          if (uuid.isEmpty || exported.contains(uuid)) continue;
          final itemCode =
              itemCodeById[(m['item_id'] as num).toInt()] ?? '';
          final warehouseCode =
              warehouseCodeById[(m['warehouse_id'] as num).toInt()] ?? '';
          final itemId = itemIdByCode[itemCode];
          final warehouseId = warehouseIdByCode[warehouseCode];
          if (itemId == null || warehouseId == null) continue;
          await txn.insert('stock_moves', {
            'item_id': itemId,
            'warehouse_id': warehouseId,
            'bucket': m['bucket'] == 'defect' ? 'defect' : 'good',
            'piece_delta': pieceDeltaFor(
                (m['type'] as String?) ?? 'in',
                (m['quantity'] as num).toDouble()),
            'carton_qty': (m['carton_qty'] as num?)?.round() ?? 0,
            'bag_qty': (m['bag_qty'] as num?)?.round() ?? 0,
            'doc_type': desktopDocTypeFor((m['type'] as String?) ?? 'in'),
            'note': m['note'],
            'move_date': m['date'],
          });
          exported.add(uuid);
        }
        await txn.insert(
          'meta',
          {'key': _exportedKey, 'value': jsonEncode(exported.toList())},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      });
    } finally {
      await desktop.close();
    }
    return file;
  }

  /// حفظ نسخة sam.db عبر حوار حفظ النظام (يمكن اختيار مجلد Google Drive
  /// إن وفره الهاتف في منتقي الملفات). يُرجع ما إذا تم الحفظ فعلياً.
  Future<bool> exportViaSaveDialog() async {
    final file = await exportToDesktopFile();
    final bytes = await file.readAsBytes();
    final uri = await FilePicker.saveFile(
      fileName: 'sam.db',
      bytes: Uint8List.fromList(bytes),
      mimeType: 'application/x-sqlite3',
    );
    return uri != null;
  }

  /// اختيار ملف sam.db من الجهاز/Drive واستيراد مخازنه وأصنافه وحركاته.
  Future<int> pickAndImportFromDesktop() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'اختر ملف قاعدة بيانات سطح المكتب sam.db',
    );
    if (picked == null) throw const FormatException('لم يتم اختيار ملف.');
    final bytes = await picked.readAsBytes();
    final dir = await getApplicationDocumentsDirectory();
    final temp = File('${dir.path}/imported-sam.db');
    await temp.writeAsBytes(bytes, flush: true);
    return importFromDesktopFile(temp);
  }

  /// استيراد ملف قاعدة سطح مكتب موجود محلياً. يُرجع عدد الحركات الجديدة.
  Future<int> importFromDesktopFile(File source) async {
    final desktop = await openDatabase(source.path, readOnly: true);
    var importedMoves = 0;
    try {
      final android = await InventoryDb.instance.database;
      await android.transaction((txn) async {
        Future<int> upsertByCode({
          required String table,
          required Map<String, Object?> values,
        }) async {
          final existing = await txn.query(table,
              columns: ['id', 'uuid'],
              where: 'code = ?',
              whereArgs: [values['code']],
              limit: 1);
          if (existing.isEmpty) return txn.insert(table, values);
          final id = (existing.first['id'] as num).toInt();
          final preserved = Map<String, Object?>.from(values)
            ..['uuid'] = existing.first['uuid'];
          await txn.update(table, preserved, where: 'id = ?', whereArgs: [id]);
          return id;
        }

        final now = DateTime.now().toIso8601String();
        final warehouseIdByCode = <String, int>{};
        for (final row in await desktop.query('warehouses')) {
          final code = (row['code'] as String?) ?? '';
          if (code.isEmpty) continue;
          final id = await upsertByCode(
            table: 'warehouses',
            values: {
              'uuid': InventoryDb.newUuid(),
              'code': code,
              'name': row['name'],
              'kind': row['kind'] == 'sub' ? 'sub' : 'main',
              'location': row['location'] ?? '',
              'note': row['note'] ?? '',
              'is_active': row['is_active'] ?? 1,
              'created_at': row['created_at'] ?? now,
              'updated_at': now,
            },
          );
          warehouseIdByCode[code] = id;
        }

        final itemIdByCode = <String, int>{};
        for (final row in await desktop.query('items')) {
          final code = (row['code'] as String?) ?? '';
          if (code.isEmpty) continue;
          final id = await upsertByCode(
            table: 'items',
            values: {
              'uuid': InventoryDb.newUuid(),
              'code': code,
              'name': row['name'],
              'unit': row['base_unit'] ?? 'قطعة',
              'category': row['category'] ?? '',
              'pieces_per_carton': row['pieces_per_carton'] ?? 0,
              'pieces_per_bag': row['pieces_per_bag'] ?? 0,
              'is_active': row['is_active'] ?? 1,
              'created_at': row['created_at'] ?? now,
              'updated_at': row['updated_at'] ?? now,
            },
          );
          itemIdByCode[code] = id;
        }

        final itemCodeByDesktopId = <int, String>{};
        for (final row in await desktop.query('items', columns: ['id', 'code'])) {
          itemCodeByDesktopId[(row['id'] as num).toInt()] =
              (row['code'] as String?) ?? '';
        }
        final warehouseCodeByDesktopId = <int, String>{};
        for (final row
            in await desktop.query('warehouses', columns: ['id', 'code'])) {
          warehouseCodeByDesktopId[(row['id'] as num).toInt()] =
              (row['code'] as String?) ?? '';
        }

        final moves = await desktop.query('stock_moves', orderBy: 'id ASC');
        for (final move in moves) {
          final desktopId = (move['id'] as num).toInt();
          final uuid = 'desktop-stockmove-$desktopId';
          final exists = await txn.query('movements',
              columns: ['id'], where: 'uuid = ?', whereArgs: [uuid], limit: 1);
          if (exists.isNotEmpty) continue;
          final itemId = itemIdByCode[
              itemCodeByDesktopId[(move['item_id'] as num).toInt()]];
          final warehouseId = warehouseIdByCode[
              warehouseCodeByDesktopId[(move['warehouse_id'] as num).toInt()]];
          if (itemId == null || warehouseId == null) continue;
          final delta = (move['piece_delta'] as num).toInt();
          final moveDateRaw = (move['move_date'] as String?) ?? now;
          await txn.insert('movements', {
            'uuid': uuid,
            'item_id': itemId,
            'warehouse_id': warehouseId,
            'type': androidTypeForDelta(delta),
            'bucket': move['bucket'] == 'defect' ? 'defect' : 'good',
            'quantity': delta.abs().toDouble(),
            'carton_qty': (move['carton_qty'] as num?)?.toDouble() ?? 0,
            'bag_qty': (move['bag_qty'] as num?)?.toDouble() ?? 0,
            'note': move['note'] ?? '',
            'date': moveDateRaw.length >= 10
                ? moveDateRaw.substring(0, 10)
                : moveDateRaw,
            'created_at': move['created_at'] ?? now,
            'updated_at': now,
          });
          importedMoves++;
        }
      });
    } finally {
      await desktop.close();
    }
    return importedMoves;
  }
}
