import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

SupabaseClient get db => Supabase.instance.client;
typedef Row = Map<String, dynamic>;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: const String.fromEnvironment('SUPABASE_URL'),
    anonKey: const String.fromEnvironment('SUPABASE_KEY'),
  );
  runApp(MaterialApp(
    title: 'إدارتي',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: const Color(0xFF2563EB)),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: StreamBuilder(
      stream: db.auth.onAuthStateChange,
      builder: (_, __) => db.auth.currentSession == null
          ? const Login()
          : Home(key: ValueKey(db.auth.currentUser!.id)),
    ),
  ));
}

void toast(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final email = TextEditingController(), pass = TextEditingController();
  bool busy = false;

  Future<void> submit() async {
    setState(() => busy = true);
    try {
      await db.auth.signInWithPassword(email: email.text.trim(), password: pass.text);
    } catch (e) {
      if (mounted) toast(context, 'تعذر الدخول: $e');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(24), children: [
            Text('إدارتي', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineLarge),
            TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'البريد الإلكتروني')),
            TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور')),
            const SizedBox(height: 24),
            FilledButton(onPressed: busy ? null : submit, child: const Text('دخول')),
          ]),
        ),
      );
}

/// يجلب كل الصفوف (Supabase يرجع 1000 كحد أقصى في الطلب)
Future<List<Row>> fetchAll(String table, String school) async {
  final all = <Row>[];
  while (true) {
    final page = await db.from(table).select().eq('school_id', school)
        .order('created_at', ascending: false).order('id')
        .range(all.length, all.length + 999);
    all.addAll(page);
    if (page.length < 1000) return all;
  }
}

class Field {
  final String key, label;
  final bool number, required;
  final Map<String, String>? options;
  const Field(this.key, this.label, {this.number = false, this.required = true, this.options});
}

const statusField = Field('status', 'الحالة', options: {'active': 'نشط', 'inactive': 'غير نشط'});
const titles = {'students': 'الطلاب', 'fees': 'الرسوم', 'expenses': 'المصروفات', 'teachers': 'المعلمين'};

List<Field> fieldsFor(String table, List<Row> students) => switch (table) {
      'students' => const [
          Field('full_name', 'اسم الطالب'), Field('grade', 'الصف'),
          Field('parent_name', 'ولي الأمر'), Field('parent_phone', 'هاتف ولي الأمر'), statusField,
        ],
      'fees' => [
          Field('student_id', 'الطالب', options: {for (final s in students) s['id']: '${s['full_name']} - ${s['grade']}'}),
          const Field('payment_type', 'نوع العملية', options: {
            'رسوم دراسية': 'رسوم دراسية', 'قسط شهري': 'قسط شهري', 'غرامة تأخير': 'غرامة تأخير',
            'خصم': 'خصم', 'استرداد مبلغ': 'استرداد مبلغ',
          }),
          const Field('amount', 'المبلغ', number: true),
          const Field('academic_year', 'السنة الدراسية'),
          const Field('notes', 'ملاحظات', required: false),
        ],
      'expenses' => const [
          Field('category', 'الفئة'), Field('description', 'الوصف'),
          Field('amount', 'المبلغ', number: true), Field('notes', 'ملاحظات', required: false),
        ],
      _ => const [
          Field('name', 'اسم المعلم'), Field('specialization', 'التخصص'), Field('phone', 'الهاتف'),
          Field('email', 'البريد'), Field('salary', 'الراتب', number: true), statusField,
        ],
    };

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  String? school, role, error;
  Map<String, List<Row>> data = {};
  int tab = 0;
  String search = '';
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  List<String> get tables => switch (role) {
        'admin' => titles.keys.toList(),
        'accountant' => ['students', 'fees', 'expenses'],
        'moderator' => ['students'],
        _ => [],
      };

  Future<void> load() async {
    setState(() { loading = true; error = null; });
    try {
      final roles = await db.from('user_school_roles').select().eq('user_id', db.auth.currentUser!.id);
      if (roles.isEmpty) throw 'لا توجد مدرسة لهذا الحساب. سجّل الدخول من الموقع أولاً.';
      final r = roles.firstWhere((r) => r['is_primary'] == true, orElse: () => roles.first);
      school = r['school_id'];
      role = r['role'];
      data = {for (final t in tables) t: await fetchAll(t, school!)};
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> edit(String table, [Row? old]) async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(
        builder: (_) => EditPage(table, school!, fieldsFor(table, data['students'] ?? []), old)));
    if (saved == true) load();
  }

  Future<void> remove(String table, Row row) async {
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
          title: const Text('تأكيد الحذف'),
          content: Text(table == 'students' ? 'قد تُحذف أيضاً مدفوعات الطالب. متأكد؟' : 'متأكد من الحذف؟'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف')),
          ],
        ));
    if (ok != true) return;
    try {
      await db.from(table).delete().eq('id', row['id']).eq('school_id', school!);
      load();
    } catch (e) {
      if (mounted) toast(context, 'فشل الحذف: $e');
    }
  }

  double sum(String t) => (data[t] ?? []).fold(0, (s, r) => s + (r['amount'] as num));

  Widget dashboard() {
    // مثل الموقع: صافي الإيراد = مجموع المبالغ (السالب خصم أو استرداد)
    final cards = {
      if (data['students'] != null) 'عدد الطلاب': '${data['students']!.length}',
      if (data['teachers'] != null) 'عدد المعلمين': '${data['teachers']!.length}',
      if (data['fees'] != null) 'صافي الإيرادات': '${sum('fees').toStringAsFixed(2)} ج.م',
      if (data['expenses'] != null) 'المصروفات': '${sum('expenses').toStringAsFixed(2)} ج.م',
      if (data['expenses'] != null) 'صافي الربح': '${(sum('fees') - sum('expenses')).toStringAsFixed(2)} ج.م',
    };
    return ListView(padding: const EdgeInsets.all(12), children: [
      for (final c in cards.entries)
        Card(child: ListTile(title: Text(c.key), subtitle: Text(c.value, style: Theme.of(context).textTheme.headlineSmall))),
    ]);
  }

  Widget listing(String table) {
    final names = {for (final s in data['students'] ?? <Row>[]) s['id']: s['full_name']};
    (String, String) text(Row r) => switch (table) {
          'students' => (r['full_name'] ?? '', '${r['grade']} • ${r['parent_phone']}'),
          'fees' => ('${names[r['student_id']] ?? ''} • ${r['amount']} ج.م', '${r['payment_type']} • ${r['payment_date']}'),
          'expenses' => ('${r['description']} • ${r['amount']} ج.م', '${r['category']} • ${r['expense_date']}'),
          _ => (r['name'] ?? '', '${r['specialization']} • ${r['salary']} ج.م'),
        };
    final rows = data[table]!.where((r) => '${text(r)}'.contains(search)).toList();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(8),
        child: TextField(key: ValueKey(table), onChanged: (v) => setState(() => search = v),
            decoration: const InputDecoration(labelText: 'بحث', prefixIcon: Icon(Icons.search))),
      ),
      Expanded(child: RefreshIndicator(
        onRefresh: load,
        child: ListView.builder(
          padding: const EdgeInsets.only(bottom: 88),
          itemCount: rows.length,
          itemBuilder: (_, i) => ListTile(
            title: Text(text(rows[i]).$1),
            subtitle: Text(text(rows[i]).$2),
            // المدفوعات لا تُعدَّل من الموبايل حفاظاً على بيانات الإيصال
            onTap: table == 'fees' ? null : () => edit(table, rows[i]),
            trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => remove(table, rows[i])),
          ),
        ),
      )),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final pages = ['home', ...tables];
    final i = tab < pages.length ? tab : 0;
    return Scaffold(
      appBar: AppBar(title: Text(titles[pages[i]] ?? 'الرئيسية'), actions: [
        IconButton(icon: const Icon(Icons.refresh), onPressed: load),
        IconButton(icon: const Icon(Icons.logout), onPressed: () => db.auth.signOut()),
      ]),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(error!)))
              : i == 0 ? dashboard() : listing(pages[i]),
      floatingActionButton: !loading && error == null && i > 0
          ? FloatingActionButton(onPressed: () => edit(pages[i]), child: const Icon(Icons.add))
          : null,
      bottomNavigationBar: pages.length < 2 ? null : NavigationBar(
        selectedIndex: i,
        onDestinationSelected: (v) => setState(() { tab = v; search = ''; }),
        destinations: [
          for (final p in pages)
            NavigationDestination(
              icon: Icon(const {'home': Icons.dashboard, 'students': Icons.school, 'fees': Icons.payments, 'expenses': Icons.receipt_long, 'teachers': Icons.person}[p]),
              label: titles[p] ?? 'الرئيسية'),
        ],
      ),
    );
  }
}

class EditPage extends StatefulWidget {
  final String table, school;
  final List<Field> fields;
  final Row? old;
  const EditPage(this.table, this.school, this.fields, this.old, {super.key});
  @override
  State<EditPage> createState() => _EditPageState();
}

class _EditPageState extends State<EditPage> {
  final form = GlobalKey<FormState>();
  late final Row values = {
    for (final f in widget.fields)
      f.key: widget.old?[f.key]?.toString() ??
          (f.key == 'status' ? 'active' : f.key == 'academic_year' ? year() : null),
  };
  bool busy = false;

  String year() {
    final n = DateTime.now();
    final y = n.month >= 8 ? n.year : n.year - 1;
    return '$y-${y + 1}';
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    form.currentState!.save();
    setState(() => busy = true);
    final row = <String, dynamic>{
      for (final f in widget.fields)
        f.key: f.number ? double.parse(values[f.key]) : values[f.key] ?? '',
      'school_id': widget.school,
    };
    if (widget.table == 'fees') {
      final type = row['payment_type'];
      final kind = type == 'خصم' ? 'discount' : type == 'استرداد مبلغ' ? 'refund' : type == 'غرامة تأخير' ? 'late_fee' : 'deposit';
      final amount = (row['amount'] as double).abs();
      row['amount'] = kind == 'discount' || kind == 'refund' ? -amount : amount;
      row['notes'] = jsonEncode({
        'text': row['notes'], 'payment_method': 'cash', 'transaction_type': kind,
        'original_amount': amount, 'receipt_number': 'M-${DateTime.now().millisecondsSinceEpoch}',
      });
    }
    try {
      if (widget.old == null) {
        row['user_id'] = db.auth.currentUser!.id;
        await db.from(widget.table).insert(row);
      } else {
        await db.from(widget.table).update(row).eq('id', widget.old!['id']).eq('school_id', widget.school);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        toast(context, 'فشل الحفظ: $e');
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(titles[widget.table]!)),
        body: Form(
          key: form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              for (final f in widget.fields)
                if (f.options != null)
                  DropdownButtonFormField<String>(
                    value: f.options!.containsKey(values[f.key]) ? values[f.key] : null,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: f.label),
                    items: [for (final o in f.options!.entries) DropdownMenuItem(value: o.key, child: Text(o.value))],
                    onChanged: (v) => values[f.key] = v,
                    validator: (v) => v == null ? 'مطلوب' : null,
                  )
                else
                  TextFormField(
                    initialValue: values[f.key],
                    decoration: InputDecoration(labelText: f.label),
                    keyboardType: f.number ? const TextInputType.numberWithOptions(decimal: true) : null,
                    onSaved: (v) => values[f.key] = v?.trim(),
                    validator: (v) {
                      if (f.required && (v == null || v.trim().isEmpty)) return 'مطلوب';
                      if (f.number && (double.tryParse(v!.trim()) ?? -1) < 0) return 'رقم غير صحيح';
                      return null;
                    },
                  ),
              const SizedBox(height: 24),
              FilledButton(onPressed: busy ? null : save, child: const Text('حفظ')),
            ]),
          ),
        ),
      );
}
