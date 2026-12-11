import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:warehouse_inventory_app/app/app_theme.dart';
import 'package:warehouse_inventory_app/app/session.dart';
import 'package:warehouse_inventory_app/db/inventory_db.dart';
import 'package:warehouse_inventory_app/screens/daily_report_screen.dart';
import 'package:warehouse_inventory_app/screens/dashboard_screen.dart';
import 'package:warehouse_inventory_app/screens/document_editor_screen.dart';
import 'package:warehouse_inventory_app/screens/documents_screen.dart';
import 'package:warehouse_inventory_app/screens/fiscal_screen.dart';
import 'package:warehouse_inventory_app/screens/item_history_screen.dart';
import 'package:warehouse_inventory_app/screens/items_screen.dart';
import 'package:warehouse_inventory_app/screens/parties_screen.dart';
import 'package:warehouse_inventory_app/screens/production_screen.dart';
import 'package:warehouse_inventory_app/screens/reports_screen.dart';
import 'package:warehouse_inventory_app/screens/settings_screen.dart';
import 'package:warehouse_inventory_app/screens/smart_reports_screen.dart';
import 'package:warehouse_inventory_app/screens/sync_screen.dart';
import 'package:warehouse_inventory_app/screens/templates_screen.dart';
import 'package:warehouse_inventory_app/screens/users_screen.dart';
import 'package:warehouse_inventory_app/screens/warehouses_screen.dart';

/// اختبار تخطيط: يفتح كل شاشة على مقاس هاتف صغير (360x640). أي نص يخرج عن
/// حدوده أو صف يتجاوز عرض الشاشة يفشل الاختبار تلقائياً.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  var itemId = 0;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    final dir = await getDatabasesPath();
    InventoryDb.testDatabasePath = '$dir/sam_ui_layout.db';
    for (final suffix in ['', '-wal', '-shm']) {
      final file = File('${InventoryDb.testDatabasePath!}$suffix');
      if (await file.exists()) await file.delete();
    }
    final user = await InventoryDb.instance.authenticate('admin', 'admin123');
    expect(user, isNotNull);
    await SamSession.login(user!);
    final warehouses = await InventoryDb.instance.getWarehouses();
    final warehouseId = warehouses.first.id;
    itemId = await InventoryDb.instance.addItem(
      name: 'صنف اختبار طويل الاسم لفحص النص داخل الحقل',
      code: 'UI-TEST-1',
      unit: 'كيس',
      piecesPerCarton: 12,
    );
    final partyId = await InventoryDb.instance.addParty(
      name: 'عميل اختبار باسم طويل جداً لفحص التخطيط',
      type: 'both',
    );
    await InventoryDb.instance.saveDocument({
      'kind': 'purchase',
      'doc_date': DateTime.now().toIso8601String().substring(0, 10),
      'party_id': partyId,
      'warehouse_id': warehouseId,
      'invoice_value': '1234567',
      'lines': [
        {
          'item_id': itemId,
          'warehouse_id': warehouseId,
          'bucket': 'good',
          'pieces': 120,
          'cartons': 10,
        },
      ],
    });
  });

  Future<void> pumpScreen(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildSamTheme(),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Directionality(textDirection: TextDirection.rtl, child: screen),
      ),
    );
    // قاعدة البيانات تعمل على مؤشر ترابط حقيقي، لذا نمنحها وقتاً حقيقياً ثم
    // نرسم الإطارات يدوياً بدل pumpAndSettle (مؤشر التحميل يتحرك دائماً).
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 80));
    }
  }

  final screens = <String, Widget Function()>{
    'لوحة التحكم': () => DashboardScreen(refreshSignal: ValueNotifier<int>(0)),
    'المستندات': () => const DocumentsScreen(),
    'محرر مستند': () => const DocumentEditorScreen(kind: 'purchase'),
    'الأصناف': () => const ItemsScreen(),
    'المخازن': () => const WarehousesScreen(),
    'الأطراف': () => const PartiesScreen(),
    'الإنتاج': () => const ProductionScreen(),
    'التقرير اليومي': () => const DailyReportScreen(),
    'التقارير': () => const ReportsScreen(),
    'التقارير الذكية': () => const SmartReportsScreen(),
    'القوالب': () => const TemplatesScreen(),
    'السنوات المالية': () => const FiscalScreen(),
    'المستخدمون': () => const UsersScreen(),
    'الإعدادات': () => const SettingsScreen(),
    'المزامنة': () => SyncScreen(onChanged: () {}, onAutoSyncChanged: () {}),
  };

  for (final entry in screens.entries) {
    testWidgets('تخطيط ${entry.key} على 360x640', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await pumpScreen(tester, entry.value());
      expect(find.byType(MaterialApp), findsOneWidget);
    });
  }

  testWidgets('تخطيط سجل الصنف على 360x640', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await pumpScreen(tester, ItemHistoryScreen(itemId: itemId));
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
