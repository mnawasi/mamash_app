import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

const _bg = Color(0xFF050A0D);
const _panel = Color(0xFF0A1A1F);
const _green = Color(0xFF16C784);
const _muted = Color(0xFF8FA3C8);

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _pretty(String ymd) {
  final p = ymd.split('-');
  if (p.length != 3) return ymd;
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final mi = int.tryParse(p[1]) ?? 1;
  return '${int.tryParse(p[2]) ?? p[2]} ${m[mi - 1]} ${p[0]}';
}

class FlightRequestPage extends StatefulWidget {
  final int tripType;
  final String from;
  final String to;
  final DateTime depart;
  final DateTime? ret;
  final int adults;
  final int children;
  final String cabin;
  const FlightRequestPage({
    super.key,
    required this.tripType,
    required this.from,
    required this.to,
    required this.depart,
    required this.ret,
    required this.adults,
    required this.children,
    required this.cabin,
  });

  @override
  State<FlightRequestPage> createState() => _FlightRequestPageState();
}

class _FlightRequestPageState extends State<FlightRequestPage> {
  late final List<TextEditingController> _names;
  final _phone = TextEditingController();
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _names = List.generate(widget.adults + widget.children, (_) => TextEditingController());
    _prefill();
  }

  @override
  void dispose() {
    for (final c in _names) {
      c.dispose();
    }
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _prefill() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;
    try {
      final d = await FirebaseFirestore.instance.collection('users').doc(u.uid).get();
      final m = d.data() ?? {};
      final name = (m['fullName'] ?? '').toString();
      final ph = (m['phoneNumber'] ?? '').toString();
      if (!mounted) return;
      setState(() {
        if (_names.isNotEmpty && _names[0].text.isEmpty) _names[0].text = name;
        if (_phone.text.isEmpty) _phone.text = ph;
      });
    } catch (_) {}
  }

  void _msg(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _submit() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return _msg('Please log in again');
    final names = _names.map((c) => c.text.trim()).toList();
    for (final n in names) {
      if (n.length < 3) return _msg('Enter every traveller\'s full name as on the passport');
    }
    final digits = _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 7) return _msg('Enter a valid phone number');

    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    final ref = 'MF-${List.generate(6, (_) => chars[r.nextInt(chars.length)]).join()}';

    setState(() => _busy = true);
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(u.uid)
          .collection('flightRequests')
          .doc(ref)
          .set({
        'reference': ref,
        'tripType': widget.tripType == 1 ? 'Round trip' : 'One-way',
        'from': widget.from,
        'to': widget.to,
        'departDate': _ymd(widget.depart),
        'returnDate': widget.ret == null ? '' : _ymd(widget.ret!),
        'adults': widget.adults,
        'children': widget.children,
        'cabin': widget.cabin,
        'passengers': names,
        'phone': _phone.text.trim(),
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
              const Text('Your booking reference', style: TextStyle(color: _muted)),
              const SizedBox(height: 6),
              SelectableText(ref,
                  style: const TextStyle(color: _green, fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              const Text(
                'We will confirm the fare and availability, then send you the payment details. You can follow the status under My Flights.',
                style: TextStyle(color: Colors.white70, height: 1.4),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK')),
          ],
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
    final trip = widget.tripType == 1 ? 'Round trip' : 'One-way';
    final pax = '${widget.adults} adult${widget.adults > 1 ? 's' : ''}'
        '${widget.children > 0 ? ', ${widget.children} child${widget.children > 1 ? 'ren' : ''}' : ''}';
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Confirm booking',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFF1B2A44)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${widget.from}  →  ${widget.to}',
                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text('$trip • ${widget.cabin} • $pax', style: const TextStyle(color: _muted)),
                const SizedBox(height: 4),
                Text(
                  'Depart ${_pretty(_ymd(widget.depart))}'
                  '${widget.ret != null ? '   Return ${_pretty(_ymd(widget.ret!))}' : ''}',
                  style: const TextStyle(color: _muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text('Travellers',
              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text('Type each name exactly as it appears on the passport or ID.',
              style: TextStyle(color: _muted, fontSize: 12.5)),
          const SizedBox(height: 10),
          for (var i = 0; i < _names.length; i++) ...[
            TextField(
              controller: _names[i],
              textCapitalization: TextCapitalization.words,
              style: const TextStyle(color: Colors.white),
              decoration: _dec(i < widget.adults
                  ? 'Adult ${i + 1} full name'
                  : 'Child ${i - widget.adults + 1} full name'),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 4),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            style: const TextStyle(color: Colors.white),
            decoration: _dec('Contact phone number'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _note,
            maxLines: 2,
            style: const TextStyle(color: Colors.white),
            decoration: _dec('Note (optional)'),
          ),
          const SizedBox(height: 18),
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
                  : const Text('Send booking request',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(height: 10),
          const Text('No payment is taken now. We confirm the fare first.',
              textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 12.5)),
        ],
      ),
    );
  }
}

class MyFlightsPage extends StatelessWidget {
  const MyFlightsPage({super.key});

  Color _statusColor(String s) {
    switch (s) {
      case 'confirmed':
      case 'ticketed':
        return _green;
      case 'rejected':
      case 'cancelled':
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
        title: const Text('My Flights',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ),
      body: u == null
          ? const Center(child: Text('Please log in', style: TextStyle(color: Colors.white70)))
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .doc(u.uid)
                  .collection('flightRequests')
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
                  return const Center(
                      child: Text('No flight requests yet', style: TextStyle(color: _muted)));
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: docs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, i) {
                    final d = docs[i].data();
                    final status = (d['status'] ?? 'pending').toString();
                    final color = _statusColor(status);
                    final ret = (d['returnDate'] ?? '').toString();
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
                          Row(
                            children: [
                              Expanded(
                                child: Text((d['reference'] ?? '').toString(),
                                    style: const TextStyle(
                                        color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(status.toUpperCase(),
                                    style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w800)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text('${d['from']}  →  ${d['to']}',
                              style: const TextStyle(color: Colors.white, fontSize: 15)),
                          const SizedBox(height: 4),
                          Text(
                            '${d['tripType']} • ${d['cabin']} • ${_pretty((d['departDate'] ?? '').toString())}'
                            '${ret.isNotEmpty ? ' → ${_pretty(ret)}' : ''}',
                            style: const TextStyle(color: _muted, fontSize: 13),
                          ),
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
