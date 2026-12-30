import 'dart:io';
import 'package:accounting_core/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sell manufactured goods without stock, then void', () {
    final dir = Directory.systemTemp.createTempSync();
    final l = Ledger('${dir.path}/a.db', 'admin');
    final c = l.addParty('مشتری'), p = l.addProduct('آب مقطر', 'W');
    int sell() => l.invoice(sale: true, party: c, items: [(product: p, qty: 3000, price: 5000, discount: 0)]);
    expect(sell, throwsStateError); // no production cost yet
    l.setPrice(p, 2000, 5000);
    final d = sell();
    expect(l.profit(DateTime(2000), DateTime(2100)).gross, 9000);
    l.voidDoc(d);
    final r = l.db.select('SELECT qty,value FROM product').first;
    expect([r['qty'], r['value'], l.balance(c)], [0, 0, 0]);
    l.db.dispose();
    dir.deleteSync(recursive: true);
  });
}
