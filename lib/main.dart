import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'extras.dart';
import 'invoice_pdf.dart';
import 'ledger.dart';
import 'util.dart';

late Ledger l;
late String dbPath;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  dbPath = '${(await getApplicationDocumentsDirectory()).path}/acc.db';
  l = Ledger(dbPath, '-')..initUsers();
  ThemeData theme(Brightness b) => ThemeData(
      fontFamily: 'Vazirmatn', colorSchemeSeed: const Color(0xff123a73), brightness: b);
  runApp(MaterialApp(
    theme: theme(Brightness.light),
    darkTheme: theme(Brightness.dark),
    locale: const Locale('fa'),
    supportedLocales: const [Locale('fa')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const App(),
  ));
}

String money(int v) => '${v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')} ریال';
int number(String s) => int.parse(latin(s).replaceAll(',', ''));

/// Asks for all fields; none may be empty. Labels containing PIN are hidden.
Future<List<String>?> ask(BuildContext context, String title, Map<String, String> fields) {
  final c = [for (final v in fields.values) TextEditingController(text: v)];
  final key = GlobalKey<FormState>();
  return showDialog(context: context, builder: (x) => AlertDialog(
    title: Text(title),
    content: Form(key: key, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < c.length; i++)
        TextFormField(controller: c[i],
            obscureText: fields.keys.elementAt(i).contains('PIN'),
            decoration: InputDecoration(labelText: fields.keys.elementAt(i)),
            validator: (v) => v!.trim().isEmpty ? 'لازم است' : null),
    ]))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(x), child: const Text('انصراف')),
      FilledButton(onPressed: () {
        if (key.currentState!.validate()) Navigator.pop(x, [for (final e in c) e.text.trim()]);
      }, child: const Text('تأیید')),
    ],
  ));
}

Future<T?> pick<T>(BuildContext context, String title, Map<T, String> options) =>
    showDialog<T>(context: context, builder: (x) => SimpleDialog(title: Text(title), children: [
      for (final o in options.entries)
        SimpleDialogOption(onPressed: () => Navigator.pop(x, o.key), child: Text(o.value)),
    ]));

class App extends StatefulWidget {
  const App({super.key});
  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  String? role;
  int tab = 0;
  bool external = false; // share sheet or file picker is open
  late final AppLifecycleListener life;
  @override
  void initState() {
    super.initState();
    life = AppLifecycleListener(onHide: () {
      if (external || role == null) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      setState(() => role = null);
    });
  }
  @override
  void dispose() { life.dispose(); super.dispose(); }

  Future<void> run(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('انجام نشد: $e')));
    }
    if (mounted) setState(() {});
  }

  Widget button(String text, Future<void> Function() f) => Padding(
      padding: const EdgeInsets.all(6),
      child: FilledButton(onPressed: () => run(f), child: Text(text)));

  Future<void> signIn() async {
    final first = !l.hasUsers;
    final v = await ask(context, first ? 'ساخت مدیر' : 'ورود', {'نام کاربری': '', 'PIN (حداقل ۴ رقم)': ''});
    if (v == null) return;
    if (first) l.addUser(v[0], latin(v[1]), 'admin');
    role = l.login(v[0], latin(v[1]));
    tab = 0;
    if (role == null) throw StateError('نام یا PIN نادرست است');
  }

  int sum(String where, [List<Object?> a = const []]) => (l.db.select(
      'SELECT SUM(debit-credit) v FROM post p JOIN entry e ON e.id=p.entry_id WHERE $where', a)
      .first['v'] as int?) ?? 0;
  List<Map<String, dynamic>> rows(String q) => l.db.select(q);

  List<Widget> dashboard() {
    final now = DateTime.now(), j = jalali(now);
    final today = DateTime(now.year, now.month, now.day);
    final month = fromShamsi('${j.y}/${j.m}/1');
    int sales(DateTime from) => -sum('account=4000 AND e.at>=?', [from.toUtc().toIso8601String()]);
    final p = l.profit(month, now);
    return [
      for (final c in {
        'فروش امروز': sales(today), 'فروش ماه': sales(month),
        if (role != 'seller') ...{
          'سود ناخالص ماه': p.gross, 'سود خالص ماه': p.net,
          'صندوق': sum('account=1000'), 'بانک': sum('account=1010'),
          'مطالبات': sum('account=1100'), 'بدهی': -sum('account=2100'),
          'چک‌های دریافتی': sum('account=1300'), 'چک‌های پرداختی': -sum('account=2300'),
        },
      }.entries)
        Card(child: ListTile(title: Text(c.key), trailing: Text(money(c.value)))),
      if (role != 'seller')
        Card(child: ListTile(
            title: const Text('چک‌های سررسید شده یا تا ۷ روز آینده'),
            trailing: Text('${l.db.select("SELECT 1 FROM cheque WHERE status='pending' AND due<=?", [today.add(const Duration(days: 7)).toUtc().toIso8601String()]).length}'))),
    ];
  }

  Future<void> newInvoice() async {
    final sale = role == 'seller' ? true
        : await pick(context, 'نوع', {true: 'فروش', false: 'خرید'});
    if (sale == null || !mounted) return;
    final party = await pick(context, 'طرف حساب',
        {for (final r in rows('SELECT * FROM party')) r['id'] as int: r['name'] as String});
    if (party == null) return;
    final items = <Item>[];
    do {
      if (!mounted) return;
      final id = await pick(context, 'کالا',
          {for (final r in rows('SELECT * FROM product')) r['id'] as int: r['name'] as String});
      if (id == null || !mounted) break;
      final v = await ask(context, 'ردیف', {'تعداد': '1', 'قیمت واحد (ریال)': '', 'تخفیف ردیف': '0'});
      if (v == null) break;
      items.add((product: id, qty: (double.parse(latin(v[0])) * 1000).round(),
          price: number(v[1]), discount: number(v[2])));
    } while (mounted && await pick(context, 'ردیف دیگر؟', {true: 'بله', false: 'خیر'}) == true);
    if (items.isEmpty || !mounted) return;
    final v = await ask(context, 'جمع فاکتور', {'تخفیف کلی': '0', 'هزینه حمل': '0', 'مالیات': '0'});
    if (v == null) return;
    l.invoice(sale: sale, party: party, items: items,
        discount: number(v[0]), freight: number(v[1]), tax: number(v[2]));
  }

  Future<void> invoiceMenu(int id) async {
    final d = l.db.select('SELECT * FROM doc WHERE id=?', [id]).first;
    final sale = d['sale'] == 1;
    final a = await pick(context, 'فاکتور $id', {
      if (sale) 'print': 'چاپ / ذخیره PDF',
      if (sale) 'share': 'ارسال PDF',
      if (role != 'seller') 'cheque': 'تسویه با چک',
      'pay': 'دریافت / پرداخت',
      'adv': 'تسویه از پیش‌دریافت',
      if (role == 'admin') 'void': 'ابطال',
    });
    if (a == 'void') l.voidDoc(id);
    if (!mounted || a == null || a == 'void') return;
    if (a == 'cheque') return chequeForm(context, incoming: sale, party: d['party_id'] as int, doc: id);
    if (a == 'print' || a == 'share') {
      final bytes = await invoicePdf(l, id, await rootBundle.load('assets/Vazirmatn-Regular.ttf'));
      external = true;
      try {
        if (a == 'print') {
          await Printing.layoutPdf(onLayout: (_) => bytes);
        } else {
          await Printing.sharePdf(bytes: bytes, filename: 'invoice-$id.pdf');
        }
      } finally { external = false; }
      return;
    }
    final v = await ask(context, 'مبلغ', a == 'adv'
        ? {'مبلغ': '${l.remaining(id)}'}
        : {'نقدی': '${l.remaining(id)}', 'بانک / کارت‌خوان': '0'});
    if (v == null) return;
    if (a == 'adv') {
      l.applyAdvance(id, number(v[0]));
    } else {
      l.pay(id, [
        if (number(v[0]) != 0) (account: 1000, amount: number(v[0])),
        if (number(v[1]) != 0) (account: 1010, amount: number(v[1])),
      ]);
    }
  }

  Future<void> partyMenu(int id) async {
    final a = await pick(context, 'طرف حساب', {'st': 'دفتر حساب', 'adv': 'ثبت پیش‌دریافت'});
    if (a == null || !mounted) return;
    if (a == 'adv') {
      final v = await ask(context, 'پیش‌دریافت', {'مبلغ': '', 'حساب (1000 صندوق، 1010 بانک)': '1000'});
      if (v != null) l.advance(id, (account: number(v[1]), amount: number(v[0])));
      return;
    }
    final now = DateTime.now();
    final v = await ask(context, 'بازه شمسی', {'از': '${jalali(now).y}/1/1', 'تا': shamsi(now)});
    if (v == null || !mounted) return;
    final end = fromShamsi(v[1]);
    final s = l.statement(id, fromShamsi(v[0]), DateTime(end.year, end.month, end.day, 23, 59, 59, 999));
    const names = {'invoice': 'فاکتور', 'payment': 'دریافت/پرداخت', 'apply': 'تسویه از پیش‌دریافت', 'void': 'ابطال', 'reversal': 'برگشت سند', 'cheque': 'ثبت چک', 'cheque_cleared': 'وصول چک', 'cheque_bounced': 'برگشت چک', 'cheque_endorsed': 'واگذاری چک'};
    final entry = await pick<int>(context, 'اول دوره: ${money(s.opening)}\nپایان: ${money(s.closing)}\n(مثبت = بدهکار)', {
      for (final r in s.rows)
        r['id'] as int: '${shamsi(DateTime.parse(r['at'] as String).toLocal())} ${names[r['kind']]}\n'
            'بدهکار ${money(r['debit'] as int)} | بستانکار ${money(r['credit'] as int)}\nمانده ${money(r['balance'] as int)}',
    });
    if (entry == null || role != 'admin' || !mounted) return;
    if (await pick(context, 'این سند برگشت بخورد؟', {true: 'بله', false: 'خیر'}) == true) l.reverse(entry);
  }

  Future<void> backup() async {
    final path = '${(await getTemporaryDirectory()).path}/backup-${DateTime.now().millisecondsSinceEpoch}.db';
    l.backup(path);
    external = true;
    try {
      await Share.shareXFiles([XFile(path), XFile('$path.sha256')]);
    } finally { external = false; }
  }

  Future<void> restore() async {
    external = true;
    final List<XFile> files;
    try {
      files = await openFiles();
    } finally { external = false; }
    if (files.isEmpty) return;
    if (files.length != 2) throw StateError('هر دو فایل db و sha256 را انتخاب کنید');
    final path = '${(await getTemporaryDirectory()).path}/restore.db';
    for (final f in files) {
      File(f.name.endsWith('.sha256') ? '$path.sha256' : path).writeAsBytesSync(await f.readAsBytes());
    }
    Ledger.verify(path);
    l.db.dispose();
    try {
      Ledger.restore(path, dbPath);
    } finally {
      l = Ledger(dbPath, '-')..initUsers();
    }
    role = null;
  }

  @override
  Widget build(BuildContext context) {
    if (role == null) {
      return Scaffold(body: Center(child: button('ورود', signIn)));
    }
    final List<Widget> body = switch (tab) {
      0 => dashboard(),
      1 => [
          button('کالای جدید', () async {
            final v = await ask(context, 'کالا', {'نام': '', 'کد SKU': ''});
            if (v != null) l.addProduct(v[0], v[1]);
          }),
          for (final r in rows('SELECT * FROM product'))
            ListTile(title: Text('${r['name']}'), trailing: Text('موجودی ${(r['qty'] as int) / 1000}')),
        ],
      2 => [
          button('شخص جدید', () async {
            final v = await ask(context, 'شخص', {'نام': '', 'سقف اعتبار (۰ = بدون سقف)': '0'});
            if (v != null) l.addParty(v[0], creditLimit: number(v[1]) == 0 ? null : number(v[1]));
          }),
          for (final r in rows('SELECT * FROM party'))
            ListTile(title: Text('${r['name']}'), subtitle: Text('مانده ${money(l.balance(r['id'] as int))}'),
                onTap: () => run(() => partyMenu(r['id'] as int))),
        ],
      3 => [
          button('فاکتور جدید', newInvoice),
          for (final r in rows('SELECT d.*,p.name FROM doc d JOIN party p ON p.id=d.party_id ORDER BY d.id DESC'))
            ListTile(
                title: Text('${r['id']} - ${r['sale'] == 1 ? 'فروش' : 'خرید'} - ${r['name']}'),
                subtitle: Text('${shamsi(DateTime.parse(r['at'] as String).toLocal())} | ${money(r['total'] as int)}'),
                trailing: Text(r['void'] == 1 ? 'باطل' : 'مانده ${money(l.remaining(r['id'] as int))}'),
                onTap: r['void'] == 1 ? null : () => run(() => invoiceMenu(r['id'] as int))),
        ],
      _ => [
          if (role != 'seller') button('ثبت هزینه', () async {
            final kind = await pick(context, 'نوع هزینه', {true: 'مستقیم', false: 'عمومی'});
            if (kind == null || !mounted) return;
            final v = await ask(context, 'هزینه از صندوق', {'مبلغ': ''});
            if (v != null) l.expense(number(v[0]), direct: kind);
          }),
          if (role != 'seller') button('چک‌ها', () => cheques(context)),
          if (role == 'admin') ...[
            button('مشخصات فروشنده', () => companyForm(context)),
            button('کاربر جدید', () async {
              final r = await pick(context, 'نقش', {'accountant': 'حسابدار', 'seller': 'فروشنده', 'admin': 'مدیر'});
              if (r == null || !mounted) return;
              final v = await ask(context, 'کاربر', {'نام کاربری': '', 'PIN': ''});
              if (v != null) l.addUser(v[0], latin(v[1]), r);
            }),
            button('پشتیبان‌گیری', backup),
            button('بازیابی (جایگزین همه اطلاعات)', restore),
          ],
          button('خروج', () async => role = null),
        ],
    };
    return Scaffold(
      appBar: AppBar(title: Text('${l.user} | ${shamsi(DateTime.now())}')),
      body: ListView(padding: const EdgeInsets.all(8), children: body),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard), label: 'داشبورد'),
          NavigationDestination(icon: Icon(Icons.inventory), label: 'کالا'),
          NavigationDestination(icon: Icon(Icons.people), label: 'اشخاص'),
          NavigationDestination(icon: Icon(Icons.receipt), label: 'فاکتور'),
          NavigationDestination(icon: Icon(Icons.more_horiz), label: 'بیشتر'),
        ],
      ),
    );
  }
}
