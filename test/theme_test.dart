import 'package:flutter_test/flutter_test.dart';
import 'package:warehouse_inventory_app/app/app_theme.dart';

void main() {
  test('ألوان الثيم تطابق متغيرات سطح المكتب v0.15.0', () {
    final theme = buildSamTheme();
    expect(theme.colorScheme.primary.toARGB32(), 0xFF0F766E);
    expect(theme.colorScheme.secondary.toARGB32(), 0xFFB45309);
    expect(theme.scaffoldBackgroundColor.toARGB32(), 0xFFF2F6F4);
    expect(theme.colorScheme.surface.toARGB32(), 0xFFFFFFFF);
    expect(theme.colorScheme.onSurface.toARGB32(), 0xFF132A2E);
    expect(theme.colorScheme.outlineVariant.toARGB32(), 0xFFD3E2DC);
    expect(theme.textTheme.bodyMedium?.fontFamily, 'Tajawal');
  });

  test('ألوان أنواع المستندات كما في سطح المكتب', () {
    expect(docKindColor('purchase').toARGB32(), 0xFF0F766E);
    expect(docKindColor('sale').toARGB32(), 0xFFB45309);
    expect(docKindColor('sale_return').toARGB32(), 0xFF7C3AED);
    expect(docKindColor('purchase_return').toARGB32(), 0xFFBE123C);
    expect(docKindColor('transfer').toARGB32(), 0xFF4338CA);
    expect(docKindColor('unknown').toARGB32(), 0xFF475569);
  });
}
