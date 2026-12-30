import 'dart:typed_data';
import 'package:pdf/widgets.dart' as pw;
import 'ledger.dart';
import 'util.dart';

String grouped(int v) => v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

Future<Uint8List> invoicePdf(Ledger l, int id, ByteData fontData) async {
  final d = l.db.select('SELECT d.*,p.name FROM doc d JOIN party p ON p.id=d.party_id WHERE d.id=?', [id]).first;
  final lines = l.db.select('SELECT l.*,p.name FROM line l JOIN product p ON p.id=l.product_id WHERE doc_id=?', [id]);
  final company = {for (final r in l.db.select('SELECT * FROM setting')) r['key'] as String: r['value'] as String};
  int posted(int account) => (l.db.select(
      "SELECT SUM(credit) v FROM post p JOIN entry e ON e.id=p.entry_id WHERE e.kind='invoice' AND e.doc_id=? AND account=?",
      [id, account]).first['v'] as int?) ?? 0;
  var sum = 0;
  final data = <List<String>>[];
  for (final r in lines) {
    final net = mulDiv(r['qty'] as int, r['price'] as int, 1000) - (r['discount'] as int);
    sum += net;
    // columns are listed left to right, so the Persian order is reversed
    data.add([grouped(net), grouped(r['discount'] as int), grouped(r['price'] as int),
      '${(r['qty'] as int) / 1000}', r['name'] as String]);
  }
  final total = d['total'] as int, freight = posted(4100), tax = posted(2200);
  final at = DateTime.parse(d['at'] as String).toLocal();
  final font = pw.Font.ttf(fontData);
  final pdf = pw.Document();
  pdf.addPage(pw.MultiPage(
    theme: pw.ThemeData.withFont(base: font, bold: font),
    textDirection: pw.TextDirection.rtl,
    build: (_) => [
      pw.Text('فاکتور فروش شماره $id${d['void'] == 1 ? ' (باطل شده)' : ''}', style: const pw.TextStyle(fontSize: 18)),
      pw.Text('تاریخ: ${shamsi(at)}  ساعت: ${at.hour}:${at.minute.toString().padLeft(2, '0')}'),
      pw.Text('فروشنده: ${company['name'] ?? '-'}  تلفن: ${company['phone'] ?? '-'}'),
      pw.Text('نشانی: ${company['address'] ?? '-'}  کد اقتصادی: ${company['code'] ?? '-'}'),
      pw.Text('خریدار: ${d['name']}'),
      pw.Text('تلفن: ${l.details('party', d['party_id'] as int)['phone'] ?? '-'}  نشانی: ${l.details('party', d['party_id'] as int)['address'] ?? '-'}'),
      pw.SizedBox(height: 12),
      pw.TableHelper.fromTextArray(headers: ['مبلغ', 'تخفیف', 'قیمت واحد', 'تعداد', 'کالا'], data: data),
      pw.SizedBox(height: 12),
      for (final t in {
        'جمع ردیف‌ها': sum, 'تخفیف کلی': sum + freight + tax - total, 'هزینه حمل': freight,
        'مالیات': tax, 'مبلغ نهایی': total,
        if (d['void'] == 0) ...{'پرداخت‌شده': total - l.remaining(id), 'مانده': l.remaining(id)},
      }.entries)
        pw.Text('${t.key}: ${grouped(t.value)} ریال'),
      pw.SizedBox(height: 40),
      pw.Text('مهر و امضای فروشنده                         امضای خریدار'),
    ],
  ));
  return pdf.save();
}
