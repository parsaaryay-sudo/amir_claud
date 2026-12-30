import 'ledger.dart';
import 'util.dart';

List<(String, List<String>)> insights(Ledger l, DateTime now, String Function(int) money) {
  String iso(DateTime t) => t.toUtc().toIso8601String();
  final ago30 = iso(now.subtract(const Duration(days: 30)));
  int sales(DateTime a, DateTime b) => (l.db.select(
      'SELECT SUM(p.credit-p.debit) v FROM post p JOIN entry e ON e.id=p.entry_id WHERE p.account=4000 AND e.at>=? AND e.at<?',
      [iso(a), iso(b)]).first['v'] as int?) ?? 0;
  final j = jalali(now);
  final month = fromShamsi('${j.y}/${j.m}/1');
  final prev = fromShamsi(j.m == 1 ? '${j.y - 1}/12/1' : '${j.y}/${j.m - 1}/1');
  final current = sales(month, DateTime(2200)), last = sales(prev, month);

  final low = <String>[], plan = <String>[];
  for (final p in l.db.select('SELECT id,name,qty FROM product')) {
    final id = p['id'] as int, stock = (p['qty'] as int) / 1000;
    final min = double.tryParse(latin(l.details('product', id)['min'] ?? '')) ?? 0;
    final sold = ((l.db.select(
        'SELECT SUM(l.qty) v FROM line l JOIN doc d ON d.id=l.doc_id WHERE l.product_id=? AND d.sale=1 AND d.void=0 AND d.at>=?',
        [id, ago30]).first['v'] as int?) ?? 0) / 1000;
    if (stock < min) low.add('${p['name']}: موجودی $stock، حداقل $min');
    final need = sold + min - stock;
    if (need > 0) plan.add('${p['name']}: $need (فروش ۳۰ روز اخیر: $sold)');
  }
  final old = <String>[
    for (final d in l.db.select(
        'SELECT d.id,x.name FROM doc d JOIN party x ON x.id=d.party_id WHERE d.sale=1 AND d.void=0 AND d.at<?', [ago30]))
      if (l.remaining(d['id'] as int) > 0)
        '${d['name']}، فاکتور ${d['id']}: ${money(l.remaining(d['id'] as int))}'
  ];
  return [
    ('بدهی‌های قدیمی‌تر از ۳۰ روز', old),
    ('چک‌های سررسید شده یا تا ۷ روز آینده', [
      for (final c in l.db.select("SELECT number,amount,due FROM cheque WHERE status='pending' AND due<=?",
          [iso(now.add(const Duration(days: 7)))]))
        'چک ${c['number']}: ${money(c['amount'] as int)}، ${shamsi(DateTime.parse(c['due'] as String).toLocal())}'
    ]),
    ('کمبود موجودی', low),
    ('پیشنهاد تولید برای ۳۰ روز آینده', plan),
    ('روند فروش', [
      'این ماه تا امروز: ${money(current)}',
      'کل ماه قبل: ${money(last)}',
      if (last > 0) 'نسبت به کل ماه قبل: ${(current * 100 / last).round()}٪',
      'میانگین روزانه ۳۰ روز اخیر: ${money(sales(now.subtract(const Duration(days: 30)), DateTime(2200)) ~/ 30)}',
    ]),
    ('مشتریان پرخرید', [
      for (final r in l.db.select(
          'SELECT x.name,SUM(d.total) v FROM doc d JOIN party x ON x.id=d.party_id WHERE d.sale=1 AND d.void=0 GROUP BY x.id ORDER BY v DESC LIMIT 5'))
        '${r['name']}: ${money(r['v'] as int)}'
    ]),
  ];
}
