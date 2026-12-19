import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;
import 'batch_c_pages.dart' show TransactionPinPage;

/// Asks for the 4-digit transaction PIN. Returns the PIN, or null if cancelled.
/// The PIN is checked on the server together with the payment.
Future<String?> askTxPin(BuildContext context, {String title = 'Enter your transaction PIN'}) async {
  var has = true;
  try {
    has = (await Supabase.instance.client.rpc('has_tx_pin')) == true;
  } catch (_) {}
  if (!context.mounted) return null;
  if (!has) {
    final go = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF0B1F1A),
        title: const Text('Set your transaction PIN', style: TextStyle(color: Colors.white)),
        content: const Text('Create a 4-digit PIN to approve payments, then try again.',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Set PIN')),
        ],
      ),
    );
    if (go == true && context.mounted) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const TransactionPinPage()));
    }
    return null;
  }
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _PinSheet(title: title),
  );
}

class _PinSheet extends StatefulWidget {
  final String title;
  const _PinSheet({required this.title});

  @override
  State<_PinSheet> createState() => _PinSheetState();
}

class _PinSheetState extends State<_PinSheet> {
  static const Color _green = Color(0xFF1FE5A0);
  String _pin = '';

  void _key(String k) {
    HapticFeedback.selectionClick();
    if (k == 'del') {
      if (_pin.isNotEmpty) setState(() => _pin = _pin.substring(0, _pin.length - 1));
      return;
    }
    if (_pin.length >= 4) return;
    setState(() => _pin += k);
    if (_pin.length == 4) {
      final done = _pin;
      Future.delayed(const Duration(milliseconds: 150), () {
        if (mounted) Navigator.pop(context, done);
      });
    }
  }

  Widget _keyBtn(String label, {String? value, IconData? icon}) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Material(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _key(value ?? label),
            child: SizedBox(
              height: 54,
              child: Center(
                child: icon != null
                    ? Icon(icon, color: Colors.white, size: 24)
                    : Text(label,
                        style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0A3329), Color(0xFF061512), Color(0xFF040C0B)],
        ),
        border: Border(top: BorderSide(color: _green, width: 1.4)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4)),
              ),
              const SizedBox(height: 18),
              const Icon(Icons.lock_outline, color: _green, size: 30),
              const SizedBox(height: 10),
              Text(widget.title,
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (int i = 0; i < 4; i++)
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 9),
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < _pin.length ? _green : Colors.transparent,
                        border: Border.all(color: i < _pin.length ? _green : Colors.white38, width: 1.6),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Row(children: [_keyBtn('1'), _keyBtn('2'), _keyBtn('3')]),
              Row(children: [_keyBtn('4'), _keyBtn('5'), _keyBtn('6')]),
              Row(children: [_keyBtn('7'), _keyBtn('8'), _keyBtn('9')]),
              Row(children: [
                const Expanded(child: SizedBox(height: 64)),
                _keyBtn('0'),
                _keyBtn('', value: 'del', icon: Icons.backspace_outlined),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks for the PIN and has the server check it (with the 5-tries lock).
/// Returns true only when the PIN is right.
Future<bool> confirmTxPin(BuildContext context) async {
  final pin = await askTxPin(context);
  if (pin == null || !context.mounted) return false;
  String err;
  try {
    final r = await Supabase.instance.client.rpc('verify_tx_pin', params: {'p_pin': pin});
    if (r is Map && r['ok'] == true) return true;
    err = (r is Map ? r['error'] : null)?.toString() ?? 'Wrong transaction PIN';
  } catch (_) {
    err = 'Could not check your PIN. Check your connection and try again.';
  }
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
  return false;
}
