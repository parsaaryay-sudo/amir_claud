import 'dart:io';
import 'package:accounting_core/invoice_pdf.dart';
import 'package:accounting_core/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cheque lifecycle and invoice pdf', () async {
    final dir = Directory.systemTemp.createTempSync();
    final l = Ledger('${dir.path}/a.db', 'admin');
    final c = l.addParty('مشتری'), s = l.addParty('تأمین'), p = l.addProduct('ضدیخ', 'Z');
    l.invoice(sale: false, party: s, items: [(product: p, qty: 2000, price: 1000, discount: 0)]);
    final d = l.invoice(sale: true, party: c, items: [(product: p, qty: 1000, price: 8000, discount: 0)]);
    final now = DateTime.now();
    int add() => l.addCheque(incoming: true, party: c, doc: d, amount: 8000,
        number: '1', bank: 'ملی', issued: now, due: now);
    final first = add();
    expect(l.remaining(d), 0);
    l.setCheque(first, 'bounced');
    expect(l.remaining(d), 8000);
    expect(() => l.setCheque(first, 'cleared'), throwsStateError);
    final second = add();
    l.setCheque(second, 'endorsed', endorsee: s);
    expect(l.balance(s), 6000);
    l.setCheque(second, 'bounced');
    expect(l.balance(s), -2000);
    expect(l.balance(c), 8000);
    final font = File('assets/Vazirmatn-Regular.ttf').readAsBytesSync().buffer.asByteData();
    final pdf = await invoicePdf(l, d, font);
    expect(String.fromCharCodes(pdf.take(4)), '%PDF');
    l.db.dispose();
    dir.deleteSync(recursive: true);
  });
}
