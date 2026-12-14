import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'country_config.dart';

class ConfirmRow {
  final String label;
  final String value;
  const ConfirmRow(this.label, this.value);
}

/// The one confirmation sheet used everywhere in Mamash Pay.
/// Returns true when the user taps Confirm.
Future<bool> showConfirmSheet(
  BuildContext context, {
  required String title,
  required String amount,
  String? subtitle,
  required List<ConfirmRow> rows,
  String? note,
  String confirmLabel = 'Confirm',
  IconData icon = Icons.verified_user_outlined,
}) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ConfirmSheet(
      title: title,
      amount: amount,
      subtitle: subtitle,
      rows: rows,
      note: note,
      confirmLabel: confirmLabel,
      icon: icon,
    ),
  );
  return ok == true;
}

class _ConfirmSheet extends StatefulWidget {
  final String title;
  final String amount;
  final String? subtitle;
  final List<ConfirmRow> rows;
  final String? note;
  final String confirmLabel;
  final IconData icon;
  const _ConfirmSheet({
    required this.title,
    required this.amount,
    required this.subtitle,
    required this.rows,
    required this.note,
    required this.confirmLabel,
    required this.icon,
  });

  @override
  State<_ConfirmSheet> createState() => _ConfirmSheetState();
}

class _ConfirmSheetState extends State<_ConfirmSheet> {
  static const Color _panel = Color(0xFF08201D);
  static const Color _green = Color(0xFF1FE5A0);
  static const Color _line = Color(0xFF15463E);

  String _balance = '...';
  final DateTime _now = DateTime.now();
  late final String _ref;

  @override
  void initState() {
    super.initState();
    final ms = _now.millisecondsSinceEpoch.toString();
    _ref = 'MP${ms.substring(ms.length - 8)}';
    _loadBalance();
  }

  Future<void> _loadBalance() async {
    String text = '-';
    try {
      final u = FirebaseAuth.instance.currentUser;
      if (u != null) {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(u.uid)
            .collection('finance')
            .doc('wallet')
            .get();
        final v = doc.data()?['ngn'];
        final n = v is num ? v.toDouble() : 0.0;
        text = '${CountryConfig.current.symbol}${_money(n)}';
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => _balance = text);
  }

  String _money(double v) {
    final s = v.toStringAsFixed(2);
    final parts = s.split('.');
    final whole = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
    return '$whole.${parts[1]}';
  }

  String get _date {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${_now.day} ${m[_now.month - 1]} ${_now.year}';
  }

  String get _time {
    final h = _now.hour % 12 == 0 ? 12 : _now.hour % 12;
    final mm = _now.minute.toString().padLeft(2, '0');
    return '$h:$mm ${_now.hour >= 12 ? 'PM' : 'AM'}';
  }

  Widget _row(String label, String value, {bool last = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: _line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 13)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(value,
                textAlign: TextAlign.right,
                style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    final all = <ConfirmRow>[
      ...widget.rows,
      ConfirmRow('Wallet balance', _balance),
      ConfirmRow('Date', _date),
      ConfirmRow('Time', _time),
      ConfirmRow('Reference', _ref),
    ];
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: h * 0.82),
      child: Container(
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0A3329), Color(0xFF061512), Color(0xFF040C0B)],
            stops: [0, .45, 1],
          ),
          border: Border(top: BorderSide(color: _green, width: 1.4)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4)),
                ),
                const SizedBox(height: 16),
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _green.withValues(alpha: 0.14),
                    border: Border.all(color: _green, width: 1.6),
                    boxShadow: [BoxShadow(color: _green.withValues(alpha: 0.3), blurRadius: 18)],
                  ),
                  child: Icon(widget.icon, color: _green, size: 26),
                ),
                const SizedBox(height: 12),
                Text(widget.title, style: const TextStyle(color: Colors.white70, fontSize: 14, letterSpacing: 0.3)),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(widget.amount,
                      style: const TextStyle(color: _green, fontSize: 38, fontWeight: FontWeight.w800)),
                ),
                if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(widget.subtitle!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white60, fontSize: 14)),
                ],
                const SizedBox(height: 16),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          decoration: BoxDecoration(
                            color: _panel,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: _line),
                          ),
                          child: Column(
                            children: [
                              for (int i = 0; i < all.length; i++)
                                _row(all[i].label, all[i].value, last: i == all.length - 1),
                            ],
                          ),
                        ),
                        if (widget.note != null && widget.note!.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(widget.note!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white54, fontSize: 12, height: 1.4)),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 52,
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context, false),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: _line),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                          ),
                          child: const Text('Cancel',
                              style: TextStyle(color: Colors.white70, fontSize: 16, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 52,
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(context, true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _green,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                          ),
                          child: Text(widget.confirmLabel,
                              style: const TextStyle(
                                  color: Color(0xFF04201A), fontSize: 17, fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
