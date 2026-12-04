import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'bill_requests_page.dart';
import 'country_config.dart';

const _bg = Color(0xFF050A0D);
const _panel = Color(0xFF0A1A1F);
const _green = Color(0xFF16C784);
const _amber = Color(0xFFFFB23E);
const _muted = Color(0xFF8FA3C8);
const _line = Color(0xFF1B2A44);

class ElectricityPage extends StatefulWidget {
  const ElectricityPage({super.key});

  @override
  State<ElectricityPage> createState() => _ElectricityPageState();
}

class _ElectricityPageState extends State<ElectricityPage> {
  final _meter = TextEditingController();
  final _amount = TextEditingController();
  String? _provider;
  bool _prepaid = true;
  bool _busy = false;

  List<String> get _providers {
    final n = CountryConfig.current.name.toLowerCase();
    if (n.contains('nigeria')) {
      return [
        'Ikeja Electric',
        'Eko Electric',
        'Abuja Electricity (AEDC)',
        'Kano Electricity (KEDCO)',
        'Kaduna Electric',
        'Ibadan Electricity (IBEDC)',
        'Enugu Electricity (EEDC)',
        'Port Harcourt Electric (PHED)',
        'Jos Electricity (JED)',
        'Benin Electricity (BEDC)',
        'Yola Electricity (YEDC)',
        'Other',
      ];
    }
    if (n.contains('ghana')) return ['ECG', 'NEDCo', 'Other'];
    return ['Local electricity provider', 'Other'];
  }

  @override
  void dispose() {
    _meter.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _msg(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _submit() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return _msg('Please log in again');
    if (_provider == null) return _msg('Select your electricity provider');
    final meter = _meter.text.trim();
    if (meter.length < 6) return _msg('Enter a valid meter number');
    final amt = double.tryParse(_amount.text.replaceAll(',', '').trim());
    if (amt == null || amt <= 0) return _msg('Enter a valid amount');

    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    final ref = 'EL-${List.generate(6, (_) => chars[r.nextInt(chars.length)]).join()}';

    setState(() => _busy = true);
    try {
      await FirebaseFirestore.instance.collection('users').doc(u.uid).collection('billRequests').doc(ref).set({
        'reference': ref,
        'category': 'Electricity',
        'provider': _provider,
        'customerNumber': meter,
        'amount': amt,
        'note': _prepaid ? 'Prepaid' : 'Postpaid',
        'meterType': _prepaid ? 'prepaid' : 'postpaid',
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
              const Text('We will process this payment and update the status under Bill history.',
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

  Widget _toggle(String label, bool on) => Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _prepaid = on),
          child: Container(
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _prepaid == on ? _green : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(label,
                style: TextStyle(color: _prepaid == on ? Colors.black : Colors.white70, fontWeight: FontWeight.w800)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final sym = CountryConfig.current.symbol;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Electricity', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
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
              gradient: const LinearGradient(colors: [Color(0xFF3A2A08), Color(0xFF0A1A1F)], begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _amber.withValues(alpha: 0.5)),
            ),
            child: Row(children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFFFB23E), Color(0xFFE8590C)]),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(Icons.lightbulb, color: Colors.white, size: 28),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Pay your light bill', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                  SizedBox(height: 4),
                  Text('Prepaid tokens and postpaid bills', style: TextStyle(color: _muted)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: _line)),
            child: Row(children: [_toggle('Prepaid', true), _toggle('Postpaid', false)]),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _provider,
            isExpanded: true,
            dropdownColor: _panel,
            style: const TextStyle(color: Colors.white),
            decoration: _dec('Electricity provider'),
            items: [for (final p in _providers) DropdownMenuItem(value: p, child: Text(p))],
            onChanged: (v) => setState(() => _provider = v),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _meter,
            keyboardType: TextInputType.number,
            style: const TextStyle(color: Colors.white),
            decoration: _dec('Meter number'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(color: Colors.white),
            decoration: _dec('Amount', prefix: '$sym '),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in const [1000, 2000, 5000, 10000])
                GestureDetector(
                  onTap: () => setState(() => _amount.text = a.toString()),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                    decoration: BoxDecoration(
                      color: _panel,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _line),
                    ),
                    child: Text('$sym$a', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 22),
          SizedBox(
            height: 54,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: _green, foregroundColor: Colors.black, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.black))
                  : const Text('Pay electricity', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(height: 10),
          const Text('Double-check your meter number. Payments to a wrong meter cannot be reversed.',
              textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 12.5)),
        ],
      ),
    );
  }
}
