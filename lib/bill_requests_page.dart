import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'country_config.dart';

const _bg = Color(0xFF050A0D);
const _panel = Color(0xFF0A1A1F);
const _green = Color(0xFF16C784);
const _muted = Color(0xFF8FA3C8);
const _line = Color(0xFF1B2A44);

const Map<String, List<String>> _providers = {
  'Internet': ['Spectranet', 'Smile', 'FibreOne', 'Tizeti', 'ipNX', 'Other'],
  'Water': ['State Water Board', 'Estate / Community Water', 'Other'],
  'Education': ['WAEC', 'NECO', 'JAMB', 'School fees', 'Other'],
  'Insurance': ['AXA Mansard', 'Leadway', 'AIICO', 'Hygeia (Health)', 'Other'],
};

const Map<String, String> _numberLabel = {
  'Internet': 'Account / Customer ID',
  'Water': 'Meter / Account number',
  'Education': 'Student / Candidate / Reference number',
  'Insurance': 'Policy / Customer number',
};

const Map<String, String> _tagline = {
  'Internet': 'Renew your home or office internet',
  'Water': 'Pay your water bills anytime',
  'Education': 'School fees, exams and other payments',
  'Insurance': 'Health, life and other policies',
};

const Map<String, IconData> _icons = {
  'Internet': Icons.router,
  'Water': Icons.water_drop,
  'Education': Icons.school,
  'Insurance': Icons.shield,
};

const Map<String, List<Color>> _colors = {
  'Internet': [Color(0xFF3FC8FF), Color(0xFF0E8FE0)],
  'Water': [Color(0xFF4A9BFF), Color(0xFF1D4ED8)],
  'Education': [Color(0xFFFF6B6B), Color(0xFFD62828)],
  'Insurance': [Color(0xFF3DDC84), Color(0xFF16A34A)],
};

String _two(int n) => n.toString().padLeft(2, '0');

String _when(dynamic ts) {
  if (ts is! Timestamp) return 'Just now';
  final d = ts.toDate().toLocal();
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${m[d.month - 1]} ${d.year}, ${_two(d.hour)}:${_two(d.minute)}';
}

Color _statusColor(String s) {
  switch (s) {
    case 'completed':
    case 'paid':
      return _green;
    case 'rejected':
    case 'failed':
      return const Color(0xFFFF5A67);
    default:
      return const Color(0xFFFFB23E);
  }
}

InputDecoration _dec(String label, {String? prefix}) => InputDecoration(
      labelText: label,
      prefixText: prefix,
      prefixStyle: const TextStyle(color: Colors.white70),
      labelStyle: const TextStyle(color: _muted),
      filled: true,
      fillColor: _panel,
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _green)),
    );

class BillRequestPage extends StatefulWidget {
  final String category;
  const BillRequestPage({super.key, required this.category});

  @override
  State<BillRequestPage> createState() => _BillRequestPageState();
}

class _BillRequestPageState extends State<BillRequestPage> {
  String? _provider;
  final _number = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _number.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _msg(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _submit() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return _msg('Please log in again');
    if (_provider == null) return _msg('Select a provider');
    final num = _number.text.trim();
    if (num.length < 4) return _msg('Enter a valid ${_numberLabel[widget.category]}');
    final amt = double.tryParse(_amount.text.replaceAll(',', '').trim());
    if (amt == null || amt <= 0) return _msg('Enter a valid amount');

    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    final ref = 'BL-${List.generate(6, (_) => chars[r.nextInt(chars.length)]).join()}';

    setState(() => _busy = true);
    try {
      await FirebaseFirestore.instance.collection('users').doc(u.uid).collection('billRequests').doc(ref).set({
        'reference': ref,
        'category': widget.category,
        'provider': _provider,
        'customerNumber': num,
        'amount': amt,
        'note': _note.text.trim(),
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: _panel,
          title: const Text('Request received', style: TextStyle(color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Your reference', style: TextStyle(color: _muted)),
              const SizedBox(height: 6),
              SelectableText(ref, style: const TextStyle(color: _green, fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              const Text('Open Bill history to see your receipt and follow the status.',
                  style: TextStyle(color: Colors.white70, height: 1.4)),
            ],
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) _msg('Could not send your request: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cat = widget.category;
    final list = _providers[cat] ?? const ['Other'];
    final cols = _colors[cat] ?? const [_green, _green];
    final sym = CountryConfig.current.symbol;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(cat, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: 'Bill history',
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BillHistoryPage())),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  colors: [cols[1].withValues(alpha: 0.45), _panel], begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: cols[0].withValues(alpha: 0.5)),
            ),
            child: Row(children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(gradient: LinearGradient(colors: cols), borderRadius: BorderRadius.circular(16)),
                child: Icon(_icons[cat] ?? Icons.receipt_long, color: Colors.white, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Pay $cat', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(_tagline[cat] ?? '', style: const TextStyle(color: _muted)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 18),
          DropdownButtonFormField<String>(
            initialValue: _provider,
            isExpanded: true,
            dropdownColor: _panel,
            style: const TextStyle(color: Colors.white),
            decoration: _dec('Provider'),
            items: [for (final p in list) DropdownMenuItem(value: p, child: Text(p))],
            onChanged: (v) => setState(() => _provider = v),
          ),
          const SizedBox(height: 12),
          TextField(controller: _number, style: const TextStyle(color: Colors.white), decoration: _dec(_numberLabel[cat] ?? 'Customer number')),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(color: Colors.white),
            decoration: _dec('Amount', prefix: '$sym '),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final a in const [1000, 2000, 5000, 10000])
              GestureDetector(
                onTap: () => setState(() => _amount.text = a.toString()),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: _line)),
                  child: Text('$sym$a', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
          ]),
          const SizedBox(height: 12),
          TextField(controller: _note, maxLines: 2, style: const TextStyle(color: Colors.white), decoration: _dec('Note (optional)')),
          const SizedBox(height: 22),
          SizedBox(
            height: 54,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: _green, foregroundColor: Colors.black, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.black))
                  : Text('Pay $cat', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}

class BillHistoryPage extends StatelessWidget {
  const BillHistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final u = FirebaseAuth.instance.currentUser;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Bill history', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ),
      body: u == null
          ? const Center(child: Text('Please log in', style: TextStyle(color: Colors.white70)))
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .doc(u.uid)
                  .collection('billRequests')
                  .orderBy('createdAt', descending: true)
                  .snapshots(),
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(child: Text('Could not load: ${snap.error}', style: const TextStyle(color: Colors.white70)));
                }
                if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: _green));
                final docs = snap.data!.docs;
                if (docs.isEmpty) return const Center(child: Text('No bill payments yet', style: TextStyle(color: _muted)));
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: docs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, i) {
                    final d = docs[i].data();
                    final status = (d['status'] ?? 'pending').toString();
                    final c = _statusColor(status);
                    return GestureDetector(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BillReceiptPage(data: d))),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: _line)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(
                              child: Text('${d['category']} • ${d['provider']}',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(color: c.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
                              child: Text(status.toUpperCase(), style: TextStyle(color: c, fontSize: 11.5, fontWeight: FontWeight.w800)),
                            ),
                          ]),
                          const SizedBox(height: 8),
                          Text('${CountryConfig.current.symbol}${d['amount']}  •  ${d['customerNumber']}',
                              style: const TextStyle(color: Colors.white, fontSize: 14)),
                          const SizedBox(height: 4),
                          Row(children: [
                            Expanded(child: Text((d['reference'] ?? '').toString(), style: const TextStyle(color: _muted, fontSize: 12.5))),
                            const Text('View receipt', style: TextStyle(color: _green, fontSize: 12.5, fontWeight: FontWeight.w700)),
                          ]),
                        ]),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}

class BillReceiptPage extends StatelessWidget {
  final Map<String, dynamic> data;
  const BillReceiptPage({super.key, required this.data});

  Widget _row(String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 120, child: Text(a, style: const TextStyle(color: _muted))),
          Expanded(child: Text(b, textAlign: TextAlign.right, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final status = (data['status'] ?? 'pending').toString();
    final c = _statusColor(status);
    final done = status == 'completed' || status == 'paid';
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Receipt', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(22), border: Border.all(color: _line)),
            child: Column(children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(color: c.withValues(alpha: 0.15), shape: BoxShape.circle),
                child: Icon(done ? Icons.check : Icons.schedule, color: c, size: 32),
              ),
              const SizedBox(height: 12),
              Text(done ? 'Payment successful' : (status == 'pending' ? 'Payment pending' : 'Payment ${status}'),
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text('${CountryConfig.current.symbol}${data['amount']}',
                  style: TextStyle(color: c, fontSize: 30, fontWeight: FontWeight.w900)),
              const SizedBox(height: 14),
              const Divider(color: _line),
              _row('Reference', (data['reference'] ?? '').toString()),
              _row('Service', (data['category'] ?? '').toString()),
              _row('Provider', (data['provider'] ?? '').toString()),
              _row('Customer no.', (data['customerNumber'] ?? '').toString()),
              if ((data['note'] ?? '').toString().isNotEmpty) _row('Note', data['note'].toString()),
              _row('Date', _when(data['createdAt'])),
              _row('Status', status.toUpperCase()),
            ]),
          ),
          const SizedBox(height: 12),
          const Text('A pending receipt turns to SUCCESSFUL once the payment is completed.',
              textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 12.5)),
        ],
      ),
    );
  }
}
