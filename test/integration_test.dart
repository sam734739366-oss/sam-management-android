import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:warehouse_inventory_app/db/inventory_db.dart';
import 'package:warehouse_inventory_app/db/smart_reports_db.dart';

/// اختبار تكاملي كامل على محرك SQLite الحقيقي (FFI على الكمبيوتر):
/// نفس شاشات وقواعد أندرويد لكن بدون جهاز.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late int warehouseId;
  late int partyId;
  late int itemId;

  setUpAll(() async {
    final dir = await getDatabasesPath();
    for (final suffix in ['', '-wal', '-shm']) {
      final file = File('$dir/sam.db$suffix');
      if (await file.exists()) await file.delete();
    }
    final user = await InventoryDb.instance.authenticate('admin', 'admin123');
    expect(user, isNotNull);
    expect(user!.isAdmin, isTrue);
    final warehouses = await InventoryDb.instance.getWarehouses();
    expect(warehouses, isNotEmpty);
    warehouseId = warehouses.first.id;
    partyId = await InventoryDb.instance.addParty(
      name: 'عميل اختبار',
      type: 'both',
      phone: '777000111',
    );
    itemId = await InventoryDb.instance.addItem(
      name: 'سكر اختبار',
      code: 'IT-TEST-1',
      unit: 'كيس',
      piecesPerCarton: 10,
    );
  });

  tearDownAll(() async {
    await InventoryDb.instance.closeForTest();
  });

  test('دورة مستندات كاملة: شراء ثم بيع ثم تعديل ثم حذف', () async {
    final db = InventoryDb.instance;
    final today = DateTime.now().toIso8601String().substring(0, 10);

    final purchase = await db.saveDocument({
      'kind': 'purchase',
      'doc_date': today,
      'party_id': partyId,
      'warehouse_id': warehouseId,
      'invoice_value': '1500',
      'lines': [
        {
          'item_id': itemId,
          'warehouse_id': warehouseId,
          'bucket': 'good',
          'pieces': 100,
          'cartons': 10,
        },
      ],
    });
    expect(purchase.warnings, isEmpty);
    expect(await db.getBalance(itemId: itemId, warehouseId: warehouseId), 100);

    final purchaseDoc = await db.getDocument(purchase.id);
    expect(purchaseDoc, isNotNull);
    expect('${purchaseDoc!['doc_no']}'.startsWith('PUR-'), isTrue);
    expect('${purchaseDoc['external_no'] ?? ''}', '');

    final sale = await db.saveDocument({
      'kind': 'sale',
      'doc_date': today,
      'party_id': partyId,
      'warehouse_id': warehouseId,
      'invoice_value': '2000',
      'external_no': 'INV-55',
      'lines': [
        {
          'item_id': itemId,
          'warehouse_id': warehouseId,
          'bucket': 'good',
          'pieces': 30,
        },
      ],
    });
    expect(await db.getBalance(itemId: itemId, warehouseId: warehouseId), 70);
    final saleDoc = await db.getDocument(sale.id);
    expect('${saleDoc!['doc_no']}'.startsWith('SAL-'), isTrue);
    expect(saleDoc['external_no'], 'INV-55');

    // تعديل الكمية يعيد حساب الحركة من جديد دون تكرار
    await db.saveDocument({
      'id': sale.id,
      'kind': 'sale',
      'doc_no': saleDoc['doc_no'],
      'doc_date': today,
      'party_id': partyId,
      'warehouse_id': warehouseId,
      'lines': [
        {
          'item_id': itemId,
          'warehouse_id': warehouseId,
          'bucket': 'good',
          'pieces': 50,
        },
      ],
    });
    expect(await db.getBalance(itemId: itemId, warehouseId: warehouseId), 50);

    await db.deleteDocument(sale.id);
    expect(await db.getBalance(itemId: itemId, warehouseId: warehouseId), 100);
    final docs = await db.listDocuments(kind: 'sale');
    expect(docs, isEmpty);
  });

  test('النقل بين المخازن والتالف والتسوية', () async {
    final db = InventoryDb.instance;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final second = await db.addWarehouse(
      name: 'مخزن اختبار 2',
      code: 'WH-TEST-2',
    );

    await db.saveDocument({
      'kind': 'transfer',
      'doc_date': today,
      'warehouse_id': warehouseId,
      'dest_warehouse_id': second,
      'lines': [
        {
          'item_id': itemId,
          'warehouse_id': warehouseId,
          'dest_warehouse_id': second,
          'bucket': 'good',
          'pieces': 25,
        },
      ],
    });
    expect(await db.getBalance(itemId: itemId, warehouseId: warehouseId), 75);
    expect(await db.getBalance(itemId: itemId, warehouseId: second), 25);

    await db.saveDocument({
      'kind': 'adjustment',
      'doc_date': today,
      'warehouse_id': second,
      'lines': [
        {
          'item_id': itemId,
          'warehouse_id': second,
          'bucket': 'good',
          'pieces': 5,
          'sign': -1,
        },
      ],
    });
    expect(await db.getBalance(itemId: itemId, warehouseId: second), 20);

    await db.saveDocument({
      'kind': 'adjustment',
      'doc_date': today,
      'warehouse_id': second,
      'lines': [
        {
          'item_id': itemId,
          'warehouse_id': second,
          'bucket': 'defect',
          'pieces': 3,
          'sign': 1,
        },
      ],
    });
    expect(
      await db.getBalance(
        itemId: itemId,
        warehouseId: second,
        bucket: 'defect',
      ),
      3,
    );
  });

  test('دفعات النفخ للغير: استلام خام، إصدار، استلام إنتاج، حذف', () async {
    final db = InventoryDb.instance;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final rawId = await db.addItem(name: 'خام اختبار', code: 'RAW-1');
    final productId = await db.addItem(name: 'منتج اختبار', code: 'PRD-1');

    final batchId = await db.saveTolling(
      partyId: partyId,
      rawItemId: rawId,
      warehouseId: warehouseId,
      piecesIn: 60,
      bagsIn: 2,
      date: today,
      note: 'دفعة اختبار',
    );
    expect(batchId, greaterThan(0));
    expect(await db.getBalance(itemId: rawId, warehouseId: warehouseId), 60);

    final orders = await db.listTolling();
    expect(
      orders.where((o) => (o['id'] as num).toInt() == batchId),
      isNotEmpty,
    );

    await db.saveDocument({
      'kind': 'prod_issue',
      'doc_date': today,
      'party_id': partyId,
      'batch_id': batchId,
      'warehouse_id': warehouseId,
      'lines': [
        {
          'item_id': rawId,
          'warehouse_id': warehouseId,
          'bucket': 'good',
          'pieces': 40,
        },
      ],
    });
    expect(await db.getBalance(itemId: rawId, warehouseId: warehouseId), 20);

    await db.saveDocument({
      'kind': 'prod_receipt',
      'doc_date': today,
      'party_id': partyId,
      'batch_id': batchId,
      'warehouse_id': warehouseId,
      'lines': [
        {
          'item_id': productId,
          'warehouse_id': warehouseId,
          'bucket': 'good',
          'pieces': 35,
        },
        {
          'item_id': productId,
          'warehouse_id': warehouseId,
          'bucket': 'defect',
          'pieces': 5,
        },
      ],
    });
    expect(
      await db.getBalance(itemId: productId, warehouseId: warehouseId),
      35,
    );
    expect(
      await db.getBalance(
        itemId: productId,
        warehouseId: warehouseId,
        bucket: 'defect',
      ),
      5,
    );
    final scrap = await db.listScrap();
    expect(
      scrap.where((s) => (s['party_id'] as num).toInt() == partyId),
      isNotEmpty,
    );

    // سطح المكتب يرفض حذف الدفعة ما دام أي مستند يشير إليها
    expect(() => db.deleteTolling(batchId), throwsA(isA<FormatException>()));

    final batchDocs = await db.listDocuments(partyId: partyId, limit: 50);
    for (final doc in batchDocs) {
      if ((doc['batch_id'] as num?)?.toInt() == batchId) {
        await db.deleteDocument((doc['id'] as num).toInt());
      }
    }
    await db.deleteTolling(batchId);
    expect(await db.getBalance(itemId: rawId, warehouseId: warehouseId), 0);
    expect(await db.getBalance(itemId: productId, warehouseId: warehouseId), 0);
  });

  test('المستخدمون: إنشاء مستخدم بصلاحيات محدودة وتسجيل دخوله', () async {
    final db = InventoryDb.instance;
    final user = await db.saveUser(
      username: 'limited',
      fullName: 'مستخدم محدود',
      role: 'user',
      screens: ['items', 'reports'],
      perms: {'view': true, 'add': false, 'edit': false, 'delete': false},
      password: 'secret123',
    );
    expect(user.screens, contains('items'));
    expect(user.canView('items'), isTrue);
    expect(user.canView('settings'), isFalse);
    expect(user.can('add'), isFalse);
    final logged = await db.authenticate('limited', 'secret123');
    expect(logged, isNotNull);
    expect(logged!.username, 'limited');
    expect(
      () => db.authenticate('limited', 'wrong'),
      throwsA(isA<FormatException>()),
    );
    await db.deleteUser(user.id);
  });

  test('الإعدادات والسنوات المالية وقوالب الطباعة', () async {
    final db = InventoryDb.instance;
    await db.setSetting('company_name', 'شركة اختبار');
    expect(await db.getSetting('company_name'), 'شركة اختبار');

    final yearId = await db.saveFiscalYear(
      name: 'اختبار 2030',
      startDate: '2030-01-01',
      endDate: '2030-12-31',
      activate: true,
    );
    final years = await db.getFiscalYears();
    expect(years.where((y) => (y['id'] as num).toInt() == yearId), isNotEmpty);
    expect(
      (years.firstWhere(
        (y) => (y['id'] as num).toInt() == yearId,
      ))['is_active'],
      1,
    );

    final templateId = await db.savePrintTemplate(
      name: 'قالب اختبار',
      title: 'نموذج جرد',
      columns: ['م', 'البيان', 'الكمية'],
      rowCount: 12,
    );
    final templates = await db.getPrintTemplates();
    expect(
      templates.where((t) => (t['id'] as num).toInt() == templateId),
      isNotEmpty,
    );
    await db.deletePrintTemplate(templateId);
  });

  test('نسخة احتياطية واسترجاع كاملة تحافظ على كل الجداول', () async {
    final db = InventoryDb.instance;
    final bytes = await db.exportDatabaseBytes();
    expect(bytes.length, greaterThan(10000));
    final before = await db.dashboardStats();
    final beforeDocs = before['documents'];
    final beforeItems = before['items'];
    await db.replaceDatabase(bytes);
    final after = await db.dashboardStats();
    expect(after['documents'], beforeDocs);
    expect(after['items'], beforeItems);
    final admin = await db.authenticate('admin', 'admin123');
    expect(admin, isNotNull);
    expect(admin!.isAdmin, isTrue);
  });

  test('التقرير اليومي يحسب وارد وصادر ومتبقي الفترة حسب المخزن', () async {
    final db = InventoryDb.instance;
    final smart = SmartReportsDb.instance;
    final wh = (await db.getWarehouses()).first.id;
    final partyId = await db.addParty(name: 'عميل ومورد يومي', type: 'both');
    final itemId = await db.addItem(code: 'DAY-01', name: 'صنف يومي');
    await db.saveDocument({
      'kind': 'purchase',
      'doc_date': '2026-06-15',
      'party_id': partyId,
      'warehouse_id': wh,
      'lines': [
        {'item_id': itemId, 'warehouse_id': wh, 'bucket': 'good', 'pieces': 80},
      ],
    });
    await db.saveDocument({
      'kind': 'sale',
      'doc_date': '2026-06-15',
      'party_id': partyId,
      'warehouse_id': wh,
      'lines': [
        {'item_id': itemId, 'warehouse_id': wh, 'bucket': 'good', 'pieces': 25},
      ],
    });
    final daily = await smart.dailyReport(
      dateFrom: '2026-06-15',
      dateTo: '2026-06-15',
      warehouseIds: [wh],
      itemIds: [itemId],
    );
    expect(daily.rows.length, 1);
    final row = daily.rows.first;
    expect(row.totalIn, 80);
    expect(row.totalOut, 25);
    expect(row.totalBalance, 55);
  });

  test(
    'ترحيل السنة المالية يسجل لقطة الأرصدة الافتتاحية دون تعديل المخزون',
    () async {
      final db = InventoryDb.instance;
      final roll = await db.fiscalYearRollover(
        name: 'ترحيل 2035',
        startDate: '2035-01-01',
        endDate: '2035-12-31',
      );
      expect(roll['name'], 'ترحيل 2035');
      final info = await db.fiscalRolloverInfo((roll['yearId'] as num).toInt());
      expect(info, isNotNull);
      expect(info!['yearName'], 'ترحيل 2035');
      expect((info['opening'] as List), isNotEmpty);
    },
  );

  test(
    'التقارير الذكية تحفظ القالب والأسعار وتحسب مطابقة الإنتاج والمبيعات',
    () async {
      final db = InventoryDb.instance;
      final smart = SmartReportsDb.instance;
      final wh = (await db.getWarehouses()).first.id;
      final rawId = await db.addItem(code: 'SM-RAW', name: 'خام ذكي');
      final goodId = await db.addItem(code: 'SM-GOOD', name: 'منتج ذكي');

      await db.saveDocument({
        'kind': 'prod_issue',
        'doc_date': '2026-07-05',
        'warehouse_id': wh,
        'lines': [
          {
            'item_id': rawId,
            'warehouse_id': wh,
            'bucket': 'good',
            'pieces': 100,
          },
        ],
      });
      await db.saveDocument({
        'kind': 'prod_receipt',
        'doc_date': '2026-07-06',
        'warehouse_id': wh,
        'lines': [
          {
            'item_id': goodId,
            'warehouse_id': wh,
            'bucket': 'good',
            'pieces': 90,
          },
          {
            'item_id': goodId,
            'warehouse_id': wh,
            'bucket': 'defect',
            'pieces': 8,
          },
        ],
      });

      final profileId = await smart.saveSmartProfile(
        name: 'خط 1',
        tolerance: 5,
        items: [
          {'role': 'raw_new', 'item_id': rawId, 'source_kind': 'prod_issue'},
          {'role': 'good', 'item_id': goodId, 'source_kind': 'prod_receipt'},
        ],
      );
      await smart.saveSmartPrice(
        profileId: profileId,
        role: 'raw_new_cost',
        amount: 10,
        validFrom: '2026-01-01',
      );
      await smart.saveSmartPrice(
        profileId: profileId,
        role: 'good_sale_price',
        amount: 20,
        validFrom: '2026-01-01',
      );
      final prodReport = await smart.runSmartProductionReport(
        profileId: profileId,
        dateFrom: '2026-07-01',
        dateTo: '2026-07-31',
        warehouseId: wh,
      );
      expect(prodReport.totals['المصروف'], '100');
      expect(prodReport.totals['السليم'], '90');

      final salesReport = await smart.runSmartSalesReport(page: 'ranking');
      expect(salesReport.columns, isNotEmpty);
    },
  );
}
