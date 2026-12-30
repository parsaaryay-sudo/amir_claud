import 'ledger.dart';
import 'util.dart';

const _p = 'FROM post p JOIN entry e ON e.id=p.entry_id JOIN account a ON a.code=p.account LEFT JOIN party x ON x.id=p.party_id';
const _range = 'e.at>=? AND e.at<=?';
const _journal = 'SELECT e.id "سند",e.at "تاریخ",a.name "حساب",x.name "شخص",p.debit "بدهکار",p.credit "بستانکار" $_p WHERE $_range';

const reports = {
  'دفتر روزنامه': '$_journal ORDER BY e.at,e.id',
  'دفتر کل': '$_journal ORDER BY a.code,e.at',
  'دفتر معین': '$_journal AND p.party_id IS NOT NULL ORDER BY a.code,x.name,e.at',
  'تراز آزمایشی': 'SELECT a.name "حساب",SUM(p.debit) "گردش بدهکار",SUM(p.credit) "گردش بستانکار",SUM(p.debit-p.credit) "مانده" $_p WHERE e.at<=? GROUP BY a.code',
  'ترازنامه': 'SELECT CASE WHEN a.code<2000 THEN \'دارایی\' WHEN a.code<3000 THEN \'بدهی\' ELSE \'سرمایه\' END "گروه", CASE WHEN a.code<4000 THEN a.name ELSE \'سود انباشته\' END "حساب", SUM(CASE WHEN a.code<2000 THEN p.debit-p.credit ELSE p.credit-p.debit END) "مبلغ" $_p WHERE e.at<=? GROUP BY 1,2 ORDER BY MIN(a.code)',
  'سود و زیان': 'SELECT a.name "حساب",SUM(p.credit-p.debit) "مبلغ" $_p WHERE a.code>=4000 AND $_range GROUP BY a.code',
  'فروش به تفکیک محصول': 'SELECT r.name "کالا",SUM(l.qty)/1000.0 "تعداد",SUM((l.qty*l.price+500)/1000-l.discount) "فروش",SUM(l.cost) "بهای تمام‌شده",SUM((l.qty*l.price+500)/1000-l.discount-l.cost) "سود" FROM line l JOIN doc e ON e.id=l.doc_id JOIN product r ON r.id=l.product_id WHERE e.sale=1 AND e.void=0 AND $_range GROUP BY r.id ORDER BY 3 DESC',
  'فروش به تفکیک مشتری': 'SELECT x.name "مشتری",COUNT(*) "فاکتور",SUM(e.total) "مبلغ" FROM doc e JOIN party x ON x.id=e.party_id WHERE e.sale=1 AND e.void=0 AND $_range GROUP BY x.id ORDER BY SUM(e.total) DESC',
  'بدهکاران و بستانکاران': 'SELECT x.name "شخص",SUM(p.debit-p.credit) "مانده (منفی: بستانکار)" $_p WHERE x.id IS NOT NULL AND e.at<=? GROUP BY x.id HAVING SUM(p.debit-p.credit)<>0 ORDER BY 2 DESC',
  'گردش صندوق و بانک': '$_journal AND p.account IN(1000,1010) ORDER BY e.at',
  'مالیات': '$_journal AND p.account=2200 ORDER BY e.at',
};

({List<String> head, List<List<Object?>> rows}) report(Ledger l, String name, DateTime from, DateTime to) {
  final sql = reports[name]!;
  final a = from.toUtc().toIso8601String(), b = to.toUtc().toIso8601String();
  final r = l.db.select(sql, sql.contains(_range) ? [a, b] : [b]);
  final head = r.columnNames;
  return (head: head, rows: [
    for (final row in r)
      [for (final h in head)
        h == 'تاریخ' ? shamsi(DateTime.parse(row[h] as String).toLocal()) : row[h]],
  ]);
}

/// UTF-8 with BOM so Excel reads Persian. Text cells cannot start a formula.
String toCsv(List<String> head, List<List<Object?>> rows) {
  String cell(Object? v) {
    var s = '${v ?? ''}';
    if (v is String && s.startsWith(RegExp(r'[=+\-@]'))) s = "'$s";
    return '"${s.replaceAll('"', '""')}"';
  }
  return '\uFEFF${[head, ...rows].map((r) => r.map(cell).join(',')).join('\r\n')}';
}
