/// مخزن كما في تطبيق سطح المكتب: كود واسم ونوع (رئيسي/فرعي) وموقع.
class Warehouse {
  const Warehouse({
    required this.id,
    required this.uuid,
    required this.code,
    required this.name,
    required this.kind,
    required this.location,
    required this.note,
    required this.isActive,
    required this.updatedAt,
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
      kind: (map['kind'] as String?) ?? 'main',
      location: (map['location'] as String?) ?? '',
      note: (map['note'] as String?) ?? '',
      isActive: ((map['is_active'] as num?)?.toInt() ?? 1) == 1,
      updatedAt: (map['updated_at'] as String?) ?? '',
    );
  }
}

/// صنف مخزون مع رصيده المحسوب من الحركات.
/// الوحدة الأساسية في الجدول اسمها unit، وتُصدَّر باسم base_unit للمزامنة
/// توافقاً مع حقل سطح المكتب.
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

  /// صافي رصيد البضاعة التالفة/المعيبة (bucket = defect) منفصلاً عن الجيد.
  final double defectBalance;
  final String createdAt;

  double get balance => totalIn - totalOut;

  factory InventoryItem.fromMap(Map<String, Object?> map) {
    return InventoryItem(
      id: (map['id'] as num).toInt(),
      uuid: (map['uuid'] as String?) ?? '',
      code: (map['code'] as String?) ?? '',
      name: map['name'] as String,
      unit: ((map['unit'] ?? map['base_unit']) as String?)?.trim().isNotEmpty == true
          ? (map['unit'] ?? map['base_unit']) as String
          : 'قطعة',
      category: (map['category'] as String?) ?? '',
      piecesPerCarton: (map['pieces_per_carton'] as num?)?.toInt() ?? 0,
      piecesPerBag: (map['pieces_per_bag'] as num?)?.toInt() ?? 0,
      totalIn: (map['total_in'] as num?)?.toDouble() ?? 0,
      totalOut: (map['total_out'] as num?)?.toDouble() ?? 0,
      defectBalance: (map['defect_balance'] as num?)?.toDouble() ?? 0,
      createdAt: map['created_at'] as String? ?? '',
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
  });

  final int id;
  final String uuid;
  final int itemId;
  final int warehouseId;
  final String warehouseName;

  /// 'in' = دخول بضاعة ، 'out' = خروج بضاعة
  final String type;

  /// 'good' بضاعة جيدة ، 'defect' بضاعة تالفة (نفس قيم سطح المكتب)
  final String bucket;

  /// الكمية بالقطع (الكمية الكلية بعد احتساب الكراتين والأكياس)
  final double quantity;
  final double cartonQty;
  final double bagQty;
  final String note;
  final String date;

  bool get isIn => type == 'in';
  bool get isDefect => bucket == 'defect';

  factory StockMovement.fromMap(Map<String, Object?> map) {
    return StockMovement(
      id: (map['id'] as num).toInt(),
      uuid: (map['uuid'] as String?) ?? '',
      itemId: (map['item_id'] as num).toInt(),
      warehouseId: (map['warehouse_id'] as num?)?.toInt() ?? 0,
      warehouseName: (map['warehouse_name'] as String?) ?? '',
      type: map['type'] as String,
      bucket: (map['bucket'] as String?) ?? 'good',
      quantity: (map['quantity'] as num).toDouble(),
      cartonQty: (map['carton_qty'] as num?)?.toDouble() ?? 0,
      bagQty: (map['bag_qty'] as num?)?.toDouble() ?? 0,
      note: (map['note'] as String?) ?? '',
      date: map['date'] as String? ?? '',
    );
  }
}

/// تنسيق الكمية: 50.0 تظهر 50 ، و 12.5 تظهر 12.5
String formatQty(double value) {
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toString();
}
