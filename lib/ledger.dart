import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';
import 'schema.dart';

part 'catalog.dart';
part 'cheques.dart';

typedef Item = ({int product, int qty, int price, int discount});
typedef Pay = ({int account, int amount});
typedef _P = (int account, int amount, int? party, int? doc); // + debit, - credit

int mulDiv(int a, int b, int c) =>
    ((BigInt.from(a) * BigInt.from(b) + BigInt.from(c ~/ 2)) ~/ BigInt.from(c)).toInt();
void _need(bool ok, String msg) { if (!ok) throw StateError(msg); }

class Ledger {
  Ledger(String path, this.user) : db = sqlite3.open(path) { db.execute(schema); }
  final Database db;
  String user;
  int _depth = 0;

  T _tx<T>(T Function() f) {
    final s = 's${_depth++}';
    db.execute('SAVEPOINT $s');
    try {
      final r = f();
      db.execute('RELEASE $s');
      return r;
    } catch (_) {
      db.execute('ROLLBACK TO $s; RELEASE $s');
      rethrow;
    } finally { _depth--; }
  }

  int _one(String sql, [List<Object?> a = const []]) =>
      (db.select(sql, a).first.values.first as int?) ?? 0;
  int _ins(String sql, List<Object?> a) { db.execute(sql, a); return db.lastInsertRowId; }
  String _time(DateTime? d) => (d ?? DateTime.now()).toUtc().toIso8601String();
  void _audit(String action, int ref, Object? before, Object? after) => db.execute(
      'INSERT INTO audit(at,user,action,ref,before,after) VALUES(?,?,?,?,?,?)',
      [_time(null), user, action, ref, jsonEncode(before), jsonEncode(after)]);

  int addParty(String name, {int? creditLimit}) => _tx(() {
    _need(name.trim().isNotEmpty, 'name required');
    final id = _ins('INSERT INTO party(name,credit_limit) VALUES(?,?)', [name, creditLimit]);
    _audit('party.create', id, null, {'name': name, 'limit': creditLimit});
    return id;
  });
  int addProduct(String name, String sku) => _tx(() {
    final id = _ins('INSERT INTO product(name,sku) VALUES(?,?)', [name, sku]);
    _audit('product.create', id, null, {'name': name, 'sku': sku});
    return id;
  });

  /// Production cost and default sale price per unit.
  void setPrice(int product, int cost, int price) => _tx(() {
    _need(cost >= 0 && price >= 0, 'invalid price');
    db.execute('INSERT OR REPLACE INTO product_price VALUES(?,?,?)', [product, cost, price]);
    _audit('product.price', product, null, {'cost': cost, 'price': price});
  });

  /// Payment for raw materials and other production costs.
  void productionCost(int amount, {int from = 1000}) => _tx(() {
    _need(amount > 0, 'amount');
    _post('expense', [(2400, amount, null, null), (from, -amount, null, null)]);
  });

  /// Cash, bank, capital, withdrawal, other income and bank fees.
  void transfer(int from, int to, int amount) => _tx(() {
    _need(amount > 0 && from != to, 'amount');
    _post('transfer', [(to, amount, null, null), (from, -amount, null, null)]);
  });

  int _post(String kind, List<_P> posts, {DateTime? at, int? doc, int? reversalOf}) {
    _need(posts.fold(0, (s, p) => s + p.$2) == 0, 'unbalanced');
    final id = _ins('INSERT INTO entry(at,kind,doc_id,reversal_of) VALUES(?,?,?,?)',
        [_time(at), kind, doc, reversalOf]);
    for (final p in posts.where((p) => p.$2 != 0)) {
      db.execute('INSERT INTO post VALUES(?,?,?,?,?,?)',
          [id, p.$1, p.$3, p.$4, p.$2 > 0 ? p.$2 : 0, p.$2 < 0 ? -p.$2 : 0]);
    }
    _audit('entry.$kind', id, null,
        [for (final p in posts) [p.$1, p.$2, p.$3, p.$4]]);
    return id;
  }

  /// Sale or purchase. [discount] is invoice-wide.
  int invoice({required bool sale, required int party, required List<Item> items,
      int discount = 0, int freight = 0, int tax = 0, DateTime? at,
      bool overLimit = false}) => _tx(() {
    _need(items.isNotEmpty && discount >= 0 && freight >= 0 && tax >= 0, 'invalid');
    final net = [for (final i in items) mulDiv(i.qty, i.price, 1000) - i.discount];
    _need(net.every((n) => n >= 0), 'line discount too big');
    final sum = net.fold(0, (a, b) => a + b);
    _need(discount <= sum, 'discount too big');
    final total = sum - discount + freight + tax;
    if (sale && !overLimit) {
      final r = db.select('SELECT credit_limit FROM party WHERE id=?', [party]).first;
      final limit = r['credit_limit'] as int?;
      _need(limit == null || balance(party) + total <= limit, 'credit limit');
    }
    final doc = _ins('INSERT INTO doc(sale,party_id,at,total) VALUES(?,?,?,?)',
        [sale ? 1 : 0, party, _time(at), total]);
    var left = sum - discount + freight; // purchase: landed cost
    var cogs = 0, made = 0;
    for (var n = 0; n < items.length; n++) {
      final i = items[n];
      final p = db.select('SELECT qty,value FROM product WHERE id=?', [i.product]).first;
      var qty = p['qty'] as int, value = p['value'] as int;
      if (sale && i.qty > qty) { // manufactured to order
        final short = i.qty - qty;
        final unit = _one('SELECT MAX(cost) FROM product_price WHERE product_id=?', [i.product]);
        _need(unit > 0, 'ابتدا در بخش کالا هزینه تولید این محصول را وارد کنید');
        final c = mulDiv(short, unit, 1000);
        db.execute('UPDATE product SET qty=qty+?,value=value+? WHERE id=?', [short, c, i.product]);
        db.execute('INSERT INTO made VALUES(?,?,?,?)', [doc, i.product, short, c]);
        qty += short;
        value += c;
        made += c;
      }
      final int cost;
      if (sale) {
        cost = i.qty == qty ? value : mulDiv(value, i.qty, qty);
        cogs += cost;
      } else {
        cost = n == items.length - 1 ? left
            : (sum == 0 ? 0 : mulDiv(sum - discount + freight, net[n], sum));
        left -= cost;
      }
      final sign = sale ? -1 : 1;
      db.execute('UPDATE product SET qty=qty+?,value=value+? WHERE id=?',
          [sign * i.qty, sign * cost, i.product]);
      db.execute('INSERT INTO line VALUES(?,?,?,?,?,?)',
          [doc, i.product, i.qty, i.price, i.discount, cost]);
    }
    _post('invoice', sale
        ? [(1100, total, party, doc), (4000, -(sum - discount), null, doc),
           (4100, -freight, null, doc), (2200, -tax, null, doc),
           (5000, cogs, null, doc), (1200, made - cogs, null, doc),
           (2400, -made, null, doc)]
        : [(1200, total - tax, null, doc), (2200, tax, null, doc),
           (2100, -total, party, doc)],
        at: at, doc: doc);
    return doc;
  });

  Row _doc(int id) => db.select('SELECT * FROM doc WHERE id=?', [id]).first;

  int remaining(int doc) {
    final sale = _doc(doc)['sale'] == 1;
    final v = _one('SELECT SUM(debit-credit) FROM post WHERE doc_id=? AND account=?',
        [doc, sale ? 1100 : 2100]);
    return sale ? v : -v;
  }

  /// Full, partial or split payment of an invoice. One entry per method.
  List<int> pay(int doc, List<Pay> pays, {DateTime? at}) => _tx(() {
    final d = _doc(doc);
    final sum = pays.fold(0, (s, p) => s + p.amount);
    _need(d['void'] == 0 && pays.every((p) => p.amount > 0) && sum <= remaining(doc),
        'invalid payment');
    final sale = d['sale'] == 1, party = d['party_id'] as int, s = sale ? 1 : -1;
    return [for (final p in pays) _post('payment',
        [(p.account, s * p.amount, null, null),
         (sale ? 1100 : 2100, -s * p.amount, party, doc)], at: at)];
  });

  /// Prepayment / on-account money received from a customer.
  int advance(int party, Pay p, {DateTime? at}) => _tx(() {
    _need(p.amount > 0, 'amount');
    return _post('payment',
        [(p.account, p.amount, null, null), (1100, -p.amount, party, null)], at: at);
  });

  int applyAdvance(int doc, int amount) => _tx(() {
    final d = _doc(doc), party = d['party_id'] as int;
    final free = -_one('SELECT SUM(debit-credit) FROM post WHERE account=1100 AND party_id=? AND doc_id IS NULL', [party]);
    _need(d['sale'] == 1 && d['void'] == 0 && amount > 0 && amount <= free &&
        amount <= remaining(doc), 'invalid allocation');
    return _post('apply', [(1100, amount, party, null), (1100, -amount, party, doc)]);
  });

  int expense(int amount, {bool direct = false, int from = 1000, DateTime? at}) => _tx(() {
    _need(amount > 0, 'amount');
    return _post('expense', [(direct ? 5100 : 6000, amount, null, null),
        (from, -amount, null, null)], at: at);
  });

  void reverse(int entry) => _tx(() {
    final rows = db.select('SELECT * FROM post WHERE entry_id=?', [entry]);
    final e = db.select('SELECT * FROM entry WHERE id=?', [entry]).first;
    _need(e['kind'] != 'invoice' && !(e['kind'] as String).startsWith('cheque') && e['reversal_of'] == null, 'use voidDoc');
    _post('reversal', [for (final r in rows) (r['account'] as int,
        (r['credit'] as int) - (r['debit'] as int), r['party_id'] as int?,
        r['doc_id'] as int?)], reversalOf: entry);
  });

  void voidDoc(int doc) => _tx(() {
    final d = _doc(doc);
    final paid = (d['total'] as int) - remaining(doc);
    _need(d['void'] == 0 && paid == 0, 'reverse payments first');
    final sign = d['sale'] == 1 ? 1 : -1;
    for (final l in db.select('SELECT * FROM line WHERE doc_id=?', [doc])) {
      db.execute('UPDATE product SET qty=qty+?,value=value+? WHERE id=?',
          [sign * (l['qty'] as int), sign * (l['cost'] as int), l['product_id']]);
    }
    for (final m in db.select('SELECT * FROM made WHERE doc_id=?', [doc])) {
      db.execute('UPDATE product SET qty=qty-?,value=value-? WHERE id=?',
          [m['qty'], m['cost'], m['product_id']]);
    }
    _need(_one('SELECT COUNT(*) FROM product WHERE qty=0 AND value<>0') == 0, 'stock already used');
    final e = _one("SELECT id FROM entry WHERE doc_id=? AND kind='invoice'", [doc]);
    final rows = db.select('SELECT * FROM post WHERE entry_id=?', [e]);
    _post('void', [for (final r in rows) (r['account'] as int,
        (r['credit'] as int) - (r['debit'] as int), r['party_id'] as int?, doc)],
        doc: doc, reversalOf: e);
    db.execute('UPDATE doc SET void=1 WHERE id=?', [doc]);
    _audit('doc.void', doc, {...d, 'void': 0}, {...d, 'void': 1});
  });

  /// Correction: void and reissue atomically.
  int amend(int old, int Function() reissue) => _tx(() {
    voidDoc(old);
    final id = reissue();
    _audit('doc.amend', old, {..._doc(old)}, {..._doc(id)});
    return id;
  });

  /// Positive: the party owes us.
  int balance(int party) => _one(
      'SELECT SUM(debit-credit) FROM post WHERE party_id=?', [party]);

  ({int opening, List<Map<String, Object?>> rows, int closing}) statement(
      int party, DateTime from, DateTime to) {
    const q = 'FROM post p JOIN entry e ON e.id=p.entry_id WHERE p.party_id=?';
    final opening = _one('SELECT SUM(debit-credit) $q AND e.at<?', [party, _time(from)]);
    var run = opening;
    final rows = [for (final r in db.select(
        'SELECT e.id,e.at,e.kind,p.doc_id,p.debit,p.credit $q AND e.at>=? AND e.at<=? ORDER BY e.at,e.id',
        [party, _time(from), _time(to)]))
      {...r, 'balance': run += (r['debit'] as int) - (r['credit'] as int)}];
    return (opening: opening, rows: rows, closing: run);
  }

  ({int gross, int net}) profit(DateTime from, DateTime to) {
    int sum(String where) => _one(
        'SELECT SUM(credit-debit) FROM post p JOIN entry e ON e.id=p.entry_id WHERE $where AND e.at>=? AND e.at<=?',
        [_time(from), _time(to)]);
    final gross = sum('account IN(4000,4100,5000,5100)');
    return (gross: gross, net: gross + sum('account IN(6000,6100,4200)'));
  }

  void backup(String path) {
    db.execute('VACUUM INTO ?', [path]);
    File('$path.sha256').writeAsStringSync('${sha256.convert(File(path).readAsBytesSync())}');
    verify(path);
  }

  static void verify(String path) {
    _need(File('$path.sha256').readAsStringSync() ==
        '${sha256.convert(File(path).readAsBytesSync())}', 'checksum mismatch');
    final b = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      _need(b.select('PRAGMA integrity_check').first.values.first == 'ok' &&
          b.select('PRAGMA foreign_key_check').isEmpty &&
          b.select('PRAGMA user_version').first.values.first == 1 &&
          b.select('SELECT entry_id FROM post GROUP BY entry_id HAVING SUM(debit)<>SUM(credit)').isEmpty,
          'bad backup');
    } finally { b.dispose(); }
  }

  /// Call only while the target database is closed.
  static void restore(String backup, String target) {
    verify(backup);
    File(backup).copySync(target);
  }
}
