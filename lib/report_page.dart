import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'main.dart';
import 'reports.dart';
import 'util.dart';

Future<void> openReports(BuildContext context) async {
  final name = await pick(context, 'گزارش‌ها', {for (final k in reports.keys) k: k});
  if (name == null || !context.mounted) return;
  final now = DateTime.now();
  final v = await ask(context, 'بازه شمسی', {'از': '${jalali(now).y}/1/1', 'تا': shamsi(now)});
  if (v == null || !context.mounted) return;
  final end = fromShamsi(v[1]);
  final r = report(l, name, fromShamsi(v[0]), DateTime(end.year, end.month, end.day, 23, 59, 59, 999));
  await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => Scaffold(
    appBar: AppBar(title: Text(name), actions: [
      IconButton(icon: const Icon(Icons.file_download), tooltip: 'خروجی Excel (CSV)', onPressed: () async {
        final file = File('${(await getTemporaryDirectory()).path}/report.csv')
          ..writeAsStringSync(toCsv(r.head, r.rows));
        external = true;
        try {
          await Share.shareXFiles([XFile(file.path)]);
        } finally { external = false; }
      }),
    ]),
    body: SingleChildScrollView(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: DataTable(
      columns: [for (final h in r.head) DataColumn(label: Text(h))],
      rows: [for (final row in r.rows) DataRow(cells: [
        for (var i = 0; i < row.length; i++)
          DataCell(Text(row[i] is int && !const ['سند', 'فاکتور'].contains(r.head[i])
              ? money(row[i] as int) : '${row[i] ?? ''}')),
      ])],
    ))),
  )));
}
