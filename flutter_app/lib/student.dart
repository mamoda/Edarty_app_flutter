import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'receipt.dart';

class StudentPage extends StatelessWidget {
  final String school;
  final Map<String, dynamic> student;
  final List<Map<String, dynamic>>? fees; // null لو الدور لا يرى الرسوم
  const StudentPage(this.school, this.student, this.fees, {super.key});

  Future<void> open(BuildContext context, Uri uri) async {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر فتح التطبيق')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = (fees ?? []).where((f) => f['student_id'] == student['id']).toList();
    final net = list.fold<num>(0, (s, f) => s + (f['amount'] as num));
    final phone = '${student['parent_phone']}'.replaceAll(RegExp(r'[^0-9+]'), '');
    var wa = phone.replaceAll('+', '');
    if (wa.startsWith('00')) wa = wa.substring(2);
    if (wa.startsWith('01')) wa = '2$wa'; // رقم مصري
    return Scaffold(
      appBar: AppBar(title: Text('${student['full_name']}')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(child: ListTile(title: Text('${student['parent_name']}'), subtitle: Text('${student['grade']} • $phone'))),
        Row(children: [
          Expanded(child: FilledButton.tonal(onPressed: () => open(context, Uri(scheme: 'tel', path: phone)), child: const Text('اتصال'))),
          const SizedBox(width: 12),
          Expanded(child: FilledButton(onPressed: () => open(context, Uri.parse('https://wa.me/$wa')), child: const Text('واتساب'))),
        ]),
        if (fees != null) Card(child: ListTile(title: const Text('صافي المدفوع'), trailing: Text('$net ج.م', style: Theme.of(context).textTheme.titleLarge))),
        for (final f in list)
          ListTile(
            title: Text('${f['payment_type']} • ${f['amount']} ج.م'),
            subtitle: Text('${f['payment_date']} • ${f['academic_year']}'),
            trailing: IconButton(
              icon: const Icon(Icons.receipt_long),
              onPressed: () async {
                try {
                  await shareReceipt(school, f, '${student['full_name']}');
                } catch (e) {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('خطأ: $e')));
                }
              },
            ),
          ),
      ]),
    );
  }
}
