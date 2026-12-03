import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

const _bg = Color(0xFF050A0D);
const _panel = Color(0xFF0A1A1F);
const _green = Color(0xFF16C784);
const _muted = Color(0xFF8FA3C8);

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

  void _msg(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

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
      await FirebaseFirestore.instance
          .collection('users')
          .doc(u.uid)
          .collection('billRequests')
          .doc(ref)
          .set({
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
              SelectableText(ref,
                  style: const TextStyle(color: _green, fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              const Text('We will process this payment and update the status under History.',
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

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: _muted),
        filled: true,
        fillColor: _panel,
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF1B2A44))),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _green)),
      );

  @override
  Widget build(BuildContext context) {
    final list = _providers[widget.category] ?? const ['Other'];
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text('${widget.category} payment',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const BillHistoryPage())),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          DropdownButtonFormField<String>(
            initialValue: _provider,
            dropdownColor: _panel,
            style: const TextStyle(color: Colors.white),
            decoration: _dec('Provider'),
            items: [for (final p in list) DropdownMenuItem(value: p, child: Text(p))],
            onChanged: (v) => setState(() => _provider = v),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _number,
            style: const TextStyle(color: Colors.white),
            decoration: _dec(_numberLabel[widget.category] ?? 'Customer number'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(color: Colors.white),
            decoration: _dec('Amount'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLines: 2,
            style: const TextStyle(color: Colors.white),
            decoration: _dec('Note (optional)'),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 54,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _green,
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.black))
                  : const Text('Submit payment request',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}

class BillHistoryPage extends StatelessWidget {
  const BillHistoryPage({super.key});

  Color _color(String s) {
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

  @override
  Widget build(BuildContext context) {
    final u = FirebaseAuth.instance.currentUser;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Bill history',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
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
                  return Center(
                      child: Text('Could not load: ${snap.error}',
                          style: const TextStyle(color: Colors.white70)));
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator(color: _green));
                }
                final docs = snap.data!.docs;
                if (docs.isEmpty) {
                  return const Center(child: Text('No bill payments yet', style: TextStyle(color: _muted)));
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: docs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, i) {
                    final d = docs[i].data();
                    final status = (d['status'] ?? 'pending').toString();
                    final c = _color(status);
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _panel,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFF1B2A44)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(
                              child: Text('${d['category']} • ${d['provider']}',
                                  style: const TextStyle(
                                      color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                  color: c.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
                              child: Text(status.toUpperCase(),
                                  style: TextStyle(color: c, fontSize: 11.5, fontWeight: FontWeight.w800)),
                            ),
                          ]),
                          const SizedBox(height: 8),
                          Text('${d['customerNumber']}  •  ${d['amount']}',
                              style: const TextStyle(color: Colors.white, fontSize: 14)),
                          const SizedBox(height: 4),
                          Text((d['reference'] ?? '').toString(),
                              style: const TextStyle(color: _muted, fontSize: 12.5)),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
