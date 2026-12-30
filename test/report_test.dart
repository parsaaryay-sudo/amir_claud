import 'dart:io';
import 'package:accounting_core/ledger.dart';
import 'package:accounting_core/reports.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('all reports run and balance sheet balances', () {
    final dir = Directory.systemTemp.createTempSync();
    final l = Ledger('${dir.path}/a.db', 'admin');
    final c = l.addParty('=x'), p = l.addProduct('آب', 'W');
    l.setPrice(p, 1000, 3000);
    l.transfer(3000, 1000, 50000);
    l.invoice(sale: true, party: c, items: [(product: p, qty: 2000, price: 3000, discount: 0)]);
    for (final name in reports.keys) {
      report(l, name, DateTime(2000), DateTime(2100));
    }
    final sheet = report(l, 'ترازنامه', DateTime(2000), DateTime(2100)).rows;
    int sum(String g) => sheet.where((r) => r[0] == g).fold(0, (s, r) => s + (r[2] as int));
    expect(sum('دارایی'), sum('بدهی') + sum('سرمایه'));
    expect(toCsv(['a'], [['=x']]), contains("'=x"));
    l.db.dispose();
    dir.deleteSync(recursive: true);
  });
}
