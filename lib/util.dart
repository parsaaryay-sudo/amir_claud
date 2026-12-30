import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'ledger.dart';

({int y, int m, int d}) jalali(DateTime t) {
  const md = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334];
  final gy2 = t.month > 2 ? t.year + 1 : t.year;
  var n = 355666 + 365 * t.year + (gy2 + 3) ~/ 4 - (gy2 + 99) ~/ 100 +
      (gy2 + 399) ~/ 400 + t.day + md[t.month - 1];
  var y = -1595 + 33 * (n ~/ 12053);
  n %= 12053;
  y += 4 * (n ~/ 1461);
  n %= 1461;
  if (n > 365) { y += (n - 1) ~/ 365; n = (n - 1) % 365; }
  return n < 186
      ? (y: y, m: 1 + n ~/ 31, d: 1 + n % 31)
      : (y: y, m: 7 + (n - 186) ~/ 30, d: 1 + (n - 186) % 30);
}

String shamsi(DateTime t) {
  final j = jalali(t);
  return '${j.y}/${j.m}/${j.d}';
}

String latin(String s) => s.replaceAllMapped(RegExp('[۰-۹٠-٩]'), (m) {
  final c = m[0]!.codeUnitAt(0);
  return '${c >= 0x6F0 ? c - 0x6F0 : c - 0x660}';
});

DateTime fromShamsi(String s) {
  final p = latin(s).split('/').map(int.parse).toList();
  var t = DateTime(p[0] + 621, 3, 19);
  for (var i = 0; i < 370; i++) {
    final j = jalali(t);
    if (j.y == p[0] && j.m == p[1] && j.d == p[2]) return t;
    t = DateTime(t.year, t.month, t.day + 1);
  }
  throw const FormatException('date');
}

String _hash(String pin, String salt) {
  List<int> h = utf8.encode('$salt:$pin');
  for (var i = 0; i < 50000; i++) { h = sha256.convert(h).bytes; }
  return base64.encode(h);
}

/// Roles: admin, accountant, seller.
extension Auth on Ledger {
  void initUsers() => db.execute(
      'CREATE TABLE IF NOT EXISTS app_user(name TEXT PRIMARY KEY,salt TEXT,hash TEXT,role TEXT)');
  bool get hasUsers => db.select('SELECT 1 FROM app_user').isNotEmpty;
  void addUser(String name, String pin, String role) {
    if (pin.length < 4 || !['admin', 'accountant', 'seller'].contains(role)) {
      throw StateError('weak pin or role');
    }
    final salt = base64.encode(List.generate(16, (_) => Random.secure().nextInt(256)));
    db.execute('INSERT INTO app_user VALUES(?,?,?,?)', [name, salt, _hash(pin, salt), role]);
    db.execute("INSERT INTO audit(at,user,action,after) VALUES(?,?,'user.create',?)",
        [DateTime.now().toUtc().toIso8601String(), user, '$name:$role']);
  }
  String? roleOf(String name) {
    final r = db.select('SELECT role FROM app_user WHERE name=?', [name]);
    return r.isEmpty ? null : r.first['role'] as String;
  }
  String? login(String name, String pin) {
    final r = db.select('SELECT * FROM app_user WHERE name=?', [name]);
    if (r.isEmpty || _hash(pin, r.first['salt'] as String) != r.first['hash']) return null;
    user = name;
    return r.first['role'] as String;
  }
}
