import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:warehouse_inventory_app/db/inventory_db.dart';
import 'package:warehouse_inventory_app/db/sam_schema.dart';

/// أعمدة كل جدول في SAM v0.15.0 كما في src/main/db.js.
const Map<String, List<String>> desktopColumns = {
  'meta': ['key', 'value'],
  'print_templates': [
    'id',
    'name',
    'title',
    'subtitle',
    'columns_json',
    'row_count',
    'landscape',
    'created_at',
    'updated_at',
  ],
  'fiscal_years': [
    'id',
    'name',
    'start_date',
    'end_date',
    'is_active',
    'created_at',
    'updated_at',
  ],
  'fiscal_rollovers': [
    'id',
    'year_id',
    'source_year_id',
    'year_name',
    'start_date',
    'item_count',
    'party_count',
    'total_pieces',
    'opening_json',
    'created_at',
  ],
  'warehouses': [
    'id',
    'code',
    'name',
    'kind',
    'location',
    'is_active',
    'note',
    'created_at',
  ],
  'items': [
    'id',
    'code',
    'name',
    'base_unit',
    'category',
    'pieces_per_carton',
    'pieces_per_bag',
    'unit_label',
    'unit_pieces',
    'image',
    'min_good_alert',
    'max_defect_alert',
    'is_active',
    'created_at',
    'updated_at',
  ],
  'parties': [
    'id',
    'name',
    'phone',
    'type',
    'notes',
    'is_active',
    'created_at',
    'updated_at',
  ],
  'stock_moves': [
    'id',
    'item_id',
    'warehouse_id',
    'bucket',
    'piece_delta',
    'carton_qty',
    'bag_qty',
    'doc_type',
    'doc_id',
    'doc_no',
    'party_id',
    'is_customer',
    'note',
    'move_date',
    'created_at',
  ],
  'documents': [
    'id',
    'kind',
    'doc_no',
    'external_no',
    'doc_date',
    'party_id',
    'warehouse_id',
    'dest_warehouse_id',
    'invoice_value',
    'blowing_fee',
    'batch_id',
    'notes',
    'created_at',
    'updated_at',
  ],
  'doc_lines': [
    'id',
    'document_id',
    'item_id',
    'warehouse_id',
    'dest_warehouse_id',
    'bucket',
    'pieces',
    'cartons',
    'bags',
    'cartons_part',
    'bags_part',
    'unit_count',
    'unit_part',
    'note',
    'sign',
  ],
  'users': [
    'id',
    'username',
    'full_name',
    'salt',
    'password_hash',
    'role',
    'is_active',
    'screens',
    'perms',
    'created_at',
    'last_login',
  ],
  'settings': ['key', 'value'],
  'prod_issues': [
    'id',
    'doc_no',
    'doc_date',
    'item_id',
    'warehouse_id',
    'cartons',
    'pieces',
    'note',
    'created_at',
    'updated_at',
  ],
  'prod_receipts': [
    'id',
    'doc_no',
    'doc_date',
    'issue_id',
    'raw_item_id',
    'carton_no',
    'carton_pieces',
    'bags_used',
    'produced_total',
    'shortage',
    'surplus',
    'note',
    'created_at',
    'updated_at',
  ],
  'prod_receipt_lines': [
    'id',
    'receipt_id',
    'item_id',
    'good',
    'defect_cans',
    'defect_ampoules',
    'bags_used',
    'breaks',
    'note',
  ],
  'prod_archive': [
    'id',
    'doc_no',
    'doc_date',
    'shift',
    'machine',
    'raw_item_id',
    'product_item_id',
    'cartons',
    'bags',
    'good',
    'defect',
    'pieces',
    'note',
    'created_at',
    'updated_at',
  ],
  'tolling_orders': [
    'id',
    'doc_no',
    'doc_date',
    'party_id',
    'raw_item_id',
    'warehouse_id',
    'pieces_in',
    'bags_in',
    'note',
    'created_at',
    'updated_at',
  ],
  'tolling_lines': [
    'id',
    'order_id',
    'item_id',
    'good',
    'defect',
    'bags',
    'note',
  ],
  'scrap_movements': [
    'id',
    'source',
    'is_customer',
    'party_id',
    'item_id',
    'warehouse_id',
    'pieces',
    'bucket',
    'doc_type',
    'doc_id',
    'doc_no',
    'note',
    'created_at',
  ],
  'smart_profiles': [
    'id',
    'name',
    'size_label',
    'tolerance',
    'active',
    'created_at',
    'updated_at',
  ],
  'smart_profile_items': [
    'id',
    'profile_id',
    'role',
    'item_id',
    'source_kind',
    'active',
    'created_at',
  ],
  'smart_prices': [
    'id',
    'profile_id',
    'role',
    'amount',
    'valid_from',
    'valid_to',
    'note',
    'created_at',
    'updated_at',
  ],
  'smart_periods': [
    'id',
    'profile_id',
    'date_from',
    'date_to',
    'is_closed',
    'mapping_json',
    'allocation_json',
    'note',
    'created_at',
    'updated_at',
  ],
  'smart_targets': [
    'id',
    'profile_id',
    'item_id',
    'condition',
    'defect_rate',
    'valid_from',
    'valid_to',
    'note',
    'created_at',
    'updated_at',
  ],
};

Future<Set<String>> tablesOf(Database db) async {
  final rows = await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type='table'",
  );
  return rows
      .map((row) => '${row['name']}')
      .where((name) => name != 'sqlite_sequence')
      .toSet();
}

Future<Set<String>> columnsOf(Database db, String table) async {
  final rows = await db.rawQuery('PRAGMA table_info($table)');
  return rows.map((row) => '${row['name']}').toSet();
}

Future<void> migrate(Database db) async {
  for (final statement in samSchema) {
    await db.execute(statement);
  }
  await InventoryDb.instance.ensureDesktopColumns(db);
}

void main() {
  sqfliteFfiInit();

  setUpAll(() {
    databaseFactory = databaseFactoryFfi;
  });

  test('مخطط أندرويد يطابق كل جداول وأعمدة سطح المكتب v0.15.0', () async {
    final db = await databaseFactory.openDatabase(inMemoryDatabasePath);
    await migrate(db);
    final tables = await tablesOf(db);
    for (final entry in desktopColumns.entries) {
      expect(tables, contains(entry.key), reason: 'جدول ${entry.key} مفقود');
      final columns = await columnsOf(db, entry.key);
      for (final column in entry.value) {
        expect(
          columns,
          contains(column),
          reason: 'عمود ${entry.key}.$column مفقود',
        );
      }
    }
    await db.close();
  });

  test(
    'فتح قاعدة سطح مكتب أقدم يكمل الأعمدة والجداول دون فقدان البيانات',
    () async {
      final dir = await Directory.systemTemp.createTemp('sam_schema_test');
      final path = '${dir.path}/sam.db';
      await File('testdata/sam_test.db').copy(path);
      final db = await databaseFactory.openDatabase(path);
      final beforeItems = (await db.rawQuery('SELECT COUNT(*) AS n FROM items'))
          .first['n'];
      final beforeUsers = (await db.rawQuery('SELECT COUNT(*) AS n FROM users'))
          .first['n'];
      await migrate(db);
      final afterItems = (await db.rawQuery('SELECT COUNT(*) AS n FROM items'))
          .first['n'];
      final afterUsers = (await db.rawQuery('SELECT COUNT(*) AS n FROM users'))
          .first['n'];
      expect(afterItems, beforeItems, reason: 'عدد الأصناف تغيّر بعد الترقية');
      expect(
        afterUsers,
        beforeUsers,
        reason: 'عدد المستخدمين تغيّر بعد الترقية',
      );
      final tables = await tablesOf(db);
      for (final table in desktopColumns.keys) {
        expect(tables, contains(table), reason: 'جدول $table لم يُضف');
      }
      final docLineColumns = await columnsOf(db, 'doc_lines');
      expect(docLineColumns, contains('sign'));
      await db.close();
      await dir.delete(recursive: true);
    },
  );
}
