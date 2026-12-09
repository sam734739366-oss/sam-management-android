import 'package:sqflite/sqflite.dart';

import '../models/inventory_item.dart';

/// طبقة التخزين المحلي SQLite.
///
/// جدولان فقط في الـ MVP:
/// - items: الأصناف (الاسم + الوحدة)
/// - movements: حركات الدخول والخروج (النوع + الكمية + التاريخ + ملاحظة)
///
/// الرصيد المتبقي لا يُخزَّن، بل يُحسب دائماً: مجموع الدخول - مجموع الخروج.
class InventoryDb {
  InventoryDb._();
  static final InventoryDb instance = InventoryDb._();

  Database? _db;

  Future<Database> get database async {
    _db ??= await _open();
    return _db!;
  }

  Future<Database> _open() async {
    final dbPath = await getDatabasesPath();
    return openDatabase(
      '$dbPath/warehouse_inventory.db',
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL UNIQUE,
            unit TEXT NOT NULL DEFAULT 'قطعة',
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE movements (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
            type TEXT NOT NULL CHECK (type IN ('in', 'out')),
            quantity REAL NOT NULL CHECK (quantity > 0),
            note TEXT NOT NULL DEFAULT '',
            date TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
        await _seedSamples(db);
      },
    );
  }

  /// بيانات تجريبية عند أول تشغيل حتى يرى المستخدم شكل الرصيد فوراً.
  /// يمكن حذف أي صنف تجريبي من شاشة تفاصيله.
  Future<void> _seedSamples(Database db) async {
    final now = DateTime.now().toIso8601String();
    final samples = <(String, String, double)>[
      ('سكر 1 كجم', 'كيس', 50),
      ('أرز 5 كجم', 'كيس', 30),
      ('زيت 1 لتر', 'قارورة', 24),
    ];
    for (final (name, unit, qty) in samples) {
      final itemId = await db.insert('items', {
        'name': name,
        'unit': unit,
        'created_at': now,
      });
      await db.insert('movements', {
        'item_id': itemId,
        'type': 'in',
        'quantity': qty,
        'note': 'رصيد افتتاحي تجريبي',
        'date': now.substring(0, 10),
        'created_at': now,
      });
    }
  }

  /// الأصناف مع الرصيد، مرتبة أبجدياً، مع بحث اختياري بالاسم.
  Future<List<InventoryItem>> getItemsWithBalance([String? search]) async {
    final db = await database;
    final where = (search != null && search.trim().isNotEmpty)
        ? "WHERE i.name LIKE ?"
        : '';
    final args = where.isEmpty ? null : ['%${search!.trim()}%'];
    final rows = await db.rawQuery(
      '''
      SELECT i.id, i.name, i.unit, i.created_at,
        COALESCE(SUM(CASE WHEN m.type = 'in'  THEN m.quantity ELSE 0 END), 0) AS total_in,
        COALESCE(SUM(CASE WHEN m.type = 'out' THEN m.quantity ELSE 0 END), 0) AS total_out
      FROM items i
      LEFT JOIN movements m ON m.item_id = i.id
      $where
      GROUP BY i.id
      ORDER BY i.name COLLATE NOCASE
      ''',
      args,
    );
    return rows.map(InventoryItem.fromMap).toList();
  }

  Future<InventoryItem?> getItem(int id) async {
    final items = await getItemsWithBalance();
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  /// إضافة صنف جديد، أو إرجاع الصنف الموجود إذا الاسم مكرر.
  Future<int> addItem(String name, String unit) async {
    final db = await database;
    final cleanName = name.trim();
    final cleanUnit = unit.trim().isEmpty ? 'قطعة' : unit.trim();
    final existing = await db.query(
      'items',
      columns: ['id'],
      where: 'name = ?',
      whereArgs: [cleanName],
      limit: 1,
    );
    if (existing.isNotEmpty) return (existing.first['id'] as num).toInt();
    return db.insert('items', {
      'name': cleanName,
      'unit': cleanUnit,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  /// تسجيل دخول/خروج مع منع الخروج بأكثر من الرصيد المتبقي.
  Future<void> addMovement({
    required int itemId,
    required String type,
    required double quantity,
    required String note,
    required DateTime date,
  }) async {
    if (quantity <= 0) throw const FormatException('الكمية يجب أن تكون أكبر من صفر');
    final db = await database;
    await db.transaction((txn) async {
      if (type == 'out') {
        final rows = await txn.rawQuery(
          '''
          SELECT COALESCE(SUM(CASE WHEN type='in' THEN quantity ELSE -quantity END), 0) AS bal
          FROM movements WHERE item_id = ?
          ''',
          [itemId],
        );
        final balance = (rows.first['bal'] as num).toDouble();
        if (quantity > balance) {
          throw FormatException(
            'الكمية أكبر من المتبقي (${formatQty(balance)}). '
            'لا يمكن إخراج ${formatQty(quantity)}.',
          );
        }
      }
      final now = DateTime.now().toIso8601String();
      await txn.insert('movements', {
        'item_id': itemId,
        'type': type,
        'quantity': quantity,
        'note': note.trim(),
        'date': date.toIso8601String().substring(0, 10),
        'created_at': now,
      });
    });
  }

  Future<List<StockMovement>> getMovements(int itemId) async {
    final db = await database;
    final rows = await db.query(
      'movements',
      where: 'item_id = ?',
      whereArgs: [itemId],
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(StockMovement.fromMap).toList();
  }

  Future<void> deleteItem(int itemId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('movements', where: 'item_id = ?', whereArgs: [itemId]);
      await txn.delete('items', where: 'id = ?', whereArgs: [itemId]);
    });
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
