import 'package:flutter/material.dart';
import 'confirm_sheet.dart';
import 'country_config.dart';
import 'pay_service.dart';

class TvSubscriptionPage extends StatefulWidget {
  const TvSubscriptionPage({super.key});

  @override
  State<TvSubscriptionPage> createState() => _TvSubscriptionPageState();
}

class _TvSubscriptionPageState extends State<TvSubscriptionPage> {
  String _selectedProvider = 'DStv';
  final TextEditingController _smartCardController =
      TextEditingController(text: '1234567890');
  String? _selectedPlan;
  String? _resolvedCustomerName;
  bool _isResolving = false;

  static const Color _bgDark = Color(0xFF121212);
  static const Color _cardDark = Color(0xFF1E1E1E);
  static const Color _accentGreen = Color(0xFF1DBF8A);

  static const Map<String, List<String>> _brands = {
    'DStv': ['D', '0xFF1565C0'],
    'GOtv': ['G', '0xFF2E7D32'],
    'Startimes': ['S', '0xFFD32F2F'],
    'Sky': ['S', '0xFF0B5CAD'],
    'Virgin Media': ['V', '0xFFC62828'],
    'BT TV': ['B', '0xFF6A1B9A'],
    'NOW': ['N', '0xFF00897B'],
    'YouTube TV': ['Y', '0xFFD32F2F'],
    'Sling': ['S', '0xFF1565C0'],
    'DirecTV': ['D', '0xFF37474F'],
    'Hulu + Live': ['H', '0xFF2E7D32'],
    'Rogers': ['R', '0xFFD32F2F'],
    'Bell': ['B', '0xFF1565C0'],
    'Telus': ['T', '0xFF2E7D32'],
  };

  // SAMPLE plans and prices, in each country's own currency. Replace with your
  // real provider prices. Each plan is [name, price, duration].
  static const Map<String, Map<String, List<List<String>>>> _catalog = {
    'Nigeria': {
      'DStv': [
        ['Padi', '4400', '1 Month'],
        ['Yanga', '6000', '1 Month'],
        ['Confam', '11000', '1 Month'],
        ['Compact', '19000', '1 Month'],
        ['Compact Plus', '30000', '1 Month'],
        ['Premium', '44500', '1 Month'],
      ],
      'GOtv': [
        ['Smallie', '1900', '1 Month'],
        ['Jinja', '3900', '1 Month'],
        ['Jolli', '5800', '1 Month'],
        ['Max', '8500', '1 Month'],
        ['Supa', '11400', '1 Month'],
      ],
      'Startimes': [
        ['Nova', '1900', '1 Month'],
        ['Basic', '3700', '1 Month'],
        ['Smart', '4700', '1 Month'],
        ['Classic', '5500', '1 Month'],
        ['Super', '9000', '1 Month'],
      ],
    },
    'Ghana': {
      'DStv': [
        ['Padi', '50', '1 Month'],
        ['Yanga', '75', '1 Month'],
        ['Confam', '135', '1 Month'],
        ['Compact', '250', '1 Month'],
        ['Premium', '450', '1 Month'],
      ],
      'GOtv': [
        ['Lite', '25', '1 Month'],
        ['Value', '40', '1 Month'],
        ['Plus', '65', '1 Month'],
        ['Max', '100', '1 Month'],
      ],
      'Startimes': [
        ['Nova', '25', '1 Month'],
        ['Basic', '40', '1 Month'],
        ['Classic', '60', '1 Month'],
        ['Super', '100', '1 Month'],
      ],
    },
    'England': {
      'Sky': [
        ['Sky Stream', '26', '1 Month'],
        ['Entertainment', '29', '1 Month'],
        ['Ultimate TV', '43', '1 Month'],
      ],
      'Virgin Media': [
        ['M100', '28', '1 Month'],
        ['M250', '32', '1 Month'],
        ['M500', '38', '1 Month'],
      ],
      'BT TV': [
        ['Entertainment', '25', '1 Month'],
        ['Sport', '40', '1 Month'],
      ],
      'NOW': [
        ['Entertainment', '10', '1 Month'],
        ['Cinema', '12', '1 Month'],
        ['Sports', '35', '1 Month'],
      ],
    },
    'USA': {
      'YouTube TV': [
        ['Base Plan', '83', '1 Month'],
      ],
      'Sling': [
        ['Orange', '46', '1 Month'],
        ['Blue', '51', '1 Month'],
        ['Orange + Blue', '66', '1 Month'],
      ],
      'DirecTV': [
        ['Entertainment', '90', '1 Month'],
        ['Choice', '110', '1 Month'],
      ],
      'Hulu + Live': [
        ['Hulu + Live TV', '77', '1 Month'],
      ],
    },
    'Canada': {
      'Rogers': [
        ['Ignite Starter', '60', '1 Month'],
        ['Ignite Popular', '85', '1 Month'],
      ],
      'Bell': [
        ['Fibe Basic', '70', '1 Month'],
        ['Fibe Popular', '95', '1 Month'],
      ],
      'Telus': [
        ['Optik Basic', '65', '1 Month'],
        ['Optik Popular', '90', '1 Month'],
      ],
    },
  };

  Map<String, List<List<String>>> get _offer =>
      _catalog[CountryConfig.current.name] ?? _catalog['Nigeria']!;

  String get _provider => _offer.containsKey(_selectedProvider) ? _selectedProvider : _offer.keys.first;

  String get _idLabel => (CountryConfig.current.name == 'Nigeria' || CountryConfig.current.name == 'Ghana')
      ? 'Smart card / IUC number'
      : 'Account number';

  List<Map<String, String>> get _providers => [
        for (final n in _offer.keys)
          {'name': n, 'icon': _brands[n]?[0] ?? n[0], 'color': _brands[n]?[1] ?? '0xFF455A64'},
      ];

  List<Map<String, String>> get _plans => [
        for (final pl in (_offer[_provider] ?? _offer.values.first))
          {'name': pl[0], 'price': pl[1], 'duration': pl[2]},
      ];

  // Original icons (no brand logos): a glyph per provider on a gradient tile.
  IconData _glyph(String name) {
    switch (name) {
      case 'DStv':
        return Icons.satellite_alt;
      case 'GOtv':
        return Icons.connected_tv;
      case 'Startimes':
        return Icons.stars_rounded;
      case 'Sky':
        return Icons.cloud_queue;
      case 'Virgin Media':
        return Icons.router;
      case 'BT TV':
        return Icons.settings_input_antenna;
      case 'NOW':
        return Icons.play_circle_fill;
      case 'YouTube TV':
        return Icons.smart_display;
      case 'Sling':
        return Icons.cell_tower;
      case 'DirecTV':
        return Icons.satellite;
      case 'Hulu + Live':
        return Icons.live_tv;
      case 'Rogers':
        return Icons.wifi_tethering;
      case 'Bell':
        return Icons.notifications_active;
      case 'Telus':
        return Icons.hub;
      default:
        return Icons.tv;
    }
  }

  String _priceLabel(String p) {
    final v = double.tryParse(p) ?? 0;
    final whole = v == v.roundToDouble();
    return '${CountryConfig.current.symbol}${whole ? CountryConfig.groupInt(v.round()) : v.toStringAsFixed(2)}';
  }

  void _resolveCustomer() {
    setState(() => _isResolving = true);
    Future.delayed(const Duration(milliseconds: 900), () {
      if (mounted) {
        setState(() {
          _isResolving = false;
          _resolvedCustomerName = 'Ibrahim Suleiman';
        });
      }
    });
  }

  @override
  void dispose() {
    _smartCardController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgDark,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildPromoBanner(),
                    const SizedBox(height: 16),
                    _buildProviderCard(),
                    const SizedBox(height: 16),
                    _buildPlansCard(),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back, color: Colors.white),
              ),
              const Text(
                'TV Subscription',
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          TextButton(
            onPressed: () {},
            child: const Text('History', style: TextStyle(color: _accentGreen)),
          ),
        ],
      ),
    );
  }

  Widget _buildPromoBanner() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F5E9),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Text(
            'Never Miss Your Favorite Shows',
            style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 14),
          ),
          SizedBox(height: 4),
          Text(
            'Renew your subscription in seconds',
            style: TextStyle(color: Colors.black54, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildProviderCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _cardDark,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: _providers.map((p) => _providerTile(p)).toList(),
          ),
          const SizedBox(height: 20),
          Text(_idLabel, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF262626),
              borderRadius: BorderRadius.circular(10),
            ),
            child: TextField(
              controller: _smartCardController,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
              decoration: const InputDecoration(border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.symmetric(vertical: 12)),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _resolveCustomer,
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: _accentGreen),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              ),
              child: const Text('Verify', style: TextStyle(color: _accentGreen)),
            ),
          ),
          if (_isResolving) ...[
            const SizedBox(height: 10),
            const Row(
              children: [
                SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: _accentGreen)),
                SizedBox(width: 10),
                Text('Verifying...', style: TextStyle(color: Colors.white54, fontSize: 12)),
              ],
            ),
          ],
          if (_resolvedCustomerName != null && !_isResolving) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: _accentGreen.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _accentGreen),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle, color: _accentGreen, size: 18),
                  const SizedBox(width: 10),
                  Text(_resolvedCustomerName!, style: const TextStyle(color: _accentGreen, fontSize: 14, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _providerTile(Map<String, String> provider) {
    final bool selected = provider['name'] == _provider;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() {
          _selectedProvider = provider['name']!;
          _selectedPlan = null;
          _resolvedCustomerName = null;
        }),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(int.parse(provider['color']!)),
                    Color(int.parse(provider['color']!)).withValues(alpha: 0.55),
                  ],
                ),
                borderRadius: BorderRadius.circular(14),
                border: selected ? Border.all(color: _accentGreen, width: 2) : null,
                boxShadow: selected
                    ? [BoxShadow(color: _accentGreen.withValues(alpha: 0.35), blurRadius: 10)]
                    : null,
              ),
              child: Center(
                child: Icon(_glyph(provider['name']!), color: Colors.white, size: 26),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              provider['name']!,
              style: TextStyle(
                color: selected ? _accentGreen : Colors.white70,
                fontSize: 11,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlansCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _cardDark,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Select a plan', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 14),
          ..._plans.map((plan) => _planTile(plan)),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _selectedPlan == null ? null : _pay,
              style: ElevatedButton.styleFrom(
                backgroundColor: _accentGreen,
                foregroundColor: Colors.black,
                disabledBackgroundColor: const Color(0xFF2A2A2A),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
              ),
              child: const Text('Continue', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pay() async {
    final found = _plans.where((p) => p['name'] == _selectedPlan).toList();
    if (found.isEmpty) return;
    final plan = found.first;
    final id = _smartCardController.text.trim();
    if (id.length < 5) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enter a valid ${_idLabel.toLowerCase()}')));
      return;
    }
    final price = double.tryParse(plan['price'] ?? '') ?? 0;
    if (price <= 0) return;
    final ok = await showConfirmSheet(
      context,
      title: 'Confirm subscription',
      amount: _priceLabel(plan['price']!),
      subtitle: '$_provider ${plan['name']}',
      icon: Icons.tv,
      rows: [
        ConfirmRow(_idLabel, id),
        ConfirmRow('Provider', _provider),
        ConfirmRow('Plan', plan['name'] ?? ''),
        ConfirmRow('Duration', plan['duration'] ?? ''),
      ],
    );
    if (ok != true || !mounted) return;
    await payService(
      context,
      kind: 'tv',
      title: '$_provider ${plan['name']}',
      subtitle: id,
      amount: price,
      currency: CountryConfig.current.currencyCode,
      details: {
        'Provider': _provider,
        'Plan': plan['name'] ?? '',
        'Duration': plan['duration'] ?? '',
        _idLabel: id,
      },
    );
  }

  Widget _planTile(Map<String, String> plan) {
    final bool selected = plan['name'] == _selectedPlan;
    return InkWell(
      onTap: () => setState(() => _selectedPlan = plan['name']),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? _accentGreen.withValues(alpha: 0.12) : const Color(0xFF262626),
          borderRadius: BorderRadius.circular(12),
          border: selected ? Border.all(color: _accentGreen) : null,
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              margin: const EdgeInsets.only(right: 12),
              decoration: BoxDecoration(
                color: (selected ? _accentGreen : Colors.white).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.live_tv, color: selected ? _accentGreen : Colors.white54, size: 20),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(plan['name']!, style: TextStyle(color: selected ? _accentGreen : Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(plan['duration']!, style: const TextStyle(color: Colors.white54, fontSize: 11)),
                ],
              ),
            ),
            Text(_priceLabel(plan['price']!), style: TextStyle(color: selected ? _accentGreen : Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
            if (selected) ...[
              const SizedBox(width: 10),
              const Icon(Icons.check_circle, color: _accentGreen, size: 18),
            ],
          ],
        ),
      ),
    );
  }
}
