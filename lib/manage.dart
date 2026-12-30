import 'dart:typed_data';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'insights.dart';
import 'ledger.dart';
import 'main.dart';
import 'util.dart';

const _fields = {
  'party': {'name': 'نام یا نام شرکت', 'phone': 'تلفن (اختیاری)', 'phone2': 'تلفن دوم (اختیاری)',
    'address': 'نشانی (اختیاری)', 'economic': 'کد اقتصادی (اختیاری)', 'nationalId': 'شناسه ملی (اختیاری)',
    'nationalCode': 'کد ملی (اختیاری)', 'category': 'دسته‌بندی (اختیاری)', 'vip': 'مشتری ویژه؟ (اختیاری)',
    'note': 'توضیحات (اختیاری)', 'limit': 'سقف اعتبار (۰ = بدون سقف)'},
  'product': {'name': 'نام محصول', 'sku': 'کد کالا', 'unit': 'واحد (عدد، لیتر، گالن، کارتن)',
    'cost': 'هزینه تولید هر واحد', 'min': 'حداقل موجودی (اختیاری)', 'barcode': 'بارکد (اختیاری)',
    'category': 'دسته‌بندی (اختیاری)', 'brand': 'برند (اختیاری)', 'note': 'توضیحات (اختیاری)'},
};

Future<void> editForm(BuildContext context, String kind, int? id) async {
  final fields = _fields[kind]!;
  final old = id == null ? <String, String>{'limit': '0'} : l.details(kind, id);
  bool isMoney(String k) => k == 'limit' || k == 'cost';
  final v = await ask(context, id == null ? 'ثبت جدید' : 'ویرایش', {
    for (final f in fields.entries)
      f.value: isMoney(f.key) && old[f.key] != null ? edit(int.parse(old[f.key]!)) : old[f.key] ?? '',
  });
  if (v == null) return;
  var i = 0;
  l.save(kind, id, {for (final k in fields.keys) k: isMoney(k) ? '${number(v[i++])}' : v[i++]});
}

Future<Uint8List?> pickImage() async {
  external = true;
  try {
    final f = await openFile(acceptedTypeGroups: const [
      XTypeGroup(label: 'image', extensions: ['jpg', 'jpeg', 'png'], mimeTypes: ['image/jpeg', 'image/png'])
    ]);
    if (f == null) return null;
    if (await f.length() > 8 * 1024 * 1024) throw StateError('حجم تصویر بیش از ۸ مگابایت است');
    return await f.readAsBytes();
  } finally { external = false; }
}

Future<void> newExpense(BuildContext context) async {
  final category = await pick(context, 'دسته هزینه', {for (final c in ['حقوق و دستمزد', 'اجاره', 'حمل‌ونقل',
    'سوخت', 'تعمیرات', 'بسته‌بندی', 'قبوض', 'اداری', 'متفرقه']) c: c});
  if (category == null || !context.mounted) return;
  final direct = await pick(context, 'نوع هزینه', {true: 'مستقیم', false: 'عمومی'});
  if (direct == null || !context.mounted) return;
  final v = await ask(context, category, {'مبلغ ($unitName)': '', 'توضیحات (اختیاری)': ''});
  if (v == null || !context.mounted) return;
  final receipt = await pick(context, 'تصویر رسید', {true: 'افزودن تصویر', false: 'بدون تصویر'});
  final bytes = receipt == true ? await pickImage() : null;
  final id = l.categorizedExpense(number(v[0]), category, v[1], direct: direct);
  if (bytes != null) l.setImage('expense', id, bytes);
}

Future<void> _page(BuildContext context, String title, List<Widget> children) => Navigator.push(context,
    MaterialPageRoute<void>(builder: (_) => Scaffold(appBar: AppBar(title: Text(title)),
        body: ListView(padding: const EdgeInsets.all(8), children: children))));

String _date(Object? iso) {
  final t = DateTime.parse(iso as String).toLocal();
  return '${shamsi(t)} ${t.hour}:${t.minute.toString().padLeft(2, '0')}';
}

Future<void> expenses(BuildContext context) => _page(context, 'هزینه‌ها و رسیدها', [
  for (final r in l.db.select('SELECT x.*,e.at,p.debit FROM expense x JOIN entry e ON e.id=x.entry_id JOIN post p ON p.entry_id=e.id AND p.debit>0 ORDER BY e.id DESC'))
    Builder(builder: (c) {
      final image = l.image('expense', r['entry_id'] as int);
      return Card(child: ListTile(
          title: Text('${r['category']}: ${money(r['debit'] as int)}'),
          subtitle: Text('${_date(r['at'])} ${r['note']}'),
          trailing: image == null ? null : const Icon(Icons.image),
          onTap: image == null ? null : () => showDialog<void>(context: c,
              builder: (_) => Dialog(child: InteractiveViewer(child: Image.memory(image))))));
    }),
]);

Future<void> history(BuildContext context) => _page(context, 'تاریخچه تغییرات', [
  for (final r in l.db.select('SELECT * FROM audit ORDER BY id DESC LIMIT 300'))
    Card(child: ExpansionTile(
        title: Text('${r['action']} #${r['ref'] ?? ''}'),
        subtitle: Text('${_date(r['at'])} | ${r['user']}'),
        children: [Padding(padding: const EdgeInsets.all(12),
            child: SelectableText('قبل: ${r['before'] ?? '-'}\nبعد: ${r['after'] ?? '-'}\n(مبالغ به ریال)'))])),
]);

Future<void> analysis(BuildContext context) => _page(context, 'هشدارها و تحلیل‌ها', [
  for (final (title, items) in insights(l, DateTime.now(), money))
    Card(child: ExpansionTile(initiallyExpanded: items.isNotEmpty, title: Text('$title (${items.length})'),
        children: [for (final s in items) ListTile(title: Text(s))])),
]);
