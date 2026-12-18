import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mamash_app/country_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;
import 'supabase_bridge.dart';
import 'package:mamash_app/main_shell.dart';
import 'package:mamash_app/signup_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _kSavedPhone = 'saved_phone';
const String _kSavedEmail = 'saved_email';

/// Remembers the phone and email on this device so the login page can show them.
Future<void> rememberLogin(String phone, String email) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSavedPhone, phone);
    await prefs.setString(_kSavedEmail, email);
  } catch (_) {}
}

/// Remembers the user's name on this device so the login page can greet them.
Future<void> rememberName(String? name) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (name == null || name.trim().isEmpty) {
      await prefs.remove('saved_name');
    } else {
      await prefs.setString('saved_name', name.trim());
    }
  } catch (_) {}
}

Future<void> rememberPhoto(String? b64) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (b64 == null || b64.isEmpty) {
      await prefs.remove('saved_photo');
    } else {
      await prefs.setString('saved_photo', b64);
    }
  } catch (_) {}
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  static const Color _green = Color(0xFF1FE5A0);
  static const Color _bg = Color(0xFF040C0B);

  final _phone = TextEditingController();
  bool? _padTarget; // true = phone, false = PIN
  bool get _onPhone => _savedPhone == null && (_padTarget ?? true);
  final _pin = TextEditingController();
  final _pinFocus = FocusNode();
  String? _savedPhone;
  String? _savedEmail;
  String? _savedPhoto;
  String? _savedName;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  @override
  void dispose() {
    _phone.dispose();
    _pin.dispose();
    _pinFocus.dispose();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _savedPhone = prefs.getString(_kSavedPhone);
        _savedEmail = prefs.getString(_kSavedEmail);
        _savedPhoto = prefs.getString('saved_photo');
        _savedName = prefs.getString('saved_name');
      });
    } catch (_) {}
  }

  Future<void> _forgetPhone() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kSavedPhone);
      await prefs.remove(_kSavedEmail);
      await prefs.remove('saved_photo');
      await prefs.remove('saved_name');
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _savedPhone = null;
      _savedEmail = null;
      _savedPhoto = null;
      _savedName = null;
      _pin.clear();
    });
  }

  void _msg(String t) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _digits(String s) => s.replaceAll(RegExp(r'[^0-9]'), '');

  /// The number without the country code and without a leading zero.
  String _national(String raw) {
    final d = _digits(raw);
    for (final c in CountryConfig.all) {
      final code = _digits(c.dial);
      if (d.startsWith(code) && d.length >= code.length + 9) {
        return d.substring(code.length).replaceFirst(RegExp(r'^0'), '');
      }
    }
    return d.replaceFirst(RegExp(r'^0'), '');
  }

  String _mask(String raw) {
    final n = _national(raw);
    if (n.length <= 4) return n;
    return n.substring(0, 2) + 'X' * (n.length - 4) + n.substring(n.length - 2);
  }

  List<String> _variants(String raw) {
    final all = _digits(raw);
    final n = _national(raw);
    final set = <String>{raw.trim(), all, n, '0$n', '+$all'};
    for (final c in CountryConfig.all) {
      final d = _digits(c.dial);
      set.add('+$d$n');
      set.add('$d$n');
    }
    set.removeWhere((e) => e.isEmpty);
    return set.toList();
  }

  Future<String?> _emailForPhone(String raw, {bool exact = false}) async {
    final vars = exact ? [raw] : _variants(raw);
    // 1) Supabase first (works before login, no Firestore permission needed).
    try {
      final r = await Supabase.instance.client
          .rpc('email_for_phone', params: {'p': vars})
          .timeout(const Duration(seconds: 12));
      String? found;
      if (r is String) {
        found = r;
      } else if (r is List && r.isNotEmpty) {
        final f = r.first;
        found = f is String ? f : (f is Map ? f['email'] as String? : null);
      } else if (r is Map) {
        found = r['email'] as String?;
      }
      if (found != null && found.trim().isNotEmpty) return found.trim();
    } catch (_) {}
    // 2) Old Firestore lookup (may be blocked by rules before login).
    try {
      final users = FirebaseFirestore.instance.collection('users');
      for (final field in ['phoneNumber', 'phone']) {
        final q = await users.where(field, whereIn: vars).limit(1).get();
        if (q.docs.isNotEmpty) return q.docs.first.data()['email'] as String?;
      }
    } catch (_) {}
    return null;
  }

  String _authMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'wrong-password':
      case 'invalid-credential':
      case 'user-not-found':
        return 'Incorrect PIN. Try again.';
      case 'too-many-requests':
        return 'Too many attempts. Try again later.';
      case 'network-request-failed':
        return 'No internet connection.';
      default:
        return e.message ?? 'Login failed';
    }
  }

  Future<void> _login() async {
    if (_loading) return;
    final raw = _savedPhone ?? _phone.text.trim();
    final pin = _pin.text;
    if (raw.isEmpty) return _msg('Enter your phone number');
    if (pin.length != 6) return _msg('Enter your 6-digit PIN');
    setState(() => _loading = true);
    try {
      String? email = _savedPhone != null ? _savedEmail : null;
      email ??= await _emailForPhone(raw, exact: _savedPhone != null);
      if (email == null || email.isEmpty) {
        _pin.clear();
        _msg('No account found for this phone number');
        return;
      }
      final cred = await FirebaseAuth.instance
          .signInWithEmailAndPassword(email: email, password: pin);
      var phone = raw;
      String? photo;
      String? uname = cred.user?.displayName;
      Map<String, dynamic> extra = {};
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(cred.user!.uid)
            .get();
        final d = doc.data();
        extra = SupaBridge.fromFirestore(d);
        final p = (d?['phoneNumber'] ?? d?['phone']) as String?;
        if (p != null && p.trim().isNotEmpty) phone = p.trim();
        final ph = d?['photoBase64'];
        if (ph is String && ph.isNotEmpty) photo = ph;
        for (final k in ['fullName', 'name', 'displayName']) {
          final v = d?[k];
          if (v is String && v.trim().isNotEmpty) {
            uname = v.trim();
            break;
          }
        }
      } catch (_) {}
      await rememberLogin(phone, email);
      await rememberPhoto(photo);
      await rememberName(uname);
      await SupaBridge.ensureSignedIn(email: email, pin: pin, name: uname, phone: phone, extra: extra);
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const MainShell()),
        (_) => false,
      );
    } on FirebaseAuthException catch (e) {
      _pin.clear();
      _msg(_authMessage(e));
    } catch (e) {
      _pin.clear();
      final t = e.toString().replaceAll('\n', ' ');
      _msg('Login failed: ${t.length > 90 ? t.substring(0, 90) : t}');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _forgot() async {
    final c = TextEditingController(text: _savedEmail ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0B1F1A),
        title: const Text('Reset PIN', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Enter your email and we will send you a reset link.',
                style: TextStyle(color: Colors.white70)),
            const SizedBox(height: 12),
            TextField(
              controller: c,
              keyboardType: TextInputType.emailAddress,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'Email',
                hintStyle: TextStyle(color: Colors.white38),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Send link')),
        ],
      ),
    );
    final email = c.text.trim();
    if (ok != true) return;
    if (email.isEmpty) return _msg('Enter your email');
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      _msg('Reset link sent to $email');
    } on FirebaseAuthException catch (e) {
      _msg(e.message ?? 'Could not send reset link');
    }
  }

  Widget _row(String label, Widget child, {Widget? trailing}) {
    return Container(
      height: 64,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _green.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            width: 104,
            height: 64,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.only(left: 22),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.25),
              borderRadius:
                  const BorderRadius.horizontal(left: Radius.circular(20)),
            ),
            child: Text(label,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 24),
          Expanded(child: child),
          if (trailing != null)
            Padding(padding: const EdgeInsets.only(right: 18), child: trailing),
        ],
      ),
    );
  }

  Widget _usernameField() {
    final saved = _savedPhone;
    if (saved != null) {
      return Text(_mask(saved),
          style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w600,
              letterSpacing: 1));
    }
    final t = _phone.text;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _padTarget = true),
      child: Container(
        height: 48,
        alignment: Alignment.centerLeft,
        child: Text(
          t.isEmpty ? 'Phone number' : t,
          style: TextStyle(
              color: t.isEmpty ? Colors.white38 : Colors.white,
              fontSize: 20,
              letterSpacing: t.isEmpty ? 0 : 1),
        ),
      ),
    );
  }

  // One key press on the in-app PIN pad.
  void _pinKey(String k) {
    if (_loading) return;
    HapticFeedback.selectionClick();
    if (_onPhone) {
      final t = _phone.text;
      if (k == 'del') {
        if (t.isNotEmpty) setState(() => _phone.text = t.substring(0, t.length - 1));
      } else if (t.length < 15) {
        setState(() => _phone.text = t + k);
      }
      return;
    }
    final cur = _pin.text;
    if (k == 'del') {
      if (cur.isNotEmpty) {
        setState(() => _pin.text = cur.substring(0, cur.length - 1));
      }
      return;
    }
    if (cur.length >= 6) return;
    setState(() => _pin.text = cur + k);
    if (_pin.text.length == 6) _login();
  }

  // Six dots that fill up as the PIN is typed.
  Widget _pinField() {
    final n = _pin.text.length;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _padTarget = false),
      child: SizedBox(
      height: 64,
      child: Row(
        children: [
          for (int i = 0; i < 6; i++)
            Container(
              margin: const EdgeInsets.only(right: 14),
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < n ? _green : Colors.transparent,
                border: Border.all(
                    color: i < n ? _green : Colors.white38, width: 1.6),
              ),
            ),
        ],
      ),
    ));
  }

  // The Mamash number pad (no phone keyboard needed).
  Widget _keypad() {
    Widget key(String label, {String? value, IconData? icon}) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Material(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _pinKey(value ?? label),
              child: SizedBox(
                height: 54,
                child: Center(
                  child: icon != null
                      ? Icon(icon, color: Colors.white, size: 24)
                      : Text(label,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(children: [key('1'), key('2'), key('3')]),
        Row(children: [key('4'), key('5'), key('6')]),
        Row(children: [key('7'), key('8'), key('9')]),
        Row(children: [
          const Expanded(child: SizedBox(height: 64)),
          key('0'),
          key('', value: 'del', icon: Icons.backspace_outlined),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final saved = _savedPhone;
    final kb = MediaQuery.of(context).viewInsets.bottom > 0;
    return Scaffold(
      backgroundColor: _bg,
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF062A22), Color(0xFF040C0B), Color(0xFF040C0B)],
                  stops: [0, .4, 1],
                ),
              ),
            ),
          ),
          kb ? const SizedBox.shrink() : Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 120,
            child: CustomPaint(painter: _WavePainter()),
          ),
          SafeArea(
            child: LayoutBuilder(builder: (context, box) {
             return SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: EdgeInsets.fromLTRB(22, 8, 22, kb ? 24 : 130),
              child: SizedBox(
                 width: box.maxWidth - 44,
                 child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF1FE5A0), Color(0xFF0E9B63)],
                          ),
                        ),
                        child: const Text('M',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 46,
                                fontWeight: FontWeight.w800,
                                fontStyle: FontStyle.italic)),
                      ),
                      const SizedBox(width: 16),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RichText(
                            text: const TextSpan(
                              style: TextStyle(
                                  fontSize: 38, fontWeight: FontWeight.w700),
                              children: [
                                TextSpan(
                                    text: 'Mamash ',
                                    style: TextStyle(color: Colors.white)),
                                TextSpan(
                                    text: 'Pay',
                                    style: TextStyle(color: _green)),
                              ],
                            ),
                          ),
                          const Text('FAST  •  SAFE  •  GLOBAL',
                              style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                  letterSpacing: 4)),
                        ],
                      ),
                    ],
                  ),
                  Offstage(
                    offstage: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                  const SizedBox(height: 14),
                  Center(
                    child: Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF0B1F1A),
                        border: Border.all(color: _green, width: 3),
                        boxShadow: [
                          BoxShadow(
                              color: _green.withValues(alpha: 0.35),
                              blurRadius: 18),
                        ],
                        image: (_savedPhoto == null || _savedPhoto!.isEmpty)
                            ? null
                            : DecorationImage(
                                image: MemoryImage(base64Decode(_savedPhoto!)),
                                fit: BoxFit.cover),
                      ),
                      child: (_savedPhoto == null || _savedPhoto!.isEmpty)
                          ? const Icon(Icons.person,
                              color: Colors.white38, size: 44)
                          : null,
                    ),
                  ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_savedName != null && _savedName!.isNotEmpty)
                    RichText(
                      text: TextSpan(
                        style: const TextStyle(fontFamily: 'Roboto', fontSize: 17, fontWeight: FontWeight.w400, height: 1.3, letterSpacing: 0.2),
                        children: [
                          TextSpan(text: '${_greeting()},\n', style: const TextStyle(color: Colors.white70)),
                          TextSpan(text: _savedName!, style: const TextStyle(color: _green, fontSize: 22, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    )
                  else
                    RichText(
                      text: TextSpan(
                        style: const TextStyle(fontFamily: 'Roboto', fontSize: 22, fontWeight: FontWeight.w600),
                        children: [
                          TextSpan(text: _greeting(), style: const TextStyle(color: Colors.white)),
                        ],
                      ),
                    ),
                  const SizedBox(height: 4),
                  const Text('Log in to continue to your wallet',
                      style: TextStyle(color: Colors.white54, fontSize: 14)),
                  const SizedBox(height: 16),
                  _row('Username', _usernameField()),
                  const SizedBox(height: 16),
                  _row('PIN', _pinField()),
                  const SizedBox(height: 10),
                  _keypad(),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerRight,
                    child: GestureDetector(
                      onTap: _forgot,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                        child: Text('Forgot?',
                            style: TextStyle(
                                color: _green,
                                fontSize: 16,
                                decoration: TextDecoration.underline,
                                decorationColor: _green)),
                      ),
                    ),
                  ),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.only(top: 20),
                      child: Center(
                          child: CircularProgressIndicator(color: _green)),
                    ),
                  if (saved != null) ...[
                    const SizedBox(height: 8),
                    Center(
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          Text('Not ${_mask(saved)} ? ',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600)),
                          GestureDetector(
                            onTap: _forgetPhone,
                            child: const Text('CLICK HERE',
                                style: TextStyle(
                                    color: _green,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    decoration: TextDecoration.underline,
                                    decorationColor: _green)),
                          ),
                        ],
                      ),
                    ),
                  ],
                  Offstage(
                    offstage: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                  const SizedBox(height: 8),
                  Center(
                    child: GestureDetector(
                      onTap: () => _msg('Agent locations are coming soon'),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.location_on, color: Colors.white, size: 26),
                          SizedBox(width: 6),
                          Text('Find Agents',
                              style: TextStyle(
                                  color: _green,
                                  fontSize: 17,
                                  decoration: TextDecoration.underline,
                                  decorationColor: _green)),
                        ],
                      ),
                    ),
                  ),
                      ],
                    ),
                  ),
                  Offstage(
                    offstage: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                  const SizedBox(height: 14),
                  Center(
                    child: GestureDetector(
                      onTap: () => _msg('Biometric login is coming soon'),
                      child: Column(
                        children: [
                          Container(
                            width: 84,
                            height: 84,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: _green, width: 2),
                              boxShadow: [
                                BoxShadow(
                                    color: _green.withValues(alpha: 0.35),
                                    blurRadius: 24),
                              ],
                            ),
                            child: const Icon(Icons.fingerprint,
                                color: _green, size: 48),
                          ),
                          const SizedBox(height: 8),
                          const Text('Use biometrics',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                      ],
                    ),
                  ),
                ],
                 ),
              ),
             );
            }),
          ),
          kb ? const SizedBox.shrink() : Positioned(
            left: 0,
            right: 0,
            bottom: 30,
            child: Center(
              child: GestureDetector(
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const SignupPage())),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text("Don't have an account? ",
                        style: TextStyle(color: Colors.white, fontSize: 17)),
                    Text('Sign up',
                        style: TextStyle(
                            color: _green,
                            fontSize: 18,
                            fontWeight: FontWeight.w700)),
                    SizedBox(width: 6),
                    Icon(Icons.arrow_forward, color: _green, size: 20),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height * 0.35)
      ..quadraticBezierTo(size.width * 0.25, size.height * 0.05,
          size.width * 0.55, size.height * 0.30)
      ..quadraticBezierTo(
          size.width * 0.80, size.height * 0.50, size.width, size.height * 0.12)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF16B97A), Color(0xFF062A22)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
