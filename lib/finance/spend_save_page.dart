import 'package:flutter/material.dart';
import 'finance_common.dart';
import 'savings_common.dart';

class SpendSavePage extends StatefulWidget {
  const SpendSavePage({super.key});

  @override
  State<SpendSavePage> createState() => _SpendSavePageState();
}

class _SpendSavePageState extends State<SpendSavePage> {
  static const Color _green2 = Color(0xFF22C55E);
  static const _percents = [5, 10, 15, 20, 25, 50];
  final _svc = SavingsService();
  final _wFeed = liveWallets();
  final _sFeed = liveSavings();
  String _code = 'NGN';
  int _active = 0; // the percent that is switched on now (0 = off)
  int _pick = 10; // the percent chosen on screen
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    financeCountry().then((c) {
      if (mounted) setState(() => _code = c.currencyCode);
    });
    loadSpendSavePercent().then((v) {
      if (mounted) {
        setState(() {
          _active = v;
          if (v > 0) _pick = v;
        });
      }
    });
  }

  @override
  void dispose() {
    _wFeed.dispose();
    _sFeed.dispose();
    super.dispose();
  }

  void _msg(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _setPercent(int v) async {
    setState(() => _busy = true);
    try {
      await _svc.setSpendSavePercent(v);
      if (mounted) setState(() => _active = v);
      _msg(v == 0 ? 'Auto-save is off' : 'Done. $v% of every payment will be saved.');
    } on SavingsException catch (e) {
      _msg(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _withdraw(Saving s) async {
    final c = configFor(_code);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: FT.panel,
        title: const Text('Withdraw everything?', style: TextStyle(color: Colors.white)),
        content: Text('${c.symbol}${money(s.balance)} goes back to your ${c.currencyName} wallet.',
            style: const TextStyle(color: Colors.white70, height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Withdraw', style: TextStyle(color: FT.green))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _svc.breakPlan(s.id);
      await Future.wait([_wFeed.refresh(), _sFeed.refresh()]);
      _msg('Money returned to your wallet');
    } on SavingsException catch (e) {
      _msg(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = configFor(_code);
    return FinScaffold(
      title: 'Spend & Save',
      subtitle: 'Save a part of everything you spend',
      accent: _green2,
      children: [
        CurrencyChips(selected: _code, onChanged: (v) => setState(() => _code = v)),
        StreamBuilder<Map<String, double>>(
          stream: _wFeed.stream,
          builder: (context, ws) {
            final wallet = ws.data?[_code] ?? 0;
            return StreamBuilder<List<Saving>>(
              stream: _sFeed.stream,
              builder: (context, ss) {
                final list = (ss.data ?? []).where((s) => s.type == 'spendsave' && s.currency == _code).toList();
                final box = list.isEmpty ? null : list.first;
                final bal = box?.balance ?? 0;
                return Column(
                  children: [
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        gradient: const LinearGradient(colors: [Color(0xFF166534), Color(0xFF14532D), Color(0xFF052E16)]),
                        border: Border.all(color: _green2.withValues(alpha: 0.6)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('In Spend & Save', style: TextStyle(color: Color(0xFFBBF7D0), fontSize: 14)),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text('${c.symbol}${money(bal)}',
                                style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w800)),
                          ),
                          const SizedBox(height: 4),
                          Text('${c.currencyName} wallet: ${c.symbol}${money(wallet)}',
                              style: const TextStyle(color: Color(0xFFBBF7D0), fontSize: 13)),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(_active == 0 ? 'Auto-save is off' : 'Auto-save is on: $_active% of every payment',
                                style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ),
                    FinPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('How much of each payment?',
                              style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          const Text(
                            'Each time you pay or send money, this part of that payment is moved from your wallet into Spend & Save.',
                            style: TextStyle(color: Color(0xFFB5D4D0), fontSize: 13, height: 1.4),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _percents.map((p) {
                              final sel = _pick == p;
                              return GestureDetector(
                                onTap: () => setState(() => _pick = p),
                                child: Container(
                                  width: 72,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    color: sel ? _green2.withValues(alpha: 0.18) : FT.inner,
                                    border: Border.all(color: sel ? _green2 : FT.line, width: sel ? 1.6 : 1),
                                  ),
                                  child: Center(
                                    child: Text('$p%',
                                        style: TextStyle(
                                            color: sel ? _green2 : Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 14),
                          Text('Example: pay ${c.symbol}${money(10000, decimals: 0)} and ${c.symbol}${money(10000 * _pick / 100)} is saved.',
                              style: const TextStyle(color: Color(0xFFD5E8E4), fontSize: 14)),
                        ],
                      ),
                    ),
                    FinButton(
                      label: _active == _pick ? 'Saving $_pick% of every payment' : 'Save $_pick% of every payment',
                      icon: Icons.bolt,
                      busy: _busy,
                      onTap: _busy ? () {} : () => _setPercent(_pick),
                    ),
                    const SizedBox(height: 10),
                    FinButton(
                      label: 'Turn off auto-save',
                      icon: Icons.power_settings_new,
                      outline: true,
                      onTap: (_active > 0 && !_busy) ? () => _setPercent(0) : () => _msg('Auto-save is already off'),
                    ),
                    const SizedBox(height: 10),
                    FinButton(
                      label: 'Withdraw all',
                      icon: Icons.north,
                      outline: true,
                      onTap: (bal > 0 && box != null && !_busy) ? () => _withdraw(box) : () => _msg('Nothing to withdraw yet'),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ],
    );
  }
}
