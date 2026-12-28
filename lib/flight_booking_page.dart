import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase, PostgrestException;
import 'flight_web_page.dart';
import 'country_config.dart';
import 'mamash_db.dart';
import 'receipt_page.dart';
import 'tx_pin.dart';

const _bg = Color(0xFF050A0D);
const _panel = Color(0xFF0A1A1F);
const _green = Color(0xFF16C784);
const _muted = Color(0xFF8FA3C8);

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _pretty(String ymd) {
  final p = ymd.split('-');
  if (p.length != 3) return ymd;
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final mi = int.tryParse(p[1]) ?? 1;
  return '${int.tryParse(p[2]) ?? p[2]} ${m[mi - 1]} ${p[0]}';
}

class FlightRequestPage extends StatefulWidget {
  final int tripType;
  final String from;
  final String to;
  final DateTime depart;
  final DateTime? ret;
  final int adults;
  final int children;
  final String cabin;
  final Map<String, dynamic> offer;
  const FlightRequestPage({
    super.key,
    required this.offer,
    required this.tripType,
    required this.from,
    required this.to,
    required this.depart,
    required this.ret,
    required this.adults,
    required this.children,
    required this.cabin,
  });

  @override
  State<FlightRequestPage> createState() => _FlightRequestPageState();
}

class _FlightRequestPageState extends State<FlightRequestPage> {
  late final List<TextEditingController> _names;
  final _phone = TextEditingController();
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _names = List.generate(widget.adults + widget.children, (_) => TextEditingController());
    _prefill();
  }

  @override
  void dispose() {
    for (final c in _names) {
      c.dispose();
    }
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _prefill() async {
    try {
      final m = await MamashDb.getUser();
      final name = (m['fullName'] ?? '').toString();
      final ph = (m['phoneNumber'] ?? '').toString();
      if (!mounted) return;
      setState(() {
        if (_names.isNotEmpty && _names[0].text.isEmpty) _names[0].text = name;
        if (_phone.text.isEmpty) _phone.text = ph;
      });
    } catch (_) {}
  }

  void _msg(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  String _money(num v) {
    final fixed = v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2);
    final parts = fixed.split('.');
    final s = parts[0];
    final b = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return parts.length > 1 ? '$b.${parts[1]}' : b.toString();
  }

  Future<void> _submit() async {
    final names = _names.map((c) => c.text.trim()).toList();
    for (final n in names) {
      if (n.length < 3) return _msg('Enter every traveller\'s full name as on the passport');
    }
    final digits = _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 7) return _msg('Enter a valid phone number');

    final pin = await askTxPin(context);
    if (pin == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final res = await Supabase.instance.client.rpc('pay_flight', params: {
        'p_pin': pin,
        'p_from': widget.offer['from'],
        'p_to': widget.offer['to'],
        'p_date': _ymd(widget.depart),
        'p_return': widget.ret == null ? null : _ymd(widget.ret!),
        'p_n': widget.offer['n'],
        'p_cabin': widget.cabin,
        'p_adults': widget.adults,
        'p_children': widget.children,
        'p_trip': widget.tripType,
        'p_passengers': names,
        'p_phone': _phone.text.trim(),
        'p_note': _note.text.trim(),
      });
      if (!mounted) return;
      if (res is! Map || res['ok'] != true) {
        _msg((res is Map ? res['error'] : null)?.toString() ?? 'Booking failed');
        return;
      }
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => PaymentReceiptPage(data: Map<String, dynamic>.from(res))),
      );
      if (mounted) {
        Navigator.pop(context);
        Navigator.pop(context);
      }
    } on PostgrestException catch (e) {
      if (mounted) _msg(e.message);
    } catch (_) {
      if (mounted) _msg('Could not book. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: _muted),
        filled: true,
        fillColor: _panel,
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF1B2A44))),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _green)),
      );

  @override
  Widget build(BuildContext context) {
    final trip = widget.tripType == 1 ? 'Round trip' : 'One-way';
    final pax = '${widget.adults} adult${widget.adults > 1 ? 's' : ''}'
        '${widget.children > 0 ? ', ${widget.children} child${widget.children > 1 ? 'ren' : ''}' : ''}';
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Confirm booking',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFF1B2A44)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${widget.from}  →  ${widget.to}',
                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text('$trip • ${widget.cabin} • $pax', style: const TextStyle(color: _muted)),
                const SizedBox(height: 4),
                Text('${widget.offer['airline']}  •  ${widget.offer['dep']} → ${widget.offer['arr']}',
                    style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 4),
                Text(
                  'Depart ${_pretty(_ymd(widget.depart))}'
                  '${widget.ret != null ? '   Return ${_pretty(_ymd(widget.ret!))}' : ''}',
                  style: const TextStyle(color: _muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text('Travellers',
              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text('Type each name exactly as it appears on the passport or ID.',
              style: TextStyle(color: _muted, fontSize: 12.5)),
          const SizedBox(height: 10),
          for (var i = 0; i < _names.length; i++) ...[
            TextField(
              controller: _names[i],
              textCapitalization: TextCapitalization.words,
              style: const TextStyle(color: Colors.white),
              decoration: _dec(i < widget.adults
                  ? 'Adult ${i + 1} full name'
                  : 'Child ${i - widget.adults + 1} full name'),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 4),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            style: const TextStyle(color: Colors.white),
            decoration: _dec('Contact phone number'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _note,
            maxLines: 2,
            style: const TextStyle(color: Colors.white),
            decoration: _dec('Note (optional)'),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 54,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _green,
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.black))
                  : Text('Pay ${_sym(widget.offer['currency'])}${_money((widget.offer['total'] as num?) ?? 0)}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(height: 10),
          const Text('The fare is taken from your wallet when you tap Pay.',
              textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 12.5)),
        ],
      ),
    );
  }
}

String _sym(dynamic code) {
  final c = '${code ?? ''}'.toUpperCase();
  for (final k in CountryConfig.all) {
    if (k.currencyCode == c) return k.symbol;
  }
  return c == 'EUR' ? '\u20ac' : '$c ';
}

String _fmtMoney(num v) {
  final fixed = v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2);
  final parts = fixed.split('.');
  final s = parts[0];
  final b = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return parts.length > 1 ? '$b.${parts[1]}' : b.toString();
}

String _duration(int mins) => '${mins ~/ 60}h ${(mins % 60).toString().padLeft(2, '0')}m';

class FlightResultsPage extends StatefulWidget {
  final int tripType;
  final String from;
  final String to;
  final DateTime depart;
  final DateTime? ret;
  final int adults;
  final int children;
  final String cabin;
  const FlightResultsPage({
    super.key,
    required this.tripType,
    required this.from,
    required this.to,
    required this.depart,
    required this.ret,
    required this.adults,
    required this.children,
    required this.cabin,
  });

  @override
  State<FlightResultsPage> createState() => _FlightResultsPageState();
}

class _FlightResultsPageState extends State<FlightResultsPage> {
  late final Future<List<Map<String, dynamic>>> _future = _load();

  String _code(String s) => RegExp(r'\(([A-Z]{3})\)').firstMatch(s)?.group(1) ?? s;

  Future<List<Map<String, dynamic>>> _load() async {
    final r = await Supabase.instance.client.functions.invoke('flight-search', body: {
      'from': _code(widget.from),
      'to': _code(widget.to),
      'date': _ymd(widget.depart),
      'return': widget.ret == null ? null : _ymd(widget.ret!),
      'cabin': widget.cabin,
      'adults': widget.adults,
      'children': widget.children,
      'trip': widget.tripType,
    });
    final d = r.data;
    if (d is! Map || d['ok'] != true) {
      throw (d is Map ? d['error'] : null)?.toString() ?? 'Could not search flights. Please try again.';
    }
    return [for (final e in (d['offers'] as List)) Map<String, dynamic>.from(e as Map)];
  }

  Future<void> _openBooking(Map<String, dynamic> o) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator(color: _green)),
    );
    var links = <Map<String, dynamic>>[];
    String? err;
    try {
      final r = await Supabase.instance.client.functions
          .invoke('flight-link', body: {'ignav_id': o['ignav_id']});
      final d = r.data;
      if (d is Map && d['ok'] == true) {
        links = [for (final e in (d['links'] as List)) Map<String, dynamic>.from(e as Map)];
      } else {
        err = (d is Map ? d['error'] : null)?.toString();
      }
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pop();
    if (links.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err ?? 'Could not get the booking link. Please try again.')));
      return;
    }
    await showModalBottomSheet(
      context: context,
      backgroundColor: _panel,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
          children: [
            const Text("Book on the airline's website",
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('You complete the booking inside Mamash. Payment is made on the seller\'s secure page, not from your wallet.',
                style: TextStyle(color: _muted, fontSize: 13)),
            const SizedBox(height: 10),
            for (final l in links)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.open_in_new, color: _green),
                title: Text('${l['provider']}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                subtitle: Text(
                    '${l['label']}${'${l['fare'] ?? ''}'.isEmpty ? '' : ' - ${l['fare']}'}',
                    style: const TextStyle(color: _muted)),
                trailing: l['amount'] == null
                    ? null
                    : Text('${_sym(l['currency'])}${_fmtMoney(l['amount'] as num)}',
                        style: const TextStyle(color: _green, fontWeight: FontWeight.w800)),
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => FlightWebPage(url: '${l['url']}', title: '${l['provider']}'),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Available flights',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${widget.from}  →  ${widget.to}\n${_pretty(_ymd(widget.depart))}'
                '${widget.ret != null ? '  •  Return ${_pretty(_ymd(widget.ret!))}' : ''}  •  ${widget.cabin}',
                style: const TextStyle(color: _muted, height: 1.4),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator(color: _green));
                }
                if (snap.hasError) {
                  final e = snap.error;
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(e is String ? e : 'Could not search flights. Please try again.',
                          textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
                    ),
                  );
                }
                final list = snap.data ?? [];
                if (list.isEmpty) {
                  return const Center(
                      child: Text('No flights found for this route', style: TextStyle(color: _muted)));
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, i) => _card(list[i]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(Map<String, dynamic> o) {
    return GestureDetector(
      onTap: () => _openBooking(o),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF1B2A44)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.flight, color: _green, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('${o['airline']}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                ),
                Text('${_sym(o['currency'])}${_fmtMoney((o['total'] as num?) ?? 0)}',
                    style: const TextStyle(color: _green, fontWeight: FontWeight.w800, fontSize: 18)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${o['dep']}',
                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    Text('${o['from']}', style: const TextStyle(color: _muted)),
                  ],
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(_duration((o['mins'] as num?)?.toInt() ?? 0),
                          style: const TextStyle(color: _muted, fontSize: 12)),
                      const Divider(color: Colors.white24, indent: 10, endIndent: 10),
                      Text(((o['stops'] as num?) ?? 0) == 0 ? 'Direct' : '${o['stops']} stop${((o['stops'] as num?) ?? 0) > 1 ? 's' : ''}',
                          style: const TextStyle(color: _muted, fontSize: 12)),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('${o['arr']}',
                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    Text('${o['to']}', style: const TextStyle(color: _muted)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(widget.tripType == 1 ? 'Round-trip total for all travellers. Tap to book.' : 'Total for all travellers. Tap to book.',
                style: const TextStyle(color: _muted, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class MyFlightsPage extends StatelessWidget {
  const MyFlightsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = MamashDb.uid;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('My Flights',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ),
      body: uid == null
          ? const Center(child: Text('Please log in', style: TextStyle(color: Colors.white70)))
          : StreamBuilder<List<Map<String, dynamic>>>(
              stream: Supabase.instance.client
                  .from('flight_bookings')
                  .stream(primaryKey: ['id'])
                  .eq('user_id', uid)
                  .order('created_at', ascending: false),
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(
                      child: Text('Could not load: ${snap.error}',
                          style: const TextStyle(color: Colors.white70)));
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator(color: _green));
                }
                final docs = snap.data!;
                if (docs.isEmpty) {
                  return const Center(child: Text('No flights booked yet', style: TextStyle(color: _muted)));
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: docs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, i) {
                    final d = docs[i];
                    final ret = (d['return_date'] ?? '').toString();
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _panel,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFF1B2A44)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text((d['reference'] ?? '').toString(),
                                    style: const TextStyle(
                                        color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _green.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text('${d['status'] ?? 'confirmed'}'.toUpperCase(),
                                    style: const TextStyle(color: _green, fontSize: 11.5, fontWeight: FontWeight.w800)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text('${d['from_city']} (${d['from_code']})  →  ${d['to_city']} (${d['to_code']})',
                              style: const TextStyle(color: Colors.white, fontSize: 15)),
                          const SizedBox(height: 4),
                          Text(
                            '${d['trip_type']} • ${d['cabin']} • ${_pretty((d['depart_date'] ?? '').toString())}'
                            '${ret.isNotEmpty ? ' → ${_pretty(ret)}' : ''}',
                            style: const TextStyle(color: _muted, fontSize: 13),
                          ),
                          const SizedBox(height: 4),
                          Text('${d['airline']}  •  ${d['dep_time']} → ${d['arr_time']}  •  ${_sym(d['currency'])}${_fmtMoney((d['amount'] as num?) ?? 0)}',
                              style: const TextStyle(color: _muted, fontSize: 13)),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
