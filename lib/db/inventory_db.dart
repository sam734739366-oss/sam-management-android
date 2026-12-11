import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../models/inventory_item.dart';
import '../models/report_result.dart';
import '../models/sam_doc.dart';
import 'sam_auth.dart';
import 'sam_schema.dart';

/// نتيجة حفظ مستند مع تحذيرات الرصيد السالب (مثل سطح المكتب).
class SamSaveResult {
  const SamSaveResult({required this.id, this.warnings = const []});
  final int id;
  final List<String> warnings;
}

/// فلاتر التقارير المشتركة.
class ReportFilters {
  const ReportFilters({
    this.from = '',
    this.to = '',
    this.warehouseId,
    this.itemId,
    this.partyId,
    this.kind = '',
  });

  final String from;
  final String to;
  final int? warehouseId;
  final int? itemId;
  final int? partyId;
  final String kind;

  ReportFilters copyWith({
    String? from,
    String? to,
    int? warehouseId,
    int? itemId,
    int? partyId,
    String? kind,
  }) => ReportFilters(
    from: from ?? this.from,
    to: to ?? this.to,
    warehouseId: warehouseId ?? this.warehouseId,
    itemId: itemId ?? this.itemId,
    partyId: partyId ?? this.partyId,
    kind: kind ?? this.kind,
  );
}

/// طبقة التخزين المحلي: نفس مخطط SAM v0.15.0 بالكامل.
///
/// الرصيد يُحسب دائماً من stock_moves (الدخول - الخروج)، ولا يُخزَّن.
/// ملف قاعدة البيانات اسمه sam.db، ويُنسخ كما هو إلى/من الكمبيوتر.
class InventoryDb {
  InventoryDb._();
  static final InventoryDb instance = InventoryDb._();

  Database? _db;
  String? _dbPath;

  /// مسار بديل للاختبارات فقط حتى لا تتصادم ملفات الاختبار مع sam.db.
  static String? testDatabasePath;

  /// 3 = مخطط سطح المكتب v0.15.0 الكامل شاملاً جداول التقارير الذكية smart_*.
  static const int schemaVersion = 3;

  Future<Database> get database async {
    _db ??= await _open();
    return _db!;
  }

  Future<String> get databasePath async {
    await database;
    return _dbPath!;
  }

  static String _today() => DateTime.now().toIso8601String().substring(0, 10);

  static String _now() =>
      DateTime.now().toIso8601String().replaceFirst('T', ' ').substring(0, 19);

  static bool _validDate(String value) =>
      RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value);

  static int _int(dynamic value, [int fallback = 0]) {
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? fallback;
  }

  static String _str(dynamic value, [String fallback = '']) =>
      value == null ? fallback : value.toString();

  static double _double(dynamic value, [double fallback = 0]) {
    if (value is num) return value.toDouble();
    return double.tryParse('${value ?? ''}'.replaceAll(',', '')) ?? fallback;
  }

  Future<Database> _open() async {
    final dir = await getDatabasesPath();
    final path = testDatabasePath ?? '$dir/sam.db';
    final legacyPath = '$dir/warehouse_inventory.db';
    if (!await File(path).exists() && await File(legacyPath).exists()) {
      await _migrateLegacy(legacyPath, path);
    }
    _dbPath = path;
    return openDatabase(
      path,
      version: schemaVersion,
      onCreate: (db, version) async {
        await _createSchema(db);
        await _seedDefaults(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        await _createSchema(db);
        await ensureDesktopColumns(db);
        await _seedDefaults(db);
      },
      onOpen: (db) async {
        await ensureDesktopColumns(db);
        await _seedDefaults(db);
      },
    );
  }

  Future<void> _createSchema(Database db) async {
    for (final statement in samSchema) {
      await db.execute(statement);
    }
  }

  Future<void> ensureDesktopColumns(Database db) async {
    Future<Set<String>> columnsOf(String table) async {
      final rows = await db.rawQuery('PRAGMA table_info($table)');
      return rows.map((row) => _str(row['name'])).toSet();
    }

    Future<void> add(String table, String column, String ddl) async {
      final columns = await columnsOf(table);
      if (!columns.contains(column)) {
        await db.execute('ALTER TABLE $table ADD COLUMN $ddl');
      }
    }

    await add('warehouses', 'location', 'location TEXT');
    await add('doc_lines', 'sign', 'sign INTEGER NOT NULL DEFAULT 1');
    await add(
      'doc_lines',
      'cartons_part',
      'cartons_part INTEGER NOT NULL DEFAULT 0',
    );
    await add('doc_lines', 'bags_part', 'bags_part INTEGER NOT NULL DEFAULT 0');
    await add(
      'doc_lines',
      'unit_count',
      'unit_count INTEGER NOT NULL DEFAULT 0',
    );
    await add('doc_lines', 'unit_part', 'unit_part INTEGER NOT NULL DEFAULT 0');
    await add(
      'prod_receipt_lines',
      'breaks',
      'breaks INTEGER NOT NULL DEFAULT 0',
    );
    await add('documents', 'external_no', 'external_no TEXT');
    await add('documents', 'blowing_fee', 'blowing_fee TEXT');
    await add('documents', 'batch_id', 'batch_id INTEGER');
    await add('documents', 'updated_at', 'updated_at TEXT');
    await add('items', 'unit_label', 'unit_label TEXT');
    await add('items', 'unit_pieces', 'unit_pieces INTEGER NOT NULL DEFAULT 0');
    await add('items', 'image', 'image TEXT');
    await add(
      'items',
      'min_good_alert',
      'min_good_alert INTEGER NOT NULL DEFAULT 0',
    );
    await add(
      'items',
      'max_defect_alert',
      'max_defect_alert INTEGER NOT NULL DEFAULT 0',
    );
    for (final table in [
      'prod_issues',
      'prod_receipts',
      'prod_archive',
      'tolling_orders',
    ]) {
      await add(table, 'updated_at', 'updated_at TEXT');
    }
    for (final statement in samSchema.where((s) => s.contains('smart_'))) {
      await db.execute(statement);
    }
    await add('smart_periods', 'mapping_json', 'mapping_json TEXT');
    await add('smart_periods', 'allocation_json', 'allocation_json TEXT');
    await add(
      'smart_targets',
      'item_id',
      'item_id INTEGER REFERENCES items(id) ON DELETE RESTRICT',
    );
  }

  Future<void> _seedDefaults(Database db) async {
    final warehouseCount =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM warehouses'),
        ) ??
        0;
    if (warehouseCount == 0) {
      await db.insert('warehouses', {
        'code': 'W01',
        'name': 'المخزن 1',
        'kind': 'sub',
        'location': '',
        'is_active': 1,
        'note': 'مخزن افتراضي — سمّه أو احذفه وأضف مخازنك من شاشة المخازن',
      });
    }

    final metaRows = await db.query(
      'meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['schema_version'],
    );
    if (metaRows.isEmpty) {
      await db.insert('meta', {'key': 'schema_version', 'value': '1'});
    }

    final userCount =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM users'),
        ) ??
        0;
    if (userCount == 0) {
      final creds = SamAuth.credentials('admin123');
      await db.insert('users', {
        'username': 'admin',
        'full_name': 'مدير النظام',
        'salt': creds.salt,
        'password_hash': creds.hash,
        'role': 'admin',
        'is_active': 1,
        'screens': jsonEncode(samAllScreens),
        'perms': jsonEncode({
          'view': true,
          'add': true,
          'edit': true,
          'delete': true,
        }),
      });
    }

    final activeYear =
        Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM fiscal_years WHERE is_active=1',
          ),
        ) ??
        0;
    if (activeYear == 0) {
      final years =
          Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM fiscal_years'),
          ) ??
          0;
      if (years == 0) {
        final year = _today().substring(0, 4);
        await db.insert('fiscal_years', {
          'name': year,
          'start_date': '$year-01-01',
          'end_date': '$year-12-31',
          'is_active': 1,
        });
      } else {
        await db.execute(
          'UPDATE fiscal_years SET is_active=1 WHERE id = (SELECT id FROM fiscal_years ORDER BY start_date DESC, id DESC LIMIT 1)',
        );
      }
    }

    for (final entry in const {
      'company_name': '',
      'company_phone': '',
      'company_address': '',
      'currency': 'ريال يمني',
    }.entries) {
      final existing = await db.query(
        'settings',
        columns: ['key'],
        where: 'key = ?',
        whereArgs: [entry.key],
        limit: 1,
      );
      if (existing.isEmpty) {
        await db.insert('settings', {'key': entry.key, 'value': entry.value});
      }
    }
  }

  /// ترحيل قاعدة MVP القديمة (warehouse_inventory.db) إلى sam.db.
  Future<void> _migrateLegacy(String legacyPath, String newPath) async {
    Database? old;
    try {
      old = await openDatabase(legacyPath, readOnly: true);
      final tables = (await old.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table'",
      )).map((row) => _str(row['name'])).toSet();
      if (!tables.contains('items')) throw const FormatException('legacy');

      final whRows = tables.contains('warehouses')
          ? await old.query('warehouses')
          : [];
      final itemRows = await old.query('items');
      final moveRows = tables.contains('movements')
          ? await old.query('movements')
          : [];

      final fresh = await openDatabase(
        newPath,
        version: schemaVersion,
        onCreate: (db, version) => _createSchema(db),
      );
      await fresh.transaction((txn) async {
        final warehouseMap = <int, int>{};
        for (final row in whRows) {
          final id = await txn.insert('warehouses', {
            'code': _str(row['code'], 'WH-${row['id']}'),
            'name': _str(row['name'], 'مخزن'),
            'kind': _str(row['kind'], 'sub') == 'main' ? 'main' : 'sub',
            'location': _str(row['location']),
            'is_active': _int(row['is_active'], 1),
            'note': _str(row['note']),
            'created_at': _str(row['created_at'], _now()),
          });
          warehouseMap[_int(row['id'])] = id;
        }
        if (warehouseMap.isEmpty) {
          final id = await txn.insert('warehouses', {
            'code': 'W01',
            'name': 'المخزن 1',
            'kind': 'sub',
            'location': '',
            'is_active': 1,
            'note': 'مخزن افتراضي',
          });
          warehouseMap[0] = id;
        }
        final fallbackWarehouse = warehouseMap.values.first;

        final itemMap = <int, int>{};
        for (final row in itemRows) {
          final id = await txn.insert('items', {
            'code': _str(row['code'], 'ITM-${row['id']}'),
            'name': _str(row['name'], 'صنف'),
            'base_unit': _str(row['unit'], 'حبة'),
            'category': _str(row['category']),
            'pieces_per_carton': _int(row['pieces_per_carton']),
            'pieces_per_bag': _int(row['pieces_per_bag']),
            'is_active': _int(row['is_active'], 1),
            'created_at': _str(row['created_at'], _now()),
            'updated_at': _str(
              row['updated_at'],
              _str(row['created_at'], _now()),
            ),
          });
          itemMap[_int(row['id'])] = id;
        }

        for (final row in moveRows) {
          final itemId = itemMap[_int(row['item_id'])];
          if (itemId == null) continue;
          final warehouseId =
              warehouseMap[_int(row['warehouse_id'])] ?? fallbackWarehouse;
          final quantity = _double(row['quantity']);
          if (quantity <= 0) continue;
          final isOut = _str(row['type']) == 'out';
          final date = _str(row['date'], _today());
          await txn.insert('stock_moves', {
            'item_id': itemId,
            'warehouse_id': warehouseId,
            'bucket': _str(row['bucket'], 'good') == 'defect'
                ? 'defect'
                : 'good',
            'piece_delta': (isOut ? -quantity : quantity).round(),
            'carton_qty': _double(row['carton_qty']).round(),
            'bag_qty': _double(row['bag_qty']).round(),
            'doc_type': isOut ? 'adjustment' : 'opening',
            'doc_no': null,
            'note': _str(row['note']),
            'move_date': _validDate(date) ? date : _today(),
            'created_at': _str(row['created_at'], _now()),
          });
        }
      });
      await fresh.close();
      await old.close();
      old = null;
      try {
        await File(legacyPath).rename('$legacyPath.migrated');
      } catch (_) {}
    } catch (_) {
      try {
        await old?.close();
      } catch (_) {}
      try {
        if (await File(newPath).exists()) {
          await File(newPath).delete();
        }
      } catch (_) {}
      rethrow;
    }
  }

  // ================= المخازن =================

  Future<void> closeForTest() async {
    await _db?.close();
    _db = null;
  }

  Future<List<Warehouse>> getWarehouses({bool includeInactive = false}) async {
    final db = await database;
    final rows = await db.query(
      'warehouses',
      where: includeInactive ? null : 'is_active = 1',
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(Warehouse.fromMap).toList();
  }

  Future<List<Warehouse>> getAllWarehouses() =>
      getWarehouses(includeInactive: true);

  Future<int> addWarehouse({
    required String name,
    String code = '',
    String kind = 'sub',
    String location = '',
    String note = '',
    bool isActive = true,
  }) async {
    final db = await database;
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const FormatException('اسم المخزن مطلوب');
    }
    final cleanCode = code.trim().isEmpty
        ? 'WH-${DateTime.now().microsecondsSinceEpoch % 1000000}'
        : code.trim();
    final clash = await db.query(
      'warehouses',
      columns: ['id'],
      where: 'code = ?',
      whereArgs: [cleanCode],
      limit: 1,
    );
    if (clash.isNotEmpty) {
      throw const FormatException('كود المخزن مستخدم بالفعل');
    }
    return db.insert('warehouses', {
      'code': cleanCode,
      'name': cleanName,
      'kind': kind == 'main' ? 'main' : 'sub',
      'location': location.trim(),
      'note': note.trim(),
      'is_active': isActive ? 1 : 0,
    });
  }

  Future<void> updateWarehouse(Warehouse warehouse) async {
    final db = await database;
    final clash = await db.query(
      'warehouses',
      columns: ['id'],
      where: 'code = ? AND id <> ?',
      whereArgs: [warehouse.code.trim(), warehouse.id],
      limit: 1,
    );
    if (clash.isNotEmpty) {
      throw const FormatException('كود المخزن مستخدم بالفعل');
    }
    await db.update(
      'warehouses',
      {
        'code': warehouse.code.trim(),
        'name': warehouse.name.trim(),
        'kind': warehouse.kind == 'main' ? 'main' : 'sub',
        'location': warehouse.location.trim(),
        'note': warehouse.note.trim(),
        'is_active': warehouse.isActive ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [warehouse.id],
    );
  }

  Future<void> deleteWarehouse(int id) async {
    final db = await database;
    final moves = await db.query(
      'stock_moves',
      columns: ['id'],
      where: 'warehouse_id = ?',
      whereArgs: [id],
      limit: 1,
    );
    final docs = await db.rawQuery(
      'SELECT id FROM documents WHERE warehouse_id=? OR dest_warehouse_id=? LIMIT 1',
      [id, id],
    );
    final lines = await db.query(
      'doc_lines',
      columns: ['id'],
      where: 'warehouse_id = ? OR dest_warehouse_id = ?',
      whereArgs: [id, id],
      limit: 1,
    );
    if (moves.isNotEmpty || docs.isNotEmpty || lines.isNotEmpty) {
      throw const FormatException(
        'لا يمكن حذف مخزن مستخدم في حركات أو مستندات. عطّله من التعديل بدلاً من حذفه.',
      );
    }
    await db.delete('warehouses', where: 'id = ?', whereArgs: [id]);
  }

  // ================= الأصناف والرصيد =================

  Future<List<InventoryItem>> getItemsWithBalance([
    String? search,
    int? warehouseId,
  ]) async {
    final db = await database;
    final conditions = <String>[];
    final args = <Object?>[];
    final warehouseFilter = warehouseId == null ? '' : 'AND m.warehouse_id = ?';
    if (warehouseId != null) args.add(warehouseId);
    if (search != null && search.trim().isNotEmpty) {
      conditions.add('(i.name LIKE ? OR i.code LIKE ? OR i.category LIKE ?)');
      final like = '%${search.trim()}%';
      args.addAll([like, like, like]);
    }
    final where = conditions.isEmpty ? '' : 'WHERE ${conditions.join(' AND ')}';
    final rows = await db.rawQuery('''
      SELECT i.*,
        COALESCE(SUM(CASE WHEN m.bucket='good' AND m.piece_delta>0 THEN m.piece_delta ELSE 0 END),0) AS total_in,
        COALESCE(SUM(CASE WHEN m.bucket='good' AND m.piece_delta<0 THEN -m.piece_delta ELSE 0 END),0) AS total_out,
        COALESCE(SUM(CASE WHEN m.bucket='defect' THEN m.piece_delta ELSE 0 END),0) AS defect_balance
      FROM items i
      LEFT JOIN stock_moves m ON m.item_id = i.id $warehouseFilter
      $where
      GROUP BY i.id
      ORDER BY i.name COLLATE NOCASE
      ''', args);
    return rows.map(InventoryItem.fromMap).toList();
  }

  Future<InventoryItem?> getItem(int id, [int? warehouseId]) async {
    final items = await getItemsWithBalance(null, warehouseId);
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  Future<double> getBalance({
    required int itemId,
    required int warehouseId,
    String bucket = 'good',
  }) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT COALESCE(SUM(piece_delta),0) AS bal
      FROM stock_moves WHERE item_id=? AND warehouse_id=? AND bucket=?
      ''',
      [itemId, warehouseId, bucket == 'defect' ? 'defect' : 'good'],
    );
    return (rows.first['bal'] as num).toDouble();
  }

  Future<int> addItem({
    required String name,
    String unit = 'حبة',
    String code = '',
    String category = '',
    int piecesPerCarton = 0,
    int piecesPerBag = 0,
    String unitLabel = '',
    int unitPieces = 0,
    int minGoodAlert = 0,
    int maxDefectAlert = 0,
    bool isActive = true,
  }) async {
    final db = await database;
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const FormatException('اسم الصنف مطلوب');
    }
    final cleanUnit = unit.trim().isEmpty ? 'حبة' : unit.trim();
    final cleanCode = code.trim().isEmpty
        ? 'ITM-${DateTime.now().microsecondsSinceEpoch % 1000000}'
        : code.trim();
    final existingByCode = await db.query(
      'items',
      columns: ['id'],
      where: 'code = ?',
      whereArgs: [cleanCode],
      limit: 1,
    );
    if (existingByCode.isNotEmpty) {
      return (existingByCode.first['id'] as num).toInt();
    }
    return db.insert('items', {
      'code': cleanCode,
      'name': cleanName,
      'base_unit': cleanUnit,
      'category': category.trim(),
      'pieces_per_carton': piecesPerCarton,
      'pieces_per_bag': piecesPerBag,
      'unit_label': unitLabel.trim().isEmpty ? null : unitLabel.trim(),
      'unit_pieces': unitPieces,
      'min_good_alert': minGoodAlert,
      'max_defect_alert': maxDefectAlert,
      'is_active': isActive ? 1 : 0,
    });
  }

  Future<void> updateItem(InventoryItem item) async {
    final db = await database;
    final clash = await db.query(
      'items',
      columns: ['id'],
      where: 'code = ? AND id <> ?',
      whereArgs: [item.code.trim(), item.id],
      limit: 1,
    );
    if (clash.isNotEmpty) {
      throw const FormatException('كود الصنف مستخدم بالفعل');
    }
    await db.update(
      'items',
      {
        'code': item.code.trim(),
        'name': item.name.trim(),
        'base_unit': item.unit.trim().isEmpty ? 'حبة' : item.unit.trim(),
        'category': item.category.trim(),
        'pieces_per_carton': item.piecesPerCarton,
        'pieces_per_bag': item.piecesPerBag,
        'unit_label': item.unitLabel.trim().isEmpty
            ? null
            : item.unitLabel.trim(),
        'unit_pieces': item.unitPieces,
        'min_good_alert': item.minGoodAlert,
        'max_defect_alert': item.maxDefectAlert,
        'is_active': item.isActive ? 1 : 0,
        'updated_at': _now(),
      },
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> deleteItem(int itemId) async {
    final db = await database;
    final moves = await db.query(
      'stock_moves',
      columns: ['id'],
      where: 'item_id = ?',
      whereArgs: [itemId],
      limit: 1,
    );
    final lines = await db.query(
      'doc_lines',
      columns: ['id'],
      where: 'item_id = ?',
      whereArgs: [itemId],
      limit: 1,
    );
    if (moves.isNotEmpty || lines.isNotEmpty) {
      throw const FormatException(
        'لا يمكن حذف صنف له حركات أو مستندات. عطّله من التعديل بدلاً من حذفه.',
      );
    }
    await db.delete('items', where: 'id = ?', whereArgs: [itemId]);
  }

  // ================= الحركات السريعة =================

  Future<void> addMovement({
    required int itemId,
    required int warehouseId,
    required String type,
    required double quantity,
    String bucket = 'good',
    double cartonQty = 0,
    double bagQty = 0,
    required String note,
    required DateTime date,
  }) async {
    if (quantity <= 0) {
      throw const FormatException('الكمية يجب أن تكون أكبر من صفر');
    }
    final db = await database;
    await db.transaction((txn) async {
      if (type == 'out') {
        final rows = await txn.rawQuery(
          '''
          SELECT COALESCE(SUM(piece_delta),0) AS bal
          FROM stock_moves WHERE item_id=? AND warehouse_id=? AND bucket=?
          ''',
          [itemId, warehouseId, bucket],
        );
        final balance = (rows.first['bal'] as num).toDouble();
        if (quantity > balance) {
          throw FormatException(
            'الكمية أكبر من المتبقي (${formatQty(balance)} ${bucket == 'defect' ? 'تالف' : 'جيد'} في هذا المخزن). '
            'لا يمكن إخراج ${formatQty(quantity)}.',
          );
        }
      }
      await txn.insert('stock_moves', {
        'item_id': itemId,
        'warehouse_id': warehouseId,
        'bucket': bucket == 'defect' ? 'defect' : 'good',
        'piece_delta': (type == 'out' ? -quantity : quantity).round(),
        'carton_qty': cartonQty.round(),
        'bag_qty': bagQty.round(),
        'doc_type': type == 'out' ? 'adjustment' : 'opening',
        'note': note.trim(),
        'move_date': date.toIso8601String().substring(0, 10),
      });
    });
  }

  Future<List<StockMovement>> getMovements(
    int itemId, {
    int limit = 300,
  }) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT m.*, COALESCE(w.name,'') AS warehouse_name
      FROM stock_moves m LEFT JOIN warehouses w ON w.id = m.warehouse_id
      WHERE m.item_id = ?
      ORDER BY m.move_date DESC, m.id DESC LIMIT ?
      ''',
      [itemId, limit],
    );
    return rows.map(StockMovement.fromMap).toList();
  }

  // ================= العملاء والموردون =================

  Future<List<Party>> getParties({String search = '', String type = ''}) async {
    final db = await database;
    final conditions = <String>[];
    final args = <Object?>[];
    if (search.trim().isNotEmpty) {
      conditions.add('(name LIKE ? OR IFNULL(phone,\'\') LIKE ?)');
      args.addAll(['%${search.trim()}%', '%${search.trim()}%']);
    }
    if (type == 'customer' || type == 'supplier') {
      conditions.add("(type=? OR type='both')");
      args.add(type);
    }
    final rows = await db.query(
      'parties',
      where: conditions.isEmpty ? null : conditions.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(Party.fromMap).toList();
  }

  Future<int> addParty({
    required String name,
    String phone = '',
    String type = 'customer',
    String notes = '',
    bool isActive = true,
  }) async {
    final db = await database;
    if (name.trim().isEmpty) {
      throw const FormatException('اسم الطرف مطلوب');
    }
    return db.insert('parties', {
      'name': name.trim(),
      'phone': phone.trim(),
      'type': const ['customer', 'supplier', 'both'].contains(type)
          ? type
          : 'customer',
      'notes': notes.trim(),
      'is_active': isActive ? 1 : 0,
    });
  }

  Future<void> updateParty(Party party) async {
    final db = await database;
    await db.update(
      'parties',
      {
        'name': party.name.trim(),
        'phone': party.phone.trim(),
        'type': const ['customer', 'supplier', 'both'].contains(party.type)
            ? party.type
            : 'customer',
        'notes': party.notes.trim(),
        'is_active': party.isActive ? 1 : 0,
        'updated_at': _now(),
      },
      where: 'id = ?',
      whereArgs: [party.id],
    );
  }

  Future<void> deleteParty(int id) async {
    final db = await database;
    final docs = await db.query(
      'documents',
      columns: ['id'],
      where: 'party_id = ?',
      whereArgs: [id],
      limit: 1,
    );
    final moves = await db.query(
      'stock_moves',
      columns: ['id'],
      where: 'party_id = ?',
      whereArgs: [id],
      limit: 1,
    );
    final tolling = await db.query(
      'tolling_orders',
      columns: ['id'],
      where: 'party_id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (docs.isNotEmpty || moves.isNotEmpty || tolling.isNotEmpty) {
      throw const FormatException(
        'لا يمكن حذف طرف مرتبط بمستندات أو حركات. عطّله من التعديل بدلاً من حذفه.',
      );
    }
    await db.delete('parties', where: 'id = ?', whereArgs: [id]);
  }

  // ================= المستندات =================

  Future<Map<String, int>> documentKindCounts() async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT kind, COUNT(*) AS n FROM documents GROUP BY kind',
    );
    return {for (final row in rows) _str(row['kind']): _int(row['n'])};
  }

  Future<String> nextDocNo(String kind, [String? docDate]) async {
    final meta = samDocKindOf(kind);
    if (meta == null) throw const FormatException('نوع المستند غير صالح');
    final db = await database;
    final date = docDate != null && _validDate(docDate) ? docDate : _today();
    final fiscal = await db.rawQuery(
      'SELECT start_date,end_date FROM fiscal_years WHERE start_date<=? AND end_date>=?',
      [date, date],
    );
    final calendarYear = date.substring(0, 4);
    final calendarPeriod =
        fiscal.isNotEmpty &&
        _str(fiscal.first['start_date']) == '$calendarYear-01-01' &&
        _str(fiscal.first['end_date']) == '$calendarYear-12-31';
    final period = fiscal.isNotEmpty && !calendarPeriod
        ? _str(fiscal.first['start_date']).replaceAll('-', '')
        : calendarYear;
    var n = await _docNoMax(db, kind, period) + 1;
    String candidate = '${meta.prefix}-$period-${n.toString().padLeft(4, '0')}';
    while (await _docNoExists(db, kind, candidate)) {
      n += 1;
      candidate = '${meta.prefix}-$period-${n.toString().padLeft(4, '0')}';
    }
    return candidate;
  }

  Future<int> _docNoMax(DatabaseExecutor db, String kind, String period) async {
    final meta = samDocKindOf(kind)!;
    var max = 0;
    final rows = await db.rawQuery(
      'SELECT doc_no FROM documents WHERE kind=?',
      [kind],
    );
    final all = <String>[for (final row in rows) _str(row['doc_no'])];
    if (kind == 'tolling_in') {
      final orders = await db.rawQuery('SELECT doc_no FROM tolling_orders');
      all.addAll(orders.map((row) => _str(row['doc_no'])));
    }
    final pattern = RegExp(
      '^${RegExp.escape(meta.prefix)}-(\\d{4}|\\d{8})-(\\d{4,})\$',
    );
    final legacy = RegExp('^${RegExp.escape(meta.prefix)}-(\\d{4,})\$');
    for (final no in all) {
      final match = pattern.firstMatch(no);
      int? sequence;
      if (match != null && match.group(1) == period) {
        sequence = int.tryParse(match.group(2)!);
      } else {
        final old = legacy.firstMatch(no);
        if (old != null) sequence = int.tryParse(old.group(1)!);
      }
      if (sequence != null && sequence > max) max = sequence;
    }
    final remembered = await db.query(
      'meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['docno_max:$kind:$period'],
      limit: 1,
    );
    final stored = remembered.isEmpty ? 0 : _int(remembered.first['value']);
    return max > stored ? max : stored;
  }

  Future<bool> _docNoExists(
    DatabaseExecutor db,
    String kind,
    String docNo,
  ) async {
    if (kind == 'tolling_in') {
      final rows = await db.rawQuery(
        'SELECT 1 FROM documents WHERE doc_no=? UNION ALL SELECT 1 FROM tolling_orders WHERE doc_no=? LIMIT 1',
        [docNo, docNo],
      );
      return rows.isNotEmpty;
    }
    final rows = await db.query(
      'documents',
      columns: ['id'],
      where: 'doc_no = ?',
      whereArgs: [docNo],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> _rememberDocNo(
    DatabaseExecutor db,
    String kind,
    String docNo,
  ) async {
    final meta = samDocKindOf(kind);
    if (meta == null) return;
    final pattern = RegExp(
      '^${RegExp.escape(meta.prefix)}-(\\d{4}|\\d{8})-(\\d{4,})\$',
    );
    final match = pattern.firstMatch(docNo);
    if (match == null) return;
    final period = match.group(1)!;
    final sequence = int.tryParse(match.group(2)!) ?? 0;
    if (sequence <= 0) return;
    final key = 'docno_max:$kind:$period';
    final existing = await db.query(
      'meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (existing.isNotEmpty && _int(existing.first['value']) >= sequence) {
      return;
    }
    await db.rawInsert(
      'INSERT INTO meta(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value',
      [key, '$sequence'],
    );
  }

  Future<List<Map<String, Object?>>> listDocuments({
    String kind = '',
    String search = '',
    String from = '',
    String to = '',
    int? partyId,
    int limit = 300,
  }) async {
    final db = await database;
    final like = '%${search.trim()}%';
    final rows = await db.rawQuery(
      '''
      SELECT d.*, p.name AS partyName, p.type AS partyType,
             w.name AS warehouseName,
             dw.name AS destWarehouseName,
             (SELECT GROUP_CONCAT(DISTINCT iw.name)
                FROM doc_lines l JOIN warehouses iw ON iw.id = l.warehouse_id
               WHERE l.document_id = d.id) AS warehouseNames,
             (SELECT COALESCE(SUM(l.pieces),0) FROM doc_lines l WHERE l.document_id=d.id) AS totalPieces,
             (SELECT COUNT(*) FROM doc_lines l WHERE l.document_id=d.id) AS lineCount
      FROM documents d
      LEFT JOIN parties p ON p.id=d.party_id
      LEFT JOIN warehouses w ON w.id=d.warehouse_id
      LEFT JOIN warehouses dw ON dw.id=d.dest_warehouse_id
      WHERE (?='' OR d.kind=?)
        AND (?='' OR d.doc_date>=?)
        AND (?='' OR d.doc_date<=?)
        AND (? IS NULL OR d.party_id=?)
        AND (?='' OR d.doc_no LIKE ? OR IFNULL(d.external_no,'') LIKE ?
             OR IFNULL(p.name,'') LIKE ? OR IFNULL(d.invoice_value,'') LIKE ?)
      ORDER BY d.doc_date DESC, d.id DESC
      LIMIT ?
      ''',
      [
        kind,
        kind,
        from,
        from,
        to,
        to,
        partyId,
        partyId,
        search.trim(),
        like,
        like,
        like,
        like,
        limit,
      ],
    );
    return rows
        .map(
          (row) => <String, Object?>{
            ...row,
            'kindAr': samDocKindLabel(_str(row['kind'])),
          },
        )
        .toList();
  }

  Future<Map<String, Object?>?> getDocument(int id) async {
    final db = await database;
    final head = await db.rawQuery(
      '''
      SELECT d.*, p.name AS partyName, p.type AS partyType,
             w.name AS warehouseName, w.code AS warehouseCode,
             dw.name AS destWarehouseName,
             t.doc_no AS batchNo
      FROM documents d
      LEFT JOIN parties p ON p.id = d.party_id
      LEFT JOIN warehouses w ON w.id = d.warehouse_id
      LEFT JOIN warehouses dw ON dw.id = d.dest_warehouse_id
      LEFT JOIN tolling_orders t ON t.id = d.batch_id
      WHERE d.id=?
      ''',
      [id],
    );
    if (head.isEmpty) return null;
    final lines = await db.rawQuery(
      '''
      SELECT l.*, i.code AS itemCode, i.name AS itemName, i.base_unit AS baseUnit,
             i.pieces_per_carton AS perCarton, i.pieces_per_bag AS perBag,
             i.unit_label AS unitLabel, i.unit_pieces AS perUnit,
             w.name AS warehouseName, dw.name AS destWarehouseName
      FROM doc_lines l
      JOIN items i ON i.id = l.item_id
      LEFT JOIN warehouses w ON w.id = l.warehouse_id
      LEFT JOIN warehouses dw ON dw.id = l.dest_warehouse_id
      WHERE l.document_id=? ORDER BY l.id
      ''',
      [id],
    );
    final headRow = head.first;
    final total = lines.fold<int>(0, (sum, line) => sum + _int(line['pieces']));
    return {
      ...headRow,
      'kindAr': samDocKindLabel(_str(headRow['kind'])),
      'lines': lines,
      'totalPieces': total,
    };
  }

  Future<SamSaveResult> saveDocument(Map<String, Object?> payload) async {
    final db = await database;
    final kind = _str(payload['kind']);
    final meta = samDocKindOf(kind);
    if (meta == null) throw const FormatException('نوع المستند غير صالح');
    final id = _int(payload['id']);
    Map<String, Object?>? current;
    if (id > 0) {
      final rows = await db.query(
        'documents',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isNotEmpty) current = rows.first;
    }
    if (id > 0 && current == null) {
      throw const FormatException('المستند غير موجود');
    }
    var date = _str(payload['doc_date']);
    if (!_validDate(date)) {
      date = current != null ? _str(current['doc_date']) : _today();
    }
    if (!_validDate(date)) date = _today();

    final rawLines = (payload['lines'] as List?) ?? const [];
    final lines = <Map<String, Object?>>[];
    for (final raw in rawLines) {
      if (raw is! Map) continue;
      final line = Map<String, Object?>.from(raw);
      final itemId = _int(line['item_id']);
      final pieces = _int(line['pieces']);
      if (itemId <= 0 || pieces <= 0) continue;
      line['item_id'] = itemId;
      line['pieces'] = pieces;
      line['bucket'] = _str(line['bucket'], 'good') == 'defect'
          ? 'defect'
          : 'good';
      line['warehouse_id'] = _int(line['warehouse_id']) > 0
          ? _int(line['warehouse_id'])
          : null;
      lines.add(line);
    }
    if (lines.isEmpty) {
      throw const FormatException('أضف سطراً واحداً على الأقل (صنف + كمية)');
    }

    if (kind == 'transfer') {
      final src = _int(payload['warehouse_id']);
      final dst = _int(payload['dest_warehouse_id']);
      if (src <= 0 || dst <= 0) {
        throw const FormatException('اختر مخزن المصدر ومخزن الوجهة');
      }
      if (src == dst) {
        throw const FormatException('لا يمكن النقل إلى نفس المخزن');
      }
    }
    if (kind == 'sale' || kind == 'purchase') {
      if (_int(payload['party_id']) <= 0) {
        throw const FormatException('اختر العميل / المورد من القائمة');
      }
    }
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (meta.perLineWarehouse && _int(line['warehouse_id']) <= 0) {
        throw FormatException(
          'اختر مخزن السطر ${i + 1} — كل سطر يذهب إلى مخزنه',
        );
      }
      if (kind == 'adjustment' &&
          _int(line['sign']) != 1 &&
          _int(line['sign']) != -1) {
        throw FormatException(
          'حدد اتجاه السطر ${i + 1}: زيادة (1) أو عجز (-1)',
        );
      }
    }

    String docNo;
    String? externalNo;
    final given = _str(payload['doc_no']).trim();
    final givenExternal = _str(payload['external_no']).trim();
    if (id > 0) {
      docNo = _str(current!['doc_no']);
      externalNo = payload.containsKey('external_no')
          ? (givenExternal.isEmpty ? null : givenExternal)
          : (current['external_no'] as String?);
    } else {
      final internalMatch = RegExp(
        '^${RegExp.escape(meta.prefix)}-(\\d{4}|\\d{8})-\\d{4,}\$',
      ).hasMatch(given);
      if (given.isNotEmpty &&
          internalMatch &&
          !await _docNoExists(db, kind, given)) {
        docNo = given;
      } else {
        docNo = await nextDocNo(kind, date);
      }
      externalNo = givenExternal.isNotEmpty
          ? givenExternal
          : (given.isNotEmpty && !internalMatch ? given : null);
    }

    var batchId = _int(payload['batch_id']) > 0
        ? _int(payload['batch_id'])
        : null;
    if (batchId != null) {
      final batch = await db.query(
        'tolling_orders',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [batchId],
        limit: 1,
      );
      if (batch.isEmpty) throw const FormatException('دفعة العميل غير موجودة');
      batchId = _int(batch.first['id']);
    }

    final result = await db.transaction((txn) async {
      var effectiveBatch = batchId;
      if (kind == 'tolling_in' && effectiveBatch == null) {
        final first = lines.first;
        final info = await txn.insert('tolling_orders', {
          'doc_no': docNo,
          'doc_date': date,
          'party_id': _int(payload['party_id']) > 0
              ? _int(payload['party_id'])
              : null,
          'raw_item_id': _int(first['item_id']),
          'warehouse_id': _int(first['warehouse_id']) > 0
              ? _int(first['warehouse_id'])
              : null,
          'pieces_in': _int(first['pieces']),
          'bags_in': _int(first['bags']),
          'note': _str(payload['notes']).trim(),
        });
        effectiveBatch = info;
      }

      if (id > 0) {
        await txn.delete(
          'stock_moves',
          where: 'doc_id = ? AND doc_type = ?',
          whereArgs: [id, kind],
        );
        await txn.delete(
          'scrap_movements',
          where: "doc_id = ? AND doc_type = 'prod_receipt'",
          whereArgs: [id],
        );
        await txn.delete(
          'doc_lines',
          where: 'document_id = ?',
          whereArgs: [id],
        );
      }

      final invoiceValue = _str(payload['invoice_value']).trim();
      final blowingFee = _str(payload['blowing_fee']).trim();
      final notes = _str(payload['notes']).trim();
      int docId;
      if (id > 0) {
        await txn.update(
          'documents',
          {
            'kind': kind,
            'doc_no': docNo,
            'external_no': externalNo,
            'doc_date': date,
            'party_id': _int(payload['party_id']) > 0
                ? _int(payload['party_id'])
                : null,
            'warehouse_id': _int(payload['warehouse_id']) > 0
                ? _int(payload['warehouse_id'])
                : null,
            'dest_warehouse_id': _int(payload['dest_warehouse_id']) > 0
                ? _int(payload['dest_warehouse_id'])
                : null,
            'invoice_value': invoiceValue.isEmpty ? null : invoiceValue,
            'blowing_fee': blowingFee.isEmpty ? null : blowingFee,
            'batch_id': effectiveBatch,
            'notes': notes.isEmpty ? null : notes,
            'updated_at': _now(),
          },
          where: 'id = ?',
          whereArgs: [id],
        );
        docId = id;
      } else {
        docId = await txn.insert('documents', {
          'kind': kind,
          'doc_no': docNo,
          'external_no': externalNo,
          'doc_date': date,
          'party_id': _int(payload['party_id']) > 0
              ? _int(payload['party_id'])
              : null,
          'warehouse_id': _int(payload['warehouse_id']) > 0
              ? _int(payload['warehouse_id'])
              : null,
          'dest_warehouse_id': _int(payload['dest_warehouse_id']) > 0
              ? _int(payload['dest_warehouse_id'])
              : null,
          'invoice_value': invoiceValue.isEmpty ? null : invoiceValue,
          'blowing_fee': blowingFee.isEmpty ? null : blowingFee,
          'batch_id': effectiveBatch,
          'notes': notes.isEmpty ? null : notes,
        });
      }
      await _rememberDocNo(txn, kind, docNo);

      Map<String, Object?>? batch;
      if (effectiveBatch != null) {
        final batchRows = await txn.query(
          'tolling_orders',
          where: 'id = ?',
          whereArgs: [effectiveBatch],
          limit: 1,
        );
        if (batchRows.isNotEmpty) batch = batchRows.first;
      }
      final moveParty = batch != null
          ? _int(batch['party_id'])
          : (_int(payload['party_id']) > 0 ? _int(payload['party_id']) : null);
      final moveCustomer = batch != null ? 1 : 0;

      for (final line in lines) {
        final itemId = _int(line['item_id']);
        final bucket = _str(line['bucket'], 'good');
        final pieces = _int(line['pieces']);
        final cartons = _int(line['cartons']);
        final bags = _int(line['bags']);
        final cartonsPart = _int(line['cartons_part']);
        final bagsPart = _int(line['bags_part']);
        final unitCount = _int(line['unit_count']);
        final unitPart = _int(line['unit_part']);
        final lineNote = _str(line['note']).trim();

        if (kind == 'transfer') {
          final src = _int(line['warehouse_id']) > 0
              ? _int(line['warehouse_id'])
              : _int(payload['warehouse_id']);
          final dst = _int(line['dest_warehouse_id']) > 0
              ? _int(line['dest_warehouse_id'])
              : _int(payload['dest_warehouse_id']);
          await txn.insert('doc_lines', {
            'document_id': docId,
            'item_id': itemId,
            'warehouse_id': src,
            'dest_warehouse_id': dst,
            'bucket': bucket,
            'pieces': pieces,
            'cartons': cartons,
            'bags': bags,
            'cartons_part': cartonsPart,
            'bags_part': bagsPart,
            'unit_count': unitCount,
            'unit_part': unitPart,
            'note': lineNote.isEmpty ? null : lineNote,
            'sign': -1,
          });
          for (final entry in [
            {
              'wh': src,
              'delta': -pieces,
              'note': lineNote.isEmpty ? 'نقل صادر' : lineNote,
            },
            {
              'wh': dst,
              'delta': pieces,
              'note': lineNote.isEmpty ? 'نقل وارد' : lineNote,
            },
          ]) {
            await txn.insert('stock_moves', {
              'item_id': itemId,
              'warehouse_id': entry['wh'],
              'bucket': bucket,
              'piece_delta': entry['delta'],
              'carton_qty': cartons,
              'bag_qty': bags,
              'doc_type': kind,
              'doc_id': docId,
              'doc_no': docNo,
              'party_id': moveParty,
              'is_customer': moveCustomer,
              'note': entry['note'],
              'move_date': date,
            });
          }
          continue;
        }

        final warehouseId = _int(line['warehouse_id']) > 0
            ? _int(line['warehouse_id'])
            : _int(payload['warehouse_id']);
        final sign = kind == 'adjustment' ? _int(line['sign']) : meta.sign;
        await txn.insert('doc_lines', {
          'document_id': docId,
          'item_id': itemId,
          'warehouse_id': warehouseId,
          'dest_warehouse_id': null,
          'bucket': bucket,
          'pieces': pieces,
          'cartons': cartons,
          'bags': bags,
          'cartons_part': cartonsPart,
          'bags_part': bagsPart,
          'unit_count': unitCount,
          'unit_part': unitPart,
          'note': lineNote.isEmpty ? null : lineNote,
          'sign': sign,
        });
        await txn.insert('stock_moves', {
          'item_id': itemId,
          'warehouse_id': warehouseId,
          'bucket': bucket,
          'piece_delta': sign * pieces,
          'carton_qty': cartons,
          'bag_qty': bags,
          'doc_type': kind,
          'doc_id': docId,
          'doc_no': docNo,
          'party_id': moveParty,
          'is_customer': moveCustomer,
          'note': lineNote.isEmpty ? null : lineNote,
          'move_date': date,
        });
      }

      if (kind == 'tolling_in' && effectiveBatch != null) {
        final first = lines.first;
        await txn.update(
          'tolling_orders',
          {
            'doc_no': docNo,
            'doc_date': date,
            'party_id': _int(payload['party_id']) > 0
                ? _int(payload['party_id'])
                : null,
            'raw_item_id': _int(first['item_id']),
            'warehouse_id': _int(first['warehouse_id']) > 0
                ? _int(first['warehouse_id'])
                : null,
            'pieces_in': _int(first['pieces']),
            'bags_in': _int(first['bags']),
            'note': notes.isEmpty ? null : notes,
            'updated_at': _now(),
          },
          where: 'id = ?',
          whereArgs: [effectiveBatch],
        );
      }

      if (kind == 'prod_receipt' && effectiveBatch != null && batch != null) {
        for (final line in lines) {
          if (_str(line['bucket'], 'good') != 'defect') continue;
          final pieces = _int(line['pieces']);
          if (pieces <= 0) continue;
          await txn.insert('scrap_movements', {
            'source': 'tolling',
            'is_customer': 1,
            'party_id': _int(batch['party_id']),
            'item_id': _int(line['item_id']),
            'warehouse_id': _int(line['warehouse_id']) > 0
                ? _int(line['warehouse_id'])
                : _int(payload['warehouse_id']),
            'pieces': pieces,
            'bucket': 'defect',
            'doc_type': 'prod_receipt',
            'doc_id': docId,
            'doc_no': docNo,
            'note': _str(line['note']).trim().isEmpty
                ? 'تالف نفخ للغير'
                : _str(line['note']).trim(),
          });
        }
      }

      final warnings = <String>[];
      final seen = <String>{};
      for (final line in lines) {
        final warehouseId = _int(line['warehouse_id']) > 0
            ? _int(line['warehouse_id'])
            : _int(payload['warehouse_id']);
        if (warehouseId <= 0) continue;
        final key = '${line['item_id']}:$warehouseId:${line['bucket']}';
        if (!seen.add(key)) continue;
        final balanceRows = await txn.rawQuery(
          'SELECT COALESCE(SUM(piece_delta),0) AS bal FROM stock_moves WHERE item_id=? AND warehouse_id=? AND bucket=?',
          [_int(line['item_id']), warehouseId, _str(line['bucket'], 'good')],
        );
        final bal = _int(balanceRows.first['bal']);
        if (bal < 0) {
          final item = await txn.query(
            'items',
            columns: ['name', 'base_unit'],
            where: 'id = ?',
            whereArgs: [_int(line['item_id'])],
            limit: 1,
          );
          final wh = await txn.query(
            'warehouses',
            columns: ['name'],
            where: 'id = ?',
            whereArgs: [warehouseId],
            limit: 1,
          );
          warnings.add(
            'رصيد «${item.isEmpty ? '' : _str(item.first['name'])}» في '
            '${wh.isEmpty ? '' : _str(wh.first['name'])} أصبح $bal '
            '${item.isEmpty ? '' : _str(item.first['base_unit'])}.',
          );
        }
      }
      return (id: docId, warnings: warnings);
    });

    return SamSaveResult(id: result.id, warnings: result.warnings);
  }

  Future<void> deleteDocument(int id) async {
    final db = await database;
    final doc = await getDocument(id);
    if (doc == null) throw const FormatException('المستند غير موجود');
    final kind = _str(doc['kind']);
    final batchId = _int(doc['batch_id']);
    await db.transaction((txn) async {
      await txn.delete(
        'stock_moves',
        where: 'doc_id = ? AND doc_type = ?',
        whereArgs: [id, kind],
      );
      await txn.delete(
        'scrap_movements',
        where: "doc_id = ? AND doc_type = 'prod_receipt'",
        whereArgs: [id],
      );
      await txn.delete('doc_lines', where: 'document_id = ?', whereArgs: [id]);
      await txn.delete('documents', where: 'id = ?', whereArgs: [id]);
      if (kind == 'tolling_in' && batchId > 0) {
        final used = await txn.query(
          'documents',
          columns: ['id'],
          where: 'batch_id = ? AND id <> ?',
          whereArgs: [batchId, id],
          limit: 1,
        );
        if (used.isEmpty) {
          await txn.delete(
            'scrap_movements',
            where: "doc_id = ? AND doc_type = 'prod_receipt'",
            whereArgs: [batchId],
          );
          await txn.delete(
            'tolling_lines',
            where: 'order_id = ?',
            whereArgs: [batchId],
          );
          await txn.delete(
            'tolling_orders',
            where: 'id = ?',
            whereArgs: [batchId],
          );
        }
      }
    });
  }

  // ================= النفخ للغير =================

  Future<List<Map<String, Object?>>> listTolling({int limit = 200}) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT t.*, p.name AS partyName, p.phone AS partyPhone,
             raw.code AS rawCode, raw.name AS rawName, raw.base_unit AS rawUnit,
             w.name AS warehouseName,
             COALESCE((SELECT SUM(-m.piece_delta) FROM stock_moves m
                JOIN documents d ON d.id=m.doc_id
                WHERE d.batch_id=t.id AND d.kind='prod_issue'),0) AS issued,
             COALESCE((SELECT SUM(CASE WHEN m.bucket='good' THEN m.piece_delta ELSE 0 END)
                FROM stock_moves m JOIN documents d ON d.id=m.doc_id
                WHERE d.batch_id=t.id AND d.kind='prod_receipt'),0) AS producedGood,
             COALESCE((SELECT SUM(CASE WHEN m.bucket='defect' THEN m.piece_delta ELSE 0 END)
                FROM stock_moves m JOIN documents d ON d.id=m.doc_id
                WHERE d.batch_id=t.id AND d.kind='prod_receipt'),0) AS producedDefect,
             COALESCE((SELECT SUM(-m.piece_delta) FROM stock_moves m
                JOIN documents d ON d.id=m.doc_id
                WHERE d.batch_id=t.id AND d.kind='sale'),0) AS delivered
      FROM tolling_orders t
      JOIN parties p ON p.id=t.party_id
      JOIN items raw ON raw.id=t.raw_item_id
      LEFT JOIN warehouses w ON w.id=t.warehouse_id
      ORDER BY t.id DESC LIMIT ?
      ''',
      [limit],
    );
    return rows.map((row) {
      final piecesIn = _int(row['pieces_in']);
      final issued = _int(row['issued']);
      final producedGood = _int(row['producedGood']);
      final delivered = _int(row['delivered']);
      final remaining = piecesIn - issued;
      final toDeliver = producedGood - delivered;
      final status = delivered > 0 && delivered >= producedGood
          ? 'delivered'
          : (producedGood > 0
                ? 'ready'
                : (issued > 0 ? 'in-production' : 'received'));
      return <String, Object?>{
        ...row,
        'remaining': remaining,
        'toDeliver': toDeliver,
        'status': status,
      };
    }).toList();
  }

  Future<int> saveTolling({
    int? id,
    required int partyId,
    required int rawItemId,
    required int warehouseId,
    required int piecesIn,
    int bagsIn = 0,
    String date = '',
    String note = '',
  }) async {
    final db = await database;
    if (partyId <= 0) throw const FormatException('اختر العميل (صاحب الخامة)');
    if (rawItemId <= 0) throw const FormatException('اختر صنف المادة الخام');
    if (warehouseId <= 0) throw const FormatException('اختر المخزن');
    if (piecesIn <= 0) {
      throw const FormatException('عدد الحبات يجب أن يكون أكبر من صفر');
    }
    var docDate = date;
    if (id != null && id > 0 && !_validDate(docDate)) {
      final current = await db.query(
        'tolling_orders',
        columns: ['doc_date'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (current.isNotEmpty) docDate = _str(current.first['doc_date']);
    }
    if (!_validDate(docDate)) docDate = _today();

    if (id != null && id > 0) {
      final existing = await db.query(
        'tolling_orders',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (existing.isEmpty) {
        throw const FormatException('دفعة النفخ غير موجودة');
      }
      final docNo = _str(existing.first['doc_no']);
      await db.transaction((txn) async {
        await txn.update(
          'tolling_orders',
          {
            'doc_no': docNo,
            'doc_date': docDate,
            'party_id': partyId,
            'raw_item_id': rawItemId,
            'warehouse_id': warehouseId,
            'pieces_in': piecesIn,
            'bags_in': bagsIn,
            'note': note.trim(),
            'updated_at': _now(),
          },
          where: 'id = ?',
          whereArgs: [id],
        );
        await txn.delete(
          'stock_moves',
          where: "doc_id = ? AND doc_type = 'tolling_in'",
          whereArgs: [id],
        );
        await txn.insert('stock_moves', {
          'item_id': rawItemId,
          'warehouse_id': warehouseId,
          'bucket': 'good',
          'piece_delta': piecesIn,
          'carton_qty': 0,
          'bag_qty': bagsIn,
          'doc_type': 'tolling_in',
          'doc_id': id,
          'doc_no': docNo,
          'party_id': partyId,
          'is_customer': 1,
          'note': note.trim().isEmpty ? 'استلام خامة العميل' : note.trim(),
          'move_date': docDate,
        });
      });
      return id;
    }

    // نفس ترقيم سطح المكتب لدفعات النفخ: TOL-0001
    var n =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM tolling_orders'),
        ) ??
        0;
    var docNo = 'TOL-${(n + 1).toString().padLeft(4, '0')}';
    while ((await db.query(
      'tolling_orders',
      columns: ['id'],
      where: 'doc_no = ?',
      whereArgs: [docNo],
      limit: 1,
    )).isNotEmpty) {
      n += 1;
      docNo = 'TOL-${(n + 1).toString().padLeft(4, '0')}';
    }
    return db.transaction((txn) async {
      final orderId = await txn.insert('tolling_orders', {
        'doc_no': docNo,
        'doc_date': docDate,
        'party_id': partyId,
        'raw_item_id': rawItemId,
        'warehouse_id': warehouseId,
        'pieces_in': piecesIn,
        'bags_in': bagsIn,
        'note': note.trim(),
      });
      await txn.insert('stock_moves', {
        'item_id': rawItemId,
        'warehouse_id': warehouseId,
        'bucket': 'good',
        'piece_delta': piecesIn,
        'carton_qty': 0,
        'bag_qty': bagsIn,
        'doc_type': 'tolling_in',
        'doc_id': orderId,
        'doc_no': docNo,
        'party_id': partyId,
        'is_customer': 1,
        'note': note.trim().isEmpty ? 'استلام خامة العميل' : note.trim(),
        'move_date': docDate,
      });
      return orderId;
    });
  }

  Future<void> deleteTolling(int id) async {
    final db = await database;
    final used = await db.query(
      'documents',
      columns: ['kind', 'doc_no'],
      where: 'batch_id = ?',
      whereArgs: [id],
      orderBy: 'id',
    );
    if (used.isNotEmpty) {
      final names = used.map((row) => _str(row['doc_no'])).join('، ');
      throw FormatException(
        'هذه الدفعة مستخدمة في ${used.length} مستند ($names) — احذف المستندات أولاً ثم احذف الدفعة.',
      );
    }
    await db.transaction((txn) async {
      await txn.delete(
        'stock_moves',
        where: "doc_type='tolling_in' AND doc_id=?",
        whereArgs: [id],
      );
      await txn.delete('tolling_lines', where: 'order_id = ?', whereArgs: [id]);
      await txn.delete('tolling_orders', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<List<Map<String, Object?>>> listScrap({int limit = 300}) async {
    final db = await database;
    return db.rawQuery(
      '''
      SELECT s.*, i.code AS itemCode, i.name AS itemName, i.base_unit AS baseUnit,
             p.name AS partyName, w.name AS warehouseName
      FROM scrap_movements s
      LEFT JOIN items i ON i.id=s.item_id
      LEFT JOIN parties p ON p.id=s.party_id
      LEFT JOIN warehouses w ON w.id=s.warehouse_id
      ORDER BY s.id DESC LIMIT ?
      ''',
      [limit],
    );
  }

  // ================= أرشيف الإنتاج =================

  Future<List<Map<String, Object?>>> listArchive({int limit = 300}) async {
    final db = await database;
    return db.rawQuery(
      '''
      SELECT a.*, raw.code AS rawCode, raw.name AS rawName,
             pr.code AS productCode, pr.name AS productName,
             a.good + a.defect AS processed
      FROM prod_archive a
      LEFT JOIN items raw ON raw.id=a.raw_item_id
      LEFT JOIN items pr ON pr.id=a.product_item_id
      ORDER BY a.id DESC LIMIT ?
      ''',
      [limit],
    );
  }

  Future<int> saveArchive(Map<String, Object?> payload) async {
    final db = await database;
    final id = _int(payload['id']);
    var date = _str(payload['doc_date']);
    if (!_validDate(date)) date = _today();
    final row = {
      'doc_no': _str(payload['doc_no']).trim().isEmpty
          ? 'ARC-${DateTime.now().millisecondsSinceEpoch}'
          : _str(payload['doc_no']).trim(),
      'doc_date': date,
      'shift': _str(payload['shift']).trim().isEmpty
          ? null
          : _str(payload['shift']).trim(),
      'machine': _str(payload['machine']).trim().isEmpty
          ? null
          : _str(payload['machine']).trim(),
      'raw_item_id': _int(payload['raw_item_id']) > 0
          ? _int(payload['raw_item_id'])
          : null,
      'product_item_id': _int(payload['product_item_id']) > 0
          ? _int(payload['product_item_id'])
          : null,
      'cartons': _int(payload['cartons']),
      'bags': _int(payload['bags']),
      'good': _int(payload['good']),
      'defect': _int(payload['defect']),
      'pieces': _int(payload['pieces']),
      'note': _str(payload['note']).trim(),
      'updated_at': _now(),
    };
    if (id > 0) {
      await db.update('prod_archive', row, where: 'id = ?', whereArgs: [id]);
      return id;
    }
    return db.insert('prod_archive', row);
  }

  Future<void> deleteArchive(int id) async {
    final db = await database;
    await db.delete('prod_archive', where: 'id = ?', whereArgs: [id]);
  }

  // ================= المستخدمون والصلاحيات =================

  Future<int> userCount() async {
    final db = await database;
    return Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM users'),
        ) ??
        0;
  }

  Future<SamUser?> authenticate(String username, String password) async {
    final db = await database;
    final clean = username.trim().toLowerCase();
    final rows = await db.query(
      'users',
      where: 'username = ?',
      whereArgs: [clean],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw const FormatException('اسم المستخدم غير موجود');
    }
    final row = rows.first;
    if (_int(row['is_active'], 1) != 1) {
      throw const FormatException('هذا المستخدم موقوف — راجع المدير');
    }
    if (!SamAuth.verify(
      password,
      _str(row['salt']),
      _str(row['password_hash']),
    )) {
      throw const FormatException('كلمة المرور غير صحيحة');
    }
    await db.update(
      'users',
      {'last_login': _now()},
      where: 'id = ?',
      whereArgs: [row['id']],
    );
    final updated = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [row['id']],
      limit: 1,
    );
    return SamUser.fromMap(updated.first);
  }

  Future<List<SamUser>> listUsers() async {
    final db = await database;
    final rows = await db.rawQuery(
      "SELECT * FROM users ORDER BY (role='admin') DESC, username",
    );
    return rows.map(SamUser.fromMap).toList();
  }

  Future<SamUser?> getUser(int id) async {
    final db = await database;
    final rows = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : SamUser.fromMap(rows.first);
  }

  Future<SamUser> saveUser({
    int? id,
    required String username,
    String fullName = '',
    String role = 'user',
    bool isActive = true,
    List<String>? screens,
    Map<String, bool>? perms,
    String? password,
  }) async {
    final db = await database;
    final clean = username.trim().toLowerCase();
    if (clean.isEmpty) throw const FormatException('اسم المستخدم مطلوب');
    final clashRows = await db.query(
      'users',
      columns: ['id'],
      where: 'username = ?',
      whereArgs: [clean],
      limit: 1,
    );
    if (clashRows.isNotEmpty && _int(clashRows.first['id']) != id) {
      throw const FormatException('اسم المستخدم مستخدم بالفعل');
    }
    final safeRole = role == 'admin' ? 'admin' : 'user';
    final safeScreens = safeRole == 'admin'
        ? List<String>.from(samAllScreens)
        : (screens ?? const <String>[]);
    final safePerms = safeRole == 'admin'
        ? {'view': true, 'add': true, 'edit': true, 'delete': true}
        : (perms ?? const <String, bool>{});
    if (id != null && id > 0) {
      final existing = await db.query(
        'users',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (existing.isEmpty) throw const FormatException('المستخدم غير موجود');
      Map<String, Object?> values = {
        'username': clean,
        'full_name': fullName.trim(),
        'role': safeRole,
        'is_active': isActive ? 1 : 0,
        'screens': jsonEncode(safeScreens),
        'perms': jsonEncode(safePerms),
      };
      if (password != null && password.isNotEmpty) {
        final creds = SamAuth.credentials(password);
        values['salt'] = creds.salt;
        values['password_hash'] = creds.hash;
      }
      await db.update('users', values, where: 'id = ?', whereArgs: [id]);
      return (await getUser(id))!;
    }
    if (password == null || password.length < 6) {
      throw const FormatException('كلمة المرور مطلوبة (6 أحرف على الأقل)');
    }
    final creds = SamAuth.credentials(password);
    final newId = await db.insert('users', {
      'username': clean,
      'full_name': fullName.trim(),
      'salt': creds.salt,
      'password_hash': creds.hash,
      'role': safeRole,
      'is_active': isActive ? 1 : 0,
      'screens': jsonEncode(safeScreens),
      'perms': jsonEncode(safePerms),
    });
    return (await getUser(newId))!;
  }

  Future<void> deleteUser(int id) async {
    final db = await database;
    final user = await getUser(id);
    if (user == null) throw const FormatException('المستخدم غير موجود');
    final admins =
        Sqflite.firstIntValue(
          await db.rawQuery(
            "SELECT COUNT(*) FROM users WHERE role='admin' AND is_active=1",
          ),
        ) ??
        0;
    if (user.role == 'admin' && admins <= 1) {
      throw const FormatException('لا يمكن حذف آخر مدير نشط في النظام');
    }
    await db.delete('users', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> changePassword({
    required int userId,
    required String oldPassword,
    required String newPassword,
  }) async {
    final db = await database;
    final rows = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (rows.isEmpty) throw const FormatException('المستخدم غير موجود');
    if (!SamAuth.verify(
      oldPassword,
      _str(rows.first['salt']),
      _str(rows.first['password_hash']),
    )) {
      throw const FormatException('كلمة المرور الحالية غير صحيحة');
    }
    final creds = SamAuth.credentials(newPassword);
    await db.update(
      'users',
      {'salt': creds.salt, 'password_hash': creds.hash},
      where: 'id = ?',
      whereArgs: [userId],
    );
  }

  // ================= الإعدادات والسنوات المالية =================

  Future<String> getSetting(String key, [String fallback = '']) async {
    final db = await database;
    final rows = await db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? fallback : _str(rows.first['value']);
  }

  Future<void> setSetting(String key, String value) async {
    final db = await database;
    await db.rawInsert(
      'INSERT INTO settings(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value',
      [key, value],
    );
  }

  Future<Map<String, String>> getAllSettings() async {
    final db = await database;
    final rows = await db.query('settings');
    return {for (final row in rows) _str(row['key']): _str(row['value'])};
  }

  Future<List<Map<String, Object?>>> getFiscalYears() async {
    final db = await database;
    return db.rawQuery('''
      SELECT y.*, r.created_at AS rolled_at,
             r.item_count AS rolloverItems,
             r.party_count AS rolloverParties,
             r.total_pieces AS rolloverPieces
      FROM fiscal_years y
      LEFT JOIN fiscal_rollovers r ON r.year_id = y.id
      ORDER BY y.start_date DESC, y.id DESC
    ''');
  }

  /// لقطة الأرصدة الافتتاحية قبل تاريخ بداية معين (مطابق لـ openingSnapshot في سطح المكتب).
  Future<List<Map<String, Object?>>> fiscalOpeningSnapshot(
    String startDate,
  ) async {
    if (!_validDate(startDate)) {
      throw const FormatException('تاريخ بداية غير صالح');
    }
    final db = await database;
    return db.rawQuery(
      '''
      SELECT m.item_id AS itemId, i.code AS itemCode, i.name AS itemName, i.base_unit AS unit,
             m.warehouse_id AS warehouseId, w.name AS warehouseName,
             m.bucket, m.is_customer AS isCustomer,
             CASE WHEN m.is_customer=1 THEN m.party_id END AS partyId,
             COALESCE(CASE WHEN m.is_customer=1 THEN p.name END,'') AS partyName,
             SUM(m.piece_delta) AS pieces
      FROM stock_moves m
      JOIN items i ON i.id=m.item_id
      JOIN warehouses w ON w.id=m.warehouse_id
      LEFT JOIN parties p ON p.id=m.party_id
      WHERE m.move_date < ?
      GROUP BY m.item_id,i.code,i.name,i.base_unit,m.warehouse_id,w.name,m.bucket,m.is_customer,
               CASE WHEN m.is_customer=1 THEN m.party_id END,
               CASE WHEN m.is_customer=1 THEN p.name END
      HAVING SUM(m.piece_delta)<>0
      ORDER BY i.name,w.name,m.is_customer DESC,p.name,m.bucket
    ''',
      [startDate],
    );
  }

  /// تفاصيل الترحيل المسجل لسنة مالية معينة.
  Future<Map<String, Object?>?> fiscalRolloverInfo(int yearId) async {
    final db = await database;
    final rows = await db.query(
      'fiscal_rollovers',
      where: 'year_id = ?',
      whereArgs: [yearId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = Map<String, Object?>.from(rows.first);
    List<Map<String, Object?>> opening = [];
    try {
      final decoded = jsonDecode(_str(row['opening_json'], '[]'));
      if (decoded is List) {
        opening = decoded
            .whereType<Map>()
            .map((e) => Map<String, Object?>.from(e))
            .toList();
      }
    } catch (_) {}
    return {
      'yearId': row['year_id'],
      'sourceYearId': row['source_year_id'],
      'yearName': row['year_name'],
      'startDate': row['start_date'],
      'itemCount': row['item_count'],
      'partyCount': row['party_count'],
      'totalPieces': row['total_pieces'],
      'createdAt': row['created_at'],
      'opening': opening,
    };
  }

  /// ترحيل وفتح سنة مالية جديدة (بدون تعديل المخزون الفعلي + نسخة احتياطية قبل التنفيذ).
  Future<Map<String, Object?>> fiscalYearRollover({
    required String name,
    required String startDate,
    required String endDate,
    int? sourceYearId,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 60) {
      throw const FormatException('اسم السنة المالية مطلوب وبحد أقصى 60 حرفاً');
    }
    if (!_validDate(startDate) ||
        !_validDate(endDate) ||
        startDate.compareTo(endDate) > 0) {
      throw const FormatException('تحقق من تاريخ بداية السنة ونهايتها');
    }
    final db = await database;
    final overlap = await db.rawQuery(
      'SELECT name FROM fiscal_years WHERE start_date <= ? AND end_date >= ? LIMIT 1',
      [endDate, startDate],
    );
    if (overlap.isNotEmpty) {
      throw FormatException(
        'الفترة تتداخل مع السنة المالية «${overlap.first['name']}»',
      );
    }

    final sourceRows = sourceYearId != null
        ? await db.query(
            'fiscal_years',
            where: 'id = ?',
            whereArgs: [sourceYearId],
            limit: 1,
          )
        : await db.query('fiscal_years', where: 'is_active = 1', limit: 1);
    final source = sourceRows.isEmpty ? null : sourceRows.first;

    final opening = await fiscalOpeningSnapshot(startDate);

    // نسخة احتياطية محققة قبل الترحيل إذا كانت القاعدة على القرص.
    String? backupPath;
    if (_dbPath != null && _dbPath != inMemoryDatabasePath) {
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(RegExp(r'[:.]'), '-')
          .substring(0, 19);
      final file = File(_dbPath!);
      if (await file.exists()) {
        final target = '${file.parent.path}/sam-before-rollover-$stamp.db';
        await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
        final copied = await file.copy(target);
        if (await copied.length() <= 0) {
          throw const FormatException(
            'تعذر أخذ نسخة احتياطية صالحة قبل الترحيل — لم يُنفذ أي تغيير',
          );
        }
        backupPath = copied.path;
      }
    }

    final itemIds = <int>{};
    final partyIds = <int>{};
    double totalPieces = 0;
    for (final row in opening) {
      itemIds.add(_int(row['itemId']));
      if (_int(row['isCustomer']) == 1 && _int(row['partyId']) > 0) {
        partyIds.add(_int(row['partyId']));
      }
      totalPieces += _double(row['pieces']);
    }

    final yearId = await db.transaction((txn) async {
      final id = await txn.insert('fiscal_years', {
        'name': trimmed,
        'start_date': startDate,
        'end_date': endDate,
        'is_active': 0,
        'updated_at': _now(),
      });
      await txn.update('fiscal_years', {
        'is_active': 0,
      }, where: 'is_active = 1');
      await txn.update(
        'fiscal_years',
        {'is_active': 1},
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.insert('fiscal_rollovers', {
        'year_id': id,
        'source_year_id': source == null ? null : _int(source['id']),
        'year_name': trimmed,
        'start_date': startDate,
        'item_count': itemIds.length,
        'party_count': partyIds.length,
        'total_pieces': totalPieces,
        'opening_json': jsonEncode(opening),
      });
      await txn.insert('settings', {
        'key': 'fiscal.view_year_id',
        'value': '$id',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return id;
    });

    return {
      'yearId': yearId,
      'name': trimmed,
      'startDate': startDate,
      'endDate': endDate,
      'itemCount': itemIds.length,
      'partyCount': partyIds.length,
      'rowCount': opening.length,
      'totalPieces': totalPieces,
      'sourceYear': source?['name'],
      'backupPath': backupPath,
    };
  }

  Future<int> saveFiscalYear({
    int? id,
    required String name,
    required String startDate,
    required String endDate,
    bool activate = false,
  }) async {
    if (!_validDate(startDate) || !_validDate(endDate)) {
      throw const FormatException('تاريخ البداية والنهاية مطلوبان');
    }
    if (startDate.compareTo(endDate) > 0) {
      throw const FormatException('بداية السنة يجب أن تسبق نهايتها');
    }
    final db = await database;
    final values = {
      'name': name.trim(),
      'start_date': startDate,
      'end_date': endDate,
      'is_active': activate ? 1 : 0,
      'updated_at': _now(),
    };
    if (values['name'] == '') {
      throw const FormatException('اسم السنة المالية مطلوب');
    }
    if (activate) {
      await db.update('fiscal_years', {'is_active': 0});
    }
    if (id != null && id > 0) {
      await db.update('fiscal_years', values, where: 'id = ?', whereArgs: [id]);
      return id;
    }
    return db.insert('fiscal_years', values);
  }

  Future<void> activateFiscalYear(int id) async {
    final db = await database;
    await db.update('fiscal_years', {'is_active': 0});
    await db.update(
      'fiscal_years',
      {'is_active': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> getPrintTemplates() async {
    final db = await database;
    return db.query('print_templates', orderBy: 'name COLLATE NOCASE');
  }

  Future<int> savePrintTemplate({
    int? id,
    required String name,
    required String title,
    String subtitle = '',
    required List<String> columns,
    int rowCount = 8,
    bool landscape = false,
  }) async {
    final db = await database;
    if (name.trim().isEmpty) throw const FormatException('اسم القالب مطلوب');
    if (title.trim().isEmpty) {
      throw const FormatException('عنوان النموذج مطلوب');
    }
    if (columns.isEmpty) {
      throw const FormatException('أضف عموداً واحداً على الأقل');
    }
    final values = {
      'name': name.trim(),
      'title': title.trim(),
      'subtitle': subtitle.trim(),
      'columns_json': jsonEncode(columns),
      'row_count': rowCount,
      'landscape': landscape ? 1 : 0,
      'updated_at': _now(),
    };
    if (id != null && id > 0) {
      await db.update(
        'print_templates',
        values,
        where: 'id = ?',
        whereArgs: [id],
      );
      return id;
    }
    return db.insert('print_templates', values);
  }

  Future<void> deletePrintTemplate(int id) async {
    final db = await database;
    await db.delete('print_templates', where: 'id = ?', whereArgs: [id]);
  }

  // ================= لوحة التحكم =================

  Future<Map<String, Object?>> dashboardStats() async {
    final db = await database;
    Future<int> count(String sql) async =>
        Sqflite.firstIntValue(await db.rawQuery(sql)) ?? 0;
    final good = await db.rawQuery(
      "SELECT COALESCE(SUM(piece_delta),0) AS n FROM stock_moves WHERE bucket='good' AND is_customer=0",
    );
    final defect = await db.rawQuery(
      "SELECT COALESCE(SUM(piece_delta),0) AS n FROM stock_moves WHERE bucket='defect' AND is_customer=0",
    );
    final customer = await db.rawQuery(
      "SELECT COALESCE(SUM(piece_delta),0) AS n FROM stock_moves WHERE is_customer=1",
    );
    final low = await db.rawQuery('''
      SELECT i.id, i.code, i.name, i.base_unit, i.min_good_alert,
             COALESCE(SUM(CASE WHEN m.bucket='good' THEN m.piece_delta ELSE 0 END),0) AS balance
      FROM items i LEFT JOIN stock_moves m ON m.item_id=i.id AND m.is_customer=0
      GROUP BY i.id HAVING balance <= 0 OR (i.min_good_alert > 0 AND balance <= i.min_good_alert)
      ORDER BY balance LIMIT 20
    ''');
    final recent = await db.rawQuery('''
      SELECT d.id, d.kind, d.doc_no, d.doc_date, d.invoice_value,
             p.name AS partyName,
             (SELECT COALESCE(SUM(l.pieces),0) FROM doc_lines l WHERE l.document_id=d.id) AS pieces
      FROM documents d LEFT JOIN parties p ON p.id=d.party_id
      ORDER BY d.id DESC LIMIT 8
    ''');
    return {
      'items': await count('SELECT COUNT(*) FROM items'),
      'warehouses': await count('SELECT COUNT(*) FROM warehouses'),
      'parties': await count('SELECT COUNT(*) FROM parties'),
      'documents': await count('SELECT COUNT(*) FROM documents'),
      'tolling': await count('SELECT COUNT(*) FROM tolling_orders'),
      'good': (good.first['n'] as num?)?.toInt() ?? 0,
      'defect': (defect.first['n'] as num?)?.toInt() ?? 0,
      'customer': (customer.first['n'] as num?)?.toInt() ?? 0,
      'lowStock': low,
      'recentDocuments': recent,
    };
  }

  // ================= التقارير =================

  ReportFilters _normalizeFilters(ReportFilters filters) {
    final from = _validDate(filters.from) ? filters.from : '';
    final to = _validDate(filters.to) ? filters.to : '';
    return filters.copyWith(from: from, to: to);
  }

  Future<ReportResult> runReport(String key, ReportFilters filters) async {
    final f = _normalizeFilters(filters);
    switch (key) {
      case 'stock_status':
        return reportStockStatus(f);
      case 'total_stock':
        return reportTotalStock(f);
      case 'movements':
        return reportMovements(f);
      case 'item_ledger':
        return reportItemLedger(f);
      case 'warehouse_flow':
        return reportWarehouseFlow(f);
      case 'shortage':
        return reportShortage(f);
      case 'damage':
        return reportDamage(f);
      case 'party_balance':
        return reportPartyBalance(f);
      case 'documents_report':
        return reportDocuments(f);
      case 'today_sales':
        return reportTodaySales(f);
      case 'production_receipts':
        return reportProductionReceipts(f);
      case 'category':
        return reportCategory(f);
      case 'production_gap':
        return reportProductionGap(f);
      case 'customer_raw':
        return reportCustomerRaw(f);
      case 'customer_statement':
        return reportPartyStatement(f, 'customer');
      case 'supplier_statement':
        return reportPartyStatement(f, 'supplier');
      case 'item_report':
        return reportItemReport(f);
      default:
        return reportMovements(f);
    }
  }

  Future<ReportResult> reportStockStatus(ReportFilters f) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT i.code, i.name, i.base_unit, w.name AS wh,
             SUM(CASE WHEN m.bucket='good' THEN m.piece_delta ELSE 0 END) AS good,
             SUM(CASE WHEN m.bucket='defect' THEN m.piece_delta ELSE 0 END) AS defect
      FROM stock_moves m
      JOIN items i ON i.id=m.item_id
      JOIN warehouses w ON w.id=m.warehouse_id
      WHERE m.is_customer=0 AND (? IS NULL OR m.warehouse_id=?)
      GROUP BY i.id, w.id ORDER BY i.name COLLATE NOCASE, w.name
      ''',
      [f.warehouseId, f.warehouseId],
    );
    var good = 0;
    var defect = 0;
    final out = <List<String>>[];
    for (final row in rows) {
      final g = _int(row['good']);
      final d = _int(row['defect']);
      good += g;
      defect += d;
      out.add([
        _str(row['code']),
        _str(row['name']),
        _str(row['wh']),
        _str(row['base_unit']),
        '$g',
        '$d',
        '${g + d}',
      ]);
    }
    return ReportResult(
      title: 'أرصدة الأصناف',
      columns: const [
        'الكود',
        'الصنف',
        'المخزن',
        'الوحدة',
        'سليم',
        'تالف',
        'الإجمالي',
      ],
      rows: out,
      totals: {
        'السليم': '$good',
        'التالف': '$defect',
        'الإجمالي': '${good + defect}',
      },
    );
  }

  Future<ReportResult> reportTotalStock(ReportFilters f) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT i.code, i.name, i.base_unit,
             COALESCE(SUM(CASE WHEN m.is_customer=0 AND m.bucket='good'
               THEN m.piece_delta ELSE 0 END),0) AS factory_good,
             COALESCE(SUM(CASE WHEN m.is_customer=0 AND m.bucket='defect'
               THEN m.piece_delta ELSE 0 END),0) AS factory_defect,
             COALESCE(SUM(CASE WHEN m.is_customer=1 AND m.bucket='good'
               THEN m.piece_delta ELSE 0 END),0) AS customer_good,
             COALESCE(SUM(CASE WHEN m.is_customer=1 AND m.bucket='defect'
               THEN m.piece_delta ELSE 0 END),0) AS customer_defect
      FROM items i LEFT JOIN stock_moves m ON m.item_id=i.id
        AND (? IS NULL OR m.warehouse_id=?)
      WHERE i.is_active=1
      GROUP BY i.id ORDER BY i.name COLLATE NOCASE
      ''',
      [f.warehouseId, f.warehouseId],
    );
    var factoryGood = 0;
    var factoryDefect = 0;
    var customerGood = 0;
    var customerDefect = 0;
    final out = <List<String>>[];
    for (final row in rows) {
      final fg = _int(row['factory_good']);
      final fd = _int(row['factory_defect']);
      final cg = _int(row['customer_good']);
      final cd = _int(row['customer_defect']);
      factoryGood += fg;
      factoryDefect += fd;
      customerGood += cg;
      customerDefect += cd;
      out.add([
        _str(row['code']),
        _str(row['name']),
        _str(row['base_unit']),
        '$fg',
        '$fd',
        '$cg',
        '$cd',
        '${fg + fd + cg + cd}',
      ]);
    }
    return ReportResult(
      title: 'متبقي المخزون الكلي',
      columns: const [
        'الكود',
        'الصنف',
        'الوحدة',
        'سليم المصنع',
        'تالف المصنع',
        'سليم العميل',
        'تالف العميل',
        'الإجمالي',
      ],
      rows: out,
      totals: {
        'سليم المصنع': '$factoryGood',
        'تالف المصنع': '$factoryDefect',
        'سليم العميل': '$customerGood',
        'تالف العميل': '$customerDefect',
        'الإجمالي':
            '${factoryGood + factoryDefect + customerGood + customerDefect}',
      },
    );
  }

  Future<ReportResult> reportMovements(ReportFilters f) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT m.*, i.code AS itemCode, i.name AS itemName, i.base_unit,
             w.name AS wh
      FROM stock_moves m
      JOIN items i ON i.id=m.item_id
      LEFT JOIN warehouses w ON w.id=m.warehouse_id
      WHERE m.is_customer=0
        AND (?='' OR m.move_date>=?) AND (?='' OR m.move_date<=?)
        AND (? IS NULL OR m.warehouse_id=?)
        AND (? IS NULL OR m.item_id=?)
      ORDER BY m.move_date, m.id LIMIT 5000
      ''',
      [
        f.from,
        f.from,
        f.to,
        f.to,
        f.warehouseId,
        f.warehouseId,
        f.itemId,
        f.itemId,
      ],
    );
    var inQty = 0;
    var outQty = 0;
    final out = <List<String>>[];
    for (final row in rows) {
      final delta = _int(row['piece_delta']);
      if (delta >= 0) {
        inQty += delta;
      } else {
        outQty += -delta;
      }
      out.add([
        _str(row['move_date']),
        _str(row['doc_no']),
        samDocKindLabel(_str(row['doc_type'])),
        '${_str(row['itemCode'])} — ${_str(row['itemName'])}',
        _str(row['wh']),
        samBucketLabel(_str(row['bucket'])),
        delta >= 0 ? '$delta' : '',
        delta < 0 ? '${-delta}' : '',
        _str(row['note']),
      ]);
    }
    return ReportResult(
      title: 'حركة المخزون',
      columns: const [
        'التاريخ',
        'المستند',
        'النوع',
        'الصنف',
        'المخزن',
        'الحالة',
        'داخل',
        'خارج',
        'ملاحظة',
      ],
      rows: out,
      totals: {
        'الداخل': '$inQty',
        'الخارج': '$outQty',
        'الصافي': '${inQty - outQty}',
      },
      landscape: true,
    );
  }

  Future<ReportResult> reportItemLedger(ReportFilters f) async {
    final db = await database;
    final itemId = f.itemId ?? 0;
    var opening = 0;
    if (f.from.isNotEmpty && itemId > 0) {
      final rows = await db.rawQuery(
        "SELECT COALESCE(SUM(piece_delta),0) AS n FROM stock_moves WHERE item_id=? AND move_date<?",
        [itemId, f.from],
      );
      opening = _int(rows.first['n']);
    }
    final rows = await db.rawQuery(
      '''
      SELECT m.*, w.name AS wh, i.name AS itemName, i.code AS itemCode, i.base_unit
      FROM stock_moves m
      JOIN items i ON i.id=m.item_id
      LEFT JOIN warehouses w ON w.id=m.warehouse_id
      WHERE m.item_id=?
        AND (?='' OR m.move_date>=?) AND (?='' OR m.move_date<=?)
      ORDER BY m.move_date, m.id
      ''',
      [itemId, f.from, f.from, f.to, f.to],
    );
    var balance = opening;
    final out = <List<String>>[
      if (opening != 0)
        ['', '', 'رصيد افتتاحي', '', '', '$opening', '$opening'],
    ];
    for (final row in rows) {
      final delta = _int(row['piece_delta']);
      balance += delta;
      out.add([
        _str(row['move_date']),
        _str(row['doc_no']),
        _str(row['wh']),
        samBucketLabel(_str(row['bucket'])),
        delta >= 0 ? '$delta' : '',
        delta < 0 ? '${-delta}' : '',
        '$balance',
      ]);
    }
    return ReportResult(
      title: 'كشف حساب صنف',
      columns: const [
        'التاريخ',
        'المستند',
        'المخزن',
        'الحالة',
        'داخل',
        'خارج',
        'الرصيد',
      ],
      rows: out,
      totals: {'الرصيد النهائي': '$balance'},
    );
  }

  Future<ReportResult> reportWarehouseFlow(ReportFilters f) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT w.name, w.code,
             SUM(CASE WHEN m.piece_delta>0 THEN m.piece_delta ELSE 0 END) AS incoming,
             SUM(CASE WHEN m.piece_delta<0 THEN -m.piece_delta ELSE 0 END) AS outgoing,
             SUM(m.piece_delta) AS net
      FROM stock_moves m JOIN warehouses w ON w.id=m.warehouse_id
      WHERE m.is_customer=0
        AND (?='' OR m.move_date>=?) AND (?='' OR m.move_date<=?)
      GROUP BY w.id ORDER BY w.name
      ''',
      [f.from, f.from, f.to, f.to],
    );
    var incoming = 0;
    var outgoing = 0;
    final out = <List<String>>[];
    for (final row in rows) {
      final i = _int(row['incoming']);
      final o = _int(row['outgoing']);
      incoming += i;
      outgoing += o;
      out.add([_str(row['code']), _str(row['name']), '$i', '$o', '${i - o}']);
    }
    return ReportResult(
      title: 'حركة المخازن',
      columns: const ['الكود', 'المخزن', 'الداخل', 'الخارج', 'الصافي'],
      rows: out,
      totals: {
        'الداخل': '$incoming',
        'الخارج': '$outgoing',
        'الصافي': '${incoming - outgoing}',
      },
    );
  }

  Future<ReportResult> reportShortage(ReportFilters f) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT i.code, i.name, i.base_unit, i.min_good_alert,
             COALESCE(SUM(CASE WHEN m.bucket='good' THEN m.piece_delta ELSE 0 END),0) AS balance
      FROM items i LEFT JOIN stock_moves m ON m.item_id=i.id AND m.is_customer=0
      WHERE (? IS NULL OR m.warehouse_id=? OR m.id IS NULL)
      GROUP BY i.id ORDER BY balance
    ''',
      [f.warehouseId, f.warehouseId],
    );
    final out = <List<String>>[];
    for (final row in rows) {
      final balance = _int(row['balance']);
      final min = _int(row['min_good_alert']);
      if (balance > 0 && (min == 0 || balance > min)) continue;
      out.add([
        _str(row['code']),
        _str(row['name']),
        _str(row['base_unit']),
        '$balance',
        min > 0 ? '$min' : '—',
        balance <= 0 ? 'نفد المخزون' : 'وصل حد التنبيه',
      ]);
    }
    return ReportResult(
      title: 'الأصناف الناقصة',
      columns: const [
        'الكود',
        'الصنف',
        'الوحدة',
        'المتبقي',
        'حد التنبيه',
        'الحالة',
      ],
      rows: out,
      note: 'الأصناف التي نفدت أو وصلت إلى حد التنبيه.',
    );
  }

  Future<ReportResult> reportDamage(ReportFilters f) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT m.move_date, m.doc_no, m.piece_delta, m.note,
             i.code, i.name, i.base_unit, w.name AS wh
      FROM stock_moves m JOIN items i ON i.id=m.item_id
      LEFT JOIN warehouses w ON w.id=m.warehouse_id
      WHERE m.bucket='defect'
        AND (?='' OR m.move_date>=?) AND (?='' OR m.move_date<=?)
        AND (? IS NULL OR m.warehouse_id=?)
      ORDER BY m.move_date, m.id
      ''',
      [f.from, f.from, f.to, f.to, f.warehouseId, f.warehouseId],
    );
    var added = 0;
    var removed = 0;
    final out = <List<String>>[];
    for (final row in rows) {
      final delta = _int(row['piece_delta']);
      if (delta >= 0) {
        added += delta;
      } else {
        removed += -delta;
      }
      out.add([
        _str(row['move_date']),
        _str(row['doc_no']),
        '${_str(row['code'])} — ${_str(row['name'])}',
        _str(row['wh']),
        delta >= 0 ? '$delta' : '',
        delta < 0 ? '${-delta}' : '',
        _str(row['note']),
      ]);
    }
    return ReportResult(
      title: 'التالف والهدر',
      columns: const [
        'التاريخ',
        'المستند',
        'الصنف',
        'المخزن',
        'داخل',
        'خارج',
        'ملاحظة',
      ],
      rows: out,
      totals: {'داخل التالف': '$added', 'خارج التالف': '$removed'},
    );
  }

  Future<ReportResult> reportPartyBalance(ReportFilters f) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT p.name, p.type, COUNT(DISTINCT d.id) AS docs,
             COALESCE(SUM(l.pieces),0) AS pieces,
             COALESCE(SUM(CASE WHEN d.invoice_value IS NOT NULL
               THEN CAST(REPLACE(d.invoice_value, ',', '') AS REAL) ELSE 0 END),0) AS value
      FROM parties p
      LEFT JOIN documents d ON d.party_id=p.id
        AND (?='' OR d.doc_date>=?) AND (?='' OR d.doc_date<=?)
      LEFT JOIN doc_lines l ON l.document_id=d.id
      WHERE (?='' OR p.type=? OR p.type='both')
      GROUP BY p.id ORDER BY p.name COLLATE NOCASE
      ''',
      [f.from, f.from, f.to, f.to, f.kind, f.kind],
    );
    var docs = 0;
    var pieces = 0;
    var value = 0.0;
    final out = <List<String>>[];
    for (final row in rows) {
      final d = _int(row['docs']);
      final p = _int(row['pieces']);
      final v = _double(row['value']);
      docs += d;
      pieces += p;
      value += v;
      out.add([
        _str(row['name']),
        _str(row['type']) == 'supplier'
            ? 'مورد'
            : (_str(row['type']) == 'both' ? 'عميل ومورد' : 'عميل'),
        '$d',
        '$p',
        formatMoney(v),
      ]);
    }
    return ReportResult(
      title: 'حساب الأطراف',
      columns: const ['الطرف', 'النوع', 'المستندات', 'القطع', 'القيمة'],
      rows: out,
      totals: {
        'المستندات': '$docs',
        'القطع': '$pieces',
        'القيمة': formatMoney(value),
      },
    );
  }

  Future<ReportResult> reportDocuments(ReportFilters f) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT d.*, p.name AS partyName, w.name AS wh,
             (SELECT COUNT(*) FROM doc_lines l WHERE l.document_id=d.id) AS lines,
             (SELECT COALESCE(SUM(l.pieces),0) FROM doc_lines l WHERE l.document_id=d.id) AS pieces
      FROM documents d
      LEFT JOIN parties p ON p.id=d.party_id
      LEFT JOIN warehouses w ON w.id=d.warehouse_id
      WHERE (?='' OR d.kind=?)
        AND (?='' OR d.doc_date>=?) AND (?='' OR d.doc_date<=?)
        AND (? IS NULL OR d.party_id=?)
      ORDER BY COALESCE(NULLIF(TRIM(d.external_no),''), d.doc_no), d.id
    ''',
      [f.kind, f.kind, f.from, f.from, f.to, f.to, f.partyId, f.partyId],
    );
    var pieces = 0;
    var value = 0.0;
    final out = <List<String>>[];
    for (final row in rows) {
      final p = _int(row['pieces']);
      final v = parseMoney(row['invoice_value']);
      pieces += p;
      value += v;
      out.add([
        _str(row['external_no']).isEmpty
            ? _str(row['doc_no'])
            : _str(row['external_no']),
        _str(row['doc_no']),
        _str(row['doc_date']),
        samDocKindLabel(_str(row['kind'])),
        _str(row['partyName']),
        _str(row['wh']),
        '${_int(row['lines'])}',
        '$p',
        formatMoney(v),
      ]);
    }
    return ReportResult(
      title: 'تقرير المستندات',
      columns: const [
        'الرقم الخارجي',
        'رقم النظام',
        'التاريخ',
        'النوع',
        'الطرف',
        'المخزن',
        'الأسطر',
        'القطع',
        'القيمة',
      ],
      rows: out,
      totals: {'القطع': '$pieces', 'القيمة': formatMoney(value)},
      landscape: true,
    );
  }

  Future<ReportResult> reportTodaySales(ReportFilters f) async {
    final db = await database;
    final date = f.from.isNotEmpty ? f.from : _today();
    final rows = await db.rawQuery(
      '''
      SELECT d.doc_no, d.external_no, d.doc_date, p.name AS partyName,
             i.code AS itemCode, i.name AS itemName, i.base_unit,
             l.pieces, l.cartons, l.bags, l.bucket
      FROM documents d
      JOIN doc_lines l ON l.document_id=d.id
      JOIN items i ON i.id=l.item_id
      LEFT JOIN parties p ON p.id=d.party_id
      WHERE d.kind='sale' AND d.doc_date=?
      ORDER BY d.id, l.id
    ''',
      [date],
    );
    var pieces = 0;
    final out = <List<String>>[];
    for (final row in rows) {
      final p = _int(row['pieces']);
      pieces += p;
      out.add([
        _str(row['doc_no']),
        _str(row['external_no']),
        _str(row['partyName']),
        '${_str(row['itemCode'])} — ${_str(row['itemName'])}',
        _str(row['base_unit']),
        samBucketLabel(_str(row['bucket'])),
        '$p',
      ]);
    }
    return ReportResult(
      title: 'مبيعات اليوم',
      columns: const [
        'رقم النظام',
        'الرقم الخارجي',
        'العميل',
        'الصنف',
        'الوحدة',
        'الحالة',
        'القطع',
      ],
      rows: out,
      totals: {'إجمالي القطع': '$pieces'},
      note: 'تاريخ التقرير: $date',
    );
  }

  Future<ReportResult> reportProductionReceipts(ReportFilters f) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT d.doc_no, d.doc_date, p.name AS partyName,
             i.name AS itemName, i.base_unit, l.pieces, l.bucket, l.bags
      FROM documents d
      JOIN doc_lines l ON l.document_id=d.id
      JOIN items i ON i.id=l.item_id
      LEFT JOIN parties p ON p.id=d.party_id
      WHERE d.kind='prod_receipt'
        AND (?='' OR d.doc_date>=?) AND (?='' OR d.doc_date<=?)
      ORDER BY d.doc_date, d.id, l.id
    ''',
      [f.from, f.from, f.to, f.to],
    );
    var good = 0;
    var defect = 0;
    final out = <List<String>>[];
    for (final row in rows) {
      final p = _int(row['pieces']);
      if (_str(row['bucket']) == 'defect') {
        defect += p;
      } else {
        good += p;
      }
      out.add([
        _str(row['doc_no']),
        _str(row['doc_date']),
        _str(row['partyName']),
        _str(row['itemName']),
        _str(row['base_unit']),
        samBucketLabel(_str(row['bucket'])),
        '$p',
        '${_int(row['bags'])}',
      ]);
    }
    return ReportResult(
      title: 'استلام الإنتاج',
      columns: const [
        'المستند',
        'التاريخ',
        'العميل',
        'الصنف',
        'الوحدة',
        'الحالة',
        'القطع',
        'الأكياس',
      ],
      rows: out,
      totals: {
        'السليم': '$good',
        'التالف': '$defect',
        'الإجمالي': '${good + defect}',
      },
    );
  }

  Future<ReportResult> reportCategory(ReportFilters f) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT COALESCE(NULLIF(TRIM(i.category),''),'بدون تصنيف') AS category,
             i.base_unit,
             SUM(CASE WHEN m.piece_delta>0 THEN m.piece_delta ELSE 0 END) AS incoming,
             SUM(CASE WHEN m.piece_delta<0 THEN -m.piece_delta ELSE 0 END) AS outgoing
      FROM items i LEFT JOIN stock_moves m ON m.item_id=i.id
        AND m.is_customer=0
        AND (?='' OR m.move_date>=?) AND (?='' OR m.move_date<=?)
      GROUP BY category, i.base_unit ORDER BY category
    ''',
      [f.from, f.from, f.to, f.to],
    );
    var incoming = 0;
    var outgoing = 0;
    final out = <List<String>>[];
    for (final row in rows) {
      final i = _int(row['incoming']);
      final o = _int(row['outgoing']);
      incoming += i;
      outgoing += o;
      out.add([
        _str(row['category']),
        _str(row['base_unit']),
        '$i',
        '$o',
        '${i - o}',
      ]);
    }
    return ReportResult(
      title: 'تقرير الفئات',
      columns: const ['الفئة', 'الوحدة', 'الوارد', 'الصادر', 'الصافي'],
      rows: out,
      totals: {
        'الوارد': '$incoming',
        'الصادر': '$outgoing',
        'الصافي': '${incoming - outgoing}',
      },
    );
  }

  Future<ReportResult> reportProductionGap(ReportFilters f) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT d.doc_no, d.doc_date, i.name AS itemName, i.base_unit,
             SUM(CASE WHEN l.bucket='good' THEN l.pieces ELSE 0 END) AS good,
             SUM(CASE WHEN l.bucket='defect' THEN l.pieces ELSE 0 END) AS defect
      FROM documents d JOIN doc_lines l ON l.document_id=d.id
      JOIN items i ON i.id=l.item_id
      WHERE d.kind='prod_receipt'
        AND (?='' OR d.doc_date>=?) AND (?='' OR d.doc_date<=?)
      GROUP BY d.id, i.id HAVING defect > 0
      ORDER BY d.doc_date, d.id
    ''',
      [f.from, f.from, f.to, f.to],
    );
    var good = 0;
    var defect = 0;
    final out = <List<String>>[];
    for (final row in rows) {
      final g = _int(row['good']);
      final d = _int(row['defect']);
      good += g;
      defect += d;
      out.add([
        _str(row['doc_no']),
        _str(row['doc_date']),
        _str(row['itemName']),
        _str(row['base_unit']),
        '$g',
        '$d',
        '${g + d}',
      ]);
    }
    return ReportResult(
      title: 'عجز وتالف الإنتاج',
      columns: const [
        'المستند',
        'التاريخ',
        'الصنف',
        'الوحدة',
        'سليم',
        'تالف',
        'الإجمالي',
      ],
      rows: out,
      totals: {
        'السليم': '$good',
        'التالف': '$defect',
        'الإجمالي': '${good + defect}',
      },
      note: 'تقرير توثيقي لسطور التالف في سندات استلام الإنتاج.',
    );
  }

  Future<ReportResult> reportCustomerRaw(ReportFilters f) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT t.doc_no, t.doc_date, p.name AS partyName, i.name AS itemName,
             i.base_unit, t.pieces_in, t.bags_in,
             COALESCE((SELECT SUM(-m.piece_delta) FROM stock_moves m
               JOIN documents d ON d.id=m.doc_id
               WHERE d.batch_id=t.id AND d.kind='prod_issue'),0) AS issued,
             COALESCE((SELECT SUM(CASE WHEN m.bucket='good' THEN m.piece_delta ELSE 0 END)
               FROM stock_moves m JOIN documents d ON d.id=m.doc_id
               WHERE d.batch_id=t.id AND d.kind='prod_receipt'),0) AS produced,
             COALESCE((SELECT SUM(-m.piece_delta) FROM stock_moves m
               JOIN documents d ON d.id=m.doc_id
               WHERE d.batch_id=t.id AND d.kind='sale'),0) AS delivered
      FROM tolling_orders t
      JOIN parties p ON p.id=t.party_id
      JOIN items i ON i.id=t.raw_item_id
      ORDER BY t.id DESC
    ''');
    var piecesIn = 0;
    var remaining = 0;
    final out = <List<String>>[];
    for (final row in rows) {
      final pi = _int(row['pieces_in']);
      final issued = _int(row['issued']);
      final produced = _int(row['produced']);
      final delivered = _int(row['delivered']);
      final rem = pi - issued;
      piecesIn += pi;
      remaining += rem;
      out.add([
        _str(row['doc_no']),
        _str(row['doc_date']),
        _str(row['partyName']),
        _str(row['itemName']),
        _str(row['base_unit']),
        '$pi',
        '$issued',
        '$rem',
        '$produced',
        '$delivered',
      ]);
    }
    return ReportResult(
      title: 'متابعة خام العميل',
      columns: const [
        'الدفعة',
        'التاريخ',
        'العميل',
        'الخامة',
        'الوحدة',
        'المستلم',
        'المصروف',
        'المتبقي',
        'المنتج',
        'المسلَّم',
      ],
      rows: out,
      totals: {'المستلم': '$piecesIn', 'المتبقي': '$remaining'},
      landscape: true,
    );
  }

  Future<ReportResult> reportPartyStatement(
    ReportFilters f,
    String type,
  ) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT d.id, d.kind, d.doc_no, d.external_no, d.doc_date, d.invoice_value,
             d.notes, p.name AS partyName
      FROM documents d JOIN parties p ON p.id=d.party_id
      WHERE (p.type=? OR p.type='both')
        AND (? IS NULL OR p.id=?)
        AND (?='' OR d.doc_date>=?) AND (?='' OR d.doc_date<=?)
      ORDER BY d.doc_date, d.id
    ''',
      [type, f.partyId, f.partyId, f.from, f.from, f.to, f.to],
    );
    var balance = 0.0;
    final out = <List<String>>[];
    for (final row in rows) {
      final value = parseMoney(row['invoice_value']);
      final kind = _str(row['kind']);
      final factor = (kind == 'sale' || kind == 'purchase') ? 1 : -1;
      balance += value * factor;
      out.add([
        _str(row['doc_date']),
        _str(row['doc_no']),
        _str(row['external_no']),
        samDocKindLabel(kind),
        _str(row['partyName']),
        formatMoney(value),
        formatMoney(balance),
      ]);
    }
    return ReportResult(
      title: type == 'supplier' ? 'كشف حساب الموردين' : 'كشف حساب العملاء',
      columns: const [
        'التاريخ',
        'رقم النظام',
        'الرقم الخارجي',
        'النوع',
        'الطرف',
        'القيمة',
        'الرصيد',
      ],
      rows: out,
      totals: {'الرصيد': formatMoney(balance)},
    );
  }

  Future<ReportResult> reportItemReport(ReportFilters f) async {
    final db = await database;
    final openingRows = await db.rawQuery(
      '''
      SELECT i.code, i.name, i.base_unit, w.name AS wh,
             COALESCE(SUM(CASE WHEN m.move_date < ? THEN m.piece_delta ELSE 0 END),0) AS opening
      FROM stock_moves m JOIN items i ON i.id=m.item_id
      JOIN warehouses w ON w.id=m.warehouse_id
      WHERE m.is_customer=0
        AND (? IS NULL OR m.item_id=?) AND (? IS NULL OR m.warehouse_id=?)
      GROUP BY i.id, w.id ORDER BY i.name, w.name
    ''',
      [f.from, f.itemId, f.itemId, f.warehouseId, f.warehouseId],
    );
    final periodRows = await db.rawQuery(
      '''
      SELECT i.code, i.name, i.base_unit, w.name AS wh,
             SUM(CASE WHEN m.piece_delta>0 THEN m.piece_delta ELSE 0 END) AS incoming,
             SUM(CASE WHEN m.piece_delta<0 THEN -m.piece_delta ELSE 0 END) AS outgoing
      FROM stock_moves m JOIN items i ON i.id=m.item_id
      JOIN warehouses w ON w.id=m.warehouse_id
      WHERE m.is_customer=0
        AND (?='' OR m.move_date>=?) AND (?='' OR m.move_date<=?)
        AND (? IS NULL OR m.item_id=?) AND (? IS NULL OR m.warehouse_id=?)
      GROUP BY i.id, w.id ORDER BY i.name, w.name
    ''',
      [
        f.from,
        f.from,
        f.to,
        f.to,
        f.itemId,
        f.itemId,
        f.warehouseId,
        f.warehouseId,
      ],
    );
    String keyOf(Map<String, Object?> row) =>
        '${_str(row['code'])}|${_str(row['name'])}|${_str(row['wh'])}';
    final map = <String, List<String>>{};
    for (final row in openingRows) {
      final key = keyOf(row);
      map[key] = [
        _str(row['code']),
        _str(row['name']),
        _str(row['wh']),
        _str(row['base_unit']),
        '${_int(row['opening'])}',
        '0',
        '0',
        '${_int(row['opening'])}',
      ];
    }
    for (final row in periodRows) {
      final key = keyOf(row);
      final values = map.putIfAbsent(
        key,
        () => [
          _str(row['code']),
          _str(row['name']),
          _str(row['wh']),
          _str(row['base_unit']),
          '0',
          '0',
          '0',
          '0',
        ],
      );
      final opening = int.tryParse(values[4]) ?? 0;
      final incoming = _int(row['incoming']);
      final outgoing = _int(row['outgoing']);
      values[5] = '$incoming';
      values[6] = '$outgoing';
      values[7] = '${opening + incoming - outgoing}';
    }
    final out = map.values.toList()
      ..sort((a, b) => '${a[1]} ${a[2]}'.compareTo('${b[1]} ${b[2]}'));
    var openingTotal = 0;
    var incomingTotal = 0;
    var outgoingTotal = 0;
    for (final row in out) {
      openingTotal += int.tryParse(row[4]) ?? 0;
      incomingTotal += int.tryParse(row[5]) ?? 0;
      outgoingTotal += int.tryParse(row[6]) ?? 0;
    }
    return ReportResult(
      title: 'تقرير الصنف',
      columns: const [
        'الكود',
        'الصنف',
        'المخزن',
        'الوحدة',
        'افتتاحي',
        'وارد',
        'صادر',
        'المتبقي',
      ],
      rows: out,
      totals: {
        'افتتاحي': '$openingTotal',
        'وارد': '$incomingTotal',
        'صادر': '$outgoingTotal',
        'المتبقي': '${openingTotal + incomingTotal - outgoingTotal}',
      },
    );
  }

  // ================= النسخ الاحتياطي والاستيراد =================

  Future<Uint8List> exportDatabaseBytes() async {
    final db = await database;
    await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    final path = _dbPath!;
    return File(path).readAsBytes();
  }

  Future<void> replaceDatabase(Uint8List bytes) async {
    final db = await database;
    final path = _dbPath!;
    final tempPath = '$path.import';
    final tempFile = File(tempPath);
    await tempFile.writeAsBytes(bytes, flush: true);

    Database? check;
    try {
      check = await openDatabase(tempPath, readOnly: true);
      final tables = (await check.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table'",
      )).map((row) => _str(row['name'])).toSet();
      if (!tables.contains('stock_moves') ||
          !tables.contains('items') ||
          !tables.contains('warehouses') ||
          !tables.contains('documents')) {
        throw const FormatException('الملف ليس قاعدة بيانات SAM صالحة.');
      }
      await check.close();
      check = null;
    } catch (e) {
      try {
        await check?.close();
      } catch (_) {}
      try {
        await tempFile.delete();
      } catch (_) {}
      if (e is FormatException) rethrow;
      throw const FormatException('تعذر فتح الملف كقاعدة بيانات SQLite صالحة.');
    }

    try {
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    } catch (_) {}
    await db.close();
    _db = null;
    for (final suffix in ['-wal', '-shm']) {
      final side = File('$path$suffix');
      if (await side.exists()) await side.delete();
    }
    final backupPath = '$path.before-import';
    try {
      if (await File(path).exists()) {
        await File(path).copy(backupPath);
      }
      await tempFile.copy(path);
    } finally {
      try {
        if (await tempFile.exists()) await tempFile.delete();
      } catch (_) {}
    }
    _db = await _open();
  }
}
