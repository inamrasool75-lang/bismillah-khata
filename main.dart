import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'firebase_options.dart';

const appName = 'بسم اللہ کھاتہ';
final money = NumberFormat('#,##0', 'en_US');
final dateFormat = DateFormat('dd-MM-yyyy  hh:mm a');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Firestore persistence is enabled by default on Android/iOS.
  runApp(const BismillahKhataApp());
}

class BismillahKhataApp extends StatelessWidget {
  const BismillahKhataApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: appName,
        debugShowCheckedModeBanner: false,
        locale: const Locale('ur'),
        supportedLocales: const [Locale('ur'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff176b55)),
          useMaterial3: true,
          scaffoldBackgroundColor: const Color(0xfff6f8f7),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xff176b55),
            foregroundColor: Colors.white,
            centerTitle: true,
          ),
        ),
        home: const AuthGate(),
      );
}

class Db {
  static final auth = FirebaseAuth.instance;
  static final fs = FirebaseFirestore.instance;
  static String get uid => auth.currentUser!.uid;
  static CollectionReference<Map<String, dynamic>> get customers =>
      fs.collection('users').doc(uid).collection('customers');
  static CollectionReference<Map<String, dynamic>> entries(String customerId) =>
      customers.doc(customerId).collection('entries');

  static Future<void> addCustomer(String name, String phone, String note) async {
    final ref = customers.doc();
    await ref.set({
      'name': name.trim(),
      'phone': phone.trim(),
      'note': note.trim(),
      'balance': 0,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // udhaar increases what the customer owes; wasooli reduces it.
  static Future<void> addEntry({
    required String customerId,
    required int amount,
    required String type,
    required String description,
  }) async {
    if (amount <= 0) throw Exception('رقم صفر سے زیادہ ہونی چاہیے۔');
    final customer = customers.doc(customerId);
    final entry = entries(customerId).doc();
    final delta = type == 'udhaar' ? amount : -amount;
    final batch = fs.batch();
    batch.set(entry, {
      'amount': amount,
      'type': type,
      'description': description.trim(),
      'createdAt': FieldValue.serverTimestamp(),
      'deviceTime': DateTime.now().toIso8601String(),
    });
    batch.update(customer, {
      'balance': FieldValue.increment(delta),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  static Future<void> deleteEntry(String customerId, String entryId,
      int amount, String type) async {
    final batch = fs.batch();
    batch.delete(entries(customerId).doc(entryId));
    batch.update(customers.doc(customerId), {
      'balance': FieldValue.increment(type == 'udhaar' ? -amount : amount),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
        stream: Db.auth.authStateChanges(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return snap.data == null ? const LoginPage() : const HomePage();
        },
      );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}
class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController();
  final pass = TextEditingController();
  bool create = false, busy = false;
  String? error;
  Future<void> submit() async {
    setState(() { busy = true; error = null; });
    try {
      if (create) {
        await Db.auth.createUserWithEmailAndPassword(
          email: email.text.trim(), password: pass.text);
      } else {
        await Db.auth.signInWithEmailAndPassword(
          email: email.text.trim(), password: pass.text);
      }
    } on FirebaseAuthException catch (e) {
      setState(() => error = e.message ?? 'لاگ اِن نہیں ہو سکا۔');
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.menu_book_rounded, size: 76, color: Color(0xff176b55)),
          const SizedBox(height: 12),
          const Text(appName, style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
          const Text('اپنا کھاتہ، اپنے موبائل میں اور کلاؤڈ پر'),
          const SizedBox(height: 28),
          TextField(controller: email, keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'ای میل', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: pass, obscureText: true,
            decoration: const InputDecoration(labelText: 'پاس ورڈ (کم از کم 6 حروف)', border: OutlineInputBorder())),
          if (error != null) Padding(padding: const EdgeInsets.all(8),
            child: Text(error!, style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: FilledButton(
            onPressed: busy ? null : submit,
            child: Text(busy ? 'انتظار کریں...' : create ? 'نیا اکاؤنٹ بنائیں' : 'لاگ اِن کریں'))),
          TextButton(onPressed: () => setState(() => create = !create),
            child: Text(create ? 'پہلے سے اکاؤنٹ ہے؟ لاگ اِن' : 'نیا اکاؤنٹ بنائیں')),
          const SizedBox(height: 8),
          const Text('اپنا ای میل اور پاس ورڈ محفوظ رکھیں۔ دوسرے موبائل پر اسی اکاؤنٹ سے لاگ اِن کریں۔',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
        ]),
      ),
    )),
  );
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(appName), actions: [
      IconButton(tooltip: 'لاگ آؤٹ', onPressed: () => Db.auth.signOut(),
        icon: const Icon(Icons.logout))
    ]),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddCustomerPage())),
      icon: const Icon(Icons.person_add), label: const Text('نیا کسٹمر')),
    body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: Db.customers.orderBy('name').snapshots(),
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text('خرابی: ${snap.error}'));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snap.data!.docs;
        final total = docs.fold<int>(0, (s, d) => s + ((d.data()['balance'] ?? 0) as num).toInt());
        return Column(children: [
          Container(width: double.infinity, margin: const EdgeInsets.all(12), padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: const Color(0xff176b55), borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              const Text('کل بقایا (کسٹمرز سے لینے ہیں)', style: TextStyle(color: Colors.white)),
              const SizedBox(height: 8),
              Text('Rs ${money.format(total)}', style: const TextStyle(color: Colors.white, fontSize: 27, fontWeight: FontWeight.bold)),
              Text('کل کسٹمرز: ${docs.length}', style: const TextStyle(color: Colors.white70)),
            ])),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(children: [const Text('کسٹمرز', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
              const Spacer(), Text('${docs.length} ریکارڈ') ])),
          Expanded(child: docs.isEmpty
            ? const Center(child: Text('ابھی کوئی کسٹمر شامل نہیں۔ + دبائیں۔'))
            : ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
              itemCount: docs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 7),
              itemBuilder: (context, i) {
                final d = docs[i], data = d.data();
                final bal = ((data['balance'] ?? 0) as num).toInt();
                return Card(child: ListTile(
                  leading: CircleAvatar(child: Text((data['name'] ?? '?').toString().characters.first)),
                  title: Text(data['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(data['phone'] ?? ''),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end,
                    children: [Text('Rs ${money.format(bal.abs())}', style: TextStyle(fontWeight: FontWeight.bold,
                      color: bal > 0 ? Colors.red : bal < 0 ? Colors.green : Colors.black87)),
                      Text(bal > 0 ? 'بقایا' : bal < 0 ? 'ایڈوانس' : 'حساب صاف', style: const TextStyle(fontSize: 11))]),
                  onTap: () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => CustomerPage(id: d.id, name: data['name'] ?? '', phone: data['phone'] ?? ''))),
                ));
              },
            )),
        ]);
      },
    ),
  );
}

class AddCustomerPage extends StatefulWidget {
  const AddCustomerPage({super.key});
  @override
  State<AddCustomerPage> createState() => _AddCustomerPageState();
}
class _AddCustomerPageState extends State<AddCustomerPage> {
  final name = TextEditingController(), phone = TextEditingController(), note = TextEditingController();
  bool busy = false;
  Future<void> save() async {
    if (name.text.trim().isEmpty) return;
    setState(() => busy = true);
    try {
      await Db.addCustomer(name.text, phone.text, note.text);
      if (mounted) Navigator.pop(context);
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
    finally { if (mounted) setState(() => busy = false); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('نیا کسٹمر')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      TextField(controller: name, decoration: const InputDecoration(labelText: 'کسٹمر کا نام *', border: OutlineInputBorder())),
      const SizedBox(height: 12),
      TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'موبائل نمبر', border: OutlineInputBorder())),
      const SizedBox(height: 12),
      TextField(controller: note, maxLines: 2, decoration: const InputDecoration(labelText: 'نوٹ / پتہ', border: OutlineInputBorder())),
      const SizedBox(height: 18),
      FilledButton(onPressed: busy ? null : save, child: Text(busy ? 'محفوظ ہو رہا ہے...' : 'کسٹمر محفوظ کریں')),
    ]),
  );
}

class CustomerPage extends StatelessWidget {
  final String id, name, phone;
  const CustomerPage({super.key, required this.id, required this.name, required this.phone});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(name), actions: [
      IconButton(tooltip: 'PDF کھاتہ', icon: const Icon(Icons.picture_as_pdf),
        onPressed: () => exportLedger(context, id, name, phone)),
    ]),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddEntryPage(customerId: id))),
      icon: const Icon(Icons.add), label: const Text('نئی انٹری')),
    body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: Db.customers.doc(id).snapshots(),
      builder: (context, customerSnap) {
        final balance = ((customerSnap.data?.data()?['balance'] ?? 0) as num).toInt();
        return Column(children: [
          Container(width: double.infinity, margin: const EdgeInsets.all(12), padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
              Text(phone.isEmpty ? 'موبائل نمبر درج نہیں' : phone),
              const SizedBox(height: 5),
              const Text('موجودہ بقایا'),
              Text('Rs ${money.format(balance.abs())}',
                style: TextStyle(fontSize: 27, fontWeight: FontWeight.bold, color: balance > 0 ? Colors.red : Colors.green)),
              Text(balance > 0 ? 'کسٹمر سے لینے ہیں' : balance < 0 ? 'کسٹمر کا ایڈوانس' : 'حساب صاف'),
            ])),
          Expanded(child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: Db.entries(id).orderBy('createdAt', descending: true).snapshots(),
            builder: (context, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final docs = snap.data!.docs;
              if (docs.isEmpty) return const Center(child: Text('ابھی کوئی لین دین نہیں۔'));
              return ListView.builder(padding: const EdgeInsets.only(bottom: 90), itemCount: docs.length,
                itemBuilder: (context, i) {
                  final d = docs[i], data = d.data();
                  final amount = ((data['amount'] ?? 0) as num).toInt();
                  final isUdhaar = data['type'] == 'udhaar';
                  final ts = data['createdAt'] as Timestamp?;
                  final dt = ts?.toDate() ?? DateTime.tryParse(data['deviceTime'] ?? '') ?? DateTime.now();
                  return Card(margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: ListTile(
                      leading: Icon(isUdhaar ? Icons.call_made : Icons.call_received,
                        color: isUdhaar ? Colors.red : Colors.green),
                      title: Text('${isUdhaar ? 'ادھار دیا' : 'وصولی ہوئی'}  Rs ${money.format(amount)}',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('${dateFormat.format(dt)}\n${data['description'] ?? ''}'),
                      isThreeLine: true,
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) async {
                          if (v == 'delete') {
                            await Db.deleteEntry(id, d.id, amount, data['type']);
                          }
                        },
                        itemBuilder: (_) => const [PopupMenuItem(value: 'delete', child: Text('انٹری حذف کریں'))],
                      ),
                    ));
                });
            },
          )),
        ]);
      },
    ),
  );
}

class AddEntryPage extends StatefulWidget {
  final String customerId;
  const AddEntryPage({super.key, required this.customerId});
  @override
  State<AddEntryPage> createState() => _AddEntryPageState();
}
class _AddEntryPageState extends State<AddEntryPage> {
  final amount = TextEditingController(), description = TextEditingController();
  String type = 'udhaar';
  bool busy = false;
  Future<void> save() async {
    final value = int.tryParse(amount.text.replaceAll(',', '').trim());
    if (value == null || value <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('درست رقم درج کریں۔')));
      return;
    }
    setState(() => busy = true);
    try {
      await Db.addEntry(customerId: widget.customerId, amount: value, type: type, description: description.text);
      if (mounted) Navigator.pop(context);
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
    finally { if (mounted) setState(() => busy = false); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('نئی لین دین انٹری')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'udhaar', label: Text('ادھار دیا'), icon: Icon(Icons.call_made)),
          ButtonSegment(value: 'wasooli', label: Text('وصولی ہوئی'), icon: Icon(Icons.call_received)),
        ],
        selected: {type}, onSelectionChanged: (v) => setState(() => type = v.first)),
      const SizedBox(height: 16),
      TextField(controller: amount, keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'رقم (روپے)', prefixText: 'Rs ', border: OutlineInputBorder())),
      const SizedBox(height: 12),
      TextField(controller: description, maxLines: 2,
        decoration: const InputDecoration(labelText: 'تفصیل / نوٹ', border: OutlineInputBorder())),
      const SizedBox(height: 18),
      FilledButton(onPressed: busy ? null : save, child: Text(busy ? 'محفوظ ہو رہا ہے...' : 'انٹری محفوظ کریں')),
    ]),
  );
}

Future<void> exportLedger(BuildContext context, String id, String name, String phone) async {
  try {
    final customer = await Db.customers.doc(id).get();
    final snap = await Db.entries(id).orderBy('createdAt').get();
    final balance = ((customer.data()?['balance'] ?? 0) as num).toInt();
    final doc = pw.Document();
    doc.addPage(pw.MultiPage(build: (_) => [
      pw.Center(child: pw.Text('Bismillah Khata', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold))),
      pw.SizedBox(height: 12),
      pw.Text('Customer: $name'),
      pw.Text('Phone: $phone'),
      pw.Text('Current balance: Rs ${money.format(balance)}'),
      pw.SizedBox(height: 12),
      pw.Table.fromTextArray(
        headers: ['Date', 'Type', 'Amount (Rs)', 'Description'],
        data: snap.docs.map((d) {
          final x = d.data();
          final ts = x['createdAt'] as Timestamp?;
          final dt = ts?.toDate() ?? DateTime.tryParse(x['deviceTime'] ?? '') ?? DateTime.now();
          return [DateFormat('dd-MM-yyyy').format(dt), x['type'] == 'udhaar' ? 'Credit' : 'Received',
            money.format((x['amount'] as num).toInt()), x['description'] ?? ''];
        }).toList(),
      ),
    ]));
    final Uint8List bytes = await doc.save();
    await Printing.sharePdf(bytes: bytes, filename: 'bismillah-khata-${name.replaceAll(' ', '-')}.pdf');
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF نہیں بن سکی: $e')));
  }
}
