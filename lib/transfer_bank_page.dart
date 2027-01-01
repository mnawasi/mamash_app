import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'country_config.dart';
import 'receipt_page.dart';
import 'send_common.dart';
import 'tx_pin.dart';

class TransferBankPage extends StatefulWidget {
  const TransferBankPage({super.key});

  @override
  State<TransferBankPage> createState() => _TransferBankPageState();
}

class _BankField {
  final String label;
  final String hint;
  final int min;
  final int max;
  const _BankField(this.label, this.hint, this.min, this.max);
}

class _BankSpec {
  final String subtitle;
  final List<String> banks;
  final List<_BankField> fields;
  const _BankSpec(this.subtitle, this.banks, this.fields);
}

class _TransferBankPageState extends State<TransferBankPage> {
  // Banks and account fields for each country (SAMPLE lists, edit to match your provider).
  static const Map<String, _BankSpec> _specs = {
    'Nigeria': _BankSpec('Send to any Nigerian bank', [
      'Access Bank', 'GTBank', 'First Bank', 'UBA', 'Zenith Bank', 'Fidelity Bank', 'Union Bank',
      'Sterling Bank', 'Stanbic IBTC', 'Wema Bank', 'Polaris Bank', 'FCMB', 'Keystone Bank',
      'Ecobank', 'Heritage Bank', 'Unity Bank', 'Providus Bank', 'Jaiz Bank', 'Kuda', 'OPay',
      'PalmPay', 'Moniepoint',
    ], [_BankField('Account number', '10 digits', 10, 10)]),
    'Ghana': _BankSpec('Send to a bank or mobile money', [
      'GCB Bank', 'Ecobank Ghana', 'Stanbic Bank Ghana', 'Absa Ghana', 'Fidelity Bank Ghana',
      'Zenith Bank Ghana', 'MTN MoMo', 'Telecel Cash', 'AT Money',
    ], [_BankField('Account or mobile money number', 'Account or phone number', 8, 16)]),
    'England': _BankSpec('Send to a UK bank account', [
      'Barclays', 'HSBC', 'Lloyds', 'NatWest', 'Santander UK', 'Monzo', 'Starling', 'Revolut',
    ], [_BankField('Sort code', '6 digits', 6, 6), _BankField('Account number', '8 digits', 8, 8)]),
    'USA': _BankSpec('Send to a US bank account', [
      'Chase', 'Bank of America', 'Wells Fargo', 'Citi', 'Capital One', 'US Bank', 'TD Bank', 'PNC',
    ], [_BankField('Routing number', '9 digits', 9, 9), _BankField('Account number', '4 to 17 digits', 4, 17)]),
    'Canada': _BankSpec('Send to a Canadian bank account', [
      'RBC', 'TD', 'Scotiabank', 'BMO', 'CIBC', 'National Bank',
    ], [
      _BankField('Institution number', '3 digits', 3, 3),
      _BankField('Transit number', '5 digits', 5, 5),
      _BankField('Account number', '7 to 12 digits', 7, 12),
    ]),
  };

  CountryConfig _country = CountryConfig.all.first;
  String? _bank;
  List<TextEditingController> _ctrls = [];
  final _narration = TextEditingController();
  int? _amount;
  List<Map<String, String>> _ngBanks = [];
  String? _acctName;
  String? _acctErr;
  bool _resolving = false;
  bool _sending = false;
  String _lastKey = '';
  bool _detecting = false;
  bool _bankAuto = false;
  String? _pickedCode;
  List<Map<String, String>> _matches = [];

  bool get _live => _country.name == 'Nigeria';
  List<String> get _bankNames => _live ? _ngBanks.map((b) => b['name']!).toList() : _spec.banks;
  String? get _bankCode {
    if (_bank != null && _pickedCode != null) return _pickedCode;
    for (final b in _ngBanks) {
      if (b['name'] == _bank) return b['code'];
    }
    return null;
  }

  _BankSpec get _spec => _specs[_country.name] ?? _specs['Nigeria']!;

  @override
  void initState() {
    super.initState();
    _applyCountry(_country);
    _loadBanks();
    loadUserCountry().then((c) {
      if (!mounted) return;
      setState(() => _applyCountry(c));
      _loadBanks();
    });
  }

  void _applyCountry(CountryConfig c) {
    for (final t in _ctrls) {
      t.dispose();
    }
    _country = c;
    _bank = null;
    _ctrls = List.generate(_spec.fields.length, (_) => TextEditingController());
    _acctName = null;
    _acctErr = null;
    _lastKey = '';
    if (_live && _ctrls.isNotEmpty) _ctrls.first.addListener(_resolve);
  }

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body) async {
    try {
      final res = await Supabase.instance.client.functions.invoke('bank-api', body: body);
      final d = res.data;
      if (d is Map) return Map<String, dynamic>.from(d);
    } catch (_) {}
    return {'ok': false, 'error': 'Could not reach the server. Check your connection and try again.'};
  }

  Future<void> _loadBanks() async {
    if (!_live || _ngBanks.isNotEmpty) return;
    final r = await _call({'action': 'banks'});
    if (!mounted || r['ok'] != true) return;
    final list = <Map<String, String>>[];
    for (final b in (r['banks'] as List? ?? const [])) {
      if (b is Map) list.add({'name': '${b['name']}', 'code': '${b['code']}'});
    }
    setState(() => _ngBanks = list);
  }

  Future<void> _resolve() async {
    if (!_live || _ctrls.isEmpty) return;
    final acct = _ctrls.first.text;
    if (acct.length != 10) {
      _lastKey = '';
      final stale = _acctName != null || _acctErr != null || _resolving || _detecting || _matches.isNotEmpty || _bankAuto;
      if (stale) {
        setState(() {
          _acctName = null;
          _acctErr = null;
          _resolving = false;
          _detecting = false;
          _matches = [];
          if (_bankAuto) {
            _bank = null;
            _pickedCode = null;
            _bankAuto = false;
          }
        });
      }
      return;
    }
    final code = _bankCode;
    if (code == null) return _detect(acct);
    final key = '$code:$acct';
    if (key == _lastKey) return;
    _lastKey = key;
    setState(() {
      _resolving = true;
      _acctName = null;
      _acctErr = null;
    });
    final r = await _call({'action': 'resolve', 'bank_code': code, 'account_number': acct});
    if (!mounted || key != _lastKey) return;
    setState(() {
      _resolving = false;
      if (r['ok'] == true) {
        _acctName = '${r['account_name']}';
      } else {
        _acctErr = '${r['error'] ?? 'We could not verify that account.'}';
      }
    });
  }

  Future<void> _detect(String acct) async {
    final key = 'detect:$acct';
    if (key == _lastKey) return;
    _lastKey = key;
    setState(() {
      _detecting = true;
      _matches = [];
      _acctName = null;
      _acctErr = null;
    });
    final r = await _call({'action': 'detect', 'account_number': acct});
    if (!mounted || key != _lastKey) return;
    final list = <Map<String, String>>[];
    for (final m in (r['matches'] as List? ?? const [])) {
      if (m is Map) {
        list.add({'name': '${m['name']}', 'code': '${m['code']}', 'account_name': '${m['account_name']}'});
      }
    }
    setState(() {
      _detecting = false;
      _matches = list;
      if (r['ok'] != true) {
        _acctErr = '${r['error'] ?? 'Could not look up the bank. Choose your bank below.'}';
      } else if (list.isEmpty) {
        _acctErr = 'We could not find this account. Choose your bank below.';
      } else if (list.length == 1) {
        _useMatch(list.first);
      }
    });
  }

  void _useMatch(Map<String, String> m) {
    _bank = m['name'];
    _pickedCode = m['code'];
    _bankAuto = true;
    _acctName = m['account_name'];
    _acctErr = null;
    _lastKey = '${m['code']}:${_ctrls.first.text}';
  }

  @override
  void dispose() {
    for (final t in _ctrls) {
      t.dispose();
    }
    _narration.dispose();
    super.dispose();
  }

  void _msg(String t) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _continue() async {
    if (_bank == null) return _msg('Choose a bank');
    for (int i = 0; i < _spec.fields.length; i++) {
      final f = _spec.fields[i];
      final len = _ctrls[i].text.length;
      if (len < f.min || len > f.max) return _msg('Enter a valid ${f.label.toLowerCase()} (${f.hint})');
    }
    final amt = _amount;
    if (amt == null || amt < minAmount(_country)) {
      return _msg('Minimum amount is ${_country.symbol}${fmtNumber(minAmount(_country))}');
    }

    double fee = 0;
    if (_live) {
      if (_bankCode == null) return _msg('Choose a bank');
      if (_resolving) return _msg('Checking the account. Please wait a moment.');
      if (_acctName == null) return _msg(_acctErr ?? 'Enter the account number so we can verify the account name');
      final q = await _call({'action': 'quote', 'amount': amt});
      if (!mounted) return;
      if (q['ok'] != true) return _msg('${q['error'] ?? 'Could not get the fee. Please try again.'}');
      fee = (q['fee'] as num?)?.toDouble() ?? 0;
    }

    final details = <String>[];
    for (int i = 0; i < _spec.fields.length; i++) {
      details.add('${_spec.fields[i].label}: ${_ctrls[i].text}');
    }
    final ok = await confirmSend(context, 'Confirm bank transfer', [
      'Bank: $_bank',
      ...details,
      if (_live && _acctName != null) 'Account name: $_acctName',
      'Amount: ${_country.symbol}${fmtNumber(amt)} ${_country.currencyCode}',
      if (fee > 0) 'Fee: ${_country.symbol}${fmtNumber(fee)}',
      if (_narration.text.trim().isNotEmpty) 'Narration: ${_narration.text.trim()}',
      '',
      'Check the details carefully. Bank transfers can\'t be undone.',
    ]);
    if (ok) _send();
  }

  Future<void> _send() async {
    if (!_live) {
      _msg('Bank transfers to ${_country.name} are coming soon');
      return;
    }
    final amt = _amount;
    final code = _bankCode;
    if (amt == null || code == null || _sending) return;
    final pin = await askTxPin(context);
    if (pin == null || !mounted) return;
    setState(() => _sending = true);
    final r = await _call({
      'action': 'send',
      'pin': pin,
      'amount': amt,
      'bank_code': code,
      'account_number': _ctrls.first.text,
      'narration': _narration.text.trim(),
    });
    if (!mounted) return;
    setState(() => _sending = false);
    if (r['ok'] == true) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => PaymentReceiptPage(data: r)));
    } else {
      _msg('${r['error'] ?? 'The transfer could not be completed. Please try again.'}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return SendShell(
      title: 'To Bank',
      subtitle: _spec.subtitle,
      children: [
        SendBanner(
          icon: Icons.account_balance,
          title: 'Send to a bank account',
          subtitle: 'Enter the account number, confirm the bank and add an amount.',
        ),
        SendPanel(
          title: 'Bank details',
          icon: Icons.account_balance_outlined,
          child: Column(
            children: [
              for (int i = 0; i < _spec.fields.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(_spec.fields[i].label, style: const TextStyle(color: Color(0xFFB5C4DA), fontSize: 13)),
                  ),
                ),
                SendField(
                  controller: _ctrls[i],
                  hint: _spec.fields[i].hint,
                  icon: Icons.pin_outlined,
                  keyboard: TextInputType.number,
                  formatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: _spec.fields[i].max,
                ),
              ],
              if (_live && _detecting)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Finding your bank...', style: TextStyle(color: Colors.white54, fontSize: 14)),
                  ),
                ),
              if (_live && _matches.length > 1) ...[
                const SizedBox(height: 10),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Which bank is it?', style: TextStyle(color: Color(0xFFB5C4DA), fontSize: 13)),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in _matches)
                      GestureDetector(
                        onTap: () => setState(() => _useMatch(m)),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: _pickedCode == m['code'] ? const Color(0x331FE5A0) : SendTheme.inner,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: _pickedCode == m['code'] ? const Color(0xFF1FE5A0) : SendTheme.innerLine),
                          ),
                          child: Text('${m['name']}',
                              style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              const Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.only(bottom: 6),
                  child: Text('Bank', style: TextStyle(color: Color(0xFFB5C4DA), fontSize: 13)),
                ),
              ),
              GestureDetector(
                onTap: () async {
                  if (_live && _ngBanks.isEmpty) {
                    _msg('Loading banks. Please try again in a moment.');
                    _loadBanks();
                    return;
                  }
                  final b = await pickFromList(context, 'Choose a bank', _bankNames);
                  if (b != null) {
                    setState(() {
                      _bank = b;
                      _pickedCode = null;
                      _bankAuto = false;
                      _matches = [];
                      _detecting = false;
                      _lastKey = '';
                    });
                    _resolve();
                  }
                },
                child: Container(
                  height: 54,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: SendTheme.inner,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: SendTheme.innerLine),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.account_balance, color: Color(0xFF9FB0D0), size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(_bank ?? 'Choose a bank',
                            style: TextStyle(color: _bank == null ? Colors.white30 : Colors.white, fontSize: 16)),
                      ),
                      const Icon(Icons.keyboard_arrow_down, color: Colors.white70),
                    ],
                  ),
                ),
              ),
              if (_live && (_resolving || _acctName != null || _acctErr != null)) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _resolving ? 'Checking account...' : (_acctName ?? _acctErr ?? ''),
                    style: TextStyle(
                      color: _acctName != null
                          ? const Color(0xFF1FE5A0)
                          : (_resolving ? Colors.white54 : const Color(0xFFFFB4A8)),
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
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
                controller: _narration,
                hint: 'Narration (optional)',
                icon: Icons.edit_note,
                maxLength: 60,
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        SendButton(label: _sending ? 'Sending...' : 'Continue', icon: Icons.send, onTap: _continue),
      ],
    );
  }
}
