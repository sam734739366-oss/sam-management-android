import 'package:flutter_test/flutter_test.dart';
import 'package:warehouse_inventory_app/db/sam_auth.dart';
import 'package:warehouse_inventory_app/models/inventory_item.dart';
import 'package:warehouse_inventory_app/models/sam_doc.dart';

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

  test('تنسيق المبالغ النصية يقبل الفواصل ويعيدها', () {
    expect(formatMoney(1234567), '1,234,567');
    expect(formatMoney(-2500), '-2,500');
    expect(parseMoney('1,234.5'), 1234.5);
    expect(parseMoney('٣'), 0);
  });

  test('أنواع المستندات تطابق بادئات سطح المكتب وإشاراتها', () {
    expect(samDocKindOf('purchase')!.prefix, 'PUR');
    expect(samDocKindOf('sale')!.sign, -1);
    expect(samDocKindOf('sale_return')!.sign, 1);
    expect(samDocKindOf('purchase_return')!.sign, -1);
    expect(samDocKindOf('transfer')!.sign, 0);
    expect(samDocKindOf('prod_issue')!.prefix, 'PRI');
    expect(samDocKindOf('prod_receipt')!.prefix, 'PRC');
    expect(samDocKindOf('gate_in')!.prefix, 'GIN');
    expect(samDocKindOf('gate_out')!.prefix, 'GOT');
    expect(samDocKindOf('adjustment')!.prefix, 'ADJ');
    expect(samDocKindOf('tolling_in')!.prefix, 'TOL');
    expect(samDocKindLabel('opening'), 'رصيد افتتاحي');
  });

  test('scrypt يتحقق من كلمة المرور بنفس صيغة سطح المكتب', () {
    const salt = '00112233445566778899aabbccddeeff';
    final hash = SamAuth.hashPassword('admin123', salt);
    expect(hash.length, 128);
    expect(SamAuth.verify('admin123', salt, hash), isTrue);
    expect(SamAuth.verify('wrong', salt, hash), isFalse);
  });
}
