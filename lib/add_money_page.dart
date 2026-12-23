import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mamash_app/country_config.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AddMoneyPage extends StatefulWidget {
  const AddMoneyPage({super.key});

  @override
  State<AddMoneyPage> createState() => _AddMoneyPageState();
}

class _AddMoneyPageState extends State<AddMoneyPage> {
  static const Color _bg = Color(0xFF040C0B);
  static const Color _panel = Color(0xFF08201D);
  static const Color _green = Color(0xFF1FE5A0);
  static const Color _line = Color(0xFF15463E);

  bool _loading = true;
  String _method = 'Bank Transfer';
  String _name = '';
  String _account = '';
  String _dollarAccount = '';
  String _phone = '';
  CountryConfig _country = CountryConfig.current;
  final TextEditingController _amount = TextEditingController();
  Map<String, dynamic>? _va;
  bool _vaBusy = false;
  String _vaMsg = '';

  final List<Map<String, dynamic>> _methods = [
    {'name': 'Bank Transfer', 'icon': Icons.account_balance_outlined},
    {'name': 'Debit Card', 'icon': Icons.credit_card},
    {'name': 'USSD', 'icon': Icons.dialpad},
  ];
  final List<int> _quick = [1000, 5000, 10000, 20000, 50000, 100000];

  @override
  void initState() {
    super.initState();
    _load();
    _loadVa();
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final user = FirebaseAuth.instance.currentUser;
    var name = user?.displayName ?? '';
    var account = '';
    var dollar = '';
    var phone = '';
    var country = CountryConfig.current;
    if (user != null) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        final d = doc.data();
        if (d != null) {
          for (final k in ['fullName', 'name', 'displayName']) {
            final v = d[k];
            if (v is String && v.trim().isNotEmpty) {
              name = v.trim();
              break;
            }
          }
          phone = ((d['phoneNumber'] ?? d['phone']) as String?)?.trim() ?? '';
          account = (d['accountNumber'] as String?)?.trim() ?? '';
          dollar = (d['dollarAccountNumber'] as String?)?.trim() ?? '';
          country = CountryConfig.fromName(d['country'] as String?);
        }
      } catch (_) {}
    }
    if (account.isEmpty && phone.isNotEmpty) {
      final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
      account =
          digits.length > 10 ? digits.substring(digits.length - 10) : digits;
    }
    if (dollar.isEmpty && account.length == 10) {
      dollar = account
          .split('')
          .map((ch) => (((int.tryParse(ch) ?? 0) + 3) % 10).toString())
          .join();
    }
    if (!mounted) return;
    setState(() {
      _name = name;
      _account = account;
      _dollarAccount = dollar;
      _phone = phone;
      _country = country;
      _loading = false;
    });
  }

  Future<void> _loadVa() async {
    try {
      final r = await Supabase.instance.client.from('virtual_accounts').select().maybeSingle();
      if (!mounted) return;
      setState(() => _va = r == null ? null : Map<String, dynamic>.from(r));
    } catch (_) {}
  }

  Future<void> _getVa() async {
    if (_vaBusy) return;
    setState(() {
      _vaBusy = true;
      _vaMsg = '';
    });
    var msg = '';
    try {
      final res = await Supabase.instance.client.functions.invoke('paystack-account', body: {});
      final d = res.data;
      if (d is Map && d['ok'] == true) {
        msg = d['status'] == 'active' ? '' : 'Creating your account number. This takes a few seconds.';
      } else {
        msg = (d is Map ? d['error'] : null)?.toString() ?? 'Could not create the account number';
      }
    } catch (_) {
      msg = 'Could not reach the server. Check your connection and try again.';
    }
    await _loadVa();
    if (!mounted) return;
    setState(() {
      _vaBusy = false;
      _vaMsg = msg;
    });
    for (var i = 0; i < 4 && mounted && _va?['status'] == 'pending'; i++) {
      await Future.delayed(const Duration(seconds: 4));
      await _loadVa();
    }
    if (mounted && _va?['status'] == 'active') setState(() => _vaMsg = '');
  }

  Widget _vaCard() {
    final active = _va?['status'] == 'active';
    final pending = _va?['status'] == 'pending';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Fund from any Nigerian bank',
              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text('Transfer from your bank app. Your wallet is credited automatically.',
              style: TextStyle(color: Colors.white54, fontSize: 13)),
          if (active) ...[
            _row('Bank', '${_va!['bank_name'] ?? ''}'),
            const Divider(color: _line, height: 1),
            _row('Account number', '${_va!['account_number'] ?? ''}', copyLabel: 'Account number'),
            const Divider(color: _line, height: 1),
            _row('Account name', '${_va!['account_name'] ?? ''}'),
          ] else ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _vaBusy ? null : _getVa,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _green,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                ),
                child: _vaBusy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.black))
                    : Text(pending ? 'Check again' : 'Get my bank account number',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              ),
            ),
            if (_vaMsg.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_vaMsg, style: const TextStyle(color: Colors.white70, fontSize: 13)),
              ),
          ],
        ],
      ),
    );
  }

  void _copy(String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$label copied')));
  }

  void _copyAll() {
    final text = 'Fund my Mamash Pay wallet\n'
        'Name: $_name\n'
        'Account number: $_account\n'
        'Wallet: ${_country.currencyName} (${_country.currencyCode})';
    _copy('Account details', text);
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back, color: Colors.white),
          ),
          const Text('Add Money',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _methodCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _line),
      ),
      child: Row(
        children: _methods.map((m) {
          final sel = m['name'] == _method;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _method = m['name'] as String),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: sel ? _green.withValues(alpha: 0.15) : Colors.transparent,
                  border: Border.all(color: sel ? _green : _line, width: sel ? 1.6 : 1),
                ),
                child: Column(
                  children: [
                    Icon(m['icon'] as IconData,
                        color: sel ? _green : Colors.white70, size: 24),
                    const SizedBox(height: 6),
                    Text(m['name'] as String,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: sel ? _green : Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _qrCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _line),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            child: QrImageView(
              data: _account,
              version: QrVersions.auto,
              size: 200,
              backgroundColor: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          Text(_name.isEmpty ? 'Mamash Pay user' : _name.toUpperCase(),
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5)),
          const SizedBox(height: 4),
          const Text('Fund your wallet to this account',
              style: TextStyle(color: Colors.white54, fontSize: 14)),
        ],
      ),
    );
  }

  Widget _row(String label, String value, {String? copyLabel}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(color: Colors.white54, fontSize: 13)),
                const SizedBox(height: 4),
                Text(value,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          if (copyLabel != null)
            IconButton(
              onPressed: () => _copy(copyLabel, value),
              icon: const Icon(Icons.copy, color: _green, size: 20),
            ),
        ],
      ),
    );
  }

  Widget _detailsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _line),
      ),
      child: Column(
        children: [
          _row('Account name', _name.isEmpty ? '-' : _name),
          const Divider(color: _line, height: 1),
          _row('Account number', _account, copyLabel: 'Account number'),
          _row('Dollar account number', _dollarAccount,
              copyLabel: 'Dollar account number'),
          const Divider(color: _line, height: 1),
          _row('Wallet', '${_country.currencyName} (${_country.currencyCode})'),
          if (_phone.isNotEmpty) ...[
            const Divider(color: _line, height: 1),
            _row('Phone', _phone, copyLabel: 'Phone number'),
          ],
        ],
      ),
    );
  }

  Widget _buttons() {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton.icon(
            onPressed: () => _copy('Account number', _account),
            icon: const Icon(Icons.copy, color: Colors.black),
            label: const Text('Copy account number',
                style: TextStyle(
                    color: Colors.black,
                    fontSize: 16,
                    fontWeight: FontWeight.w700)),
            style: ElevatedButton.styleFrom(
              backgroundColor: _green,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26)),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: OutlinedButton.icon(
            onPressed: _copyAll,
            icon: const Icon(Icons.share, color: _green),
            label: const Text('Copy all details',
                style: TextStyle(
                    color: _green, fontSize: 16, fontWeight: FontWeight.w600)),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: _green),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _amountCard() {
    final sym = _country.symbol;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Enter amount',
              style: TextStyle(color: Colors.white54, fontSize: 13)),
          const SizedBox(height: 8),
          TextField(
            controller: _amount,
            keyboardType: TextInputType.number,
            style: const TextStyle(
                color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              prefixText: '$sym ',
              prefixStyle: const TextStyle(color: Colors.white, fontSize: 22),
              filled: true,
              fillColor: _bg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: _line),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: _line),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: _green),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _quick.map((a) {
              return GestureDetector(
                onTap: () => setState(() => _amount.text = a.toString()),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _line),
                  ),
                  child: Text('$sym$a',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('$_method funding will be available once we connect a payment partner'))),
              style: ElevatedButton.styleFrom(
                backgroundColor: _green,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(26)),
              ),
              child: const Text('Continue',
                  style: TextStyle(
                      color: Colors.black,
                      fontSize: 16,
                      fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _note(String text) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _green.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, color: _green, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: const TextStyle(
                    color: Colors.white70, fontSize: 13, height: 1.4)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bank = _method == 'Bank Transfer';
    return Scaffold(
      backgroundColor: _bg,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF062A22), Color(0xFF040C0B), Color(0xFF040C0B)],
            stops: [0, .4, 1],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _header(),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: _green))
                    : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                        child: Column(
                          children: [
                            _methodCard(),
                            const SizedBox(height: 16),
                            if (bank && _account.isNotEmpty) ...[
                              if (_country.currencyCode == 'NGN') ...[
                                _vaCard(),
                                const SizedBox(height: 16),
                              ],
                              _qrCard(),
                              const SizedBox(height: 16),
                              _detailsCard(),
                              const SizedBox(height: 20),
                              _buttons(),
                              const SizedBox(height: 16),
                              _note('Send money from any Mamash Pay account to this '
                                  'account number, or scan the QR code. For bank transfers '
                                  'in Nigeria, use the bank account number above.'),
                            ] else if (bank)
                              const Padding(
                                padding: EdgeInsets.all(24),
                                child: Text(
                                    'We could not load your account details. Please try again.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: Colors.white70)),
                              )
                            else ...[
                              _amountCard(),
                              const SizedBox(height: 16),
                              _note('$_method funding will be available once we '
                                  'connect a payment partner.'),
                            ],
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
