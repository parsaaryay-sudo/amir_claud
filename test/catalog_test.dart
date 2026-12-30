import 'dart:io';
import 'package:accounting_core/insights.dart';
import 'package:accounting_core/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('edit keeps history; alerts and expenses work', () {
    final dir = Directory.systemTemp.createTempSync();
    final l = Ledger('${dir.path}/a.db', 'admin');
    final d = {'name': 'آب', 'sku': 'W', 'cost': '1000', 'min': '5'};
    final id = l.save('product', null, d);
    l.save('product', id, {...d, 'name': 'آب مقطر'});
    expect(l.details('product', id)['name'], 'آب مقطر');
    expect(l.db.select("SELECT * FROM audit WHERE action='product.save'").length, 2);
    l.categorizedExpense(500, 'سوخت', '');
    final low = insights(l, DateTime.now(), (v) => '$v').firstWhere((s) => s.$1 == 'کمبود موجودی');
    expect(low.$2, hasLength(1));
    l.db.dispose();
    dir.deleteSync(recursive: true);
  });
}
