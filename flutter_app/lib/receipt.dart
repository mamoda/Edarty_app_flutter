import 'dart:convert';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> shareReceipt(String schoolId, Map<String, dynamic> fee, String student) async {
  final school = await Supabase.instance.client.from('schools').select('name, phone').eq('id', schoolId).single();
  Map notes = {};
  try {
    notes = jsonDecode(fee['notes']) as Map;
  } catch (_) {}
  const methods = {'cash': 'نقدي', 'card': 'بطاقة', 'bank_transfer': 'تحويل بنكي', 'check': 'شيك'};
  final number = notes['receipt_number'] ?? '${fee['id']}'.substring(0, 8);
  final rows = {
    'رقم الإيصال': '$number',
    'الطالب': student,
    'البيان': '${fee['payment_type']}',
    'المبلغ': '${(fee['amount'] as num).abs()} ج.م',
    'طريقة الدفع': methods[notes['payment_method']] ?? '-',
    'التاريخ': '${fee['payment_date']}',
    'السنة الدراسية': '${fee['academic_year']}',
  };
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(base: await PdfGoogleFonts.cairoRegular(), bold: await PdfGoogleFonts.cairoBold()),
  );
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a5,
    textDirection: pw.TextDirection.rtl,
    build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      pw.Text('${school['name']}', textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
      pw.Text('${school['phone'] ?? ''}', textAlign: pw.TextAlign.center),
      pw.Divider(),
      for (final r in rows.entries)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 5),
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Text(r.key, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            pw.Text(r.value),
          ]),
        ),
    ]),
  ));
  await Printing.sharePdf(bytes: await doc.save(), filename: 'receipt-$number.pdf');
}
