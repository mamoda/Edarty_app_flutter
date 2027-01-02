import 'dart:typed_data';
import 'package:excel/excel.dart' as xl;
import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

class ReportsPage extends StatefulWidget {
  final List<Map<String, dynamic>> fees, expenses, students;
  const ReportsPage(this.fees, this.expenses, this.students, {super.key});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  DateTimeRange range = DateTimeRange(start: DateTime(DateTime.now().year, DateTime.now().month), end: DateTime.now());

  String day(DateTime d) => d.toIso8601String().substring(0, 10);

  List<(String, String, num)> get rows {
    final names = {for (final s in widget.students) s['id']: s['full_name']};
    bool inside(Object? d) => '$d'.compareTo(day(range.start)) >= 0 && '$d'.compareTo(day(range.end)) <= 0;
    return [
      for (final f in widget.fees)
        if (inside(f['payment_date'])) ('${f['payment_date']}', '${f['payment_type']} - ${names[f['student_id']] ?? ''}', f['amount'] as num),
      for (final e in widget.expenses)
        if (inside(e['expense_date'])) ('${e['expense_date']}', '${e['category']} - ${e['description']}', -(e['amount'] as num)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
  }

  String get name => 'report_${day(range.start)}_${day(range.end)}';

  Future<void> excel() async {
    final book = xl.Excel.createExcel();
    final sheet = book['Sheet1']..isRTL = true;
    sheet.appendRow([xl.TextCellValue('التاريخ'), xl.TextCellValue('البيان'), xl.TextCellValue('المبلغ')]);
    for (final r in rows) {
      sheet.appendRow([xl.TextCellValue(r.$1), xl.TextCellValue(r.$2), xl.DoubleCellValue(r.$3.toDouble())]);
    }
    await Share.shareXFiles(
      [XFile.fromData(Uint8List.fromList(book.encode()!), mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')],
      fileNameOverrides: ['$name.xlsx'],
    );
  }

  Future<void> pdf(num total) async {
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: await PdfGoogleFonts.cairoRegular(), bold: await PdfGoogleFonts.cairoBold()));
    doc.addPage(pw.MultiPage(
      textDirection: pw.TextDirection.rtl,
      maxPages: 500,
      build: (_) => [
        pw.Text('تقرير مالي من ${day(range.start)} إلى ${day(range.end)}'),
        pw.Text('الصافي: $total ج.م'),
        pw.TableHelper.fromTextArray(
          headers: ['المبلغ', 'البيان', 'التاريخ'],
          data: [for (final r in rows) ['${r.$3}', r.$2, r.$1]],
        ),
      ],
    ));
    await Printing.sharePdf(bytes: await doc.save(), filename: '$name.pdf');
  }

  Future<void> safe(Future<void> Function() job) async {
    try {
      await job();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('فشل التصدير: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = rows;
    final total = list.fold<num>(0, (s, r) => s + r.$3);
    return Scaffold(
      appBar: AppBar(title: const Text('التقارير')),
      body: Column(children: [
        TextButton.icon(
          icon: const Icon(Icons.date_range),
          label: Text('${day(range.start)}  ←  ${day(range.end)}'),
          onPressed: () async {
            final picked = await showDateRangePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime(2100), initialDateRange: range);
            if (picked != null) setState(() => range = picked);
          },
        ),
        Text('الصافي: $total ج.م', style: Theme.of(context).textTheme.headlineSmall),
        Expanded(child: ListView.builder(
          itemCount: list.length,
          itemBuilder: (_, i) => ListTile(title: Text(list[i].$2), subtitle: Text(list[i].$1), trailing: Text('${list[i].$3}')),
        )),
        SafeArea(child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          FilledButton.tonal(style: FilledButton.styleFrom(minimumSize: const Size(140, 48)), onPressed: () => safe(() => pdf(total)), child: const Text('PDF')),
          FilledButton.tonal(style: FilledButton.styleFrom(minimumSize: const Size(140, 48)), onPressed: () => safe(excel), child: const Text('Excel')),
        ])),
      ]),
    );
  }
}
