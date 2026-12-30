import 'package:flutter/material.dart';

const palette = [Color(0xff1e3a8a), Color(0xff1d4ed8), Color(0xff0369a1), Color(0xff0e7490),
  Color(0xff0f766e), Color(0xff3730a3), Color(0xff334155), Color(0xff2563eb)];

LinearGradient gradient(Color c) => LinearGradient(
    begin: Alignment.topRight, end: Alignment.bottomLeft,
    colors: [c, Color.lerp(c, const Color(0xff0f172a), .3)!]);

Widget statCard(String title, String value, IconData icon, Color color) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(gradient: gradient(color), borderRadius: BorderRadius.circular(20)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Icon(icon, color: Colors.white70, size: 28),
      Text(title, style: const TextStyle(color: Colors.white70)),
      FittedBox(child: Text(value, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold))),
    ]));

Widget tile(int n, IconData icon, String title, String sub, {VoidCallback? onTap, ImageProvider? picture}) => Card(
    child: ListTile(
        leading: CircleAvatar(backgroundColor: palette[n % palette.length],
            backgroundImage: picture,
            child: picture == null ? Icon(icon, color: Colors.white) : null),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(sub), onTap: onTap));

Widget salesChart(List<({String label, int value})> days) {
  final top = days.fold(1, (m, d) => d.value > m ? d.value : m);
  return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(children: [
    const Text('فروش ۷ روز اخیر'),
    const SizedBox(height: 10),
    SizedBox(height: 140, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (var i = 0; i < days.length; i++)
        Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
          TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: days[i].value <= 0 ? 0 : days[i].value / top),
              duration: const Duration(milliseconds: 700),
              builder: (_, t, __) => Container(height: 4 + 110 * t, margin: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(gradient: gradient(palette[1]), borderRadius: BorderRadius.circular(8)))),
          Text(days[i].label, style: const TextStyle(fontSize: 11)),
        ])),
    ])),
  ])));
}
