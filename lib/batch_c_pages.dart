import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
      counterText: '',
      filled: true,
      fillColor: _panel,
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _green)),
    );

// ---------------- Transaction PIN ----------------
class TransactionPinPage extends StatefulWidget {
  const TransactionPinPage({super.key});
  @override
  State<TransactionPinPage> createState() => _TransactionPinPageState();
}

class _TransactionPinPageState extends State<TransactionPinPage> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  String? _hash;
  String? _salt;
  bool _loading = true;
  bool _busy = false;

  DocumentReference<Map<String, dynamic>>? get _ref {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return null;
    return FirebaseFirestore.instance.collection('users').doc(u.uid).collection('settings').doc('security');
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await _ref?.get();
      final m = d?.data();
      _hash = m?['pinHash']?.toString();
      _salt = m?['pinSalt']?.toString();
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  String _h(String salt, String pin) => sha256.convert(utf8.encode('$salt:$pin')).toString();

  void _msg(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _save() async {
    final r = _ref;
    if (r == null) return _msg('Please log in again');
    final has = _hash != null && _hash!.isNotEmpty;
    if (has && _h(_salt ?? '', _old.text.trim()) != _hash) return _msg('Current PIN is not correct');
    final p = _new.text.trim();
    if (!RegExp(r'^\d{4}$').hasMatch(p)) return _msg('The PIN must be exactly 4 digits');
    if (p != _confirm.text.trim()) return _msg('The two PINs do not match');
    final rnd = Random.secure();
    final salt = base64UrlEncode(List.generate(12, (_) => rnd.nextInt(256)));
    setState(() => _busy = true);
    try {
      await r.set({'pinHash': _h(salt, p), 'pinSalt': salt, 'pinUpdatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
      if (!mounted) return;
      _msg(has ? 'Transaction PIN changed' : 'Transaction PIN set');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) _msg('Could not save: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _pinField(TextEditingController c, String label) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 4,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: const TextStyle(color: Colors.white, letterSpacing: 6),
          decoration: _dec(label),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final has = _hash != null && _hash!.isNotEmpty;
    return Scaffold(
      backgroundColor: _bg,
      appBar: _bar('Transaction PIN'),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _green))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                Text(has ? 'Change your 4-digit transaction PIN.' : 'Create a 4-digit PIN to approve payments.',
                    style: const TextStyle(color: _muted, height: 1.4)),
                const SizedBox(height: 16),
                if (has) _pinField(_old, 'Current PIN'),
                _pinField(_new, 'New PIN'),
                _pinField(_confirm, 'Confirm new PIN'),
                const SizedBox(height: 8),
                SizedBox(
                  height: 54,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                        backgroundColor: _green, foregroundColor: Colors.black, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                    onPressed: _busy ? null : _save,
                    child: _busy
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.black))
                        : Text(has ? 'Change PIN' : 'Set PIN', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('Never share your PIN with anyone, including Mamash Pay staff.',
                    textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 12.5)),
              ],
            ),
    );
  }
}

// ---------------- Device management ----------------
class DeviceManagementPage extends StatelessWidget {
  const DeviceManagementPage({super.key});

  String _fmt(DateTime? d) {
    if (d == null) return 'Unknown';
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final l = d.toLocal();
    return '${l.day} ${m[l.month - 1]} ${l.year}, ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final u = FirebaseAuth.instance.currentUser;
    final meta = u?.metadata;
    Widget row(String a, String b) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 120, child: Text(a, style: const TextStyle(color: _muted))),
            Expanded(child: Text(b, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
          ]),
        );
    return Scaffold(
      backgroundColor: _bg,
      appBar: _bar('Device management'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: _line)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: _green.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.smartphone, color: _green),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('This device', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: _green.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
                  child: const Text('ACTIVE', style: TextStyle(color: _green, fontSize: 11.5, fontWeight: FontWeight.w800)),
                ),
              ]),
              const SizedBox(height: 10),
              row('Account', u?.email ?? u?.phoneNumber ?? 'Signed in'),
              row('Member since', _fmt(meta?.creationTime)),
              row('Last sign-in', _fmt(meta?.lastSignInTime)),
            ]),
          ),
          const SizedBox(height: 14),
          const Text(
            'If you lose this phone or see anything strange, change your password from Security and log in again on your new device.',
            style: TextStyle(color: _muted, height: 1.45),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFFF5A67),
                  side: const BorderSide(color: Color(0xFFFF5A67)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
              icon: const Icon(Icons.logout),
              label: const Text('Log out of this device', style: TextStyle(fontWeight: FontWeight.w800)),
              onPressed: () async {
                final nav = Navigator.of(context);
                await FirebaseAuth.instance.signOut();
                nav.popUntil((r) => r.isFirst);
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------- Wallet currencies ----------------
class CurrenciesPage extends StatefulWidget {
  const CurrenciesPage({super.key});
  @override
  State<CurrenciesPage> createState() => _CurrenciesPageState();
}

class _CurrenciesPageState extends State<CurrenciesPage> {
  static const _list = <List<String>>[
    ['NGN', 'Nigerian Naira', 'Nigeria'],
    ['GHS', 'Ghanaian Cedi', 'Ghana'],
    ['CAD', 'Canadian Dollar', 'Canada'],
    ['USD', 'US Dollar', 'United States'],
    ['GBP', 'British Pound', 'England'],
  ];
  String _sel = 'NGN';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final v = p.getString('display_currency');
      if (v != null && mounted) setState(() => _sel = v);
    } catch (_) {}
  }

  Future<void> _pick(String c) async {
    setState(() => _sel = c);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('display_currency', c);
    } catch (_) {}
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$c selected as your preferred currency')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: _bar('Wallet currencies'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Choose the currency you want to see first. Your wallet balances stay in the currency of your country.',
              style: TextStyle(color: _muted, height: 1.4)),
          const SizedBox(height: 14),
          for (final c in _list) ...[
            GestureDetector(
              onTap: () => _pick(c[0]),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _panel,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _sel == c[0] ? _green : _line, width: _sel == c[0] ? 1.6 : 1),
                ),
                child: Row(children: [
                  Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: _green.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(23)),
                    child: Text(c[0], style: const TextStyle(color: _green, fontWeight: FontWeight.w800, fontSize: 13)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c[1], style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15.5)),
                      const SizedBox(height: 2),
                      Text(c[2], style: const TextStyle(color: _muted, fontSize: 12.5)),
                    ]),
                  ),
                  if (_sel == c[0]) const Icon(Icons.check_circle, color: _green),
                ]),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}
