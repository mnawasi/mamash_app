import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:mamash_app/main_shell.dart';
import '../tx_pin.dart';
import 'ng_places.dart';

class CardsPage extends StatefulWidget {
  const CardsPage({super.key});

  @override
  State<CardsPage> createState() => _CardsPageState();
}

class _CardsPageState extends State<CardsPage> {
  static const Color _bg = Color(0xFF03110F);
  static const Color _panel = Color(0xFF08201D);
  static const Color _green = Color(0xFF1FE5A0);
  static const Color _line = Color(0xFF15463E);

  SupabaseClient get _db => Supabase.instance.client;

  Map<String, dynamic>? _card;
  List<Map<String, dynamic>> _txs = [];
  bool _loading = true;
  bool _busy = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    try {
      final rows = await _db.from('cards').select().neq('status', 'canceled').limit(1);
      final list = List<Map<String, dynamic>>.from(rows as List);
      var txs = <Map<String, dynamic>>[];
      if (list.isNotEmpty) {
        final t = await _db
            .from('card_transactions')
            .select()
            .eq('card_id', list.first['id'])
            .order('created_at', ascending: false)
            .limit(25);
        txs = List<Map<String, dynamic>>.from(t as List);
      }
      if (!mounted) return;
      setState(() {
        _card = list.isEmpty ? null : list.first;
        _txs = txs;
        _loading = false;
      });
    } catch (_) {
      if (mounted && !quiet) setState(() => _loading = false);
    }
  }

  void _msg(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  num _n(dynamic v) => num.tryParse('$v') ?? 0;

  String _money(dynamic v) {
    final s = _n(v).toStringAsFixed(2);
    final parts = s.split('.');
    final b = StringBuffer();
    for (var i = 0; i < parts[0].length; i++) {
      if (i > 0 && (parts[0].length - i) % 3 == 0) b.write(',');
      b.write(parts[0][i]);
    }
    return '\u20A6$b.${parts[1]}';
  }

  /// Calls the card-api Edge Function. Returns the reply map, or null after
  /// showing an error.
  Future<Map<String, dynamic>?> _api(Map<String, dynamic> body) async {
    try {
      final res = await _db.functions.invoke('card-api', body: body);
      final d = res.data;
      final m = d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
      if (m['ok'] == true) return m;
      _msg('${m['error'] ?? 'Something went wrong. Please try again.'}');
    } catch (_) {
      _msg('Could not reach the server. Check your connection and try again.');
    }
    return null;
  }

  Future<String?> _askAmount(String title) async {
    final c = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _panel,
        title: Text(title, style: const TextStyle(color: Colors.white)),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(color: Colors.white, fontSize: 20),
          decoration: const InputDecoration(
            prefixText: '\u20A6 ',
            prefixStyle: TextStyle(color: Colors.white, fontSize: 20),
            hintText: '0.00',
            hintStyle: TextStyle(color: Colors.white38),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Continue')),
        ],
      ),
    );
    c.dispose();
    return r;
  }

  Future<void> _move(bool fund) async {
    final card = _card;
    if (card == null || _busy) return;
    final raw = await _askAmount(fund ? 'Add money to card' : 'Move money to wallet');
    final amt = double.tryParse((raw ?? '').replaceAll(',', ''));
    if (amt == null || amt <= 0) return;
    if (!mounted) return;
    final pin = await askTxPin(context);
    if (pin == null) return;
    setState(() => _busy = true);
    try {
      final r = await _db.rpc(fund ? 'card_fund' : 'card_withdraw',
          params: {'p_card': card['id'], 'p_amount': amt, 'p_pin': pin});
      final m = r is Map ? r : {};
      if (m['ok'] == true) {
        _msg(fund ? 'Card funded' : 'Moved to your wallet');
      } else {
        _msg('${m['error'] ?? 'Could not complete this'}');
      }
    } on PostgrestException catch (e) {
      _msg(e.message);
    } catch (_) {
      _msg('Could not complete this. Please try again.');
    }
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _toggleFreeze() async {
    final card = _card;
    if (card == null || _busy) return;
    final frozen = card['status'] == 'frozen';
    setState(() => _busy = true);
    final r = await _api({'action': 'set_status', 'card_id': card['id'], 'status': frozen ? 'active' : 'frozen'});
    if (r != null) _msg(frozen ? 'Card unfrozen' : 'Card frozen');
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _showDetails() async {
    final card = _card;
    if (card == null || _busy) return;
    final pin = await askTxPin(context, title: 'Enter PIN to show card details');
    if (pin == null) return;
    setState(() => _busy = true);
    final r = await _api({'action': 'token', 'card_id': card['id'], 'pin': pin});
    if (mounted) setState(() => _busy = false);
    if (r == null || !mounted) return;
    final page = '''<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
<style>body{background:#08201D;color:#fff;font-family:sans-serif;margin:0;padding:18px}
.l{color:#9CC7C0;font-size:13px;margin-top:16px}.v{background:#E8F3F1;border-radius:10px;padding:0 12px;font-size:22px;min-height:36px}.v iframe{height:34px;width:100%;border:0}#e{color:#ffb4a8;margin-top:14px}#d{color:#6f9a93;font-size:11px;margin-top:12px;word-break:break-all}</style>
</head><body>
<div class="l">Card number</div><div class="v" id="num"></div>
<div class="l">CVV</div><div class="v" id="cvv"></div>
<div id="e"></div><div id="d"></div>
<script>
var card = ${jsonEncode(r['sudo_card_id'])}, tok = ${jsonEncode(r['token'])}, vault = ${jsonEncode(r['vault_id'])}, probe = ${jsonEncode(r['probe'])};
function log(m){ document.getElementById('d').textContent += m + ' | '; }
window.onerror = function(m){ log('js error: ' + m); };
var mcount = 0;
window.addEventListener('message', function(e){ if (mcount++ < 12) { var d = ''; try { d = typeof e.data === 'string' ? e.data : JSON.stringify(e.data); } catch(x) {} log('msg ' + String(e.origin || '?').replace('https://', '') + ' ' + d.slice(0, 90)); } });
['error','warn'].forEach(function(k){ var o = console[k]; console[k] = function(){ try { log(k + ': ' + Array.prototype.slice.call(arguments).join(' ').slice(0, 140)); } catch(x) {} if (o) o.apply(console, arguments); }; });
function fail(m){ document.getElementById('e').textContent = 'Could not load card details. ' + (m || ''); }
function go(id, path, sel){
  try {
    var sp = SecureProxy.create(vault);
    var q = sp.request({name:id, method:'GET', path:'/cards/'+card+'/secure-data/'+path,
      headers:{'Authorization':'Bearer '+tok}, htmlWrapper:'text', jsonPathSelector:sel, serializers:[]});
    q.render('#'+id); log(id + ' render called; sp=' + Object.keys(sp).join(',') + ' q=' + Object.keys(q).join(','));
  } catch(err){ fail(String(err && err.message || err)); }
}
var t0 = Date.now();
function since(){ return ((Date.now() - t0) / 1000).toFixed(1) + 's'; }
log('viewer-v4 page up');
function start(){ log('script loaded ' + since()); if (typeof SecureProxy === 'undefined') { fail('(viewer script did not load)'); } else { go('num','number','data.number'); go('cvv','cvv2','data.cvv2'); } }
var sc = document.createElement('script');
sc.onload = start;
sc.onerror = function(){ log('script load FAILED ' + since()); fail('(could not download the viewer)'); };
sc.src = ${jsonEncode(r['script_url'])};
document.head.appendChild(sc);
setTimeout(function(){ if (typeof SecureProxy === 'undefined') log('script still loading after 8s'); }, 8000);
setTimeout(function(){ log('viewer-v2 after 3s: iframes num=' + document.querySelectorAll('#num iframe').length + ' cvv=' + document.querySelectorAll('#cvv iframe').length + ' tokenLen=' + String(tok).length + ' vault=' + vault + ' probe=' + JSON.stringify(probe) + ' origin=' + location.origin + ' viewer-v3 frames=' + Array.prototype.map.call(document.querySelectorAll('iframe'), function(f){ return f.src.slice(0, 90); }).join(' ; ')); }, 3000);
</script></body></html>''';
    final dbg = ValueNotifier<String>('');
    void note(String t) => dbg.value = '${dbg.value}$t | ';
    final ctl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setOnConsoleMessage((m) => note('console ${m.level.name}: ${m.message}'))
      ..setNavigationDelegate(NavigationDelegate(
        onWebResourceError: (e) => note('res-error ${e.errorCode} ${e.description} main=${e.isForMainFrame}'),
        onHttpError: (e) => note('http ${e.response?.statusCode} ${e.request?.uri}'),
      ))
      ..setBackgroundColor(const Color(0xFF08201D))
      ..loadHtmlString(page, baseUrl: 'https://bbzxtsosmbspcppjqcii.supabase.co');
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => SizedBox(
        height: 470,
        child: Column(
          children: [
            const SizedBox(height: 14),
            const Text('Card details',
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
            Text('Expires ${card['expiry'] ?? '--/--'}', style: const TextStyle(color: Color(0xFFB5D4D0))),
            Expanded(child: WebViewWidget(controller: ctl)),
            ValueListenableBuilder<String>(
              valueListenable: dbg,
              builder: (context, v, child) => SizedBox(
                height: 70,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Text(v, style: const TextStyle(color: Color(0xFF6F9A93), fontSize: 10)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _create() async {
    if (_busy) return;
    final form = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _CreateForm(
        email: FirebaseAuth.instance.currentUser?.email ?? '',
        name: FirebaseAuth.instance.currentUser?.displayName ?? '',
      ),
    );
    if (form == null || !mounted) return;
    final pin = await askTxPin(context, title: 'Enter PIN to create your card');
    if (pin == null) return;
    setState(() => _busy = true);
    final r = await _api({
      'action': 'create_card',
      'pin': pin,
      'first_name': form['first'],
      'last_name': form['last'],
      'dob': form['dob'],
      'email': form['email'],
      'phone': form['phone'],
      'bvn': form['bvn'],
      'address': {
        'line1': form['line1'],
        'city': form['city'],
        'state': form['state'],
        'postal_code': form['postal'],
      },
    });
    if (r != null) _msg('Your card is ready');
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF063A31), Color(0xFF03110F)],
            stops: [0, .4],
          ),
        ),
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: _load,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _header(),
                  const SizedBox(height: 16),
                  _cardView(),
                  const SizedBox(height: 18),
                  if (_loading)
                    const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator(color: _green)))
                  else if (_card == null)
                    _createButton()
                  else ...[
                    _actions(),
                    const SizedBox(height: 22),
                    _history(),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        GestureDetector(
          onTap: () => ShellNav.index.value = 0,
          child: const Icon(Icons.arrow_back, color: Colors.white, size: 28),
        ),
        const SizedBox(width: 16),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Cards', style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
              Text('Spend online with your naira card', style: TextStyle(color: Color(0xFFB5D4D0), fontSize: 14)),
            ],
          ),
        ),
        if (_busy) const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: _green)),
      ],
    );
  }

  Widget _chip() {
    return Container(
      width: 44,
      height: 33,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(7),
        gradient: const LinearGradient(
            begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF5D98B), Color(0xFFC9972B)]),
      ),
      child: Stack(
        children: [
          Positioned(left: 0, right: 0, top: 15, child: Container(height: 1.3, color: const Color(0x66000000))),
          Positioned(top: 0, bottom: 0, left: 15, child: Container(width: 1.3, color: const Color(0x66000000))),
          Positioned(top: 0, bottom: 0, right: 15, child: Container(width: 1.3, color: const Color(0x66000000))),
        ],
      ),
    );
  }

  Widget _cardView() {
    final c = _card;
    final frozen = c?['status'] == 'frozen';
    final colors = frozen
        ? const [Color(0xFF26302F), Color(0xFF495B58), Color(0xFF172120)]
        : const [Color(0xFF052E26), Color(0xFF0B7A5A), Color(0xFF12C48B)];
    final last4 = (c?['last4'] ?? '').toString();
    final name = (FirebaseAuth.instance.currentUser?.displayName ?? '').toUpperCase();
    Widget ring(double size, double alpha) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: alpha), width: 1.5),
          ),
        );
    return AspectRatio(
      aspectRatio: 1.586,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
          boxShadow: [BoxShadow(color: colors[2].withValues(alpha: 0.35), blurRadius: 26, offset: const Offset(0, 12))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
            children: [
              Positioned(right: -60, top: -70, child: ring(230, 0.10)),
              Positioned(right: -20, top: -30, child: ring(150, 0.10)),
              Positioned(left: -70, bottom: -90, child: ring(220, 0.07)),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('Mamash Pay',
                            style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: 0.3)),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.28), borderRadius: BorderRadius.circular(10)),
                          child: Text(frozen ? 'FROZEN' : 'VIRTUAL \u2022 NGN',
                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        _chip(),
                        const SizedBox(width: 10),
                        Icon(Icons.contactless, color: Colors.white.withValues(alpha: 0.85), size: 26),
                      ],
                    ),
                    const Spacer(),
                    if (c != null)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(_money(c['balance']),
                              style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                          const SizedBox(width: 8),
                          const Padding(
                            padding: EdgeInsets.only(bottom: 4),
                            child: Text('balance', style: TextStyle(color: Colors.white70, fontSize: 12)),
                          ),
                        ],
                      ),
                    const SizedBox(height: 8),
                    Text(
                        '\u2022\u2022\u2022\u2022   \u2022\u2022\u2022\u2022   \u2022\u2022\u2022\u2022   ${last4.isEmpty ? '\u2022\u2022\u2022\u2022' : last4}',
                        style: const TextStyle(color: Colors.white, fontSize: 18, letterSpacing: 1.5, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('CARD HOLDER', style: TextStyle(color: Colors.white60, fontSize: 9, letterSpacing: 1)),
                              Text(name.isEmpty ? 'YOUR NAME' : name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text('EXPIRES', style: TextStyle(color: Colors.white60, fontSize: 9, letterSpacing: 1)),
                            Text((c?['expiry'] ?? '\u2022\u2022/\u2022\u2022').toString(),
                                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _createButton() {
    return Column(
      children: [
        const Text('Get a virtual naira card to pay online. Add money from your wallet whenever you need it.',
            textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFB5D4D0), fontSize: 14)),
        const SizedBox(height: 14),
        GestureDetector(
          onTap: _busy ? null : _create,
          child: Container(
            height: 56,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(colors: [Color(0xFF1FE5A0), Color(0xFF14C9A8)]),
            ),
            child: const Center(
              child: Text('Create my card',
                  style: TextStyle(color: Color(0xFF04201A), fontSize: 17, fontWeight: FontWeight.w800)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _actions() {
    final frozen = _card?['status'] == 'frozen';
    Widget item(IconData icon, String label, VoidCallback onTap) {
      return Expanded(
        child: GestureDetector(
          onTap: _busy ? null : onTap,
          child: Column(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(shape: BoxShape.circle, color: _panel, border: Border.all(color: _green.withValues(alpha: 0.6))),
                child: Icon(icon, color: _green, size: 26),
              ),
              const SizedBox(height: 8),
              Text(label, style: const TextStyle(color: Colors.white, fontSize: 12.5)),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        item(Icons.add, 'Add money', () => _move(true)),
        item(Icons.call_made, 'To wallet', () => _move(false)),
        item(Icons.ac_unit, frozen ? 'Unfreeze' : 'Freeze', _toggleFreeze),
        item(Icons.visibility_outlined, 'Details', _showDetails),
      ],
    );
  }

  Widget _history() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: _line)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Card activity', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (_txs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Text('No card activity yet', style: TextStyle(color: Color(0xFFB5D4D0))),
            ),
          for (final t in _txs) _txRow(t),
        ],
      ),
    );
  }

  Widget _txRow(Map<String, dynamic> t) {
    final kind = (t['kind'] ?? '').toString();
    final plus = kind == 'fund' || kind == 'refund';
    final title = {
      'fund': 'Added from wallet',
      'withdraw': 'Moved to wallet',
      'refund': 'Refund',
    }[kind] ?? ((t['merchant'] ?? '').toString().isEmpty ? 'Card payment' : t['merchant'].toString());
    final when = DateTime.tryParse('${t['created_at']}')?.toLocal();
    final sub = when == null
        ? ''
        : '${when.day.toString().padLeft(2, '0')}/${when.month.toString().padLeft(2, '0')}/${when.year}  '
            '${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Icon(plus ? Icons.south_west : Icons.north_east, color: plus ? _green : const Color(0xFFFF9A8A), size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                Text(sub, style: const TextStyle(color: Color(0xFFB5D4D0), fontSize: 12)),
              ],
            ),
          ),
          Text('${plus ? '+' : '-'}${_money(t['amount'])}',
              style: TextStyle(color: plus ? _green : Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _CreateForm extends StatefulWidget {
  final String email;
  final String name;
  const _CreateForm({required this.email, required this.name});

  @override
  State<_CreateForm> createState() => _CreateFormState();
}

class _CreateFormState extends State<_CreateForm> {
  final _f = <String, TextEditingController>{};
  String? _err;
  String? _state;
  String? _city;
  bool _otherCity = false;

  TextEditingController _c(String k, [String init = '']) =>
      _f.putIfAbsent(k, () => TextEditingController(text: init));

  @override
  void initState() {
    super.initState();
    final parts = widget.name.trim().split(RegExp(r'\s+'));
    _c('first', parts.isNotEmpty ? parts.first : '');
    _c('last', parts.length > 1 ? parts.last : '');
    _c('email', widget.email);
  }

  @override
  void dispose() {
    for (final c in _f.values) {
      c.dispose();
    }
    super.dispose();
  }

  InputDecoration _deco(String label, {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: const TextStyle(color: Color(0xFFB5D4D0)),
      hintStyle: const TextStyle(color: Colors.white30),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF15463E))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1FE5A0))),
    );
  }

  Widget _field(String k, String label, {TextInputType? type, String? hint}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: _c(k),
        keyboardType: type,
        style: const TextStyle(color: Colors.white),
        decoration: _deco(label, hint: hint),
      ),
    );
  }

  Widget _drop(String label, String? value, List<String> items, ValueChanged<String?> onChanged, {Key? key}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DropdownButtonFormField<String>(
        key: key,
        initialValue: value,
        isExpanded: true,
        menuMaxHeight: 320,
        dropdownColor: const Color(0xFF0B2B26),
        style: const TextStyle(color: Colors.white, fontSize: 16),
        iconEnabledColor: const Color(0xFF1FE5A0),
        decoration: _deco(label),
        items: [for (final i in items) DropdownMenuItem(value: i, child: Text(i))],
        onChanged: onChanged,
      ),
    );
  }

  Widget _dobField() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: _c('dob'),
        readOnly: true,
        style: const TextStyle(color: Colors.white),
        decoration: _deco('Date of birth', hint: 'Tap to choose').copyWith(
          suffixIcon: const Icon(Icons.calendar_today, color: Color(0xFF1FE5A0), size: 20),
        ),
        onTap: _pickDob,
      ),
    );
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final cur = DateTime.tryParse(_c('dob').text);
    final d = await showDatePicker(
      context: context,
      initialDate: cur ?? DateTime(now.year - 25, now.month, now.day),
      firstDate: DateTime(1920),
      lastDate: DateTime(now.year - 18, now.month, now.day),
    );
    if (d == null || !mounted) return;
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    setState(() => _c('dob').text = '${d.year}-$mm-$dd');
  }

  void _submit() {
    String v(String k) => _c(k).text.trim();
    if (v('first').length < 2 || v('last').length < 2) return setState(() => _err = 'Enter your first and last name');
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v('dob'))) return setState(() => _err = 'Choose your date of birth');
    if (!v('email').contains('@')) return setState(() => _err = 'Enter a valid email');
    if (v('phone').replaceAll(RegExp(r'\D'), '').length < 7) return setState(() => _err = 'Enter a valid phone number');
    for (final k in ['line1', 'city', 'state', 'postal']) {
      if (v(k).isEmpty) return setState(() => _err = 'Fill in your full address');
    }
    final bvn = v('bvn');
    if (bvn.isNotEmpty && bvn.replaceAll(RegExp(r'\D'), '').length != 11) {
      return setState(() => _err = 'BVN must be 11 digits');
    }
    Navigator.pop(context, {for (final e in _f.entries) e.key: e.value.text.trim()});
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.of(context).viewInsets.bottom + 18),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Create your card', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Use your real details, as they appear on your ID.', style: TextStyle(color: Color(0xFFB5D4D0))),
            const SizedBox(height: 14),
            _field('first', 'First name'),
            _field('last', 'Last name'),
            _dobField(),
            _field('email', 'Email', type: TextInputType.emailAddress),
            _field('phone', 'Phone number', hint: '+2348012345678', type: TextInputType.phone),
            _field('line1', 'Street address'),
            _drop('Country', 'Nigeria', const ['Nigeria'], (_) {}),
            _drop('State', _state, kNgPlaces.keys.toList(), (s) {
              setState(() {
                _state = s;
                _city = null;
                _otherCity = false;
                _c('state').text = s ?? '';
                _c('city').text = '';
              });
            }),
            _drop('City', _otherCity ? 'Other (type it)' : _city, [...(kNgPlaces[_state] ?? const <String>[]), 'Other (type it)'], (c) {
              setState(() {
                _otherCity = c == 'Other (type it)';
                _city = _otherCity ? null : c;
                _c('city').text = _otherCity ? '' : (c ?? '');
              });
            }, key: ValueKey('city-${_state ?? ''}')),
            if (_otherCity) _field('city', 'Type your city'),
            _field('postal', 'Postal code', type: TextInputType.number),
            _field('bvn', 'BVN (optional)', type: TextInputType.number),
            if (_err != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_err!, style: const TextStyle(color: Color(0xFFFF9A8A)))),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1FE5A0), foregroundColor: const Color(0xFF04201A)),
                onPressed: _submit,
                child: const Text('Continue', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
