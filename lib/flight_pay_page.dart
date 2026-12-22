import 'dart:math' show asin, cos, pi, sin, sqrt;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;
import 'country_config.dart';
import 'flight_booking_page.dart';
import 'mamash_db.dart';

class FlightPayPage extends StatefulWidget {
  const FlightPayPage({super.key});

  @override
  State<FlightPayPage> createState() => _FlightPayPageState();
}

class _FlightPayPageState extends State<FlightPayPage> {
  static const Color _bg = Color(0xFF050A0D);
  static const Color _panel = Color(0xFF0A1A1F);
  static const Color _green = Color(0xFF16C784);

  int _tripType = 0; // 0 one-way, 1 round trip
  String _from = '';
  String _to = '';
  bool _hasHome = false;
  DateTime? _depart;
  DateTime? _return;
  int _adults = 1;
  int _children = 0;
  String _cabin = 'Economy';
  String _homeCountry = '';

  List<String> _cities = [];
  final Map<String, String> _cityCountry = {};
  final Map<String, List<double>> _coords = {};

  static const _capitals = {'Nigeria': 'ABV', 'Ghana': 'ACC', 'Canada': 'YOW', 'USA': 'IAD', 'England': 'LHR'};
  static const _hubs = {'Nigeria': 'LOS', 'Ghana': 'KMS', 'Canada': 'YYZ', 'USA': 'JFK', 'England': 'MAN'};

  @override
  void initState() {
    super.initState();
    _loadCities();
  }

  String? _labelFor(String code) {
    for (final c in _cities) {
      if (c.endsWith('($code)')) return c;
    }
    return null;
  }

  String _codeOf(String label) => RegExp(r'\(([A-Z]{3})\)').firstMatch(label)?.group(1) ?? '';

  // Loads the airports, then sets From = the user's own city and To = the capital
  // of the user's country (or the main hub when the user already lives in the capital).
  Future<void> _loadCities() async {
    try {
      final rows = await Supabase.instance.client.from('airports').select('code, city, country, lat, lon').order('city');
      final user = await MamashDb.getUser();
      final country = CountryConfig.fromName(user['country'] as String?).name;
      final list = <String>[];
      for (final r in rows) {
        final label = '${r['city']} (${r['code']})';
        list.add(label);
        _cityCountry[label] = '${r['country']}';
        final la = (r['lat'] as num?)?.toDouble();
        final lo = (r['lon'] as num?)?.toDouble();
        if (la != null && lo != null) _coords[label] = [la, lo];
      }
      list.sort((a, b) {
        final ia = _cityCountry[a] == country ? 0 : 1;
        final ib = _cityCountry[b] == country ? 0 : 1;
        return ia != ib ? ia - ib : a.compareTo(b);
      });
      _cities = list;
      final home = user['homeAirport'] as String?;
      final cap = _capitals[country];
      final hub = _hubs[country];
      final fromCode = (home != null && home.isNotEmpty) ? home : hub;
      final toCode = (fromCode == cap) ? hub : cap;
      if (!mounted) return;
      setState(() {
        _hasHome = home != null && home.isNotEmpty;
        _homeCountry = country;
        final f = fromCode == null ? null : _labelFor(fromCode);
        if (f != null) _from = f;
        final t = toCode == null ? null : _labelFor(toCode);
        if (t != null) _to = t;
      });
    } catch (_) {}
  }

  String _fmt(DateTime? d) {
    if (d == null) return 'Select date';
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  Future<void> _pickDate(bool isReturn) async {
    final now = DateTime.now();
    final first = isReturn ? (_depart ?? now) : now;
    final picked = await showDatePicker(
      context: context,
      initialDate: first,
      firstDate: first,
      lastDate: now.add(const Duration(days: 365)),
      builder: (context, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(primary: _green, surface: Color(0xFF111214)),
        ),
        child: child!,
      ),
    );
    if (picked == null) return;
    setState(() {
      if (isReturn) {
        _return = picked;
      } else {
        _depart = picked;
        if (_return != null && _return!.isBefore(picked)) _return = null;
      }
    });
  }

  double _km(double a, double b, double c, double d) {
    const r = 6371.0;
    final dLat = (c - a) * pi / 180;
    final dLon = (d - b) * pi / 180;
    final x = sin(dLat / 2) * sin(dLat / 2) +
        cos(a * pi / 180) * cos(c * pi / 180) * sin(dLon / 2) * sin(dLon / 2);
    return 2 * r * asin(sqrt(x));
  }

  // Finds the airport closest to where the phone is right now.
  Future<String?> _nearestAirport() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _msg('Turn on location (GPS) on your phone, or type your city');
        return null;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        _msg('Location permission is off. Allow it in phone settings, or type your city');
        return null;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 15)),
      );
      String? best;
      var bestKm = double.infinity;
      for (final e in _coords.entries) {
        final d = _km(pos.latitude, pos.longitude, e.value[0], e.value[1]);
        if (d < bestKm) {
          bestKm = d;
          best = e.key;
        }
      }
      if (best == null) _msg('Could not find an airport near you. Type your city instead');
      return best;
    } catch (_) {
      _msg('Could not get your location. Type your city instead');
      return null;
    }
  }

  Future<void> _pickCity(bool isFrom) async {
    var choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _CityPicker(cities: _cities, countries: _cityCountry, homeCountry: _homeCountry, showLocation: isFrom),
    );
    if (choice == '__LOCATION__') choice = await _nearestAirport();
    final picked = choice;
    if (picked == null || !mounted) return;
    setState(() => isFrom ? _from = picked : _to = picked);
    // The first city you pick as "From" is remembered as the city you live in.
    if (isFrom && !_hasHome) {
      _hasHome = true;
      try {
        await MamashDb.mergeUser({'homeAirport': _codeOf(picked)});
      } catch (_) {}
    }
  }

  void _swap() => setState(() {
        final t = _from;
        _from = _to;
        _to = t;
      });

  void _search() {
    if (_from.isEmpty || _to.isEmpty) {
      _msg('Choose where you are flying from and to');
      return;
    }
    if (_from == _to) {
      _msg('Origin and destination must be different');
      return;
    }
    if (_depart == null) {
      _msg('Select a departure date');
      return;
    }
    if (_tripType == 1 && _return == null) {
      _msg('Select a return date');
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FlightResultsPage(
          tripType: _tripType,
          from: _from,
          to: _to,
          depart: _depart!,
          ret: _tripType == 1 ? _return : null,
          adults: _adults,
          children: _children,
          cabin: _cabin,
        ),
      ),
    );
  }

  void _msg(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            tooltip: 'My flights',
            icon: const Icon(Icons.receipt_long),
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const MyFlightsPage())),
          ),
        ],
        title: const Text('Flight Pay', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _banner(),
            const SizedBox(height: 16),
            _tripToggle(),
            const SizedBox(height: 12),
            _routeCard(),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _field('Departure', _fmt(_depart), Icons.calendar_today, () => _pickDate(false))),
                if (_tripType == 1) ...[
                  const SizedBox(width: 10),
                  Expanded(child: _field('Return', _fmt(_return), Icons.event, () => _pickDate(true))),
                ],
              ],
            ),
            const SizedBox(height: 12),
            _passengers(),
            const SizedBox(height: 12),
            _cabinPicker(),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _search,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _green,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                ),
                child: const Text('Search Flights', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Why Flight Pay?', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            _perk(Icons.public, '30+ Countries', 'Book flights worldwide'),
            _perk(Icons.verified_user, 'Best Rates', 'Pay from your Naira or Dollar wallet'),
            _perk(Icons.bolt, 'Instant Booking', 'Get your ticket in minutes'),
          ],
        ),
      ),
    );
  }

  Widget _banner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(colors: [Color(0xFF0B3A6B), Color(0xFF0A1A2A)]),
        border: Border.all(color: _green.withValues(alpha: 0.4)),
      ),
      child: const Row(
        children: [
          Icon(Icons.flight, color: Colors.white, size: 46),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Text('Fly Beyond ', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                  Text('Borders', style: TextStyle(color: _green, fontSize: 18, fontWeight: FontWeight.w800)),
                ]),
                SizedBox(height: 4),
                Text('Book flights worldwide with ease.', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tripToggle() {
    Widget tab(String label, int i) {
      final sel = _tripType == i;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _tripType = i),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: sel ? _green : Colors.transparent,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Center(
              child: Text(label,
                  style: TextStyle(color: sel ? Colors.black : Colors.white70, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: _green.withValues(alpha: 0.25)),
      ),
      child: Row(children: [tab('One way', 0), tab('Round trip', 1)]),
    );
  }

  Widget _routeCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _box(),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _routeItem('From', _from, () => _pickCity(true)),
                const Divider(color: Colors.white12, height: 20),
                _routeItem('To', _to, () => _pickCity(false)),
              ],
            ),
          ),
          GestureDetector(
            onTap: _swap,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF0E2A33),
                border: Border.all(color: _green.withValues(alpha: 0.5)),
              ),
              child: const Icon(Icons.swap_vert, color: _green),
            ),
          ),
        ],
      ),
    );
  }

  Widget _routeItem(String label, String value, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
          const SizedBox(height: 2),
          Row(
            children: [
              Expanded(
                child: Text(value.isEmpty ? 'Tap to type or choose a city' : value,
                    style: TextStyle(
                        color: value.isEmpty ? Colors.white38 : Colors.white,
                        fontSize: value.isEmpty ? 15 : 17,
                        fontWeight: FontWeight.w700)),
              ),
              const Icon(Icons.search, color: Colors.white38, size: 18),
              const SizedBox(width: 8),
            ],
          ),
        ],
      ),
    );
  }

  Widget _field(String label, String value, IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: _box(),
        child: Row(
          children: [
            Icon(icon, color: _green, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
                  Text(value, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _passengers() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _box(),
      child: Column(
        children: [
          _counter('Adults', '12+ years', _adults, 1, (v) => setState(() => _adults = v)),
          const Divider(color: Colors.white12, height: 20),
          _counter('Children', '2-11 years', _children, 0, (v) => setState(() => _children = v)),
        ],
      ),
    );
  }

  Widget _counter(String title, String sub, int value, int min, ValueChanged<int> onChanged) {
    Widget btn(IconData i, VoidCallback? f) => GestureDetector(
          onTap: f,
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: f == null ? Colors.white12 : _green),
            ),
            child: Icon(i, size: 16, color: f == null ? Colors.white24 : _green),
          ),
        );
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              Text(sub, style: const TextStyle(color: Colors.white54, fontSize: 11)),
            ],
          ),
        ),
        btn(Icons.remove, value > min ? () => onChanged(value - 1) : null),
        SizedBox(
          width: 36,
          child: Center(child: Text('$value', style: const TextStyle(color: Colors.white, fontSize: 16))),
        ),
        btn(Icons.add, value < 9 ? () => onChanged(value + 1) : null),
      ],
    );
  }

  Widget _cabinPicker() {
    const cabins = ['Economy', 'Premium', 'Business'];
    return Row(
      children: cabins.map((c) {
        final sel = _cabin == c;
        return Expanded(
          child: GestureDetector(
            onTap: () => setState(() => _cabin = c),
            child: Container(
              margin: EdgeInsets.only(right: c == cabins.last ? 0 : 8),
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: sel ? _green.withValues(alpha: 0.15) : _panel,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: sel ? _green : Colors.white12),
              ),
              child: Center(
                child: Text(c,
                    style: TextStyle(
                        color: sel ? _green : Colors.white70, fontWeight: FontWeight.w600, fontSize: 13)),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _perk(IconData icon, String title, String sub) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: _panel, shape: BoxShape.circle, border: Border.all(color: Colors.white12)),
            child: Icon(icon, color: _green, size: 18),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              Text(sub, style: const TextStyle(color: Colors.white54, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }

  BoxDecoration _box() => BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _green.withValues(alpha: 0.25)),
      );
}

class _CityPicker extends StatefulWidget {
  final List<String> cities;
  final Map<String, String> countries;
  final String homeCountry;
  final bool showLocation;
  const _CityPicker({required this.cities, required this.countries, required this.homeCountry, required this.showLocation});

  @override
  State<_CityPicker> createState() => _CityPickerState();
}

class _CityPickerState extends State<_CityPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final list = widget.cities
        .where((c) => _q.isEmpty || c.toLowerCase().contains(_q) || (widget.countries[c] ?? '').toLowerCase().contains(_q))
        .toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.7,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: TextField(
                  autofocus: true,
                  style: const TextStyle(color: Colors.white),
                  onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: 'Type a city, airport code or country',
                    hintStyle: const TextStyle(color: Colors.white38),
                    prefixIcon: const Icon(Icons.search, color: Colors.white54),
                    filled: true,
                    fillColor: const Color(0xFF0F1B1F),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
              ),
              if (widget.showLocation && _q.isEmpty)
                ListTile(
                  leading: const Icon(Icons.my_location, color: Color(0xFF16C784)),
                  title: const Text('Use my current location', style: TextStyle(color: Colors.white)),
                  subtitle: const Text('Finds the airport nearest to you',
                      style: TextStyle(color: Colors.white54, fontSize: 12)),
                  onTap: () => Navigator.pop(context, '__LOCATION__'),
                ),
              Expanded(
                child: list.isEmpty
                    ? const Center(child: Text('No city found', style: TextStyle(color: Colors.white54)))
                    : ListView.builder(
                        itemCount: list.length,
                        itemBuilder: (_, i) {
                          final c = list[i];
                          final hc = widget.homeCountry;
                          final inHome = hc.isNotEmpty && widget.countries[c] == hc;
                          final prevHome = i > 0 && widget.countries[list[i - 1]] == hc;
                          String? head;
                          if (_q.isEmpty && hc.isNotEmpty) {
                            if (i == 0) {
                              head = inHome ? 'Near you: $hc' : 'All airports';
                            } else if (!inHome && prevHome) {
                              head = 'Other countries';
                            }
                          }
                          final tile = ListTile(
                            leading: const Icon(Icons.flight_takeoff, color: Color(0xFF16C784)),
                            title: Text(c, style: const TextStyle(color: Colors.white)),
                            subtitle: Text(widget.countries[c] ?? '', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                            onTap: () => Navigator.pop(context, c),
                          );
                          if (head == null) return tile;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                                child: Text(head,
                                    style: const TextStyle(
                                        color: Color(0xFF16C784), fontSize: 12, fontWeight: FontWeight.w800)),
                              ),
                              tile,
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
