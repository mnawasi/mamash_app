import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../country_config.dart';

const _bg = Color(0xFF03110F);
const _panel = Color(0xFF08201D);
const _green = Color(0xFF1FE5A0);
const _line = Color(0xFF15463E);
const _muted = Color(0xFFB5D4D0);

class _Brand {
  final String id;
  final String name;
  final Color color;
  final double sellPct;
  final double buyPct;
  const _Brand(this.id, this.name, this.color, this.sellPct, this.buyPct);
}

// PLACEHOLDER percentages. Real ones are read from Firestore: giftcardRates/{id}
// fields sellPct, buyPct, and optional fx<CODE> (local currency per 1 USD).
const List<_Brand> _brands = [
  _Brand('amazon', 'Amazon', Color(0xFFFF9900), 78, 105),
  _Brand('apple', 'Apple / iTunes', Color(0xFFB0B7C3), 75, 105),
  _Brand('googleplay', 'Google Play', Color(0xFF34A853), 72, 105),
  _Brand('steam', 'Steam', Color(0xFF3B82C4), 74, 105),
  _Brand('netflix', 'Netflix', Color(0xFFE50914), 68, 106),
  _Brand('spotify', 'Spotify', Color(0xFF1DB954), 68, 106),
  _Brand('xbox', 'Xbox', Color(0xFF107C10), 70, 105),
  _Brand('playstation', 'PlayStation', Color(0xFF2F6FDB), 72, 105),
  _Brand('walmart', 'Walmart', Color(0xFF0071CE), 70, 105),
  _Brand('ebay', 'eBay', Color(0xFFE53238), 68, 106),
  _Brand('nike', 'Nike', Color(0xFFFF6B35), 65, 106),
  _Brand('sephora', 'Sephora', Color(0xFFCC66FF), 65, 106),
];

const Map<String, double> _cardUsd = {'USD': 1.0, 'GBP': 1.27, 'CAD': 0.73};
const Map<String, String> _cardSym = {'USD': '\$', 'GBP': '\u00a3', 'CAD': 'C\$'};
const Map<String, String> _cardFlag = {
  'USD': '\u{1F1FA}\u{1F1F8}',
  'GBP': '\u{1F1EC}\u{1F1E7}',
  'CAD': '\u{1F1E8}\u{1F1E6}',
};

String _num(num v) {
  if (v >= 100) return CountryConfig.groupInt(v.round());
  if (v == v.roundToDouble()) return v.round().toString();
  return v.toStringAsFixed(2);
}

String _local(num v) => '${CountryConfig.current.symbol}${_num(v)}';

class _Quote {
  final double localPerUsd;
  final double sellPct;
  final double buyPct;
  const _Quote(this.localPerUsd, this.sellPct, this.buyPct);

  double _usd(String cardCur, num face) => face * (_cardUsd[cardCur] ?? 1);
  double sell(String cardCur, num face) => _usd(cardCur, face) * localPerUsd * sellPct / 100;
  double buy(String cardCur, num face) => _usd(cardCur, face) * localPerUsd * buyPct / 100;
  double sellRate(String cardCur) => sell(cardCur, 1);
  double buyRate(String cardCur) => buy(cardCur, 1);
}

Future<_Quote> _loadQuote(_Brand b) async {
  final c = CountryConfig.current;
  var fx = c.name == 'Nigeria' ? 1 / 0.00069 : c.perNgn / 0.00069;
  if (c.currencyCode == 'USD') fx = 1;
  var sell = b.sellPct;
  var buy = b.buyPct;
  try {
    final d = await FirebaseFirestore.instance.collection('giftcardRates').doc(b.id).get();
    final m = d.data();
    if (m != null) {
      final s = m['sellPct'];
      final bu = m['buyPct'];
      final f = m['fx${c.currencyCode}'];
      if (s is num && s > 0) sell = s.toDouble();
      if (bu is num && bu > 0) buy = bu.toDouble();
      if (f is num && f > 0) fx = f.toDouble();
    }
  } catch (_) {}
  return _Quote(fx, sell, buy);
}

Color _statusColor(String s) {
  switch (s) {
    case 'completed':
      return _green;
    case 'rejected':
      return const Color(0xFFFF5A67);
    default:
      return const Color(0xFFFFB23E);
  }
}

String _when(dynamic ts) {
  if (ts is! Timestamp) return 'Just now';
  final d = ts.toDate().toLocal();
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.day} ${m[d.month - 1]} ${d.year}, ${two(d.hour)}:${two(d.minute)}';
}

InputDecoration _dec(String label, {String? hint}) => InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF6B8F88)),
      labelStyle: const TextStyle(color: _muted),
      filled: true,
      fillColor: _panel,
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _green)),
    );

// Card colors for each brand (colors only, no logos).
const Map<String, List<Color>> _themes = {
  'amazon': [Color(0xFF131A22), Color(0xFF37475A)],
  'apple': [Color(0xFF3A3A3C), Color(0xFF000000)],
  'googleplay': [Color(0xFF00A86B), Color(0xFF2979FF)],
  'steam': [Color(0xFF171A21), Color(0xFF2A475E)],
  'netflix': [Color(0xFF0B0B0B), Color(0xFFB20710)],
  'spotify': [Color(0xFF0E0E0E), Color(0xFF1DB954)],
  'xbox': [Color(0xFF0E7A0D), Color(0xFF084D08)],
  'playstation': [Color(0xFF003791), Color(0xFF0070D1)],
  'walmart': [Color(0xFF0071CE), Color(0xFF004C91)],
  'ebay': [Color(0xFFE53238), Color(0xFF0064D2)],
  'nike': [Color(0xFF111111), Color(0xFFFA5400)],
  'sephora': [Color(0xFF000000), Color(0xFF555555)],
};

Widget _brandCard(_Brand b, {double? w, double? h}) {
  final t = _themes[b.id] ?? [b.color, b.color];
  return Container(
    width: w,
    height: h,
    padding: const EdgeInsets.all(10),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: t),
      border: Border.all(color: Colors.white24),
      boxShadow: [BoxShadow(color: t.last.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 4))],
    ),
    child: Stack(
      children: [
        Positioned(
          right: -26,
          top: -26,
          child: Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.09)),
          ),
        ),
        Align(
          alignment: Alignment.center,
          child: Text(b.name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
        ),
        const Align(
          alignment: Alignment.bottomLeft,
          child: Text('GIFT CARD', style: TextStyle(color: Colors.white70, fontSize: 8.5, letterSpacing: 1.6)),
        ),
      ],
    ),
  );
}

Widget _button(String? label, VoidCallback? onTap) => GestureDetector(
      onTap: onTap,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(colors: [Color(0xFF1FE5A0), Color(0xFF14C9A8)]),
        ),
        child: Center(
          child: label == null
              ? const SizedBox(
                  width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFF04201A)))
              : Text(label, style: const TextStyle(color: Color(0xFF04201A), fontSize: 17, fontWeight: FontWeight.w800)),
        ),
      ),
    );

class BrandGiftCardsPage extends StatefulWidget {
  const BrandGiftCardsPage({super.key});

  @override
  State<BrandGiftCardsPage> createState() => _BrandGiftCardsPageState();
}

class _BrandGiftCardsPageState extends State<BrandGiftCardsPage> {
  bool _sell = false;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final c = CountryConfig.current;
    final list = _brands.where((b) => b.name.toLowerCase().contains(_q.toLowerCase())).toList();
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Buy & sell gift cards',
            style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'My orders',
            icon: const Icon(Icons.receipt_long, color: _green),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BrandOrdersPage())),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(26), border: Border.all(color: _line)),
            child: Row(children: [_seg('Buy', !_sell, () => setState(() => _sell = false)), _seg('Sell', _sell, () => setState(() => _sell = true))]),
          ),
          const SizedBox(height: 12),
          Text('Rates are shown in ${c.currencyName} (${c.currencyCode}) ${c.flag}',
              style: const TextStyle(color: _muted, fontSize: 13)),
          const SizedBox(height: 10),
          TextField(
            style: const TextStyle(color: Colors.white),
            decoration: _dec('Search brand').copyWith(prefixIcon: const Icon(Icons.search, color: _muted)),
            onChanged: (v) => setState(() => _q = v),
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.45,
            children: list.map((b) {
              return GestureDetector(
                onTap: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => BrandTradePage(brandId: b.id, sell: _sell))),
                child: _brandCard(b),
              );
            }).toList(),
          ),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 30),
              child: Center(child: Text('No brand found', style: TextStyle(color: _muted))),
            ),
        ],
      ),
    );
  }

  Widget _seg(String label, bool sel, VoidCallback onTap) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 44,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: sel ? const LinearGradient(colors: [Color(0xFF0E6B4E), Color(0xFF0A4A3A)]) : null,
              border: sel ? Border.all(color: _green.withValues(alpha: 0.7)) : null,
            ),
            child: Center(
              child: Text(label,
                  style: TextStyle(
                      color: sel ? Colors.white : Colors.white70, fontSize: 15, fontWeight: sel ? FontWeight.w700 : FontWeight.w500)),
            ),
          ),
        ),
      );
}

class BrandTradePage extends StatefulWidget {
  final String brandId;
  final bool sell;
  const BrandTradePage({super.key, required this.brandId, required this.sell});

  @override
  State<BrandTradePage> createState() => _BrandTradePageState();
}

class _BrandTradePageState extends State<BrandTradePage> {
  late final _Brand _b = _brands.firstWhere((x) => x.id == widget.brandId);
  final _custom = TextEditingController();
  final _code = TextEditingController();
  final _note = TextEditingController();
  String _cur = 'USD';
  double? _face;
  _Quote? _quote;
  bool _busy = false;

  static const _faces = [10.0, 25.0, 50.0, 100.0, 200.0];

  @override
  void initState() {
    super.initState();
    _loadQuote(_b).then((q) {
      if (mounted) setState(() => _quote = q);
    });
  }

  @override
  void dispose() {
    _custom.dispose();
    _code.dispose();
    _note.dispose();
    super.dispose();
  }

  void _msg(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  double? get _total {
    final q = _quote;
    final f = _face;
    if (q == null || f == null) return null;
    return widget.sell ? q.sell(_cur, f) : q.buy(_cur, f);
  }

  Future<void> _submit() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return _msg('Please log in again');
    final q = _quote;
    final face = _face;
    final total = _total;
    if (q == null) return _msg('Loading rates, try again');
    if (face == null || face <= 0) return _msg('Choose or enter the card amount');
    if (face > 2000) return _msg('Maximum is 2,000 per order');
    final code = _code.text.trim();
    if (widget.sell && code.length < 6) return _msg('Enter the gift card code');
    if (total == null) return;

    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    final ref = 'GC-${List.generate(6, (_) => chars[r.nextInt(chars.length)]).join()}';
    final c = CountryConfig.current;

    setState(() => _busy = true);
    try {
      await FirebaseFirestore.instance.collection('users').doc(u.uid).collection('giftCardOrders').doc(ref).set({
        'reference': ref,
        'type': widget.sell ? 'sell' : 'buy',
        'brandId': _b.id,
        'brand': _b.name,
        'cardCurrency': _cur,
        'faceValue': face,
        'rate': widget.sell ? q.sellRate(_cur) : q.buyRate(_cur),
        'amount': double.parse(total.toStringAsFixed(2)),
        'currency': c.currencyCode,
        'country': c.name,
        if (widget.sell) 'cardCode': code,
        'note': _note.text.trim(),
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: _panel,
          title: Text(widget.sell ? 'Sell request sent' : 'Order sent', style: const TextStyle(color: Colors.white)),
          content: Text(
            widget.sell
                ? 'Reference $ref\n\nWe will check your ${_b.name} card. When it is approved, ${_local(total)} is added to your wallet.'
                : 'Reference $ref\n\nYour ${_b.name} order is waiting for approval. ${_local(total)} is taken from your wallet and the code appears in My orders.',
            style: const TextStyle(color: Colors.white70, height: 1.5),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK', style: TextStyle(color: _green)))],
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      _msg('Could not send. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sell = widget.sell;
    final q = _quote;
    final c = CountryConfig.current;
    final total = _total;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text('${sell ? 'Sell' : 'Buy'} ${_b.name}',
            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          Row(children: [
            _brandCard(_b, w: 110, h: 70),
            const SizedBox(width: 14),
            Expanded(
              child: Text(sell ? 'Sell your ${_b.name} card' : 'Buy a ${_b.name} card',
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
            ),
          ]),
          const SizedBox(height: 18),
          const Text('Card country', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            children: _cardUsd.keys.map((k) {
              final sel = _cur == k;
              return ChoiceChip(
                label: Text('${_cardFlag[k]} $k', style: TextStyle(color: sel ? const Color(0xFF04201A) : Colors.white)),
                selected: sel,
                selectedColor: _green,
                backgroundColor: _panel,
                onSelected: (_) => setState(() => _cur = k),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          Text('Card amount (${_cardSym[_cur]})', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _faces.map((a) {
              final sel = _face == a && _custom.text.isEmpty;
              return GestureDetector(
                onTap: () => setState(() {
                  _face = a;
                  _custom.clear();
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: sel ? _green.withValues(alpha: 0.15) : _panel,
                    border: Border.all(color: sel ? _green : _line),
                  ),
                  child: Text('${_cardSym[_cur]}${a.round()}',
                      style: TextStyle(color: sel ? _green : Colors.white, fontWeight: FontWeight.w800)),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _custom,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(color: Colors.white),
            decoration: _dec('Or enter another amount'),
            onChanged: (v) => setState(() => _face = double.tryParse(v.trim())),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: _line)),
            child: q == null
                ? const Center(child: Padding(padding: EdgeInsets.all(6), child: CircularProgressIndicator(color: _green)))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Rate ${c.flag}', style: const TextStyle(color: _muted, fontSize: 12.5)),
                      const SizedBox(height: 4),
                      Text('${_cardSym[_cur]}1 = ${_local(sell ? q.sellRate(_cur) : q.buyRate(_cur))}',
                          style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 10),
                      Text(sell ? 'You receive' : 'You pay', style: const TextStyle(color: _muted, fontSize: 12.5)),
                      const SizedBox(height: 4),
                      Text(total == null ? '${c.symbol}0' : _local(total),
                          style: const TextStyle(color: _green, fontSize: 26, fontWeight: FontWeight.w900)),
                    ],
                  ),
          ),
          const SizedBox(height: 16),
          if (sell) ...[
            TextField(
              controller: _code,
              textCapitalization: TextCapitalization.characters,
              style: const TextStyle(color: Colors.white, letterSpacing: 1),
              decoration: _dec('Gift card code'),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _note,
            maxLines: 2,
            style: const TextStyle(color: Colors.white),
            decoration: _dec(sell ? 'Note (optional): receipt number, PIN, etc.' : 'Note (optional)'),
          ),
          const SizedBox(height: 12),
          Text(
            sell
                ? 'Only send real, unused cards. Used or fake codes are rejected and the account can be blocked. The rate is locked when you send. Payment is made after we verify the card.'
                : 'The rate is locked when you send. Your wallet is charged when the order is approved, and the code appears in My orders.',
            style: const TextStyle(color: _muted, fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 18),
          _button(_busy ? null : (sell ? 'Send for approval' : 'Place order'), _busy ? null : _submit),
        ],
      ),
    );
  }
}

class BrandOrdersPage extends StatelessWidget {
  const BrandOrdersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('My gift card orders', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
      ),
      body: uid == null
          ? const Center(child: Text('Please log in.', style: TextStyle(color: Colors.white70)))
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance.collection('users').doc(uid).collection('giftCardOrders').snapshots(),
              builder: (context, snap) {
                if (snap.hasError) {
                  return const Center(child: Text('Could not load orders.', style: TextStyle(color: Colors.white70)));
                }
                if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: _green));
                final docs = snap.data!.docs.toList()
                  ..sort((a, b) {
                    final x = a.data()['createdAt'];
                    final y = b.data()['createdAt'];
                    if (x is Timestamp && y is Timestamp) return y.compareTo(x);
                    return 0;
                  });
                if (docs.isEmpty) {
                  return const Center(child: Text('No orders yet', style: TextStyle(color: _muted, fontSize: 16)));
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: docs.map((d) => _tile(context, d.data())).toList(),
                );
              },
            ),
    );
  }

  Widget _tile(BuildContext context, Map<String, dynamic> m) {
    final sell = m['type'] == 'sell';
    final status = (m['status'] ?? 'pending').toString();
    final cur = (m['currency'] ?? CountryConfig.current.currencyCode).toString();
    final sym = CountryConfig.all.firstWhere((c) => c.currencyCode == cur, orElse: () => CountryConfig.current).symbol;
    final amt = m['amount'] is num ? m['amount'] as num : 0;
    return GestureDetector(
      onTap: () => _detail(context, m, sym),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: _line)),
        child: Row(
          children: [
            Icon(sell ? Icons.call_made : Icons.call_received, color: sell ? const Color(0xFFFFB23E) : _green),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${sell ? 'Sell' : 'Buy'} ${m['brand'] ?? ''}',
                      style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w800)),
                  Text('${m['reference'] ?? ''}  \u2022  ${_when(m['createdAt'])}',
                      style: const TextStyle(color: _muted, fontSize: 12)),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('$sym${_num(amt)}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                Text(status.toUpperCase(),
                    style: TextStyle(color: _statusColor(status), fontSize: 11.5, fontWeight: FontWeight.w800)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _detail(BuildContext context, Map<String, dynamic> m, String sym) {
    final sell = m['type'] == 'sell';
    final status = (m['status'] ?? 'pending').toString();
    final delivered = m['deliveredCode'];
    final face = m['faceValue'] is num ? m['faceValue'] as num : 0;
    final cs = _cardSym[m['cardCurrency']] ?? '';
    Widget row(String a, String b) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(a, style: const TextStyle(color: _muted)),
            Flexible(child: Text(b, textAlign: TextAlign.right, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
          ]),
        );
    showModalBottomSheet(
      context: context,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(status.toUpperCase(),
                  style: TextStyle(color: _statusColor(status), fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 1)),
              const SizedBox(height: 12),
              row('Reference', '${m['reference'] ?? ''}'),
              row('Type', sell ? 'Sell' : 'Buy'),
              row('Brand', '${m['brand'] ?? ''}'),
              row('Card value', '$cs${_num(face)} ${m['cardCurrency'] ?? ''}'),
              row('Rate locked', '$sym${_num(m['rate'] is num ? m['rate'] as num : 0)} per $cs 1'),
              row(sell ? 'You receive' : 'You pay', '$sym${_num(m['amount'] is num ? m['amount'] as num : 0)}'),
              row('Date', _when(m['createdAt'])),
              if (!sell && status == 'completed' && delivered is String && delivered.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                      color: const Color(0xFF051A17),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _green.withValues(alpha: 0.6))),
                  child: SelectableText(delivered,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: 1)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
