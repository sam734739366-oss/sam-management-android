import 'dart:convert';

import '../models/inventory_item.dart';
import '../models/report_result.dart';
import 'inventory_db.dart';

/// خلية حركة صنف داخل مخزن واحد في التقرير اليومي.
class DailyWarehouseCell {
  const DailyWarehouseCell({
    required this.inQty,
    required this.outQty,
    required this.balance,
    required this.opening,
  });

  final int inQty;
  final int outQty;
  final int balance;
  final int opening;
}

/// صف صنف في التقرير اليومي.
class DailyReportRow {
  const DailyReportRow({
    required this.itemId,
    required this.itemCode,
    required this.itemName,
    required this.baseUnit,
    required this.category,
    required this.perCarton,
    required this.perBag,
    required this.unitLabel,
    required this.perUnit,
    required this.cells,
    required this.totalIn,
    required this.totalOut,
    required this.totalBalance,
    required this.totalOpening,
  });

  final int itemId;
  final String itemCode;
  final String itemName;
  final String baseUnit;
  final String category;
  final int perCarton;
  final int perBag;
  final String unitLabel;
  final int perUnit;
  final Map<int, DailyWarehouseCell> cells;
  final int totalIn;
  final int totalOut;
  final int totalBalance;
  final int totalOpening;
}

/// إجمالي التقرير اليومي مجمّع حسب الوحدة.
class DailyUnitTotal {
  const DailyUnitTotal({
    required this.unit,
    required this.itemsCount,
    required this.inQty,
    required this.outQty,
    required this.balance,
    required this.opening,
  });

  final String unit;
  final int itemsCount;
  final int inQty;
  final int outQty;
  final int balance;
  final int opening;
}

/// نتيجة التقرير اليومي المطابق لدالة dailyReport في سطح المكتب.
class DailyReportData {
  const DailyReportData({
    required this.from,
    required this.to,
    required this.buckets,
    required this.includeOpening,
    required this.includeCustomer,
    required this.warehouses,
    required this.rows,
    required this.warehouseTotals,
    required this.grandIn,
    required this.grandOut,
    required this.grandBalance,
    required this.grandOpening,
    required this.totalsByUnit,
  });

  final String from;
  final String to;
  final List<String> buckets;
  final bool includeOpening;
  final bool includeCustomer;
  final List<Warehouse> warehouses;
  final List<DailyReportRow> rows;
  final Map<int, DailyWarehouseCell> warehouseTotals;
  final int grandIn;
  final int grandOut;
  final int grandBalance;
  final int grandOpening;
  final List<DailyUnitTotal> totalsByUnit;

  /// تحويل التقرير اليومي إلى جدول قابل للطباعة كملف PDF.
  ReportResult toPrintableReport({bool showPacks = false}) {
    final cols = <String>[
      'الكود',
      'الصنف',
      'الوحدة',
      if (includeOpening) 'الافتتاحي',
      for (final w in warehouses) ...[
        '${w.name} وارد',
        '${w.name} صادر',
        '${w.name} متبقي',
      ],
      'إجمالي وارد',
      'إجمالي صادر',
      'إجمالي متبقي',
      if (showPacks) 'التعبئة',
    ];
    final out = <List<String>>[];
    for (final row in rows) {
      if (row.totalIn == 0 &&
          row.totalOut == 0 &&
          row.totalBalance == 0 &&
          (!includeOpening || row.totalOpening == 0)) {
        continue;
      }
      out.add([
        row.itemCode,
        row.itemName,
        row.baseUnit,
        if (includeOpening) '${row.totalOpening}',
        for (final w in warehouses) ...[
          '${row.cells[w.id]?.inQty ?? 0}',
          '${row.cells[w.id]?.outQty ?? 0}',
          '${row.cells[w.id]?.balance ?? 0}',
        ],
        '${row.totalIn}',
        '${row.totalOut}',
        '${row.totalBalance}',
        if (showPacks) _packText(row),
      ]);
    }
    return ReportResult(
      title: from == to
          ? 'التقرير اليومي ($from)'
          : 'التقرير اليومي ($from إلى $to)',
      columns: cols,
      rows: out,
      totals: {
        if (includeOpening) 'الافتتاحي': '$grandOpening',
        'وارد الفترة': '$grandIn',
        'صادر الفترة': '$grandOut',
        'المتبقي': '$grandBalance',
      },
      landscape: warehouses.length > 1 || cols.length > 7,
    );
  }

  static String _packText(DailyReportRow row) {
    final parts = <String>[];
    if (row.perCarton > 0) {
      final c = row.totalBalance ~/ row.perCarton;
      final r = row.totalBalance % row.perCarton;
      parts.add(r == 0 ? '$c كرتون' : '$c كرتون + $r');
    }
    if (row.perBag > 0) {
      final b = row.totalBalance ~/ row.perBag;
      final r = row.totalBalance % row.perBag;
      parts.add(r == 0 ? '$b كيس' : '$b كيس + $r');
    }
    return parts.isEmpty ? '—' : parts.join(' / ');
  }
}

/// أدوار الأصناف في قوالب التقارير الذكية (مطابق لـ smart-reports.js).
const Map<String, String> smartProfileRoleLabels = {
  'raw_new': 'خام جديد (صرف إنتاج)',
  'raw_reworked': 'خام محرز (صرف إنتاج)',
  'raw_return': 'خام مرتجع (من/إلى الإنتاج)',
  'good': 'منتج سليم (استلام إنتاج)',
  'defect_pre': 'تالف قبل الإنتاج',
  'defect_post': 'تالف بعد الإنتاج',
  'ready_made': 'منتج جاهز (مبيعات/مرتجع)',
  'excluded': 'مستبعد',
};

const Map<String, String> smartSourceKindLabels = {
  'prod_issue': 'صرف خام للإنتاج',
  'prod_receipt': 'استلام إنتاج',
  'sale': 'فاتورة مبيعات',
  'sale_return': 'مرتجع مبيعات',
};

const Map<String, Set<String>> smartRoleAllowedSources = {
  'raw_new': {'prod_issue'},
  'raw_reworked': {'prod_issue'},
  'raw_return': {'prod_issue', 'prod_receipt'},
  'good': {'prod_receipt'},
  'defect_pre': {'prod_receipt'},
  'defect_post': {'prod_receipt'},
  'ready_made': {'sale', 'sale_return'},
  'excluded': {'prod_issue', 'prod_receipt', 'sale', 'sale_return'},
};

const Map<String, String> smartPriceRoleLabels = {
  'raw_new_cost': 'تكلفة الخام الجديد',
  'raw_reworked_cost': 'تكلفة الخام المحرز',
  'good_sale_price': 'سعر بيع المنتج السليم',
  'ready_cost': 'تكلفة المنتج الجاهز',
  'ready_sale_price': 'سعر بيع المنتج الجاهز',
};

/// طبقة التقرير اليومي والتقارير الذكية المطابقة لـ src/main/db.js وsrc/main/smart-reports.js.
class SmartReportsDb {
  SmartReportsDb._();
  static final SmartReportsDb instance = SmartReportsDb._();

  static String _today() => DateTime.now().toIso8601String().substring(0, 10);
  static String _now() =>
      DateTime.now().toIso8601String().replaceFirst('T', ' ').substring(0, 19);
  static int _int(dynamic v, [int f = 0]) =>
      v is num ? v.toInt() : (int.tryParse('${v ?? ''}') ?? f);
  static double _double(dynamic v, [double f = 0]) => v is num
      ? v.toDouble()
      : (double.tryParse('${v ?? ''}'.replaceAll(',', '')) ?? f);
  static String _str(dynamic v, [String f = '']) =>
      v == null ? f : v.toString();
  static bool _validDate(String d) =>
      RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d);

  Future<DailyReportData> dailyReport({
    String dateFrom = '',
    String dateTo = '',
    List<String> buckets = const ['good'],
    bool includeCustomer = false,
    bool includeOpening = false,
    List<int> warehouseIds = const [],
    List<int> itemIds = const [],
    List<int> partyIds = const [],
    List<String> kinds = const [],
    List<String> categories = const [],
  }) async {
    final db = await InventoryDb.instance.database;
    final today = _today();
    var from = _validDate(dateFrom.trim()) ? dateFrom.trim() : '';
    var to = _validDate(dateTo.trim()) ? dateTo.trim() : '';
    if (from.isEmpty && to.isEmpty) {
      from = today;
      to = today;
    } else if (from.isEmpty) {
      from = to;
    } else if (to.isEmpty) {
      to = from;
    }
    if (from.compareTo(to) > 0) {
      final tmp = from;
      from = to;
      to = tmp;
    }

    final validBuckets = buckets
        .where((b) => b == 'good' || b == 'defect')
        .toSet()
        .toList();
    if (validBuckets.isEmpty) validBuckets.add('good');
    final bPh = List.filled(validBuckets.length, '?').join(',');
    final custWhere = includeCustomer ? '' : 'AND m.is_customer = 0';
    final openWhere = includeOpening ? '' : "AND m.doc_type <> 'opening'";

    final extra = <String>[];
    final extraArgs = <Object?>[];
    if (kinds.isNotEmpty) {
      extra.add('m.doc_type IN (${List.filled(kinds.length, '?').join(',')})');
      extraArgs.addAll(kinds);
    }
    if (partyIds.isNotEmpty) {
      extra.add(
        'm.party_id IN (${List.filled(partyIds.length, '?').join(',')})',
      );
      extraArgs.addAll(partyIds);
    }
    if (itemIds.isNotEmpty) {
      extra.add('m.item_id IN (${List.filled(itemIds.length, '?').join(',')})');
      extraArgs.addAll(itemIds);
    }
    if (warehouseIds.isNotEmpty) {
      extra.add(
        'm.warehouse_id IN (${List.filled(warehouseIds.length, '?').join(',')})',
      );
      extraArgs.addAll(warehouseIds);
    }
    final catWhere = categories.isNotEmpty
        ? "AND IFNULL(i.category,'') IN (${List.filled(categories.length, '?').join(',')})"
        : '';
    final extraSql = extra.isNotEmpty ? 'AND ${extra.join(' AND ')}' : '';

    final moveRows = await db.rawQuery(
      '''
      SELECT m.item_id AS itemId, m.warehouse_id AS warehouseId,
             SUM(CASE WHEN m.piece_delta > 0 THEN m.piece_delta ELSE 0 END) AS inQty,
             SUM(CASE WHEN m.piece_delta < 0 THEN -m.piece_delta ELSE 0 END) AS outQty
      FROM stock_moves m JOIN items i ON i.id = m.item_id
      WHERE m.move_date BETWEEN ? AND ? AND m.bucket IN ($bPh)
        $custWhere $openWhere $extraSql $catWhere
      GROUP BY m.item_id, m.warehouse_id
    ''',
      [from, to, ...validBuckets, ...extraArgs, ...categories],
    );

    final balRows = await db.rawQuery(
      '''
      SELECT m.item_id AS itemId, m.warehouse_id AS warehouseId,
             SUM(m.piece_delta) AS balance
      FROM stock_moves m JOIN items i ON i.id = m.item_id
      WHERE m.bucket IN ($bPh) $custWhere $extraSql $catWhere
      GROUP BY m.item_id, m.warehouse_id
    ''',
      [...validBuckets, ...extraArgs, ...categories],
    );

    final openRows = await db.rawQuery(
      '''
      SELECT m.item_id AS itemId, m.warehouse_id AS warehouseId,
             SUM(m.piece_delta) AS opening
      FROM stock_moves m JOIN items i ON i.id = m.item_id
      WHERE m.doc_type = 'opening' AND m.bucket IN ($bPh)
        $custWhere $extraSql $catWhere
      GROUP BY m.item_id, m.warehouse_id
    ''',
      [...validBuckets, ...extraArgs, ...categories],
    );

    final mvMap = <String, ({int inQty, int outQty})>{};
    for (final r in moveRows) {
      mvMap['${_int(r['itemId'])}:${_int(r['warehouseId'])}'] = (
        inQty: _int(r['inQty']),
        outQty: _int(r['outQty']),
      );
    }
    final balMap = <String, int>{};
    for (final r in balRows) {
      balMap['${_int(r['itemId'])}:${_int(r['warehouseId'])}'] = _int(
        r['balance'],
      );
    }
    final openMap = <String, int>{};
    for (final r in openRows) {
      openMap['${_int(r['itemId'])}:${_int(r['warehouseId'])}'] = _int(
        r['opening'],
      );
    }

    final allWhs = await InventoryDb.instance.getWarehouses();
    final whs = warehouseIds.isEmpty
        ? allWhs
        : allWhs.where((w) => warehouseIds.contains(w.id)).toList();

    final itemArgs = <Object?>[...itemIds, ...categories];
    final itemRows = await db.rawQuery('''
      SELECT id, code, name, base_unit, IFNULL(category,'') AS category,
             pieces_per_carton AS perCarton, pieces_per_bag AS perBag,
             IFNULL(unit_label,'') AS unitLabel, unit_pieces AS perUnit
      FROM items
      WHERE is_active = 1
        ${itemIds.isNotEmpty ? 'AND id IN (${List.filled(itemIds.length, '?').join(',')})' : ''}
        ${categories.isNotEmpty ? "AND IFNULL(category,'') IN (${List.filled(categories.length, '?').join(',')})" : ''}
      ORDER BY code
    ''', itemArgs);

    final whTotals = <int, ({int inQty, int outQty, int balance, int opening})>{
      for (final w in whs) w.id: (inQty: 0, outQty: 0, balance: 0, opening: 0),
    };
    var grandIn = 0;
    var grandOut = 0;
    var grandBalance = 0;
    var grandOpening = 0;

    final rows = <DailyReportRow>[];
    final unitAgg =
        <
          String,
          ({int items, int inQty, int outQty, int balance, int opening})
        >{};

    for (final it in itemRows) {
      final itemId = _int(it['id']);
      final cells = <int, DailyWarehouseCell>{};
      var totalIn = 0;
      var totalOut = 0;
      var totalBalance = 0;
      var totalOpening = 0;
      for (final w in whs) {
        final key = '$itemId:${w.id}';
        final mv = mvMap[key] ?? (inQty: 0, outQty: 0);
        final bal = balMap[key] ?? 0;
        final opn = openMap[key] ?? 0;
        cells[w.id] = DailyWarehouseCell(
          inQty: mv.inQty,
          outQty: mv.outQty,
          balance: bal,
          opening: opn,
        );
        totalIn += mv.inQty;
        totalOut += mv.outQty;
        totalBalance += bal;
        totalOpening += opn;
        final prev = whTotals[w.id]!;
        whTotals[w.id] = (
          inQty: prev.inQty + mv.inQty,
          outQty: prev.outQty + mv.outQty,
          balance: prev.balance + bal,
          opening: prev.opening + opn,
        );
      }
      grandIn += totalIn;
      grandOut += totalOut;
      grandBalance += totalBalance;
      grandOpening += totalOpening;

      final baseUnit = _str(it['base_unit'], 'حبة');
      final prevU =
          unitAgg[baseUnit] ??
          (items: 0, inQty: 0, outQty: 0, balance: 0, opening: 0);
      unitAgg[baseUnit] = (
        items: prevU.items + 1,
        inQty: prevU.inQty + totalIn,
        outQty: prevU.outQty + totalOut,
        balance: prevU.balance + totalBalance,
        opening: prevU.opening + totalOpening,
      );

      rows.add(
        DailyReportRow(
          itemId: itemId,
          itemCode: _str(it['code']),
          itemName: _str(it['name']),
          baseUnit: baseUnit,
          category: _str(it['category']),
          perCarton: _int(it['perCarton']),
          perBag: _int(it['perBag']),
          unitLabel: _str(it['unitLabel']),
          perUnit: _int(it['perUnit']),
          cells: cells,
          totalIn: totalIn,
          totalOut: totalOut,
          totalBalance: totalBalance,
          totalOpening: totalOpening,
        ),
      );
    }

    return DailyReportData(
      from: from,
      to: to,
      buckets: validBuckets,
      includeOpening: includeOpening,
      includeCustomer: includeCustomer,
      warehouses: whs,
      rows: rows,
      warehouseTotals: {
        for (final entry in whTotals.entries)
          entry.key: DailyWarehouseCell(
            inQty: entry.value.inQty,
            outQty: entry.value.outQty,
            balance: entry.value.balance,
            opening: entry.value.opening,
          ),
      },
      grandIn: grandIn,
      grandOut: grandOut,
      grandBalance: grandBalance,
      grandOpening: grandOpening,
      totalsByUnit: [
        for (final e in unitAgg.entries)
          DailyUnitTotal(
            unit: e.key,
            itemsCount: e.value.items,
            inQty: e.value.inQty,
            outQty: e.value.outQty,
            balance: e.value.balance,
            opening: e.value.opening,
          ),
      ],
    );
  }

  // ================= قوالب وأسعار وأهداف التقارير الذكية =================

  Future<List<Map<String, Object?>>> listSmartProfiles() async {
    final db = await InventoryDb.instance.database;
    final profiles = await db.query('smart_profiles', orderBy: 'id');
    final out = <Map<String, Object?>>[];
    for (final p in profiles) {
      final items = await db.rawQuery(
        '''
        SELECT m.id, m.role, m.item_id, m.source_kind,
               i.name AS itemName, i.code AS itemCode, i.base_unit AS baseUnit
        FROM smart_profile_items m
        JOIN items i ON i.id = m.item_id
        WHERE m.profile_id = ? AND m.active = 1
        ORDER BY m.id
      ''',
        [p['id']],
      );
      out.add({...p, 'items': items});
    }
    return out;
  }

  static bool _rolesConflict(String left, String right) {
    if (left == right) return false;
    if (left == 'raw_return') {
      return right != 'raw_new' && right != 'raw_reworked';
    }
    if (right == 'raw_return') {
      return left != 'raw_new' && left != 'raw_reworked';
    }
    return true;
  }

  Future<int> saveSmartProfile({
    int? id,
    required String name,
    String sizeLabel = '',
    int tolerance = 0,
    List<Map<String, Object?>> items = const [],
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('اسم قالب التقارير الذكية مطلوب');
    }
    if (tolerance < 0) {
      throw const FormatException('سماحية الفرق لا يمكن أن تكون سالبة');
    }

    // التحقق من عدم تضارب الأدوار على الصنف نفسه كما في smart-reports.js
    final rolesByItem = <int, Set<String>>{};
    final rolesByItemSource = <String, Set<String>>{};
    final seen = <String>{};
    final normalized = <({String role, int itemId, String sourceKind})>[];
    for (final m in items) {
      final role = _str(m['role']).trim();
      final sourceKind = _str(m['source_kind']).trim();
      final itemId = _int(m['item_id']);
      if (!smartProfileRoleLabels.containsKey(role)) {
        throw const FormatException('دور الصنف في القالب غير صالح');
      }
      final allowed = smartRoleAllowedSources[role];
      if (allowed == null || !allowed.contains(sourceKind)) {
        throw const FormatException('نوع مستند الربط غير متوافق مع دور الصنف');
      }
      if (itemId <= 0) throw const FormatException('الصنف غير صالح');

      final itemRoles = rolesByItem.putIfAbsent(itemId, () => {});
      if (itemRoles.any((prev) => _rolesConflict(prev, role))) {
        throw const FormatException(
          'لا يمكن ربط الصنف نفسه بأدوار متناقضة داخل القالب',
        );
      }
      itemRoles.add(role);

      final srcKey = '$itemId:$sourceKind';
      final srcRoles = rolesByItemSource.putIfAbsent(srcKey, () => {});
      if (srcRoles.isNotEmpty && !srcRoles.contains(role)) {
        throw const FormatException(
          'لا يمكن ربط الصنف نفسه ونوع المستند نفسه بأدوار مختلفة',
        );
      }
      srcRoles.add(role);

      final uniq = '$role:$itemId:$sourceKind';
      if (seen.add(uniq)) {
        normalized.add((role: role, itemId: itemId, sourceKind: sourceKind));
      }
    }

    final db = await InventoryDb.instance.database;
    return db.transaction((txn) async {
      int profileId;
      if (id != null && id > 0) {
        await txn.update(
          'smart_profiles',
          {
            'name': trimmed,
            'size_label': sizeLabel.trim().isEmpty ? null : sizeLabel.trim(),
            'tolerance': tolerance,
            'updated_at': _now(),
          },
          where: 'id = ?',
          whereArgs: [id],
        );
        profileId = id;
        await txn.delete(
          'smart_profile_items',
          where: 'profile_id = ?',
          whereArgs: [profileId],
        );
      } else {
        profileId = await txn.insert('smart_profiles', {
          'name': trimmed,
          'size_label': sizeLabel.trim().isEmpty ? null : sizeLabel.trim(),
          'tolerance': tolerance,
          'active': 1,
          'updated_at': _now(),
        });
      }
      for (final row in normalized) {
        await txn.insert('smart_profile_items', {
          'profile_id': profileId,
          'role': row.role,
          'item_id': row.itemId,
          'source_kind': row.sourceKind,
          'active': 1,
        });
      }
      return profileId;
    });
  }

  Future<void> deleteSmartProfile(int id) async {
    final db = await InventoryDb.instance.database;
    await db.delete('smart_profiles', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, Object?>>> listSmartPrices(int profileId) async {
    final db = await InventoryDb.instance.database;
    return db.query(
      'smart_prices',
      where: 'profile_id = ?',
      whereArgs: [profileId],
      orderBy: 'valid_from DESC, id DESC',
    );
  }

  Future<int> saveSmartPrice({
    int? id,
    required int profileId,
    required String role,
    required double amount,
    required String validFrom,
    String? validTo,
    String note = '',
  }) async {
    if (!smartPriceRoleLabels.containsKey(role)) {
      throw const FormatException('نوع السعر غير صالح');
    }
    if (amount < 0) throw const FormatException('السعر لا يكون سالباً');
    if (!_validDate(validFrom)) {
      throw const FormatException('تاريخ بداية الصلاحية غير صالح');
    }
    final cleanTo = validTo?.trim() ?? '';
    if (cleanTo.isNotEmpty &&
        (!_validDate(cleanTo) || cleanTo.compareTo(validFrom) < 0)) {
      throw const FormatException('تاريخ نهاية الصلاحية غير صالح');
    }
    final db = await InventoryDb.instance.database;
    final values = {
      'profile_id': profileId,
      'role': role,
      'amount': amount,
      'valid_from': validFrom,
      'valid_to': cleanTo.isEmpty ? null : cleanTo,
      'note': note.trim().isEmpty ? null : note.trim(),
      'updated_at': _now(),
    };
    if (id != null && id > 0) {
      await db.update('smart_prices', values, where: 'id = ?', whereArgs: [id]);
      return id;
    }
    return db.insert('smart_prices', values);
  }

  Future<void> deleteSmartPrice(int id) async {
    final db = await InventoryDb.instance.database;
    await db.delete('smart_prices', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, Object?>>> listSmartTargets(int profileId) async {
    final db = await InventoryDb.instance.database;
    return db.rawQuery(
      '''
      SELECT t.*, i.name AS itemName
      FROM smart_targets t
      LEFT JOIN items i ON i.id = t.item_id
      WHERE t.profile_id = ?
      ORDER BY t.valid_from DESC, t.id DESC
    ''',
      [profileId],
    );
  }

  Future<int> saveSmartTarget({
    int? id,
    required int profileId,
    int? itemId,
    required String condition,
    required double defectRate,
    required String validFrom,
    String? validTo,
    String note = '',
  }) async {
    if (condition != 'new' && condition != 'reworked') {
      throw const FormatException('حالة الخام يجب أن تكون new أو reworked');
    }
    if (defectRate < 0 || defectRate > 1) {
      throw const FormatException(
        'نسبة التالف المستهدفة يجب أن تكون بين 0 و 1',
      );
    }
    if (!_validDate(validFrom)) {
      throw const FormatException('تاريخ بداية الصلاحية غير صالح');
    }
    final cleanTo = validTo?.trim() ?? '';
    if (cleanTo.isNotEmpty &&
        (!_validDate(cleanTo) || cleanTo.compareTo(validFrom) < 0)) {
      throw const FormatException('تاريخ نهاية الصلاحية غير صالح');
    }
    final db = await InventoryDb.instance.database;
    final values = {
      'profile_id': profileId,
      'item_id': itemId,
      'condition': condition,
      'defect_rate': defectRate,
      'valid_from': validFrom,
      'valid_to': cleanTo.isEmpty ? null : cleanTo,
      'note': note.trim().isEmpty ? null : note.trim(),
      'updated_at': _now(),
    };
    if (id != null && id > 0) {
      await db.update(
        'smart_targets',
        values,
        where: 'id = ?',
        whereArgs: [id],
      );
      return id;
    }
    return db.insert('smart_targets', values);
  }

  Future<void> deleteSmartTarget(int id) async {
    final db = await InventoryDb.instance.database;
    await db.delete('smart_targets', where: 'id = ?', whereArgs: [id]);
  }

  Future<double?> _activeSmartPrice(
    int profileId,
    String role,
    String atDate,
  ) async {
    final db = await InventoryDb.instance.database;
    final rows = await db.rawQuery(
      '''
      SELECT amount FROM smart_prices
      WHERE profile_id = ? AND role = ?
        AND valid_from <= ?
        AND (valid_to IS NULL OR valid_to >= ?)
      ORDER BY valid_from DESC, id DESC
      LIMIT 1
    ''',
      [profileId, role, atDate, atDate],
    );
    if (rows.isEmpty) return null;
    return _double(rows.first['amount']);
  }

  /// تشغيل تقرير مطابقة الإنتاج والتكاليف الذكي (مطابق لـ runProductionReport).
  Future<ReportResult> runSmartProductionReport({
    required int profileId,
    String dateFrom = '',
    String dateTo = '',
    int? warehouseId,
    bool closed = true,
  }) async {
    final db = await InventoryDb.instance.database;
    final profiles = await listSmartProfiles();
    final profile = profiles.firstWhere(
      (p) => _int(p['id']) == profileId,
      orElse: () =>
          throw const FormatException('قالب التقارير الذكية غير موجود'),
    );
    final mappings = (profile['items'] as List).cast<Map<String, Object?>>();
    final roleMap = <String, String>{};
    for (final m in mappings) {
      roleMap['${_int(m['item_id'])}:${_str(m['source_kind'])}'] = _str(
        m['role'],
      );
    }

    final where = <String>[
      "d.kind IN ('prod_issue', 'prod_receipt')",
      'd.batch_id IS NULL',
    ];
    final args = <Object?>[];
    if (_validDate(dateFrom)) {
      where.add('d.doc_date >= ?');
      args.add(dateFrom);
    }
    if (_validDate(dateTo)) {
      where.add('d.doc_date <= ?');
      args.add(dateTo);
    }
    if (warehouseId != null) {
      where.add('COALESCE(l.warehouse_id, d.warehouse_id) = ?');
      args.add(warehouseId);
    }

    final lines = await db.rawQuery('''
      SELECT d.kind, d.doc_date, l.item_id, l.pieces, l.bucket,
             i.name AS itemName, i.base_unit AS baseUnit
      FROM doc_lines l
      JOIN documents d ON d.id = l.document_id
      JOIN items i ON i.id = l.item_id
      WHERE ${where.join(' AND ')}
    ''', args);

    var rawNew = 0;
    var rawReworked = 0;
    var rawReturn = 0;
    var good = 0;
    var defectPre = 0;
    var defectPost = 0;
    var unmapped = 0;

    for (final line in lines) {
      final key = '${_int(line['item_id'])}:${_str(line['kind'])}';
      final role = roleMap[key];
      final pieces = _int(line['pieces']);
      switch (role) {
        case 'raw_new':
          rawNew += pieces;
        case 'raw_reworked':
          rawReworked += pieces;
        case 'raw_return':
          rawReturn += pieces;
        case 'good':
          if (_str(line['bucket']) == 'defect') {
            defectPost += pieces;
          } else {
            good += pieces;
          }
        case 'defect_pre':
          defectPre += pieces;
        case 'defect_post':
          defectPost += pieces;
        case 'excluded':
          break;
        default:
          unmapped++;
      }
    }

    final issued = rawNew + rawReworked;
    final accounted = good + defectPre + defectPost + rawReturn;
    final difference = issued - accounted;
    final producedBase = good + defectPre + defectPost;
    final yieldRate = issued > 0 ? (good / issued) * 100 : 0.0;
    final defectRate = producedBase > 0
        ? ((defectPre + defectPost) / producedBase) * 100
        : 0.0;

    final priceDate = _validDate(dateTo) ? dateTo : _today();
    final newCost = await _activeSmartPrice(
      profileId,
      'raw_new_cost',
      priceDate,
    );
    final reworkedCost = await _activeSmartPrice(
      profileId,
      'raw_reworked_cost',
      priceDate,
    );
    final goodPrice = await _activeSmartPrice(
      profileId,
      'good_sale_price',
      priceDate,
    );

    final rawCost =
        (rawNew * (newCost ?? 0)) +
        (rawReworked * (reworkedCost ?? newCost ?? 0));
    final prodValue = good * (goodPrice ?? 0);
    final margin = prodValue - rawCost;

    if (_validDate(dateFrom) && _validDate(dateTo)) {
      await db.rawInsert(
        '''
        INSERT INTO smart_periods(profile_id, date_from, date_to, is_closed, mapping_json, updated_at)
        VALUES(?, ?, ?, ?, ?, ?)
        ON CONFLICT(profile_id, date_from, date_to) DO UPDATE SET
          is_closed = excluded.is_closed,
          mapping_json = excluded.mapping_json,
          updated_at = excluded.updated_at
      ''',
        [
          profileId,
          dateFrom,
          dateTo,
          closed ? 1 : 0,
          jsonEncode(
            mappings
                .map(
                  (m) => {
                    'role': m['role'],
                    'item_id': m['item_id'],
                    'source_kind': m['source_kind'],
                  },
                )
                .toList(),
          ),
          _now(),
        ],
      );
    }

    final tolerance = _int(profile['tolerance']);
    final diffStatus = !closed && difference > 0
        ? 'خام تحت التشغيل (مفتوحة)'
        : difference.abs() <= tolerance
        ? 'مطابق ضمن السماحية'
        : (difference > 0 ? 'عجز غير مفسر' : 'زيادة');

    return ReportResult(
      title: 'التقرير الذكي للإنتاج — ${profile['name']}',
      columns: const ['البند', 'القيمة', 'ملاحظة'],
      rows: [
        ['خام جديد مصروف', '$rawNew', ''],
        ['خام محرز مصروف', '$rawReworked', ''],
        ['إجمالي الخام المصروف', '$issued', ''],
        [
          'المنتج السليم',
          '$good',
          '${yieldRate.toStringAsFixed(1)}% نسبة الإنتاج',
        ],
        ['تالف قبل الإنتاج', '$defectPre', ''],
        [
          'تالف بعد الإنتاج',
          '$defectPost',
          '${defectRate.toStringAsFixed(1)}% نسبة التالف',
        ],
        ['خام مرتجع', '$rawReturn', ''],
        ['إجمالي الكمية المفسرة', '$accounted', ''],
        ['الفرق (المصروف - المفسر)', '$difference', diffStatus],
        if (newCost != null || reworkedCost != null)
          ['تكلفة الخام التقديرية', formatMoney(rawCost), 'عند $priceDate'],
        if (goodPrice != null)
          ['قيمة المنتج السليم', formatMoney(prodValue), 'عند $priceDate'],
        if (goodPrice != null && (newCost != null || reworkedCost != null))
          ['هامش الإنتاج التقديري', formatMoney(margin), ''],
        if (unmapped > 0)
          ['سطور غير مربوطة بالقالب', '$unmapped', 'اربطها من إعدادات القالب'],
      ],
      totals: {
        'المصروف': '$issued',
        'السليم': '$good',
        'التالف': '${defectPre + defectPost}',
        'الفرق': '$difference',
      },
    );
  }

  /// تقارير المبيعات والعملاء والترتيب والخطط المستقبلية الذكية.
  Future<ReportResult> runSmartSalesReport({
    required String page, // ready | customers | ranking | plans
    String dateFrom = '',
    String dateTo = '',
    int horizonDays = 30,
  }) async {
    final db = await InventoryDb.instance.database;
    final where = <String>[
      "d.kind IN ('sale', 'sale_return')",
      'd.batch_id IS NULL',
    ];
    final args = <Object?>[];
    if (_validDate(dateFrom)) {
      where.add('d.doc_date >= ?');
      args.add(dateFrom);
    }
    if (_validDate(dateTo)) {
      where.add('d.doc_date <= ?');
      args.add(dateTo);
    }

    if (page == 'customers') {
      final rows = await db.rawQuery('''
        SELECT COALESCE(p.name, 'غير محدد') AS partyName,
               COUNT(DISTINCT d.id) AS docsCount,
               SUM(CASE WHEN d.kind='sale' THEN l.pieces ELSE 0 END) AS sold,
               SUM(CASE WHEN d.kind='sale_return' THEN l.pieces ELSE 0 END) AS returned,
               SUM(CASE WHEN d.kind='sale' THEN l.pieces ELSE -l.pieces END) AS netQty
        FROM doc_lines l
        JOIN documents d ON d.id = l.document_id
        LEFT JOIN parties p ON p.id = d.party_id
        WHERE ${where.join(' AND ')}
        GROUP BY d.party_id, partyName
        ORDER BY netQty DESC
      ''', args);
      return ReportResult(
        title: 'تحليل العملاء الذكي',
        columns: const ['العميل', 'المستندات', 'المبيعات', 'المرتجع', 'الصافي'],
        rows: [
          for (final r in rows)
            [
              _str(r['partyName']),
              '${_int(r['docsCount'])}',
              '${_int(r['sold'])}',
              '${_int(r['returned'])}',
              '${_int(r['netQty'])}',
            ],
        ],
      );
    }

    if (page == 'plans') {
      final end = _validDate(dateTo) ? dateTo : _today();
      final endDate = DateTime.tryParse(end) ?? DateTime.now();
      final startWindow = endDate
          .subtract(Duration(days: horizonDays - 1))
          .toIso8601String()
          .substring(0, 10);
      final rows = await db.rawQuery(
        '''
        SELECT i.code, i.name, i.base_unit,
               MIN(d.doc_date) AS firstDate,
               SUM(CASE WHEN d.doc_date BETWEEN ? AND ? THEN
                 (CASE WHEN d.kind='sale' THEN l.pieces ELSE -l.pieces END)
               ELSE 0 END) AS windowNet
        FROM doc_lines l
        JOIN documents d ON d.id = l.document_id
        JOIN items i ON i.id = l.item_id
        WHERE d.kind IN ('sale', 'sale_return') AND d.batch_id IS NULL AND d.doc_date <= ?
        GROUP BY i.id, i.code, i.name, i.base_unit
        ORDER BY windowNet DESC, i.name
      ''',
        [startWindow, end, end],
      );

      final out = <List<String>>[];
      for (final r in rows) {
        final first = DateTime.tryParse(_str(r['firstDate']));
        final historyDays = first == null
            ? 0
            : endDate.difference(first).inDays + 1;
        final net = _int(r['windowNet']);
        final enough = historyDays >= horizonDays;
        final daily = enough ? net / horizonDays : 0.0;
        final baseForecast = enough ? (daily * horizonDays).round() : null;
        out.add([
          _str(r['code']),
          _str(r['name']),
          _str(r['base_unit']),
          '$historyDays يوم',
          baseForecast == null
              ? 'بيانات غير كافية'
              : '${(baseForecast * 0.9).round()}',
          baseForecast == null ? '—' : '$baseForecast',
          baseForecast == null ? '—' : '${(baseForecast * 1.1).round()}',
        ]);
      }
      return ReportResult(
        title: 'الخطط المستقبلية ($horizonDays يوماً)',
        columns: const [
          'الكود',
          'الصنف',
          'الوحدة',
          'التاريخ المتاح',
          'محافظ',
          'أساسي',
          'متفائل',
        ],
        rows: out,
        landscape: true,
      );
    }

    // ready أو ranking
    final rows = await db.rawQuery('''
      SELECT i.code, i.name, i.base_unit,
             SUM(CASE WHEN d.kind='sale' THEN l.pieces ELSE 0 END) AS sold,
             SUM(CASE WHEN d.kind='sale_return' THEN l.pieces ELSE 0 END) AS returned,
             SUM(CASE WHEN d.kind='sale' THEN l.pieces ELSE -l.pieces END) AS netQty
      FROM doc_lines l
      JOIN documents d ON d.id = l.document_id
      JOIN items i ON i.id = l.item_id
      WHERE ${where.join(' AND ')}
      GROUP BY i.id, i.code, i.name, i.base_unit
      ORDER BY netQty DESC
    ''', args);
    var totalSold = 0;
    var totalRet = 0;
    for (final r in rows) {
      totalSold += _int(r['sold']);
      totalRet += _int(r['returned']);
    }
    return ReportResult(
      title: page == 'ranking'
          ? 'ترتيب الأصناف بالمبيعات'
          : 'ملخص المبيعات والمرتجع الذكي',
      columns: const [
        'الترتيب',
        'الكود',
        'الصنف',
        'الوحدة',
        'المبيعات',
        'المرتجع',
        'الصافي',
      ],
      rows: [
        for (var idx = 0; idx < rows.length; idx++)
          [
            '${idx + 1}',
            _str(rows[idx]['code']),
            _str(rows[idx]['name']),
            _str(rows[idx]['base_unit']),
            '${_int(rows[idx]['sold'])}',
            '${_int(rows[idx]['returned'])}',
            '${_int(rows[idx]['netQty'])}',
          ],
      ],
      totals: {
        'المبيعات': '$totalSold',
        'المرتجع': '$totalRet',
        'الصافي': '${totalSold - totalRet}',
      },
    );
  }
}
