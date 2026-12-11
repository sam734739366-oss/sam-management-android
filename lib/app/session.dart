import 'package:flutter/foundation.dart';

import '../db/inventory_db.dart';
import '../models/inventory_item.dart';

/// جلسة المستخدم الحالي داخل التطبيق (مثل session في سطح المكتب).
abstract final class SamSession {
  static final ValueNotifier<SamUser?> current = ValueNotifier<SamUser?>(null);

  static SamUser? get user => current.value;

  static bool get isLoggedIn => current.value != null;

  static bool canView(String screen) {
    final user = current.value;
    return user != null && user.canView(screen);
  }

  static bool can(String action) {
    final user = current.value;
    return user != null && user.can(action);
  }

  static Future<void> login(SamUser user) async {
    current.value = user;
  }

  static Future<void> logout() async {
    current.value = null;
  }

  /// إعادة قراءة المستخدم من قاعدة البيانات بعد تعديل صلاحياته.
  static Future<void> refresh() async {
    final user = current.value;
    if (user == null) return;
    final updated = await InventoryDb.instance.getUser(user.id);
    current.value = updated;
  }
}
