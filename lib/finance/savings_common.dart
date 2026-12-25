import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../country_config.dart';
import '../mamash_db.dart';
import 'finance_common.dart';

const List<String> kWalletCodes = ['NGN', 'GHS', 'CAD', 'USD', 'GBP'];

double minFor(String code) => code == 'NGN' ? 100 : 1;

CountryConfig configFor(String code) {
  for (final c in CountryConfig.all) {
    if (c.currencyCode == code) return c;
  }
  return CountryConfig.all.first;
}

String dateLabel(DateTime d) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${m[d.month - 1]} ${d.day}, ${d.year}';
}

/// Wallet balances by currency code, e.g. {'NGN': 20000, 'GHS': 1000}.
Stream<Map<String, double>> walletStream() {
  return MamashDb.walletStream().map((w) {
    final out = <String, double>{};
    w.forEach((k, v) {
      if (v is num) out[k.toUpperCase()] = v.toDouble();
    });
    return out;
  });
}

/// A live feed that also re-reads from the server on demand (after money moves),
/// so the screen shows the new balance straight away.
class LiveFeed<T> {
  final Stream<T> _source;
  final Future<T> Function() _fetch;
  late final StreamController<T> _c;
  StreamSubscription<T>? _sub;
  bool _closed = false;

  LiveFeed(this._source, this._fetch) {
    _c = StreamController<T>(
      onListen: () {
        _sub = _source.listen(_add, onError: (_) {});
        refresh();
      },
      onCancel: () => _sub?.cancel(),
    );
  }

  void _add(T v) {
    if (!_closed && !_c.isClosed) _c.add(v);
  }

  Stream<T> get stream => _c.stream;

  Future<void> refresh() async {
    try {
      _add(await _fetch());
    } catch (_) {}
  }

  void dispose() {
    _closed = true;
    _sub?.cancel();
    _c.close();
  }
}

Future<Map<String, double>> fetchWallets() async {
  final w = await MamashDb.getWallet();
  final out = <String, double>{};
  w.forEach((k, v) {
    if (v is num) out[k.toUpperCase()] = v.toDouble();
  });
  return out;
}

Future<List<Saving>> fetchSavings() async {
  final uid = MamashDb.uid;
  if (uid == null) return <Saving>[];
  final rows = await Supabase.instance.client.from('savings').select().eq('user_id', uid);
  return (rows as List).map((r) => Saving.fromRow(Map<String, dynamic>.from(r as Map))).toList();
}

LiveFeed<Map<String, double>> liveWallets() => LiveFeed(walletStream(), fetchWallets);
LiveFeed<List<Saving>> liveSavings() => LiveFeed(savingsStream(), fetchSavings);

class Saving {
  final String id;
  final String type;
  final String currency;
  final String status;
  final double balance;
  final DateTime? lockedUntil;
  final DateTime? createdAt;
  final int? lockDays;
  const Saving({
    required this.id,
    required this.type,
    required this.currency,
    required this.status,
    required this.balance,
    this.lockedUntil,
    this.createdAt,
    this.lockDays,
  });

  factory Saving.fromRow(Map<String, dynamic> m) {
    DateTime? ts(dynamic v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();
    return Saving(
      id: '${m['id']}',
      type: '${m['type'] ?? ''}',
      currency: '${m['currency'] ?? 'NGN'}',
      status: '${m['status'] ?? 'active'}',
      balance: ((m['balance'] as num?) ?? num.tryParse('${m['balance']}') ?? 0).toDouble(),
      lockedUntil: ts(m['locked_until']),
      createdAt: ts(m['created_at']),
      lockDays: (m['lock_days'] as num?)?.toInt(),
    );
  }
}

Stream<List<Saving>> savingsStream() {
  final uid = MamashDb.uid;
  if (uid == null) return Stream.value(<Saving>[]);
  return Supabase.instance.client
      .from('savings')
      .stream(primaryKey: ['id'])
      .eq('user_id', uid)
      .map((rows) => rows.map((r) => Saving.fromRow(Map<String, dynamic>.from(r))).toList());
}

/// The percent of every payment that goes into Spend & Save (0 = off).
Future<int> loadSpendSavePercent() async {
  final uid = MamashDb.uid;
  if (uid == null) return 0;
  try {
    final r = await Supabase.instance.client
        .from('savings_settings')
        .select('percent')
        .eq('user_id', uid)
        .maybeSingle();
    return ((r?['percent'] as num?) ?? 0).toInt();
  } catch (_) {
    return 0;
  }
}

class SavingsException implements Exception {
  final String message;
  SavingsException(this.message);
  @override
  String toString() => message;
}

/// All the money moves happen on the server (Postgres functions). The app only asks.
class SavingsService {
  Future<Map<String, dynamic>> _call(String name, Map<String, dynamic> data) async {
    try {
      final r = await Supabase.instance.client.rpc(name, params: data);
      return r is Map ? Map<String, dynamic>.from(r) : <String, dynamic>{};
    } on PostgrestException catch (e) {
      throw SavingsException(e.message);
    } catch (_) {
      throw SavingsException('Could not reach the server. Check your connection.');
    }
  }

  Future<Map<String, dynamic>> deposit({
    required String type,
    required String currency,
    required double amount,
    String? planId,
    int? lockDays,
  }) =>
      _call('savings_deposit', {
        'p_type': type,
        'p_currency': currency,
        'p_amount': amount,
        'p_plan': planId,
        'p_lock_days': lockDays,
      });

  Future<Map<String, dynamic>> breakPlan(String planId) => _call('savings_break', {'p_plan': planId});

  Future<Map<String, dynamic>> setSpendSavePercent(int percent) =>
      _call('set_spend_save_percent', {'p_percent': percent});
}

class CurrencyChips extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onChanged;
  const CurrencyChips({super.key, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: kWalletCodes.map((code) {
          final c = configFor(code);
          final sel = code == selected;
          return GestureDetector(
            onTap: () => onChanged(code),
            child: Container(
              margin: const EdgeInsets.only(right: 8, bottom: 14),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                color: sel ? FT.green.withValues(alpha: 0.15) : FT.panel,
                border: Border.all(color: sel ? FT.green : FT.line, width: sel ? 1.5 : 1),
              ),
              child: Row(
                children: [
                  Text(c.flag, style: const TextStyle(fontSize: 18)),
                  const SizedBox(width: 6),
                  Text(code,
                      style: TextStyle(color: sel ? FT.green : Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

Future<double?> askAmount(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  required CountryConfig ccy,
  required double walletBalance,
}) {
  return showModalBottomSheet<double>(
    context: context,
    isScrollControlled: true,
    backgroundColor: FT.panel,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _AmountSheet(title: title, confirmLabel: confirmLabel, ccy: ccy, walletBalance: walletBalance),
  );
}

class _AmountSheet extends StatefulWidget {
  final String title;
  final String confirmLabel;
  final CountryConfig ccy;
  final double walletBalance;
  const _AmountSheet({required this.title, required this.confirmLabel, required this.ccy, required this.walletBalance});

  @override
  State<_AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<_AmountSheet> {
  final _ctrl = TextEditingController();
  String _error = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _quick(int pct) {
    final v = (widget.walletBalance * pct).floorToDouble() / 100;
    setState(() => _ctrl.text = v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(2));
  }

  void _ok() {
    final v = double.tryParse(_ctrl.text.trim());
    final min = minFor(widget.ccy.currencyCode);
    if (v == null || v <= 0) return setState(() => _error = 'Enter an amount');
    if (v < min) return setState(() => _error = 'Minimum is ${widget.ccy.symbol}${money(min, decimals: 0)}');
    if (v > widget.walletBalance) return setState(() => _error = 'That is more than your wallet balance');
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('Wallet balance: ${widget.ccy.symbol}${money(widget.walletBalance)}',
                style: const TextStyle(color: Color(0xFFB5D4D0), fontSize: 13.5)),
            const SizedBox(height: 14),
            Row(
              children: [25, 50, 75, 100].map((p) {
                return Expanded(
                  child: GestureDetector(
                    onTap: () => _quick(p),
                    child: Container(
                      height: 40,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: FT.green.withValues(alpha: 0.6)),
                      ),
                      child: Center(
                        child: Text(p == 100 ? 'Max' : '$p%',
                            style: const TextStyle(color: FT.green, fontSize: 13.5, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: FT.inner,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: FT.line),
              ),
              child: Row(
                children: [
                  Text(widget.ccy.symbol, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                      cursorColor: FT.green,
                      style: const TextStyle(color: Colors.white, fontSize: 18),
                      decoration: const InputDecoration(
                        filled: true,
                        fillColor: Colors.transparent,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        hintText: 'Amount',
                        hintStyle: TextStyle(color: Colors.white30),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_error, style: const TextStyle(color: Color(0xFFFF5A67), fontSize: 13.5)),
              ),
            const SizedBox(height: 18),
            FinButton(label: widget.confirmLabel, icon: Icons.check, onTap: _ok),
          ],
        ),
      ),
    );
  }
}
