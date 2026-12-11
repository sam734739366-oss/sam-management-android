import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warehouse_inventory_app/app/app_theme.dart';

double _contrast(Color foreground, Color background) {
  final first = foreground.computeLuminance();
  final second = background.computeLuminance();
  final lighter = first > second ? first : second;
  final darker = first > second ? second : first;
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  test('ألوان الثيم تطابق متغيرات سطح المكتب v0.15.0', () {
    final theme = buildSamTheme();
    expect(theme.colorScheme.primary.toARGB32(), 0xFF115E59);
    expect(theme.colorScheme.secondary.toARGB32(), 0xFFB45309);
    expect(theme.scaffoldBackgroundColor.toARGB32(), 0xFFF2F6F4);
    expect(theme.colorScheme.surface.toARGB32(), 0xFFFFFFFF);
    expect(theme.colorScheme.onSurface.toARGB32(), 0xFF132A2E);
    expect(theme.colorScheme.outlineVariant.toARGB32(), 0xFFD3E2DC);
    expect(theme.textTheme.bodyMedium?.fontFamily, 'Tajawal');
    expect(theme.textTheme.bodyMedium?.color, SamColors.ink);
  });

  test('النصوص والأزرار تحافظ على تباين مقروء فوق الخلفيات', () {
    final theme = buildSamTheme();
    final button = theme.filledButtonTheme.style!;
    final disabledForeground = button.foregroundColor!.resolve({
      WidgetState.disabled,
    })!;
    final disabledBackground = button.backgroundColor!.resolve({
      WidgetState.disabled,
    })!;

    expect(
      _contrast(theme.colorScheme.onPrimary, theme.colorScheme.primary),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrast(theme.colorScheme.onSurface, theme.colorScheme.surface),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrast(disabledForeground, disabledBackground),
      greaterThanOrEqualTo(4.5),
    );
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
