import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SalariesPage extends StatefulWidget {
  final String school;
  final List<Map<String, dynamic>> teachers;
  const SalariesPage(this.school, this.teachers, {super.key});
  @override
  State<SalariesPage> createState() => _SalariesPageState();
}

class _SalariesPageState extends State<SalariesPage> {
  final db = Supabase.instance.client;
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  Map<String, Map<String, dynamic>> records = {};
  bool busy = true, ready = false;

  String get label => '${month.month}/${month.year}';
  String get today => DateTime.now().toIso8601String().substring(0, 10);

  @override
  void initState() {
    super.initState();
    run(() async {});
  }

  /// ينفذ العملية ثم يعيد تحميل حالة الشهر
  Future<void> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      ready = false;
    });
    try {
      await action();
      final rows = await db.from('teacher_salaries').select()
          .eq('school_id', widget.school).eq('month', month.month).eq('year', month.year);
      records = {for (final r in rows) '${r['teacher_id']}': r};
      ready = true;
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('حدث خطأ: $e')));
    }
    if (mounted) setState(() => busy = false);
  }

  void move(int step) {
    month = DateTime(month.year, month.month + step);
    run(() async {});
  }

  List<Map<String, dynamic>> get missing => widget.teachers
      .where((t) => t['status'] == 'active' && !records.containsKey('${t['id']}'))
      .toList();

  /// نفس منطق الموقع: سجلات معلقة + مصروف واحد بالإجمالي
  Future<void> prepare() async {
    final list = missing;
    final total = list.fold<num>(0, (s, t) => s + (t['salary'] as num));
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
          title: Text('تجهيز رواتب $label'),
          content: Text('${list.length} معلم بإجمالي $total ج.م، وهيتسجل المبلغ في المصروفات.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('تأكيد')),
          ],
        ));
    if (ok != true) return;
    final owner = {'user_id': db.auth.currentUser!.id, 'school_id': widget.school};
    await run(() async {
      await db.from('teacher_salaries').insert([
        for (final t in list)
          {...owner, 'teacher_id': t['id'], 'month': month.month, 'year': month.year,
           'amount': t['salary'], 'status': 'pending', 'notes': 'راتب شهر $label'},
      ]);
      await db.from('expenses').insert({...owner, 'category': 'رواتب المعلمين',
        'description': 'رواتب المعلمين لشهر $label', 'amount': total,
        'expense_date': today, 'notes': 'صرف رواتب ${list.length} معلم'});
    });
  }

  Future<void> pay(Object id) => run(() => db.from('teacher_salaries')
      .update({'status': 'paid', 'payment_date': today}).eq('id', id).eq('school_id', widget.school));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('رواتب المعلمين')),
        body: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            TextButton(onPressed: busy ? null : () => move(-1), child: const Text('السابق')),
            Text(label, style: Theme.of(context).textTheme.titleLarge),
            TextButton(onPressed: busy ? null : () => move(1), child: const Text('التالي')),
          ]),
          if (busy) const LinearProgressIndicator(),
          Expanded(child: ListView(children: [
            for (final t in widget.teachers)
              if (ready && (t['status'] == 'active' || records.containsKey('${t['id']}')))
                ListTile(
                  title: Text('${t['name']}'),
                  subtitle: Text('${records['${t['id']}']?['amount'] ?? t['salary']} ج.م'),
                  trailing: switch (records['${t['id']}']?['status']) {
                    null => const Text('لم يُجهز'),
                    'paid' => const Chip(label: Text('تم الصرف')),
                    _ => FilledButton.tonal(
                        onPressed: busy ? null : () => pay(records['${t['id']}']!['id']),
                        child: const Text('صرف')),
                  },
                ),
          ])),
          if (ready && missing.isNotEmpty)
            SafeArea(child: Padding(
              padding: const EdgeInsets.all(12),
              child: FilledButton(onPressed: busy ? null : prepare, child: Text('تجهيز رواتب ${missing.length} معلم')),
            )),
        ]),
      );
}
