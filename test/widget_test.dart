import 'package:flutter_test/flutter_test.dart';
import 'package:warehouse_inventory_app/models/inventory_item.dart';
import 'package:warehouse_inventory_app/sync/desktop_converter.dart';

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

  test('تحويلات توافق sam.db تحافظ على إشارة الحركة والنوع', () {
    expect(DesktopConverter.pieceDeltaFor('in', 50), 50);
    expect(DesktopConverter.pieceDeltaFor('out', 12), -12);
    expect(DesktopConverter.androidTypeForDelta(-1), 'out');
    expect(DesktopConverter.androidTypeForDelta(0), 'in');
    expect(DesktopConverter.androidTypeForDelta(7), 'in');
    expect(DesktopConverter.desktopDocTypeFor('in'), 'opening');
    expect(DesktopConverter.desktopDocTypeFor('out'), 'adjustment');
  });
}
