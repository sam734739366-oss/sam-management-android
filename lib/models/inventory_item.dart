/// صنف مخزون مع رصيده المحسوب من الحركات.
class InventoryItem {
  const InventoryItem({
    required this.id,
    required this.name,
    required this.unit,
    required this.totalIn,
    required this.totalOut,
    required this.createdAt,
  });

  final int id;
  final String name;
  final String unit;
  final double totalIn;
  final double totalOut;
  final String createdAt;

  double get balance => totalIn - totalOut;

  factory InventoryItem.fromMap(Map<String, Object?> map) {
    return InventoryItem(
      id: (map['id'] as num).toInt(),
      name: map['name'] as String,
      unit: (map['unit'] as String?)?.trim().isNotEmpty == true
          ? map['unit'] as String
          : 'قطعة',
      totalIn: (map['total_in'] as num?)?.toDouble() ?? 0,
      totalOut: (map['total_out'] as num?)?.toDouble() ?? 0,
      createdAt: map['created_at'] as String? ?? '',
    );
  }
}

/// حركة دخول أو خروج واحدة على صنف.
class StockMovement {
  const StockMovement({
    required this.id,
    required this.itemId,
    required this.type,
    required this.quantity,
    required this.note,
    required this.date,
  });

  final int id;
  final int itemId;

  /// 'in' = دخول بضاعة ، 'out' = خروج بضاعة
  final String type;
  final double quantity;
  final String note;
  final String date;

  bool get isIn => type == 'in';

  factory StockMovement.fromMap(Map<String, Object?> map) {
    return StockMovement(
      id: (map['id'] as num).toInt(),
      itemId: (map['item_id'] as num).toInt(),
      type: map['type'] as String,
      quantity: (map['quantity'] as num).toDouble(),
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
