import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'airtime_page.dart';
import 'bill_requests_page.dart';
import 'buy_data_page.dart';
import 'electricity_page.dart';
import 'tv_subscription_page.dart';

const _bg = Color(0xFF050A0D);
const _panel = Color(0xFF0A1A1F);
const _green = Color(0xFF16C784);
const _muted = Color(0xFF8FA3C8);
const _line = Color(0xFF1B2A44);

AppBar _bar(String t) => AppBar(
      backgroundColor: _bg,
      elevation: 0,
      iconTheme: const IconThemeData(color: Colors.white),
      title: Text(t, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
    );

InputDecoration _dec(String label) => InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: _muted),
      filled: true,
      fillColor: _panel,
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _green)),
    );

// ---------------- Terms & Conditions ----------------
class TermsPage extends StatelessWidget {
  const TermsPage({super.key});

  static const _sections = <List<String>>[
    ['1. About Mamash Pay', 'Mamash Pay is a digital wallet and payments app. By creating an account you agree to these terms.'],
    ['2. Your account', 'You must be 18 or older and give true information. Keep your PIN private. Mamash Pay will never ask you for your PIN, and you are responsible for activity done with it.'],
    ['3. Payments and requests', 'Some services, such as bill payments, flights and withdrawals, are processed as requests. A request shows as pending until it is confirmed, completed or rejected, and you can follow its status in the app.'],
    ['4. Fees and limits', 'Transaction limits depend on your account tier. Any fee is shown before you confirm a payment.'],
    ['5. Verification', 'We may ask you to verify your identity before raising your limits or using some services.'],
    ['6. Misuse', 'We may restrict or close accounts used for fraud, illegal activity or abuse of the service.'],
    ['7. Privacy', 'We keep your details safe and use them only to run your account and the services you request.'],
    ['8. Changes', 'We may update these terms. Continuing to use the app means you accept the updated terms.'],
    ['9. Contact', 'For help, use the Mamash AI assistant or the support options in the app.'],
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: _bar('Terms & Conditions'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
        children: [
          for (final s in _sections) ...[
            Text(s[0], style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(s[1], style: const TextStyle(color: Colors.white70, height: 1.5)),
            const SizedBox(height: 18),
          ],
        ],
      ),
    );
  }
}

// ---------------- All billers (also used for Filters) ----------------
class AllBillersPage extends StatefulWidget {
  const AllBillersPage({super.key});
  @override
  State<AllBillersPage> createState() => _AllBillersPageState();
}

class _AllBillersPageState extends State<AllBillersPage> {
  String _q = '';

  List<(String, String, IconData, Widget Function())> get _items => [
        ('Electricity', 'PHCN / DisCo prepaid and postpaid', Icons.lightbulb, () => ElectricityPage()),
        ('Airtime', 'MTN, Airtel, Glo, 9mobile', Icons.smartphone, () => AirtimePage()),
        ('Data', 'Data bundles for all networks', Icons.wifi, () => BuyDataPage()),
        ('Cable TV', 'DSTV, GOtv, Startimes', Icons.tv, () => TvSubscriptionPage()),
        ('Internet', 'Spectranet, Smile, FibreOne, Tizeti, ipNX', Icons.router, () => BillRequestPage(category: 'Internet')),
        ('Water', 'State Water Board, estate water', Icons.water_drop, () => BillRequestPage(category: 'Water')),
        ('Education', 'WAEC, NECO, JAMB, school fees', Icons.school, () => BillRequestPage(category: 'Education')),
        ('Insurance', 'AXA Mansard, Leadway, AIICO, Hygeia', Icons.shield, () => BillRequestPage(category: 'Insurance')),
      ];

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final list = _items.where((e) => e.$1.toLowerCase().contains(q) || e.$2.toLowerCase().contains(q)).toList();
    return Scaffold(
      backgroundColor: _bg,
      appBar: _bar('All billers'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              style: const TextStyle(color: Colors.white),
              decoration: _dec('Search billers or providers').copyWith(prefixIcon: const Icon(Icons.search, color: _muted)),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? const Center(child: Text('No biller found', style: TextStyle(color: _muted)))
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final e = list[i];
                      return GestureDetector(
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => e.$4())),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: _line)),
                          child: Row(children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(color: _green.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
                              child: Icon(e.$3, color: _green),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(e.$1, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15.5)),
                                const SizedBox(height: 2),
                                Text(e.$2, style: const TextStyle(color: _muted, fontSize: 12.5)),
                              ]),
                            ),
                            const Icon(Icons.chevron_right, color: Colors.white54),
                          ]),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// ---------------- AutoPay ----------------
class AutoPayPage extends StatefulWidget {
  const AutoPayPage({super.key});
  @override
  State<AutoPayPage> createState() => _AutoPayPageState();
}

class _AutoPayPageState extends State<AutoPayPage> {
  static const _cats = ['Electricity', 'Cable TV', 'Internet', 'Water', 'Education', 'Insurance', 'Airtime', 'Data'];
  String? _cat;
  String _freq = 'Monthly';
  final _provider = TextEditingController();
  final _number = TextEditingController();
  final _amount = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _provider.dispose();
    _number.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _msg(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _save() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return _msg('Please log in again');
    if (_cat == null) return _msg('Select what to pay');
    if (_provider.text.trim().isEmpty) return _msg('Enter the provider');
    if (_number.text.trim().length < 4) return _msg('Enter a valid customer number');
    final amt = double.tryParse(_amount.text.replaceAll(',', '').trim());
    if (amt == null || amt <= 0) return _msg('Enter a valid amount');
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    final ref = 'AP-${List.generate(6, (_) => chars[r.nextInt(chars.length)]).join()}';
    setState(() => _busy = true);
    try {
      await FirebaseFirestore.instance.collection('users').doc(u.uid).collection('billRequests').doc(ref).set({
        'reference': ref,
        'category': _cat,
        'provider': _provider.text.trim(),
        'customerNumber': _number.text.trim(),
        'amount': amt,
        'note': 'AutoPay - $_freq',
        'type': 'autopay',
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (!mounted) return;
      _msg('AutoPay request saved: $ref. You can follow it under History.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) _msg('Could not save: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: _bar('AutoPay'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          const Text('Pay a bill automatically every week or month. We confirm your request first.',
              style: TextStyle(color: _muted, height: 1.4)),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _cat,
            dropdownColor: _panel,
            style: const TextStyle(color: Colors.white),
            decoration: _dec('What to pay'),
            items: [for (final c in _cats) DropdownMenuItem(value: c, child: Text(c))],
            onChanged: (v) => setState(() => _cat = v),
          ),
          const SizedBox(height: 12),
          TextField(controller: _provider, style: const TextStyle(color: Colors.white), decoration: _dec('Provider (e.g. DSTV, Ikeja Electric)')),
          const SizedBox(height: 12),
          TextField(controller: _number, style: const TextStyle(color: Colors.white), decoration: _dec('Customer / meter / phone number')),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(color: Colors.white),
            decoration: _dec('Amount each time'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _freq,
            dropdownColor: _panel,
            style: const TextStyle(color: Colors.white),
            decoration: _dec('How often'),
            items: const [DropdownMenuItem(value: 'Weekly', child: Text('Weekly')), DropdownMenuItem(value: 'Monthly', child: Text('Monthly'))],
            onChanged: (v) => setState(() => _freq = v ?? 'Monthly'),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 54,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: _green, foregroundColor: Colors.black, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.black))
                  : const Text('Set up AutoPay', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------- Saved contacts ----------------
class SavedContactsPage extends StatelessWidget {
  const SavedContactsPage({super.key});

  Future<void> _add(BuildContext context) async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;
    final name = TextEditingController();
    final phone = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: _panel,
        title: const Text('Save contact', style: TextStyle(color: Colors.white)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, style: const TextStyle(color: Colors.white), decoration: _dec('Name')),
          const SizedBox(height: 10),
          TextField(controller: phone, keyboardType: TextInputType.phone, style: const TextStyle(color: Colors.white), decoration: _dec('Phone number')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
        ],
      ),
    );
    final n = name.text.trim();
    final p = phone.text.trim();
    if (ok != true) return;
    if (n.isEmpty || p.replaceAll(RegExp(r'[^0-9]'), '').length < 7) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a name and a valid phone number')));
      return;
    }
    await FirebaseFirestore.instance.collection('users').doc(u.uid).collection('contacts').add({
      'name': n,
      'phone': p,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final u = FirebaseAuth.instance.currentUser;
    return Scaffold(
      backgroundColor: _bg,
      appBar: _bar('Saved contacts'),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _green,
        foregroundColor: Colors.black,
        onPressed: () => _add(context),
        icon: const Icon(Icons.person_add),
        label: const Text('Add contact'),
      ),
      body: u == null
          ? const Center(child: Text('Please log in', style: TextStyle(color: Colors.white70)))
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance.collection('users').doc(u.uid).collection('contacts').orderBy('createdAt', descending: true).snapshots(),
              builder: (context, snap) {
                if (snap.hasError) return Center(child: Text('Could not load: ${snap.error}', style: const TextStyle(color: Colors.white70)));
                if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: _green));
                final docs = snap.data!.docs;
                if (docs.isEmpty) return const Center(child: Text('No saved contacts yet', style: TextStyle(color: _muted)));
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                  itemCount: docs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final d = docs[i].data();
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: _line)),
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: _green.withValues(alpha: 0.18),
                          child: Text(((d['name'] ?? '?').toString().isEmpty ? '?' : (d['name'] as String)[0]).toUpperCase(),
                              style: const TextStyle(color: _green, fontWeight: FontWeight.w800)),
                        ),
                        title: Text((d['name'] ?? '').toString(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                        subtitle: Text((d['phone'] ?? '').toString(), style: const TextStyle(color: _muted)),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, color: Color(0xFFFF5A67)),
                          onPressed: () => docs[i].reference.delete(),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
