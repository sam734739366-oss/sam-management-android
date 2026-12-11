import 'dart:convert';

/// مخزن كما في تطبيق سطح المكتب: كود واسم ونوع وموقع.
class Warehouse {
  const Warehouse({
    required this.id,
    this.uuid = '',
    required this.code,
    required this.name,
    this.kind = 'sub',
    this.location = '',
    this.note = '',
    this.isActive = true,
    this.updatedAt = '',
  });

  final int id;
  final String uuid;
  final String code;
  final String name;

  /// 'main' رئيسي ، 'sub' فرعي (نفس قيم سطح المكتب)
  final String kind;
  final String location;
  final String note;
  final bool isActive;
  final String updatedAt;

  String get kindLabel => kind == 'sub' ? 'فرعي' : 'رئيسي';

  factory Warehouse.fromMap(Map<String, Object?> map) {
    return Warehouse(
      id: (map['id'] as num).toInt(),
      uuid: (map['uuid'] as String?) ?? '',
      code: (map['code'] as String?) ?? '',
      name: (map['name'] as String?) ?? '',
      kind: (map['kind'] as String?) ?? 'sub',
      location: (map['location'] as String?) ?? '',
      note: (map['note'] as String?) ?? '',
      isActive: ((map['is_active'] as num?)?.toInt() ?? 1) == 1,
      updatedAt: (map['updated_at'] as String?) ?? '',
    );
  }
}

/// صنف مخزون مع رصيده المحسوب من الحركات.
class InventoryItem {
  const InventoryItem({
    required this.id,
    required this.name,
    required this.unit,
    required this.totalIn,
    required this.totalOut,
    required this.createdAt,
    this.uuid = '',
    this.code = '',
    this.category = '',
    this.piecesPerCarton = 0,
    this.piecesPerBag = 0,
    this.defectBalance = 0,
    this.unitLabel = '',
    this.unitPieces = 0,
    this.minGoodAlert = 0,
    this.maxDefectAlert = 0,
    this.isActive = true,
    this.image = '',
  });

  final int id;
  final String uuid;
  final String code;
  final String name;
  final String unit;
  final String category;
  final int piecesPerCarton;
  final int piecesPerBag;
  final double totalIn;
  final double totalOut;

  /// صافي رصيد البضاعة التالفة/المعيبة (bucket = defect).
  final double defectBalance;
  final String createdAt;
  final String unitLabel;
  final int unitPieces;
  final int minGoodAlert;
  final int maxDefectAlert;
  final bool isActive;
  final String image;

  double get balance => totalIn - totalOut;

  /// إجمالي الرصيد بكل الحالات (جيد + تالف).
  double get totalBalance => balance + defectBalance;

  bool get belowMin => minGoodAlert > 0 && balance <= minGoodAlert;

  factory InventoryItem.fromMap(Map<String, Object?> map) {
    return InventoryItem(
      id: (map['id'] as num).toInt(),
      uuid: (map['uuid'] as String?) ?? '',
      code: (map['code'] as String?) ?? '',
      name: (map['name'] as String?) ?? '',
      unit:
          ((map['unit'] ?? map['base_unit']) as String?)?.trim().isNotEmpty ==
              true
          ? (map['unit'] ?? map['base_unit']) as String
          : 'حبة',
      category: (map['category'] as String?) ?? '',
      piecesPerCarton: (map['pieces_per_carton'] as num?)?.toInt() ?? 0,
      piecesPerBag: (map['pieces_per_bag'] as num?)?.toInt() ?? 0,
      totalIn: (map['total_in'] as num?)?.toDouble() ?? 0,
      totalOut: (map['total_out'] as num?)?.toDouble() ?? 0,
      defectBalance: (map['defect_balance'] as num?)?.toDouble() ?? 0,
      createdAt: (map['created_at'] as String?) ?? '',
      unitLabel: (map['unit_label'] as String?) ?? '',
      unitPieces: (map['unit_pieces'] as num?)?.toInt() ?? 0,
      minGoodAlert: (map['min_good_alert'] as num?)?.toInt() ?? 0,
      maxDefectAlert: (map['max_defect_alert'] as num?)?.toInt() ?? 0,
      isActive: ((map['is_active'] as num?)?.toInt() ?? 1) == 1,
      image: (map['image'] as String?) ?? '',
    );
  }
}

/// حركة دخول أو خروج واحدة على صنف ومخزن.
class StockMovement {
  const StockMovement({
    required this.id,
    required this.itemId,
    required this.type,
    required this.quantity,
    required this.note,
    required this.date,
    this.uuid = '',
    this.warehouseId = 0,
    this.warehouseName = '',
    this.bucket = 'good',
    this.cartonQty = 0,
    this.bagQty = 0,
    this.docNo = '',
    this.docType = '',
  });

  final int id;
  final String uuid;
  final int itemId;
  final int warehouseId;
  final String warehouseName;

  /// 'in' = دخول بضاعة ، 'out' = خروج بضاعة
  final String type;

  /// 'good' بضاعة جيدة ، 'defect' بضاعة تالفة
  final String bucket;

  /// الكمية بالقطع (الكمية الكلية بعد احتساب الكراتين والأكياس)
  final double quantity;
  final double cartonQty;
  final double bagQty;
  final String note;
  final String date;
  final String docNo;
  final String docType;

  bool get isIn => type == 'in';
  bool get isDefect => bucket == 'defect';

  factory StockMovement.fromMap(Map<String, Object?> map) {
    final delta = (map['piece_delta'] as num?)?.toDouble();
    final type = (map['type'] as String?) ?? ((delta ?? 0) < 0 ? 'out' : 'in');
    return StockMovement(
      id: (map['id'] as num).toInt(),
      uuid: (map['uuid'] as String?) ?? '',
      itemId: (map['item_id'] as num).toInt(),
      warehouseId: (map['warehouse_id'] as num?)?.toInt() ?? 0,
      warehouseName: (map['warehouse_name'] as String?) ?? '',
      type: type,
      bucket: (map['bucket'] as String?) ?? 'good',
      quantity: (map['quantity'] as num?)?.toDouble() ?? (delta ?? 0).abs(),
      cartonQty: (map['carton_qty'] as num?)?.toDouble() ?? 0,
      bagQty: (map['bag_qty'] as num?)?.toDouble() ?? 0,
      note: (map['note'] as String?) ?? '',
      date: ((map['date'] ?? map['move_date']) as String?) ?? '',
      docNo: (map['doc_no'] as String?) ?? '',
      docType: (map['doc_type'] as String?) ?? '',
    );
  }
}

/// عميل / مورد / كلاهما.
class Party {
  const Party({
    required this.id,
    required this.name,
    this.phone = '',
    this.type = 'customer',
    this.notes = '',
    this.isActive = true,
  });

  final int id;
  final String name;
  final String phone;

  /// customer | supplier | both
  final String type;
  final String notes;
  final bool isActive;

  String get typeLabel {
    switch (type) {
      case 'supplier':
        return 'مورد';
      case 'both':
        return 'عميل ومورد';
      default:
        return 'عميل';
    }
  }

  factory Party.fromMap(Map<String, Object?> map) => Party(
    id: (map['id'] as num).toInt(),
    name: (map['name'] as String?) ?? '',
    phone: (map['phone'] as String?) ?? '',
    type: (map['type'] as String?) ?? 'customer',
    notes: (map['notes'] as String?) ?? '',
    isActive: ((map['is_active'] as num?)?.toInt() ?? 1) == 1,
  );
}

const List<String> samAllScreens = [
  'dashboard',
  'items',
  'warehouses',
  'parties',
  'transactions',
  'production',
  'daily',
  'reports',
  'templates',
  'fiscal',
  'settings',
];

const Map<String, String> samScreenLabels = {
  'dashboard': 'لوحة التحكم',
  'items': 'الأصناف',
  'warehouses': 'المخازن',
  'parties': 'العملاء والموردون',
  'transactions': 'العمليات',
  'production': 'الإنتاج',
  'daily': 'التقرير اليومي',
  'reports': 'التقارير',
  'templates': 'قوالب الطباعة',
  'fiscal': 'السنوات المالية',
  'settings': 'الإعدادات',
};

const Map<String, String> samPermLabels = {
  'view': 'عرض',
  'add': 'إضافة',
  'edit': 'تعديل',
  'delete': 'حذف نهائي',
};

/// مستخدم النظام بصلاحياته (نفس بنية users في سطح المكتب).
class SamUser {
  const SamUser({
    required this.id,
    required this.username,
    this.fullName = '',
    this.role = 'user',
    this.isActive = true,
    this.screens = const [],
    this.perms = const {},
    this.lastLogin = '',
  });

  final int id;
  final String username;
  final String fullName;
  final String role;
  final bool isActive;
  final List<String> screens;
  final Map<String, bool> perms;
  final String lastLogin;

  bool get isAdmin => role == 'admin';

  String get displayName => fullName.trim().isEmpty ? username : fullName;

  bool canView(String screen) {
    if (!isActive) return false;
    if (isAdmin) return true;
    if (screens.contains(screen)) return true;
    final normalized = switch (screen) {
      'daily' => 'reports',
      'templates' => 'reports',
      'fiscal' => 'settings',
      _ => screen,
    };
    return screens.contains(normalized);
  }

  bool can(String action) {
    if (!isActive) return false;
    if (isAdmin) return true;
    return perms[action] == true;
  }

  factory SamUser.fromMap(Map<String, Object?> map) {
    List<String> screens = [];
    Map<String, bool> perms = {};
    final rawScreens = map['screens'];
    if (rawScreens is String && rawScreens.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawScreens);
        if (decoded is List) {
          screens = decoded.map((e) => e.toString()).toList();
        }
      } catch (_) {}
    }
    final rawPerms = map['perms'];
    if (rawPerms is String && rawPerms.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawPerms);
        if (decoded is Map) {
          perms = decoded.map((k, v) => MapEntry(k.toString(), v == true));
        }
      } catch (_) {}
    }
    return SamUser(
      id: (map['id'] as num).toInt(),
      username: (map['username'] as String?) ?? '',
      fullName: (map['full_name'] as String?) ?? '',
      role: (map['role'] as String?) ?? 'user',
      isActive: ((map['is_active'] as num?)?.toInt() ?? 1) == 1,
      screens: screens,
      perms: perms,
      lastLogin: (map['last_login'] as String?) ?? '',
    );
  }
}

/// تنسيق الكمية: 50.0 تظهر 50 ، و 12.5 تظهر 12.5
String formatQty(double value) {
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toString();
}

/// تنسيق المبالغ النصية كما يكتبها المستخدم في سطح المكتب.
String formatMoney(num value) {
  final rounded = value.round();
  final text = rounded.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    if (i > 0 && (text.length - i) % 3 == 0) buffer.write(',');
    buffer.write(text[i]);
  }
  return '${rounded < 0 ? '-' : ''}$buffer';
}

double parseMoney(dynamic value) {
  if (value == null) return 0;
  if (value is num) return value.toDouble();
  final cleaned = value
      .toString()
      .replaceAll(',', '')
      .replaceAll('٫', '.')
      .trim();
  return double.tryParse(cleaned) ?? 0;
}
