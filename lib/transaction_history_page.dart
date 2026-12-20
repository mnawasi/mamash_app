import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'receipt_page.dart';

class TransactionHistoryPage extends StatefulWidget {
  const TransactionHistoryPage({super.key});

  @override
  State<TransactionHistoryPage> createState() => _TransactionHistoryPageState();
}

class _TransactionHistoryPageState extends State<TransactionHistoryPage> {
  String _selectedFilter = 'All';
  final TextEditingController _searchController = TextEditingController();

  static const Color _bgDark = Color(0xFF121212);
  static const Color _cardDark = Color(0xFF1E1E1E);
  static const Color _accentGreen = Color(0xFF1DBF8A);

  final List<Map<String, String>> _filters = [
    {'label': 'All'},
    {'label': 'Credit'},
    {'label': 'Debit'},
  ];

  List<Map<String, dynamic>> _rows = [];
  bool _loadingRows = true;
  String? _err;

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  Future<void> _load() async {
    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid != null) {
        final r = await Supabase.instance.client
            .from('transactions')
            .select()
            .eq('user_id', uid)
            .order('created_at', ascending: false)
            .limit(200);
        _rows = List<Map<String, dynamic>>.from(r);
      }
    } catch (e) {
      _err = e.toString();
    }
    if (mounted) setState(() => _loadingRows = false);
  }

  String _sym(String? c) {
    switch ((c ?? 'NGN').toUpperCase()) {
      case 'NGN':
        return '\u20a6';
      case 'USD':
        return '\$';
      case 'GBP':
        return '\u00a3';
      case 'EUR':
        return '\u20ac';
      case 'GHS':
        return 'GH\u20b5';
      default:
        return '${(c ?? '').toUpperCase()} ';
    }
  }

  String _num(num v) {
    final parts = v.toStringAsFixed(2).split('.');
    final s = parts[0];
    final b = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return '$b.${parts[1]}';
  }

  Map<String, List<Map<String, String>>> get _groupedTransactions {
    final q = _searchController.text.trim().toLowerCase();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final out = <String, List<Map<String, String>>>{};
    for (final r in _rows) {
      final title = (r['title'] ?? '').toString();
      final sub = (r['subtitle'] ?? '').toString();
      if (q.isNotEmpty && !('$title $sub'.toLowerCase().contains(q))) continue;
      final dt = (DateTime.tryParse((r['created_at'] ?? '').toString()) ?? now).toLocal();
      final day = DateTime(dt.year, dt.month, dt.day);
      final diff = today.difference(day).inDays;
      final label = diff == 0
          ? 'Today'
          : diff == 1
              ? 'Yesterday'
              : '${_months[dt.month - 1]} ${dt.day}, ${dt.year}';
      final credit = r['type'] == 'credit';
      final amt = (r['amount'] is num) ? (r['amount'] as num) : (num.tryParse('${r['amount']}') ?? 0);
      final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
      final time = '$h:${dt.minute.toString().padLeft(2, '0')} ${dt.hour >= 12 ? 'PM' : 'AM'}';
      (out[label] ??= []).add({
        'title': title,
        'subtitle': sub,
        'amount': '${credit ? '+' : '-'}${_sym(r['currency']?.toString())}${_num(amt)}',
        'time': time,
        'type': credit ? 'credit' : 'debit',
        'i': _rows.indexOf(r).toString(),
      });
    }
    return out;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, String>> _filteredList(List<Map<String, String>> list) {
    if (_selectedFilter == 'All') return list;
    final type = _selectedFilter == 'Credit' ? 'credit' : 'debit';
    return list.where((tx) => tx['type'] == type).toList();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgDark,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context),
            _buildSearchField(),
            const SizedBox(height: 12),
            _buildFilterTabs(),
            const SizedBox(height: 12),
            Expanded(child: _buildTransactionsList()),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back, color: Colors.white),
          ),
          const Text(
            'Transaction History',
            style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: _cardDark,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.search, color: Colors.white54, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: const InputDecoration(
                hintText: 'Search transactions',
                hintStyle: TextStyle(color: Colors.white38),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterTabs() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: _filters.map((f) {
          final bool selected = f['label'] == _selectedFilter;
          return Padding(
            padding: const EdgeInsets.only(right: 10),
            child: GestureDetector(
              onTap: () => setState(() => _selectedFilter = f['label']!),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                decoration: BoxDecoration(
                  color: selected ? _accentGreen : _cardDark,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  f['label']!,
                  style: TextStyle(
                    color: selected ? Colors.black : Colors.white70,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildTransactionsList() {
    final entries = _groupedTransactions.entries
        .map((e) => MapEntry(e.key, _filteredList(e.value)))
        .where((e) => e.value.isNotEmpty)
        .toList();

    if (entries.isEmpty) {
      return Center(
        child: _loadingRows
            ? const CircularProgressIndicator(color: _accentGreen)
            : Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_err == null ? 'No transactions found' : 'Could not load: $_err',
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.white38, fontSize: 14)),
              ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final group = entries[index];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(group.key, style: const TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: _cardDark,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: group.value.asMap().entries.map((entry) {
                  final isLast = entry.key == group.value.length - 1;
                  return Column(
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _open(entry.value),
                        child: _transactionTile(entry.value),
                      ),
                      if (!isLast) const Divider(color: Colors.white12, height: 1),
                    ],
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 8),
          ],
        );
      },
    );
  }

  // Tapping a transaction opens its receipt. The server builds it (both parties for
  // transfers); if that is not possible it is built from the row itself.
  Future<void> _open(Map<String, String> tx) async {
    final i = int.tryParse(tx['i'] ?? '');
    if (i == null || i < 0 || i >= _rows.length) return;
    final r = _rows[i];
    final ref = '${r['reference'] ?? ''}';
    Map<String, dynamic>? data;
    if (ref.isNotEmpty) {
      try {
        final res = await Supabase.instance.client.rpc('get_receipt', params: {'p_ref': ref});
        if (res is Map && res['ok'] == true) data = Map<String, dynamic>.from(res);
      } catch (_) {}
    }
    data ??= {
      'title': r['title'],
      'subtitle': r['subtitle'],
      'reference': ref.isEmpty ? '-' : ref,
      'created_at': r['created_at'],
      'amount': r['amount'],
      'currency': r['currency'] ?? 'NGN',
      'status': r['status'],
      'details': {'Type': r['type'] == 'credit' ? 'Credit' : 'Debit'},
    };
    if (!mounted) return;
    final Map<String, dynamic> d = data;
    final transfer = d['kind'] == 'transfer';
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => transfer ? TransferReceiptPage(data: d) : PaymentReceiptPage(data: d),
      ),
    );
  }

  Widget _transactionTile(Map<String, String> tx) {
    final bool isCredit = tx['type'] == 'credit';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: isCredit ? _accentGreen.withValues(alpha: 0.15) : const Color(0xFF3A1212),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isCredit ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
              color: isCredit ? _accentGreen : Colors.redAccent,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tx['title']!, style: const TextStyle(color: Colors.white, fontSize: 14)),
                const SizedBox(height: 2),
                Text(tx['subtitle']!, style: const TextStyle(color: Colors.white54, fontSize: 11)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                tx['amount']!,
                style: TextStyle(color: isCredit ? _accentGreen : Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(tx['time']!, style: const TextStyle(color: Colors.white38, fontSize: 10)),
            ],
          ),
        ],
      ),
    );
  }
}
