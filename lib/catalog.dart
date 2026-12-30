part of 'ledger.dart';

extension Catalog on Ledger {
  Map<String, String> details(String kind, int id) {
    final base = db.select('SELECT * FROM $kind WHERE id=?', [id]).first;
    final extra = db.select('SELECT data FROM info WHERE kind=? AND id=?', [kind, id]);
    return {
      if (extra.isNotEmpty) ...Map<String, String>.from(jsonDecode(extra.first['data'] as String) as Map),
      'name': base['name'] as String,
      if (kind == 'party') 'limit': '${base['credit_limit'] ?? 0}'
      else ...{'sku': base['sku'] as String,
        'cost': '${_one('SELECT MAX(cost) FROM product_price WHERE product_id=?', [id])}'},
    };
  }

  /// Creates or edits a party or product, keeping before and after in the audit.
  int save(String kind, int? id, Map<String, String> d) => _tx(() {
    _need((kind == 'party' || kind == 'product') && d['name']!.trim().isNotEmpty, 'invalid');
    final before = id == null ? null : details(kind, id);
    final int key;
    if (kind == 'party') {
      key = id ?? addParty(d['name']!);
      final limit = int.parse(d['limit'] ?? '0');
      db.execute('UPDATE party SET name=?,credit_limit=? WHERE id=?', [d['name'], limit == 0 ? null : limit, key]);
    } else {
      key = id ?? addProduct(d['name']!, d['sku']!);
      db.execute('UPDATE product SET name=?,sku=? WHERE id=?', [d['name'], d['sku'], key]);
      setPrice(key, int.parse(d['cost']!), 0);
    }
    db.execute('INSERT OR REPLACE INTO info VALUES(?,?,?)', [kind, key, jsonEncode(d)]);
    _audit('$kind.save', key, before, d);
    return key;
  });

  void setImage(String kind, int id, Uint8List bytes) => _tx(() {
    db.execute('INSERT OR REPLACE INTO image VALUES(?,?,?)', [kind, id, bytes]);
    _audit('$kind.image', id, null, {'bytes': bytes.length});
  });
  Uint8List? image(String kind, int id) {
    final r = db.select('SELECT data FROM image WHERE kind=? AND id=?', [kind, id]);
    return r.isEmpty ? null : r.first['data'] as Uint8List;
  }

  int categorizedExpense(int amount, String category, String note, {bool direct = false}) => _tx(() {
    final id = expense(amount, direct: direct);
    db.execute('INSERT INTO expense VALUES(?,?,?)', [id, category, note]);
    return id;
  });
}
