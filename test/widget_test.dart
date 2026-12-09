import 'package:flutter_test/flutter_test.dart';
import 'package:warehouse_inventory_app/models/inventory_item.dart';

void main() {
  test('formatQty يعرض الأعداد الصحيحة بلا كسور', () {
    expect(formatQty(50), '50');
    expect(formatQty(0), '0');
    expect(formatQty(12.5), '12.5');
  });

  test('رصيد الصنف = الدخول - الخروج', () {
    const item = InventoryItem(
      id: 1,
      name: 'سكر',
      unit: 'كيس',
      totalIn: 50,
      totalOut: 12,
      createdAt: '',
    );
    expect(item.balance, 38);
  });
}
