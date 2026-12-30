import 'package:flutter/material.dart';

const navy = Color(0xff172554), blue = Color(0xff2563eb), teal = Color(0xff0d9488);
const palette = [blue, teal, Color(0xff6366f1), Color(0xff0284c7), Color(0xff0891b2), Color(0xff4f46e5), Color(0xff1e40af), Color(0xff0f766e)];
const brand = LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [navy, blue, teal]);

ThemeData appTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final surface = dark ? const Color(0xff172033) : Colors.white;
  final round = BorderRadius.circular(18);
  return ThemeData(
    fontFamily: 'Vazirmatn', brightness: b,
    colorScheme: ColorScheme.fromSeed(seedColor: blue, brightness: b),
    scaffoldBackgroundColor: dark ? const Color(0xff0b1220) : const Color(0xfff2f5fc),
    cardTheme: CardThemeData(color: surface, elevation: 3, shadowColor: navy.withAlpha(40),
        shape: RoundedRectangleBorder(borderRadius: round)),
    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: surface,
        contentPadding: const EdgeInsets.all(16),
        border: OutlineInputBorder(borderRadius: round, borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: round, borderSide: BorderSide(color: blue.withAlpha(50)))),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: surface, indicatorColor: blue.withAlpha(45), elevation: 8),
  );
}

Widget _bubble(IconData icon, Color c, {ImageProvider? picture}) => CircleAvatar(
    radius: 25, backgroundColor: c.withAlpha(35), backgroundImage: picture,
    child: picture == null ? Icon(icon, color: c) : null);

Widget statCard(String title, String value, IconData icon, Color color) => Card(
    child: Padding(padding: const EdgeInsets.all(12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      _bubble(icon, color),
      Text(title, style: const TextStyle(fontSize: 12)),
      FittedBox(child: Text(value, style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.bold))),
    ])));

Widget hero(String title, String value, String sub) => Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(gradient: brand, borderRadius: BorderRadius.circular(28),
        boxShadow: [BoxShadow(color: blue.withAlpha(90), blurRadius: 18, offset: const Offset(0, 8))]),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(title, style: const TextStyle(color: Colors.white70)),
      FittedBox(alignment: Alignment.centerRight, fit: BoxFit.scaleDown,
          child: Text(value, style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.bold))),
      Text(sub, style: const TextStyle(color: Colors.white70)),
    ]));

Widget tile(int n, IconData icon, String title, String sub, {VoidCallback? onTap, ImageProvider? picture}) => Card(
    child: ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: _bubble(icon, palette[n % palette.length], picture: picture),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: sub.isEmpty ? null : Text(sub), trailing: const Icon(Icons.chevron_right), onTap: onTap));

IconData iconFor(String text) {
  const icons = {'جدید': Icons.add_circle, 'هزینه تولید': Icons.factory, 'رسید': Icons.receipt_long,
    'هزینه': Icons.money_off, 'گزارش': Icons.bar_chart, 'صندوق': Icons.account_balance, 'واحد پول': Icons.currency_exchange,
    'چک': Icons.payments, 'تاریخچه': Icons.history, 'هشدار': Icons.auto_awesome, 'فروشنده': Icons.store,
    'پشتیبان': Icons.cloud_upload, 'بازیابی': Icons.restore, 'اثر انگشت': Icons.fingerprint, 'خروج': Icons.logout};
  for (final e in icons.entries) {
    if (text.contains(e.key)) return e.value;
  }
  return Icons.arrow_back;
}

Widget salesChart(List<({String label, int value})> days) {
  final top = days.fold(1, (m, d) => d.value > m ? d.value : m);
  return Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
    const Text('فروش ۷ روز اخیر', style: TextStyle(fontWeight: FontWeight.bold)),
    const SizedBox(height: 12),
    SizedBox(height: 140, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (final d in days)
        Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
          TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: d.value <= 0 ? 0 : d.value / top),
              duration: const Duration(milliseconds: 800), curve: Curves.easeOutCubic,
              builder: (_, t, __) => Container(height: 6 + 108 * t, width: 18,
                  decoration: BoxDecoration(gradient: brand, borderRadius: BorderRadius.circular(9)))),
          Text(d.label, style: const TextStyle(fontSize: 11)),
        ])),
    ])),
  ])));
}
