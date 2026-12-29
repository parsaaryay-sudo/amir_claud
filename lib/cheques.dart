part of 'ledger.dart';

/// status: pending, cleared, bounced, endorsed
extension Cheques on Ledger {
  int addCheque({required bool incoming, required int party, required int amount,
      required String number, required String bank, required DateTime issued,
      required DateTime due, int? doc}) => _tx(() {
    _need(amount > 0 && number.isNotEmpty, 'invalid cheque');
    if (doc != null) {
      final d = _doc(doc);
      _need(d['void'] == 0 && d['party_id'] == party &&
          (d['sale'] == 1) == incoming && amount <= remaining(doc), 'invalid cheque for invoice');
    }
    final id = _ins(
        'INSERT INTO cheque(incoming,party_id,doc_id,number,bank,issued,due,amount) VALUES(?,?,?,?,?,?,?,?)',
        [incoming ? 1 : 0, party, doc, number, bank, _time(issued), _time(due), amount]);
    _post('cheque', incoming
        ? [(1300, amount, null, null), (1100, -amount, party, doc)]
        : [(2100, amount, party, doc), (2300, -amount, null, null)], doc: doc);
    _audit('cheque.create', id, null, {'number': number, 'amount': amount});
    return id;
  });

  void setCheque(int id, String status, {int? endorsee}) => _tx(() {
    final c = db.select('SELECT * FROM cheque WHERE id=?', [id]).first;
    final old = c['status'] as String, a = c['amount'] as int;
    final incoming = c['incoming'] == 1;
    final party = c['party_id'] as int, doc = c['doc_id'] as int?;
    final List<_P> posts;
    if (status == 'cleared' && old == 'pending') {
      posts = incoming
          ? [(1010, a, null, null), (1300, -a, null, null)]
          : [(2300, a, null, null), (1010, -a, null, null)];
    } else if (status == 'bounced' && old == 'pending') {
      posts = incoming
          ? [(1100, a, party, doc), (1300, -a, null, null)]
          : [(2300, a, null, null), (2100, -a, party, doc)];
    } else if (status == 'bounced' && old == 'endorsed') {
      posts = [(1100, a, party, doc), (2100, -a, c['endorsee'] as int, null)];
    } else if (status == 'endorsed' && old == 'pending' && incoming &&
        endorsee != null && endorsee != party) {
      posts = [(2100, a, endorsee, null), (1300, -a, null, null)];
    } else {
      throw StateError('invalid status change');
    }
    _post('cheque_$status', posts, doc: doc);
    db.execute('UPDATE cheque SET status=?,endorsee=COALESCE(?,endorsee) WHERE id=?',
        [status, endorsee, id]);
    _audit('cheque.$status', id, {'status': old}, {'status': status});
  });
}
