import 'dart:io';
import 'package:accounting_core/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late Ledger l;
  late int c, s, p;
  final from = DateTime(2000), to = DateTime(2100);
  setUp(() {
    dir = Directory.systemTemp.createTempSync();
    l = Ledger('${dir.path}/a.db', 'admin');
    c = l.addParty('مشتری');
    s = l.addParty('تأمین‌کننده');
    p = l.addProduct('آب مقطر', 'W1');
    l.invoice(sale: false, party: s, freight: 1000,
        items: [(product: p, qty: 10000, price: 1000, discount: 0)]);
  });
  tearDown(() { l.db.dispose(); dir.deleteSync(recursive: true); });
  int sell() => l.invoice(sale: true, party: c,
      items: [(product: p, qty: 4000, price: 2000, discount: 0)]);

  test('split payments, ledger and profit', () {
    final d = sell();
    l.pay(d, [(account: 1000, amount: 3000), (account: 1010, amount: 1000)]);
    expect(l.remaining(d), 4000);
    expect(() => l.pay(d, [(account: 1000, amount: 4001)]), throwsStateError);
    l.advance(c, (account: 1000, amount: 5000));
    l.applyAdvance(d, 4000);
    expect(l.remaining(d), 0);
    expect(l.statement(c, from, to).closing, -1000);
    expect(l.statement(c, to, to).opening, -1000);
    l.expense(500, direct: true);
    l.expense(600);
    expect(l.profit(from, to), (gross: 3100, net: 2500));
  });
  test('stock in/out, void and immutability', () {
    int qty() => l.db.select('SELECT qty FROM product').first['qty'] as int;
    final d = sell();
    expect(qty(), 6000);
    l.voidDoc(d);
    expect(qty(), 10000);
    expect(l.balance(c), 0);
    expect(() => l.db.execute('DELETE FROM doc'), throwsA(anything));
    expect(l.db.select("SELECT * FROM audit WHERE action='doc.void'"), isNotEmpty);
  });
  test('backup restores and detects damage', () {
    sell();
    final b = '${dir.path}/b.db';
    l.backup(b);
    Ledger.restore(b, '${dir.path}/new.db');
    final r = Ledger('${dir.path}/new.db', 'admin');
    expect(r.balance(c), 8000);
    r.db.dispose();
    File(b).writeAsBytesSync([0], mode: FileMode.append);
    expect(() => Ledger.verify(b), throwsStateError);
  });
}
