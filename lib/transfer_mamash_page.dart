import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'mamash_db.dart';
import 'receipt_page.dart';
import 'tx_pin.dart';
import 'country_config.dart';
import 'send_common.dart';

class TransferMamashPage extends StatefulWidget {
  // Set when the user scans a Mamash QR code: the account is filled in and checked at once.
  final String? initialAccount;
  const TransferMamashPage({super.key, this.initialAccount});

  @override
  State<TransferMamashPage> createState() => _TransferMamashPageState();
}

class _TransferMamashPageState extends State<TransferMamashPage> {
  CountryConfig _country = CountryConfig.all.first;
  int _mode = 0; // 0 account number, 1 phone number, 2 username
  String? _foundName;
  String? _foundAccount;
  String? _lookErr;
  bool _looking = false;
  Timer? _debounce;
  final _recipient = TextEditingController();
  final _note = TextEditingController();
  int? _amount;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    loadUserCountry().then((c) {
      if (mounted) setState(() => _country = c);
    });
    final pre = widget.initialAccount;
    if (pre != null && pre.isNotEmpty) {
      _mode = 0;
      _recipient.text = pre;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onChanged(pre);
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _recipient.dispose();
    _note.dispose();
    super.dispose();
  }

  void _msg(String t) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  String get _digits => _recipient.text.replaceAll(RegExp(r'[^0-9]'), '').replaceFirst(RegExp(r'^0+'), '');

  String get _input => _recipient.text.trim();

  bool get _inputValid {
    switch (_mode) {
      case 0:
        return RegExp(r'^\d{8,12}$').hasMatch(_input);
      case 1:
        return _digits.length >= 7 && _digits.length <= 11;
      default:
        return RegExp(r'^[A-Za-z0-9_.]{3,}$').hasMatch(_input);
    }
  }

  void _onChanged(String _) {
    _debounce?.cancel();
    setState(() {
      _foundName = null;
      _foundAccount = null;
      _lookErr = null;
      _looking = _inputValid;
    });
    if (!_inputValid) return;
    _debounce = Timer(const Duration(milliseconds: 450), _lookup);
  }

  Future<void> _lookup() async {
    final snap = '$_mode|${_recipient.text}';
    try {
      final r = await Supabase.instance.client.rpc('lookup_account', params: {
        'p_account': _mode == 0 ? _input : '',
        'p_phone': _mode == 1 ? '${_country.dial}$_digits' : '',
        'p_username': _mode == 2 ? _input : '',
      });
      if (!mounted || snap != '$_mode|${_recipient.text}') return;
      setState(() {
        _looking = false;
        if (r is Map && r['ok'] == true) {
          _foundName = '${r['name']}';
          _foundAccount = '${r['account'] ?? ''}';
        } else {
          _lookErr = (r is Map ? r['error'] : null)?.toString() ?? 'No Mamash account found';
        }
      });
    } catch (_) {
      if (!mounted || snap != '$_mode|${_recipient.text}') return;
      setState(() {
        _looking = false;
        _lookErr = 'Could not check the account. Check your connection.';
      });
    }
  }

  Future<void> _continue() async {
    if (!_inputValid) {
      return _msg(_mode == 0
          ? 'Enter the account number'
          : _mode == 1
              ? 'Enter a valid phone number'
              : 'Enter a valid username');
    }
    if (_looking) return _msg('Checking the account, one moment');
    final name = _foundName;
    if (name == null) return _msg(_lookErr ?? 'No Mamash account found');
    final amt = _amount;
    if (amt == null || amt < minAmount(_country)) {
      return _msg('Minimum amount is ${_country.symbol}${fmtNumber(minAmount(_country))}');
    }

    final acct = _foundAccount;
    final ok = await confirmSend(context, 'Confirm transfer', [
      'To: $name',
      if (acct != null && acct.isNotEmpty) 'Account No: $acct',
      'Amount: ${_country.symbol}${fmtNumber(amt)} ${_country.currencyCode}',
      if (_note.text.trim().isNotEmpty) 'Note: ${_note.text.trim()}',
    ]);
    if (ok) _send();
  }

  // Money moves on the server (Postgres function transfer_to_mamash): it finds the
  // recipient, checks the balance and moves the money in one safe step.
  Future<void> _send() async {
    final amt = _amount;
    if (amt == null || _busy) return;
    final pin = await askTxPin(context);
    if (pin == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final res = await Supabase.instance.client.rpc('transfer_to_mamash', params: {
        'p_phone': _mode == 1 ? '${_country.dial}$_digits' : '',
        'p_username': _mode == 2 ? _recipient.text.trim() : '',
        'p_account': _mode == 0 ? _input : '',
        'p_amount': amt,
        'p_currency': _country.currencyCode,
        'p_note': _note.text.trim(),
        'p_pin': pin,
      });
      if (!mounted) return;
      if (res is Map && res['ok'] == true) {
        setState(() {
          _recipient.clear();
          _note.clear();
          _foundName = null;
          _foundAccount = null;
          _lookErr = null;
        });
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => TransferReceiptPage(data: Map<String, dynamic>.from(res))),
        );
      } else {
        _msg((res is Map ? res['error'] : null)?.toString() ?? 'Transfer failed');
      }
    } on PostgrestException catch (e) {
      _msg(e.message);
    } catch (_) {
      _msg('Could not send. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SendShell(
      title: 'Transfer to Mamash',
      subtitle: 'Send money to another Mamash wallet',
      children: [
        const SendBanner(
          icon: Icons.send,
          title: 'Send to a Mamash user',
          subtitle: 'Enter their account number, phone number or username. Their name shows before you confirm.',
        ),
        SendPanel(
          title: 'Recipient',
          icon: Icons.person_outline,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: SendTheme.inner,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: SendTheme.innerLine),
                ),
                child: Row(
                  children: [
                    _modeTab('Account no.', 0),
                    _modeTab('Phone', 1),
                    _modeTab('Username', 2),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SendField(
                controller: _recipient,
                hint: _mode == 0 ? 'Account number' : (_mode == 1 ? 'Phone number' : 'Username'),
                icon: _mode == 1 ? null : (_mode == 0 ? Icons.pin_outlined : Icons.alternate_email),
                prefix: _mode == 1
                    ? Text(_country.dial, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600))
                    : null,
                keyboard: _mode == 2 ? TextInputType.text : (_mode == 1 ? TextInputType.phone : TextInputType.number),
                formatters: _mode == 0 ? [FilteringTextInputFormatter.digitsOnly] : null,
                maxLength: _mode == 0 ? 12 : null,
                onChanged: _onChanged,
              ),
              _nameBox(),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: Text('Recent', style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 13)),
              ),
              const SizedBox(height: 8),
              _recent(),
            ],
          ),
        ),
        SendPanel(
          title: 'Amount',
          icon: Icons.payments_outlined,
          child: Column(
            children: [
              AmountPicker(country: _country, onChanged: (v) => setState(() => _amount = v)),
              const SizedBox(height: 10),
              SendField(
                controller: _note,
                hint: 'Add a note (optional)',
                icon: Icons.edit_note,
                maxLength: 60,
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        SendButton(label: 'Continue', icon: Icons.send, onTap: _continue),
      ],
    );
  }

  Widget _nameBox() {
    if (_looking) {
      return const Padding(
        padding: EdgeInsets.only(top: 10),
        child: Row(
          children: [
            SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: SendTheme.green)),
            SizedBox(width: 10),
            Text('Checking account...', style: TextStyle(color: Colors.white54, fontSize: 13)),
          ],
        ),
      );
    }
    final name = _foundName;
    if (name != null) {
      final acct = _foundAccount ?? '';
      return Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: SendTheme.green.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: SendTheme.green.withValues(alpha: 0.6)),
        ),
        child: Row(
          children: [
            const Icon(Icons.verified, color: SendTheme.green, size: 26),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                  Text(acct.isEmpty ? 'Mamash account' : 'Mamash account  \u2022  $acct',
                      style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
                ],
              ),
            ),
          ],
        ),
      );
    }
    final err = _lookErr;
    if (err != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: Color(0xFFFF7A7A), size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(err, style: const TextStyle(color: Color(0xFFFF7A7A), fontSize: 13))),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _modeTab(String label, int mode) {
    final sel = _mode == mode;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          _debounce?.cancel();
          setState(() {
            _mode = mode;
            _recipient.clear();
            _foundName = null;
            _foundAccount = null;
            _lookErr = null;
            _looking = false;
          });
        },
        child: Container(
          height: 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: sel ? const LinearGradient(colors: [Color(0xFF3CF0B0), Color(0xFF14C98B)]) : null,
          ),
          child: Center(
            child: Text(label,
                style: TextStyle(color: sel ? Colors.black : Colors.white70, fontSize: 13, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }

  Widget _recent() {
    const empty = Padding(
      padding: EdgeInsets.symmetric(vertical: 6),
      child: Text('No recent transfers yet', style: TextStyle(color: Colors.white38, fontSize: 13.5)),
    );
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: MamashDb.docs('recentRecipients').stream(),
      builder: (context, snap) {
        final docs = (snap.data ?? const <Map<String, dynamic>>[]).take(6).toList();
        if (docs.isEmpty) return empty;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: docs.map((d) {
              final m = d;
              final name = (m['name'] ?? '') as String;
              final phone = (m['phone'] ?? '') as String;
              final initials = name.trim().isEmpty
                  ? '?'
                  : name.trim().split(RegExp(r'\s+')).take(2).map((w) => w[0].toUpperCase()).join();
              return GestureDetector(
                onTap: () {
                  if (phone.isEmpty) return;
                  setState(() {
                    _mode = 1;
                    _recipient.text = phone.startsWith(_country.dial)
                        ? phone.substring(_country.dial.length)
                        : phone.replaceFirst('+', '');
                  });
                  _onChanged('');
                },
                child: Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: SendTheme.green.withValues(alpha: 0.2),
                        child: Text(initials, style: const TextStyle(color: SendTheme.green, fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        width: 60,
                        child: Text(name.split(' ').first,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }
}
