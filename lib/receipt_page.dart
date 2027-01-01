import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'country_config.dart';
import 'receipt_share.dart';

/// Receipt shown after a successful Mamash-to-Mamash transfer.
class TransferReceiptPage extends StatelessWidget {
  final Map<String, dynamic> data;
  TransferReceiptPage({super.key, required this.data});
  final GlobalKey _shot = GlobalKey();

  static const Color _green = Color(0xFF1FE5A0);
  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  String _sym(dynamic code) {
    final c = '${code ?? ''}'.toUpperCase();
    for (final k in CountryConfig.all) {
      if (k.currencyCode == c) return k.symbol;
    }
    return c.isEmpty ? '' : '$c ';
  }

  String _num(dynamic v) {
    final n = v is num ? v : (num.tryParse('$v') ?? 0);
    final fixed = n.toStringAsFixed(2);
    final parts = fixed.split('.');
    final s = parts[0];
    final b = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return parts.length > 1 ? '$b.${parts[1]}' : b.toString();
  }

  DateTime get _when => (DateTime.tryParse('${data['created_at']}') ?? DateTime.now()).toLocal();

  String get _date => '${_when.day} ${_months[_when.month - 1]} ${_when.year}';

  String get _time {
    final w = _when;
    final h = w.hour % 12 == 0 ? 12 : w.hour % 12;
    return '$h:${w.minute.toString().padLeft(2, '0')}:${w.second.toString().padLeft(2, '0')} ${w.hour >= 12 ? 'PM' : 'AM'}';
  }

  String get _amount => '${_sym(data['currency'])}${_num(data['amount'])}';

  bool get _converted =>
      data['recv_currency'] != null && data['recv_currency'] != data['currency'];

  String get _recvAmount => '${_sym(data['recv_currency'])}${_num(data['recv_amount'])}';

  String get _plain {
    final note = '${data['note'] ?? ''}'.trim();
    return [
      'Mamash Pay - Money Beyond Borders',
      'Transfer Successful',
      'Amount: $_amount',
      if (_converted) 'Recipient received: $_recvAmount',
      'From: ${data['sender_name']} (${data['sender_account']})',
      'To: ${data['recipient_name']} (${data['recipient_account']})',
      'Transaction ID: ${data['reference']}',
      'Date: $_date',
      'Time: $_time',
      'Status: Successful',
      if (note.isNotEmpty) 'Note: $note',
    ].join('\n');
  }

  Widget _row(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 13)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(value,
                textAlign: TextAlign.right,
                style: TextStyle(
                    color: Colors.white, fontSize: 14, fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Widget _party(String label, String name, String account) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF15463E)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 12)),
          const SizedBox(height: 4),
          Text(name, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text('Account No: $account', style: const TextStyle(color: Color(0xFFB5D4D0), fontSize: 13)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final note = '${data['note'] ?? ''}'.trim();
    return Scaffold(
      backgroundColor: const Color(0xFF03110F),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            children: [
              RepaintBoundary(
                key: _shot,
                child: Container(
                color: const Color(0xFF03110F),
                padding: const EdgeInsets.all(12),
                child: Container(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF0A3329), Color(0xFF061512), Color(0xFF040C0B)],
                  ),
                  border: Border.all(color: _green.withValues(alpha: 0.6), width: 1.2),
                  boxShadow: [BoxShadow(color: _green.withValues(alpha: 0.2), blurRadius: 18)],
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _green, width: 2),
                          ),
                          child: const Center(
                            child: Text('M', style: TextStyle(color: _green, fontSize: 22, fontWeight: FontWeight.w900)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Mamash Pay',
                                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                            Text('Money Beyond Borders', style: TextStyle(color: _green, fontSize: 12)),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _green.withValues(alpha: 0.15),
                        border: Border.all(color: _green, width: 2),
                      ),
                      child: const Icon(Icons.check_rounded, color: _green, size: 36),
                    ),
                    const SizedBox(height: 12),
                    const Text('Transfer Successful',
                        style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(_amount,
                          style: const TextStyle(color: _green, fontSize: 38, fontWeight: FontWeight.w800)),
                    ),
                    if (_converted)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('Recipient received $_recvAmount',
                            style: const TextStyle(color: Colors.white60, fontSize: 13)),
                      ),
                    const SizedBox(height: 18),
                    _party('From', '${data['sender_name']}', '${data['sender_account']}'),
                    _party('To', '${data['recipient_name']}', '${data['recipient_account']}'),
                    const Divider(color: Color(0xFF15463E), height: 22),
                    _row('Transaction ID', '${data['reference']}', bold: true),
                    _row('Date', _date),
                    _row('Time', _time),
                    _row('Status', 'Successful'),
                    if (note.isNotEmpty) _row('Note', note),
                    const Divider(color: Color(0xFF15463E), height: 22),
                    const Text('Mamash Pay  \u2022  Money Beyond Borders',
                        style: TextStyle(color: Colors.white54, fontSize: 12)),
                  ],
                ),
              ))),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: () => ReceiptShare.image(context, _shot, '${data['reference']}'),
                        icon: const Icon(Icons.image_outlined, color: _green, size: 18),
                        label: const Text('Share image', style: TextStyle(color: _green, fontWeight: FontWeight.w700)),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: _green),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: () => ReceiptShare.pdf(context, _shot, '${data['reference']}'),
                        icon: const Icon(Icons.picture_as_pdf_outlined, color: _green, size: 18),
                        label: const Text('Share PDF', style: TextStyle(color: _green, fontWeight: FontWeight.w700)),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: _green),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _plain));
                          ScaffoldMessenger.of(context)
                              .showSnackBar(const SnackBar(content: Text('Receipt details copied')));
                        },
                        icon: const Icon(Icons.copy, color: Colors.white70, size: 18),
                        label: const Text('Copy', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFF15463E)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(context),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _green,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                        ),
                        child: const Text('Done',
                            style: TextStyle(color: Color(0xFF04201A), fontSize: 17, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}


String _rcSym(dynamic code) {
  final c = '${code ?? ''}'.toUpperCase();
  for (final k in CountryConfig.all) {
    if (k.currencyCode == c) return k.symbol;
  }
  return c.isEmpty ? '' : '$c ';
}

String _rcNum(dynamic v) {
  final n = v is num ? v : (num.tryParse('$v') ?? 0);
  final fixed = n.toStringAsFixed(2);
  final parts = fixed.split('.');
  final s = parts[0];
  final b = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return parts.length > 1 ? '$b.${parts[1]}' : b.toString();
}

/// Receipt for every payment that is not a Mamash-to-Mamash transfer
/// (airtime, data, TV, betting, bank transfers, flights...).
class PaymentReceiptPage extends StatelessWidget {
  final Map<String, dynamic> data;
  PaymentReceiptPage({super.key, required this.data});
  final GlobalKey _shot = GlobalKey();

  static const Color _green = Color(0xFF1FE5A0);
  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  DateTime get _when => (DateTime.tryParse('${data['created_at']}') ?? DateTime.now()).toLocal();
  String get _date => '${_when.day} ${_months[_when.month - 1]} ${_when.year}';
  String get _time {
    final w = _when;
    final h = w.hour % 12 == 0 ? 12 : w.hour % 12;
    return '$h:${w.minute.toString().padLeft(2, '0')}:${w.second.toString().padLeft(2, '0')} ${w.hour >= 12 ? 'PM' : 'AM'}';
  }

  bool get _pending => '${data['status']}' == 'pending';
  String get _amount => '${_rcSym(data['currency'])}${_rcNum(data['amount'])}';

  List<MapEntry<String, String>> get _details {
    final out = <MapEntry<String, String>>[];
    final d = data['details'];
    if (d is Map) {
      d.forEach((k, v) {
        final s = '$v'.trim();
        if (s.isNotEmpty && s != 'null') out.add(MapEntry('$k', s));
      });
    }
    return out;
  }

  String get _plain {
    final payer = '${data['sender_name'] ?? ''}'.trim();
    return [
      'Mamash Pay - Money Beyond Borders',
      '${data['title']}',
      'Amount: $_amount',
      if (payer.isNotEmpty) 'Paid by: $payer (${data['sender_account'] ?? ''})',
      for (final e in _details) '${e.key}: ${e.value}',
      'Transaction ID: ${data['reference']}',
      'Date: $_date',
      'Time: $_time',
      'Status: ${_pending ? 'Processing' : 'Successful'}',
    ].join('\n');
  }

  Widget _row(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 13)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(value,
                textAlign: TextAlign.right,
                style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final payer = '${data['sender_name'] ?? ''}'.trim();
    final sub = '${data['subtitle'] ?? ''}'.trim();
    return Scaffold(
      backgroundColor: const Color(0xFF03110F),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            children: [
              RepaintBoundary(
                key: _shot,
                child: Container(
                color: const Color(0xFF03110F),
                padding: const EdgeInsets.all(12),
                child: Container(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF0A3329), Color(0xFF061512), Color(0xFF040C0B)],
                  ),
                  border: Border.all(color: _green.withValues(alpha: 0.6), width: 1.2),
                  boxShadow: [BoxShadow(color: _green.withValues(alpha: 0.2), blurRadius: 18)],
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _green, width: 2),
                          ),
                          child: const Center(
                            child: Text('M', style: TextStyle(color: _green, fontSize: 22, fontWeight: FontWeight.w900)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Mamash Pay', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                            Text('Money Beyond Borders', style: TextStyle(color: _green, fontSize: 12)),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _green.withValues(alpha: 0.15),
                        border: Border.all(color: _green, width: 2),
                      ),
                      child: Icon(_pending ? Icons.schedule : Icons.check_rounded, color: _green, size: 34),
                    ),
                    const SizedBox(height: 12),
                    Text(_pending ? (data['kind'] == 'bank' ? 'Transfer Processing' : 'Order Submitted') : 'Payment Successful',
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text('${data['title']}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70, fontSize: 14)),
                    if (sub.isNotEmpty)
                      Text(sub, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white38, fontSize: 12.5)),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(_amount, style: const TextStyle(color: _green, fontSize: 38, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 14),
                    const Divider(color: Color(0xFF15463E), height: 22),
                    if (payer.isNotEmpty) _row('Paid by', '$payer\nAccount No: ${data['sender_account'] ?? ''}'),
                    for (final e in _details) _row(e.key, e.value),
                    _row('Transaction ID', '${data['reference']}', bold: true),
                    _row('Date', _date),
                    _row('Time', _time),
                    _row('Status', _pending ? 'Processing' : 'Successful'),
                    const Divider(color: Color(0xFF15463E), height: 22),
                    if (_pending)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text('Your payment was taken from your wallet and the order is being processed.',
                            textAlign: TextAlign.center, style: TextStyle(color: Colors.white54, fontSize: 12.5)),
                      ),
                    const Text('Mamash Pay  \u2022  Money Beyond Borders',
                        style: TextStyle(color: Colors.white54, fontSize: 12)),
                  ],
                ),
              ))),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: () => ReceiptShare.image(context, _shot, '${data['reference']}'),
                        icon: const Icon(Icons.image_outlined, color: _green, size: 18),
                        label: const Text('Share image', style: TextStyle(color: _green, fontWeight: FontWeight.w700)),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: _green),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: () => ReceiptShare.pdf(context, _shot, '${data['reference']}'),
                        icon: const Icon(Icons.picture_as_pdf_outlined, color: _green, size: 18),
                        label: const Text('Share PDF', style: TextStyle(color: _green, fontWeight: FontWeight.w700)),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: _green),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _plain));
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Receipt details copied')));
                        },
                        icon: const Icon(Icons.copy, color: Colors.white70, size: 18),
                        label: const Text('Copy', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFF15463E)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(context),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _green,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                        ),
                        child: const Text('Done',
                            style: TextStyle(color: Color(0xFF04201A), fontSize: 17, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
