import 'package:flutter/material.dart';
import 'ledger.dart';
import 'main.dart';
import 'util.dart';

const chequeStatus = {'pending': 'در جریان وصول', 'cleared': 'وصول‌شده', 'bounced': 'برگشتی', 'endorsed': 'واگذارشده'};

Future<Map<int, String>> _parties() async =>
    {for (final r in l.db.select('SELECT * FROM party')) r['id'] as int: r['name'] as String};

Future<void> chequeForm(BuildContext context, {required bool incoming, required int party, int? doc}) async {
  final today = shamsi(DateTime.now());
  final v = await ask(context, incoming ? 'چک دریافتی' : 'چک پرداختی', {
    'شماره چک': '', 'بانک و شعبه': '', 'تاریخ صدور': today, 'تاریخ سررسید': today,
    'مبلغ ($unitName)': doc == null ? '' : edit(l.remaining(doc)),
  });
  if (v == null) return;
  l.addCheque(incoming: incoming, party: party, doc: doc, number: v[0], bank: v[1],
      issued: fromShamsi(v[2]), due: fromShamsi(v[3]), amount: number(v[4]));
}

Future<void> cheques(BuildContext context) async {
  final list = l.db.select('SELECT c.*,p.name FROM cheque c JOIN party p ON p.id=c.party_id ORDER BY c.due');
  final id = await pick<int>(context, 'چک‌ها', {
    0: '+ چک جدید',
    for (final c in list)
      c['id'] as int: '${c['incoming'] == 1 ? 'دریافتی' : 'پرداختی'} ${c['number']} | ${c['name']}\n'
          '${money(c['amount'] as int)} | سررسید ${shamsi(DateTime.parse(c['due'] as String).toLocal())} | ${chequeStatus[c['status']]}',
  });
  if (id == null || !context.mounted) return;
  if (id == 0) {
    final incoming = await pick(context, 'نوع', {true: 'دریافتی', false: 'پرداختی'});
    if (incoming == null || !context.mounted) return;
    final options = await _parties();
    if (!context.mounted) return;
    final party = await pick(context, 'طرف حساب', options);
    if (party == null || !context.mounted) return;
    return chequeForm(context, incoming: incoming, party: party);
  }
  final status = await pick(context, 'وضعیت جدید',
      {for (final e in chequeStatus.entries) if (e.key != 'pending') e.key: e.value});
  if (status == null || !context.mounted) return;
  int? endorsee;
  if (status == 'endorsed') {
    final options = await _parties();
    if (!context.mounted) return;
    endorsee = await pick(context, 'واگذار به', options);
    if (endorsee == null) return;
  }
  l.setCheque(id, status, endorsee: endorsee);
}

Future<void> companyForm(BuildContext context) async {
  final old = {for (final r in l.db.select('SELECT * FROM setting')) r['key']: r['value'] as String};
  const fields = {'name': 'نام شرکت', 'phone': 'تلفن', 'address': 'نشانی', 'code': 'کد اقتصادی'};
  final v = await ask(context, 'مشخصات فروشنده',
      {for (final f in fields.entries) f.value: old[f.key] ?? '-'});
  if (v == null) return;
  var i = 0;
  for (final k in fields.keys) {
    l.db.execute('INSERT OR REPLACE INTO setting VALUES(?,?)', [k, v[i++]]);
  }
}
