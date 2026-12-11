import 'package:flutter_test/flutter_test.dart';
import 'package:warehouse_inventory_app/services/update_service.dart';

void main() {
  group('فحص التحديثات', () {
    test('يقارن وسوم GitHub بالإصدار المحلي', () {
      expect(UpdateService.isNewer('v1.3.0-android', '1.2.0'), isTrue);
      expect(UpdateService.isNewer('v1.2.1', '1.2.0'), isTrue);
      expect(UpdateService.isNewer('v1.2.0-android', '1.2.0'), isFalse);
      expect(UpdateService.isNewer('v1.1.9', '1.2.0'), isFalse);
      expect(UpdateService.isNewer('إصدار-1.10.0', '1.9.9'), isTrue);
    });

    test('يقبل الوسوم غير القياسية ويعيد صفراً عند عدم وجود رقم', () {
      expect(UpdateService.isNewer('release-2.0.0', '1.2.0'), isTrue);
      expect(UpdateService.isNewer('latest', '1.2.0'), isFalse);
    });

    test('تنسيق الأحجام مقروء', () {
      expect(UpdateService.formatBytes(900), '900 بايت');
      expect(UpdateService.formatBytes(2048), '2 ك.ب');
      expect(UpdateService.formatBytes(5 * 1024 * 1024), '5.0 م.ب');
    });
  });
}
