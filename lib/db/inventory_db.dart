import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../models/inventory_item.dart';

/// طبقة التخزين المحلي SQLite بنفس مفاهيم تطبيق سطح المكتب SAM:
/// - warehouses: المخازن (كود، اسم، رئيسي/فرعي، موقع)
/// - items: الأصناف (كود، اسم، وحدة أساسية، تصنيف، قطع/كرتون، قطع/كيس)
/// - movements: دفتر الحركات (دخول/خروج، جيد/تالف، مخزن، قطع وكراتين وأكياس)
///
/// الرصيد يُحسب دائماً من الحركات ولا يُخزَّن: الدخول - الخروج.
/// أعمدة uuid و updated_at مضافة للمزامنة بين الأجهزة بملف JSON عبر Google Drive.
class InventoryDb {
  InventoryDb._();
  static final InventoryDb instance = InventoryDb._();

  Database? _db;
  static const int schemaVersion = 2;

  Future<Database> get database async {
    _db ??= await _open();
    return _db!;
  }

  Future<Database> _open() async {
    final dbPath = await getDatabasesPath();
    return openDatabase(
      '$dbPath/warehouse_inventory.db',
      version: schemaVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  static String newUuid() {
    final now = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    final rand = Random.secure().nextInt(1 << 32).toRadixString(16);
    return '$now-$rand';
  }

  Future<void> _onCreate(Database db, int version) async {
    await _createTables(db);
    await _seedDefaults(db);
  }

  Future<void> _createTables(Database db) async {
    await db.execute('''
      CREATE TABLE warehouses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT NOT NULL UNIQUE,
        code TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        kind TEXT NOT NULL DEFAULT 'main' CHECK (kind IN ('main','sub')),
        location TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT NOT NULL UNIQUE,
        code TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        unit TEXT NOT NULL DEFAULT 'قطعة',
        category TEXT NOT NULL DEFAULT '',
        pieces_per_carton INTEGER NOT NULL DEFAULT 0,
        pieces_per_bag INTEGER NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE movements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT NOT NULL UNIQUE,
        item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
        warehouse_id INTEGER NOT NULL REFERENCES warehouses(id) ON DELETE RESTRICT,
        type TEXT NOT NULL CHECK (type IN ('in', 'out')),
        bucket TEXT NOT NULL DEFAULT 'good' CHECK (bucket IN ('good','defect')),
        quantity REAL NOT NULL CHECK (quantity > 0),
        carton_qty REAL NOT NULL DEFAULT 0,
        bag_qty REAL NOT NULL DEFAULT 0,
        note TEXT NOT NULL DEFAULT '',
        date TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // ترقية قاعدة MVP الأولى (items/movements) إلى مخطط SAM.
      await db.execute('''
        CREATE TABLE IF NOT EXISTS warehouses (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          uuid TEXT NOT NULL UNIQUE,
          code TEXT NOT NULL UNIQUE,
          name TEXT NOT NULL,
          kind TEXT NOT NULL DEFAULT 'main' CHECK (kind IN ('main','sub')),
          location TEXT NOT NULL DEFAULT '',
          note TEXT NOT NULL DEFAULT '',
          is_active INTEGER NOT NULL DEFAULT 1,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
      final now = DateTime.now().toIso8601String();
      await db.insert('warehouses', {
        'uuid': newUuid(),
        'code': 'MAIN',
        'name': 'المخزن الرئيسي',
        'kind': 'main',
        'location': '',
        'note': '',
        'is_active': 1,
        'created_at': now,
        'updated_at': now,
      });
      final wh = await db.query('warehouses', columns: ['id'], limit: 1);
      final defaultWarehouseId = (wh.first['id'] as num).toInt();

      Future<void> addColumn(String table, String column, String ddl) async {
        final cols = await db.rawQuery('PRAGMA table_info($table)');
        final names = cols.map((c) => c['name']).toSet();
        if (!names.contains(column)) {
          await db.execute('ALTER TABLE $table ADD COLUMN $ddl');
        }
      }

      await addColumn('items', 'uuid', "uuid TEXT NOT NULL DEFAULT ''");
      await addColumn('items', 'code', "code TEXT NOT NULL DEFAULT ''");
      await addColumn('items', 'category', "category TEXT NOT NULL DEFAULT ''");
      await addColumn(
          'items', 'pieces_per_carton', 'pieces_per_carton INTEGER NOT NULL DEFAULT 0');
      await addColumn(
          'items', 'pieces_per_bag', 'pieces_per_bag INTEGER NOT NULL DEFAULT 0');
      await addColumn('items', 'is_active', 'is_active INTEGER NOT NULL DEFAULT 1');
      await addColumn('items', 'updated_at', "updated_at TEXT NOT NULL DEFAULT ''");
      await db.execute("UPDATE items SET uuid = 'mig-item-' || id WHERE uuid = ''");
      await db.execute("UPDATE items SET code = 'ITM-' || id WHERE code = ''");
      await db.execute(
          "UPDATE items SET updated_at = created_at WHERE updated_at = ''");

      await addColumn('movements', 'uuid', "uuid TEXT NOT NULL DEFAULT ''");
      await addColumn(
          'movements', 'warehouse_id', 'warehouse_id INTEGER NOT NULL DEFAULT $defaultWarehouseId');
      await addColumn(
          'movements', 'bucket', "bucket TEXT NOT NULL DEFAULT 'good'");
      await addColumn('movements', 'carton_qty', 'carton_qty REAL NOT NULL DEFAULT 0');
      await addColumn('movements', 'bag_qty', 'bag_qty REAL NOT NULL DEFAULT 0');
      await addColumn('movements', 'updated_at', "updated_at TEXT NOT NULL DEFAULT ''");
      await db.execute(
          "UPDATE movements SET uuid = 'mig-move-' || id WHERE uuid = ''");
      await db.execute(
          "UPDATE movements SET updated_at = created_at WHERE updated_at = ''");
    }
  }

  Future<void> _seedDefaults(Database db) async {
    final now = DateTime.now().toIso8601String();
    final warehouseId = await db.insert('warehouses', {
      'uuid': newUuid(),
      'code': 'MAIN',
      'name': 'المخزن الرئيسي',
      'kind': 'main',
      'location': '',
      'note': '',
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    });
    final samples = <(String, String, String, double)>[
      ('ITM-001', 'سكر 1 كجم', 'كيس', 50),
      ('ITM-002', 'أرز 5 كجم', 'كيس', 30),
      ('ITM-003', 'زيت 1 لتر', 'قارورة', 24),
    ];
    for (final (code, name, unit, qty) in samples) {
      final itemId = await db.insert('items', {
        'uuid': newUuid(),
        'code': code,
        'name': name,
        'unit': unit,
        'category': '',
        'pieces_per_carton': 0,
        'pieces_per_bag': 0,
        'is_active': 1,
        'created_at': now,
        'updated_at': now,
      });
      await db.insert('movements', {
        'uuid': newUuid(),
        'item_id': itemId,
        'warehouse_id': warehouseId,
        'type': 'in',
        'bucket': 'good',
        'quantity': qty,
        'carton_qty': 0,
        'bag_qty': 0,
        'note': 'رصيد افتتاحي تجريبي',
        'date': now.substring(0, 10),
        'created_at': now,
        'updated_at': now,
      });
    }
  }

  // ---------- المخازن ----------

  Future<List<Warehouse>> getWarehouses() async {
    final db = await database;
    final rows = await db.query('warehouses', orderBy: 'name COLLATE NOCASE');
    return rows.map(Warehouse.fromMap).toList();
  }

  Future<int> addWarehouse({
    required String name,
    String code = '',
    String kind = 'main',
    String location = '',
    String note = '',
  }) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final cleanName = name.trim();
    final cleanCode = code.trim().isEmpty
        ? 'WH-${DateTime.now().microsecondsSinceEpoch % 100000}'
        : code.trim();
    return db.insert('warehouses', {
      'uuid': newUuid(),
      'code': cleanCode,
      'name': cleanName,
      'kind': kind == 'sub' ? 'sub' : 'main',
      'location': location.trim(),
      'note': note.trim(),
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateWarehouse(Warehouse warehouse) async {
    final db = await database;
    await db.update(
      'warehouses',
      {
        'code': warehouse.code.trim(),
        'name': warehouse.name.trim(),
        'kind': warehouse.kind == 'sub' ? 'sub' : 'main',
        'location': warehouse.location.trim(),
        'note': warehouse.note.trim(),
        'is_active': warehouse.isActive ? 1 : 0,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [warehouse.id],
    );
  }

  Future<void> deleteWarehouse(int id) async {
    final db = await database;
    final moves = await db.query('movements',
        columns: ['id'], where: 'warehouse_id = ?', whereArgs: [id], limit: 1);
    if (moves.isNotEmpty) {
      throw const FormatException(
          'لا يمكن حذف مخزن فيه حركات. عطّله من التعديل بدلاً من حذفه.');
    }
    await db.delete('warehouses', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- الأصناف والرصيد ----------

  /// الأصناف مع الرصيد. عند تمرير [warehouseId] يكون الرصيد لذلك المخزن فقط.
  Future<List<InventoryItem>> getItemsWithBalance([
    String? search,
    int? warehouseId,
  ]) async {
    final db = await database;
    final conditions = <String>[];
    final args = <Object?>[];
    if (search != null && search.trim().isNotEmpty) {
      conditions.add("(i.name LIKE ? OR i.code LIKE ?)");
      args.addAll(['%${search.trim()}%', '%${search.trim()}%']);
    }
    final warehouseFilter = warehouseId == null ? '' : 'AND m.warehouse_id = ?';
    if (warehouseId != null) args.add(warehouseId);
    final where = conditions.isEmpty ? '' : 'WHERE ${conditions.join(' AND ')}';
    final rows = await db.rawQuery(
      '''
      SELECT i.id, i.uuid, i.code, i.name, i.unit, i.category,
        i.pieces_per_carton, i.pieces_per_bag, i.created_at,
        COALESCE(SUM(CASE WHEN m.type='in' AND m.bucket='good' THEN m.quantity ELSE 0 END),0) AS total_in,
        COALESCE(SUM(CASE WHEN m.type='out' AND m.bucket='good' THEN m.quantity ELSE 0 END),0) AS total_out,
        COALESCE(SUM(CASE WHEN m.bucket='defect' THEN (CASE WHEN m.type='in' THEN m.quantity ELSE -m.quantity END) ELSE 0 END),0) AS defect_balance
      FROM items i
      LEFT JOIN movements m ON m.item_id = i.id $warehouseFilter
      $where
      GROUP BY i.id
      ORDER BY i.name COLLATE NOCASE
      ''',
      args,
    );
    return rows.map(InventoryItem.fromMap).toList();
  }

  Future<InventoryItem?> getItem(int id, [int? warehouseId]) async {
    final items = await getItemsWithBalance(null, warehouseId);
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  /// صافي رصيد صنف في مخزن ونوع بضاعة محددين (للتحقق قبل الخروج وعرضه في النموذج).
  Future<double> getBalance({
    required int itemId,
    required int warehouseId,
    String bucket = 'good',
  }) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT COALESCE(SUM(CASE WHEN type='in' THEN quantity ELSE -quantity END),0) AS bal
      FROM movements WHERE item_id=? AND warehouse_id=? AND bucket=?
      ''',
      [itemId, warehouseId, bucket],
    );
    return (rows.first['bal'] as num).toDouble();
  }

  Future<int> addItem({
    required String name,
    String unit = 'قطعة',
    String code = '',
    String category = '',
    int piecesPerCarton = 0,
    int piecesPerBag = 0,
  }) async {
    final db = await database;
    final cleanName = name.trim();
    final cleanUnit = unit.trim().isEmpty ? 'قطعة' : unit.trim();
    final cleanCode = code.trim().isEmpty
        ? 'ITM-${DateTime.now().microsecondsSinceEpoch % 1000000}'
        : code.trim();
    final existingByCode = await db.query('items',
        columns: ['id'], where: 'code = ?', whereArgs: [cleanCode], limit: 1);
    if (existingByCode.isNotEmpty) {
      return (existingByCode.first['id'] as num).toInt();
    }
    final now = DateTime.now().toIso8601String();
    return db.insert('items', {
      'uuid': newUuid(),
      'code': cleanCode,
      'name': cleanName,
      'unit': cleanUnit,
      'category': category.trim(),
      'pieces_per_carton': piecesPerCarton,
      'pieces_per_bag': piecesPerBag,
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateItem(InventoryItem item) async {
    final db = await database;
    await db.update(
      'items',
      {
        'code': item.code.trim(),
        'name': item.name.trim(),
        'unit': item.unit.trim().isEmpty ? 'قطعة' : item.unit.trim(),
        'category': item.category.trim(),
        'pieces_per_carton': item.piecesPerCarton,
        'pieces_per_bag': item.piecesPerBag,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> deleteItem(int itemId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('movements', where: 'item_id = ?', whereArgs: [itemId]);
      await txn.delete('items', where: 'id = ?', whereArgs: [itemId]);
    });
  }

  // ---------- الحركات ----------

  /// تسجيل دخول/خروج. [quantity] بالقطع بعد احتساب الكراتين والأكياس في الواجهة.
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
          SELECT COALESCE(SUM(CASE WHEN type='in' THEN quantity ELSE -quantity END),0) AS bal
          FROM movements WHERE item_id=? AND warehouse_id=? AND bucket=?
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
      final now = DateTime.now().toIso8601String();
      await txn.insert('movements', {
        'uuid': newUuid(),
        'item_id': itemId,
        'warehouse_id': warehouseId,
        'type': type,
        'bucket': bucket == 'defect' ? 'defect' : 'good',
        'quantity': quantity,
        'carton_qty': cartonQty,
        'bag_qty': bagQty,
        'note': note.trim(),
        'date': date.toIso8601String().substring(0, 10),
        'created_at': now,
        'updated_at': now,
      });
    });
  }

  Future<List<StockMovement>> getMovements(int itemId) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT m.*, COALESCE(w.name,'') AS warehouse_name
      FROM movements m LEFT JOIN warehouses w ON w.id = m.warehouse_id
      WHERE m.item_id = ?
      ORDER BY m.date DESC, m.id DESC
      ''',
      [itemId],
    );
    return rows.map(StockMovement.fromMap).toList();
  }

  // ---------- بيانات المزامنة الخام ----------

  Future<Map<String, Object?>> exportRawData() async {
    final db = await database;
    return {
      'warehouses': await db.query('warehouses', orderBy: 'id'),
      'items': await db.query('items', orderBy: 'id'),
      'movements': await db.query('movements', orderBy: 'id'),
    };
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
