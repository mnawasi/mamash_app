import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../finance/finance_common.dart';
import '../finance/savings_common.dart' show configFor;
import '../mamash_db.dart';

class SavingChallengePage extends StatefulWidget {
  const SavingChallengePage({super.key});

  @override
  State<SavingChallengePage> createState() => _SavingChallengePageState();
}

class _SavingChallengePageState extends State<SavingChallengePage> {
  static const Color _gold = Color(0xFFFFC83D);
  final _sb = Supabase.instance.client;
  late final Stream<List<Map<String, dynamic>>> _stream;
  final _custom = TextEditingController();
  String _code = 'NGN';
  String _plan = 'daily';
  int _pick = 200;
  bool _busy = false;
  List<Map<String, dynamic>> _board = [];
  int? _myRank;
  int _boardTotal = 0;
  List<Map<String, dynamic>> _log = [];
  String? _logFor;

  List<int> get _presets => _code == 'NGN' ? [100, 200, 500, 1000] : [1, 2, 5, 10];

  @override
  void initState() {
    super.initState();
    final uid = MamashDb.uid;
    _stream = uid == null
        ? Stream.value(const <Map<String, dynamic>>[])
        : _sb.from('challenges').stream(primaryKey: ['id']).eq('user_id', uid);
    financeCountry().then((c) {
      if (!mounted) return;
      setState(() {
        _code = c.currencyCode;
        _pick = _presets[1];
      });
    });
    _loadBoard();
  }

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  void _msg(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _loadBoard() async {
    try {
      final r = await _sb.rpc('challenge_leaderboard');
      if (r is Map && r['ok'] == true && mounted) {
        setState(() {
          _board = [for (final x in (r['top'] as List? ?? [])) Map<String, dynamic>.from(x as Map)];
          _myRank = (r['my_rank'] as num?)?.toInt();
          _boardTotal = (r['total'] as num?)?.toInt() ?? 0;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadLog(String id) async {
    try {
      final r = await _sb
          .from('challenge_log')
          .select()
          .eq('challenge_id', id)
          .order('created_at', ascending: false)
          .limit(7);
      if (mounted) setState(() => _log = List<Map<String, dynamic>>.from(r));
    } catch (_) {}
  }

  Future<void> _run(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job();
    } on PostgrestException catch (e) {
      _msg(e.message);
    } catch (_) {
      _msg('Could not reach the server. Check your connection.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _join() async {
    final typed = double.tryParse(_custom.text.trim());
    final base = typed ?? _pick.toDouble();
    await _run(() async {
      await _sb.rpc('challenge_join', params: {'p_plan': _plan, 'p_base': base, 'p_currency': _code});
      _msg('You are in! Make your first save.');
      _loadBoard();
    });
  }

  Future<void> _save(Map<String, dynamic> c) async {
    final sym = configFor('${c['currency']}').symbol;
    await _run(() async {
      final r = await _sb.rpc('challenge_save', params: {'p_tz': DateTime.now().timeZoneOffset.inMinutes});
      if (r is Map) {
        _msg('Saved $sym${money((r['amount'] as num?) ?? 0)}. Streak: ${r['streak']}');
      }
      _loadLog('${c['id']}');
      _loadBoard();
    });
  }

  Future<void> _end(Map<String, dynamic> c) async {
    final sym = configFor('${c['currency']}').symbol;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: FT.panel,
        title: const Text('End the challenge?', style: TextStyle(color: Colors.white)),
        content: Text(
          'Everything you saved (${sym}${money((c['total'] as num?) ?? 0)}) goes back to your wallet and your streak is lost.',
          style: const TextStyle(color: Colors.white70, height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep going')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('End challenge', style: TextStyle(color: Color(0xFFFF5A67))),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      await _sb.rpc('challenge_end');
      _msg('Challenge ended. Your money is back in your wallet.');
      _log = [];
      _logFor = null;
      _loadBoard();
    });
  }

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  bool _doneThisPeriod(Map<String, dynamic> c) {
    final raw = DateTime.tryParse('${c['last_period'] ?? ''}');
    if (raw == null) return false;
    final last = DateTime(raw.year, raw.month, raw.day);
    final t = _today;
    final start = c['plan'] == 'daily' ? t : DateTime(t.year, t.month, t.day - (t.weekday - 1));
    return !last.isBefore(start);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _stream,
      builder: (context, snap) {
        final rows = (snap.data ?? const <Map<String, dynamic>>[]).where((r) => r['status'] == 'active').toList();
        final c = rows.isEmpty ? null : rows.first;
        if (c != null && _logFor != '${c['id']}') {
          _logFor = '${c['id']}';
          WidgetsBinding.instance.addPostFrameCallback((_) => _loadLog('${c['id']}'));
        }
        return FinScaffold(
          title: 'Savings Challenge',
          subtitle: 'Small steps. Worldwide possibilities.',
          accent: _gold,
          children: c == null ? _joinView() : _activeView(c),
        );
      },
    );
  }

  // ---------------- not joined yet ----------------
  List<Widget> _joinView() {
    final cfg = configFor(_code);
    final typed = double.tryParse(_custom.text.trim());
    final base = typed ?? _pick.toDouble();
    final year = _plan == 'daily' ? base * 365 : base * 1378;
    return [
      _hero('Pick a plan, save a little each time, and climb the leaderboard.'),
      FinPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Choose your plan', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            _planCard('daily', 'Daily saver', 'Save the same amount every day for 365 days.'),
            const SizedBox(height: 10),
            _planCard('weekly', '52-week step-up', 'Week 1 you save 1x, week 2 you save 2x, up to week 52.'),
          ],
        ),
      ),
      FinPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_plan == 'daily' ? 'How much each day?' : 'Your starting amount (week 1)',
                style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _presets.map((p) {
                final sel = _custom.text.trim().isEmpty && _pick == p;
                return GestureDetector(
                  onTap: () => setState(() {
                    _pick = p;
                    _custom.clear();
                  }),
                  child: Container(
                    width: 78,
                    height: 46,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: sel ? _gold.withValues(alpha: 0.18) : FT.inner,
                      border: Border.all(color: sel ? _gold : FT.line, width: sel ? 1.6 : 1),
                    ),
                    child: Center(
                      child: Text('${cfg.symbol}${money(p, decimals: 0)}',
                          style: TextStyle(color: sel ? _gold : Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Container(
              height: 50,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: FT.inner,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: FT.line),
              ),
              child: Row(
                children: [
                  Text(cfg.symbol, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _custom,
                      onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                      cursorColor: _gold,
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                      decoration: const InputDecoration(
                        filled: true,
                        fillColor: Colors.transparent,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        hintText: 'Or type your own amount',
                        hintStyle: TextStyle(color: Colors.white30),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _plan == 'daily'
                  ? 'In a year you would save ${cfg.symbol}${money(year, decimals: 0)}.'
                  : 'After 52 weeks you would save ${cfg.symbol}${money(year, decimals: 0)}.',
              style: const TextStyle(color: Color(0xFFD5E8E4), fontSize: 14),
            ),
          ],
        ),
      ),
      FinButton(label: 'Join the challenge', icon: Icons.emoji_events, busy: _busy, onTap: _join),
      const SizedBox(height: 10),
      const Text(
        'Your saved money is kept in your challenge pot, not in your wallet. You can end the challenge any time to get it back. Your first name and last initial appear on the leaderboard.',
        style: TextStyle(color: Color(0xFFB5D4D0), fontSize: 12.5, height: 1.4),
      ),
      const SizedBox(height: 16),
      ..._leaderboard(),
    ];
  }

  Widget _planCard(String id, String title, String sub) {
    final sel = _plan == id;
    return GestureDetector(
      onTap: () => setState(() => _plan = id),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: sel ? _gold.withValues(alpha: 0.12) : FT.inner,
          border: Border.all(color: sel ? _gold : FT.line, width: sel ? 1.6 : 1),
        ),
        child: Row(
          children: [
            Icon(id == 'daily' ? Icons.today : Icons.stairs, color: sel ? _gold : Colors.white70, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(sub, style: const TextStyle(color: Color(0xFFB5D4D0), fontSize: 12.5, height: 1.3)),
                ],
              ),
            ),
            Icon(sel ? Icons.radio_button_checked : Icons.radio_button_off, color: sel ? _gold : Colors.white38),
          ],
        ),
      ),
    );
  }

  Widget _hero(String text) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(colors: [Color(0xFF7A4E0B), Color(0xFF4A3008), Color(0xFF2A1C06)]),
        border: Border.all(color: _gold.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.public, color: _gold, size: 40),
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 14.5, height: 1.4))),
        ],
      ),
    );
  }

  // ---------------- in the challenge ----------------
  List<Widget> _activeView(Map<String, dynamic> c) {
    final cfg = configFor('${c['currency']}');
    final plan = '${c['plan']}';
    final base = ((c['base'] as num?) ?? 0).toDouble();
    final deposits = ((c['deposits'] as num?) ?? 0).toInt();
    final streak = ((c['streak'] as num?) ?? 0).toInt();
    final best = ((c['best_streak'] as num?) ?? 0).toInt();
    final total = ((c['total'] as num?) ?? 0).toDouble();
    final goal = plan == 'daily' ? 365 : 52;
    final unit = plan == 'daily' ? 'day' : 'week';
    final finished = deposits >= goal;
    final done = _doneThisPeriod(c);
    final nextAmt = plan == 'daily' ? base : base * (deposits + 1);
    final badges = plan == 'daily' ? [3, 7, 30, 100] : [2, 4, 12, 26];

    return [
      Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(colors: [Color(0xFF7A4E0B), Color(0xFF4A3008), Color(0xFF2A1C06)]),
          border: Border.all(color: _gold.withValues(alpha: 0.5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(plan == 'daily' ? 'Daily saver' : '52-week step-up',
                style: const TextStyle(color: Color(0xFFFFE2A0), fontSize: 14)),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text('${cfg.symbol}${money(total)}',
                  style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w800)),
            ),
            const Text('saved so far', style: TextStyle(color: Color(0xFFFFE2A0), fontSize: 13)),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: _stat('Streak', '$streak ${unit}${streak == 1 ? '' : 's'}')),
                Expanded(child: _stat('Best streak', '$best')),
                Expanded(child: _stat('Progress', '$deposits/$goal')),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (deposits / goal).clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: Colors.white12,
                valueColor: const AlwaysStoppedAnimation(_gold),
              ),
            ),
          ],
        ),
      ),
      if (finished)
        const FinPanel(
          child: Text('Challenge complete! You did it. Withdraw your savings below.',
              style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
        )
      else
        FinButton(
          label: done
              ? (plan == 'daily' ? 'Saved today. See you tomorrow' : 'Saved this week. See you next week')
              : 'Save ${cfg.symbol}${money(nextAmt, decimals: nextAmt == nextAmt.roundToDouble() ? 0 : 2)} ${plan == 'daily' ? 'today' : 'this week'}',
          icon: done ? Icons.check_circle : Icons.savings,
          busy: _busy,
          outline: done,
          onTap: done ? () => _msg('You have already saved for this $unit') : () => _save(c),
        ),
      const SizedBox(height: 10),
      FinButton(
        label: finished ? 'Withdraw and finish' : 'End challenge and withdraw',
        icon: Icons.north,
        outline: true,
        onTap: _busy ? null : () => _end(c),
      ),
      const SizedBox(height: 16),
      FinPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Badges', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: badges.map((t) {
                final earned = best >= t;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    color: earned ? _gold.withValues(alpha: 0.16) : FT.inner,
                    border: Border.all(color: earned ? _gold : FT.line),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(earned ? Icons.emoji_events : Icons.lock_outline, size: 17, color: earned ? _gold : Colors.white38),
                      const SizedBox(width: 6),
                      Text('$t-$unit streak',
                          style: TextStyle(color: earned ? _gold : Colors.white54, fontSize: 13, fontWeight: FontWeight.w700)),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
      if (_log.isNotEmpty)
        FinPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Recent saves', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              for (final l in _log)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Text('${plan == 'daily' ? 'Day' : 'Week'} ${l['n']}',
                          style: const TextStyle(color: Colors.white70, fontSize: 14)),
                      const Spacer(),
                      Text('${cfg.symbol}${money((l['amount'] as num?) ?? 0)}',
                          style: const TextStyle(color: FT.green, fontSize: 14.5, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ..._leaderboard(),
    ];
  }

  Widget _stat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFFFFE2A0), fontSize: 12)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
      ],
    );
  }

  // ---------------- global leaderboard ----------------
  List<Widget> _leaderboard() {
    return [
      FinPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.public, color: _gold, size: 22),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Global leaderboard',
                      style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                ),
                if (_myRank != null)
                  Text('You: #$_myRank of $_boardTotal',
                      style: const TextStyle(color: _gold, fontSize: 13, fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 4),
            const Text('Ranked by streak, then by number of saves.',
                style: TextStyle(color: Color(0xFFB5D4D0), fontSize: 12.5)),
            const SizedBox(height: 10),
            if (_board.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Text('Be the first on the board. Make your first save!',
                    style: TextStyle(color: Colors.white54, fontSize: 13.5)),
              )
            else
              for (final r in _board)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: r['me'] == true ? _gold.withValues(alpha: 0.14) : FT.inner,
                    border: Border.all(color: r['me'] == true ? _gold : FT.line),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 34,
                        child: Text('#${r['rank']}',
                            style: TextStyle(
                                color: ((r['rank'] as num?) ?? 99) <= 3 ? _gold : Colors.white60,
                                fontSize: 14,
                                fontWeight: FontWeight.w800)),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(r['me'] == true ? '${r['name']} (you)' : '${r['name']}',
                                style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w700)),
                            if ('${r['country'] ?? ''}'.isNotEmpty)
                              Text('${r['country']}', style: const TextStyle(color: Colors.white38, fontSize: 11.5)),
                          ],
                        ),
                      ),
                      Text('${r['streak']} ${r['plan'] == 'daily' ? 'd' : 'w'} streak',
                          style: const TextStyle(color: FT.green, fontSize: 13, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
          ],
        ),
      ),
    ];
  }
}
