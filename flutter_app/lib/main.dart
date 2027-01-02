import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'receipt.dart';
import 'salaries.dart';
import 'student.dart';
import 'reports.dart';

SupabaseClient get db => Supabase.instance.client;
typedef DbRow = Map<String, dynamic>;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: const String.fromEnvironment('SUPABASE_URL'),
    anonKey: const String.fromEnvironment('SUPABASE_KEY'),
  );
  runApp(MaterialApp(
    title: 'إدارتي',
    debugShowCheckedModeBanner: false,
    theme: appTheme(Brightness.light),
    darkTheme: appTheme(Brightness.dark),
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

const navy = Color(0xFF132A4F), green = Color(0xFF6CB52D);

ThemeData appTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final cs = ColorScheme.fromSeed(seedColor: navy, brightness: b).copyWith(
      primary: dark ? const Color(0xFF9BD65F) : navy,
      onPrimary: dark ? navy : Colors.white,
      secondary: green);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  final base = ThemeData(colorScheme: cs);
  return base.copyWith(
    textTheme: GoogleFonts.cairoTextTheme(base.textTheme),
    scaffoldBackgroundColor: dark ? const Color(0xFF0B1628) : const Color(0xFFF4F6FA),
    appBarTheme: AppBarTheme(backgroundColor: navy, foregroundColor: Colors.white, centerTitle: true,
        titleTextStyle: GoogleFonts.cairo(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
    cardTheme: CardThemeData(elevation: 1, shadowColor: Colors.black26, color: dark ? const Color(0xFF15233B) : Colors.white, shape: shape),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF15233B) : Colors.white,
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: cs.outlineVariant)),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(64, 52), shape: shape)),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(backgroundColor: green, foregroundColor: Colors.white),
    navigationBarTheme: NavigationBarThemeData(indicatorColor: green.withValues(alpha: 0.25)),
  );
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
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
              child: Image.asset('assets/logo.png', height: 100),
            ),
            const SizedBox(height: 32),
            Text('مرحباً بك', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
            const Text('سجّل الدخول لإدارة مدرستك', textAlign: TextAlign.center),
            const SizedBox(height: 24),
            TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'البريد الإلكتروني', prefixIcon: Icon(Icons.mail_outline))),
            const SizedBox(height: 12),
            TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور', prefixIcon: Icon(Icons.lock_outline))),
            const SizedBox(height: 24),
            FilledButton(onPressed: busy ? null : submit, child: const Text('دخول')),
          ]),
        ),
      );
}

/// يجلب كل الصفوف (Supabase يرجع 1000 كحد أقصى في الطلب)
Future<List<DbRow>> fetchAll(String table, String school) async {
  final all = <DbRow>[];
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

List<Field> fieldsFor(String table, List<DbRow> students) => switch (table) {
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
          const Field('payment_method', 'طريقة الدفع', options: {'cash': 'نقدي', 'card': 'بطاقة', 'bank_transfer': 'تحويل بنكي', 'check': 'شيك'}),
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
  Map<String, List<DbRow>> data = {};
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

  Future<void> edit(String table, [DbRow? old]) async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(
        builder: (_) => EditPage(table, school!, fieldsFor(table, data['students'] ?? []), old)));
    if (saved == true) load();
  }

  Future<void> remove(String table, DbRow row) async {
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
    final cs = Theme.of(context).colorScheme;
    final money = data.containsKey('fees') && data.containsKey('expenses');
    final now = DateTime.now();
    final months = [for (var i = 5; i >= 0; i--) DateTime(now.year, now.month - i)];
    final values = [
      for (final m in months)
        (data['fees'] ?? <DbRow>[])
            .where((r) => '${r['payment_date']}'.startsWith('${m.year}-${'${m.month}'.padLeft(2, '0')}'))
            .fold(0.0, (t, r) => t + (r['amount'] as num))
    ];
    final top = values.fold(1.0, (a, b) => b > a ? b : a);
    Widget stat(String label, String value, IconData icon) => SizedBox(
        width: (MediaQuery.sizeOf(context).width - 32) / 2,
        child: Card(margin: const EdgeInsets.all(2), child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(backgroundColor: green.withValues(alpha: 0.15), child: Icon(icon, color: green)),
            const SizedBox(height: 8),
            Text(label),
            FittedBox(child: Text(value, style: Theme.of(context).textTheme.headlineSmall)),
          ]),
        )));
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(padding: const EdgeInsets.all(12), children: [
        if (money)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(colors: [navy, Color(0xFF24508F)]),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('صافي الربح', style: TextStyle(color: Colors.white70)),
              Text('${(sum('fees') - sum('expenses')).toStringAsFixed(2)} ج.م',
                  style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold)),
            ]),
          ),
        const SizedBox(height: 8),
        Wrap(spacing: 4, runSpacing: 4, children: [
        if (data['students'] != null) stat('الطلاب', '${data['students']!.length}', Icons.school),
        if (data['teachers'] != null) stat('المعلمين', '${data['teachers']!.length}', Icons.person),
        if (data['fees'] != null) stat('الإيرادات', sum('fees').toStringAsFixed(0), Icons.trending_up),
        if (data['expenses'] != null) stat('المصروفات', sum('expenses').toStringAsFixed(0), Icons.trending_down),
        ]),
        const SizedBox(height: 8),
        if (data['fees'] != null)
          Card(child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              const Text('الإيرادات آخر 6 شهور'),
              const SizedBox(height: 12),
              SizedBox(height: 160, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (var i = 0; i < 6; i++)
                  Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    FittedBox(child: Text(values[i].toStringAsFixed(0))),
                    Container(
                      height: values[i] > 0 ? 110 * values[i] / top : 2,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(color: green, borderRadius: BorderRadius.circular(6)),
                    ),
                    Text('${months[i].month}'),
                  ])),
              ])),
            ]),
          )),
      ]),
    );
  }

  Widget listing(String table) {
    final names = {for (final s in data['students'] ?? <DbRow>[]) s['id']: s['full_name']};
    (String, String) text(DbRow r) => switch (table) {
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
          itemBuilder: (_, i) => Card(margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), child: ListTile(
            title: Text(text(rows[i]).$1),
            subtitle: Text(text(rows[i]).$2),
            // المدفوعات لا تُعدَّل من الموبايل حفاظاً على بيانات الإيصال
            onTap: table == 'fees'
                ? null
                : table == 'students'
                    ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => StudentPage(school!, rows[i], data['fees'])))
                    : () => edit(table, rows[i]),
            leading: CircleAvatar(child: Text(text(rows[i]).$1.isEmpty ? '؟' : text(rows[i]).$1.characters.first)),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (table == 'students')
                IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => edit(table, rows[i])),
              if (table == 'fees')
                IconButton(
                  icon: const Icon(Icons.receipt_long),
                  onPressed: () async {
                    try {
                      await shareReceipt(school!, rows[i], '${names[rows[i]['student_id']] ?? ''}');
                    } catch (e) {
                      if (mounted) toast(context, 'تعذر إنشاء الإيصال: $e');
                    }
                  },
                ),
              IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => remove(table, rows[i])),
            ]),
          )),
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
        if (!loading && pages[i] == 'teachers')
          IconButton(
            tooltip: 'الرواتب',
            icon: const Icon(Icons.account_balance_wallet),
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => SalariesPage(school!, data['teachers']!)));
              load();
            },
          ),
        if (!loading && data['fees'] != null && data['expenses'] != null)
          IconButton(
            tooltip: 'التقارير',
            icon: const Icon(Icons.bar_chart),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReportsPage(data['fees']!, data['expenses']!, data['students']!))),
          ),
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
  final DbRow? old;
  const EditPage(this.table, this.school, this.fields, this.old, {super.key});
  @override
  State<EditPage> createState() => _EditPageState();
}

class _EditPageState extends State<EditPage> {
  final form = GlobalKey<FormState>();
  late final DbRow values = {
    for (final f in widget.fields)
      f.key: widget.old?[f.key]?.toString() ??
          (f.key == 'status' ? 'active' : f.key == 'payment_method' ? 'cash' : f.key == 'academic_year' ? year() : null),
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
        'text': row['notes'], 'payment_method': row.remove('payment_method'), 'transaction_type': kind,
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
