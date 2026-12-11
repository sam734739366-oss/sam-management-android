import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/key_derivators/api.dart';
import 'package:pointycastle/key_derivators/scrypt.dart';

/// إنشاء والتحقق من كلمات المرور بنفس طريقة سطح المكتب:
/// scrypt(password, saltHex, 64) حيث الملح نص hex كما يمرره Node.
abstract final class SamAuth {
  static const int _n = 16384;
  static const int _r = 8;
  static const int _p = 1;
  static const int _length = 64;

  static String newSalt() {
    final random = Random.secure();
    final bytes = Uint8List.fromList(
      List<int>.generate(16, (_) => random.nextInt(256)),
    );
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static String hashPassword(String password, String salt) {
    final derivator = Scrypt()
      ..init(
        ScryptParameters(
          _n,
          _r,
          _p,
          _length,
          Uint8List.fromList(utf8.encode(salt)),
        ),
      );
    final key = derivator.process(Uint8List.fromList(utf8.encode(password)));
    return key.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static ({String salt, String hash}) credentials(String password) {
    if (password.length < 6) {
      throw const FormatException('كلمة المرور يجب أن تكون 6 أحرف على الأقل');
    }
    final salt = newSalt();
    return (salt: salt, hash: hashPassword(password, salt));
  }

  static bool verify(String password, String salt, String expectedHash) {
    try {
      final candidate = hashPassword(password, salt);
      return _constantTimeEquals(candidate, expectedHash.toLowerCase());
    } catch (_) {
      return false;
    }
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
