import 'package:accounting_core/util.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('shamsi', () {
    expect(shamsi(DateTime(2026, 3, 21)), '1405/1/1');
    expect(shamsi(DateTime(2026, 12, 29)), '1405/10/8');
    expect(fromShamsi('۱۴۰۵/۱۰/۸'), DateTime(2026, 12, 29));
  });
}
