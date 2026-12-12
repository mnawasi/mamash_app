import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'login_page.dart';

/// Shown until the user has verified an email OR a phone number (one is enough).
class VerifyContactPage extends StatefulWidget {
  final VoidCallback onVerified;
  const VerifyContactPage({super.key, required this.onVerified});

  @override
  State<VerifyContactPage> createState() => _VerifyContactPageState();
}

class _VerifyContactPageState extends State<VerifyContactPage> {
  static const Color _bg = Color(0xFF030D0B);
  static const Color _panel = Color(0xFF0A1715);
  static const Color _green = Color(0xFF1FE5A0);
  static const Color _line = Color(0xFF1A3A33);

  final _phone = TextEditingController();
  final _code = TextEditingController();
  String? _verificationId;
  bool _emailSent = false;
  bool _busy = false;

  User? get _user => FirebaseAuth.instance.currentUser;

  @override
  void initState() {
    super.initState();
    _prefillPhone();
  }

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  void _msg(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _prefillPhone() async {
    final u = _user;
    if (u == null) return;
    try {
      final d = (await FirebaseFirestore.instance.collection('users').doc(u.uid).get()).data();
      final p = (d?['phoneNumber'] ?? d?['phone']);
      if (p is String && mounted) _phone.text = p.trim();
    } catch (_) {}
  }

  Future<void> _sendEmail() async {
    final u = _user;
    if (u == null) return;
    setState(() => _busy = true);
    try {
      await u.sendEmailVerification();
      if (mounted) setState(() => _emailSent = true);
      _msg('Verification link sent to ${u.email}. Check your inbox and spam.');
    } on FirebaseAuthException catch (e) {
      _msg(e.code == 'too-many-requests' ? 'Too many requests. Wait a few minutes and try again.' : 'Could not send the email. Try again.');
    } catch (_) {
      _msg('Could not send the email. Check your connection.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkEmail() async {
    setState(() => _busy = true);
    try {
      await _user?.reload();
      final u = _user;
      if (u != null && (u.emailVerified || u.phoneNumber != null)) {
        widget.onVerified();
        return;
      }
      _msg('Not verified yet. Open the link in your email first.');
    } catch (_) {
      _msg('Could not check. Check your connection.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendSms() async {
    final number = _phone.text.replaceAll(' ', '').trim();
    if (!RegExp(r'^\+\d{8,15}$').hasMatch(number)) return _msg('Enter your phone number with country code, like +2348012345678');
    setState(() => _busy = true);
    await FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber: number,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (cred) => _link(cred),
      verificationFailed: (e) {
        if (!mounted) return;
        setState(() => _busy = false);
        _msg(e.code == 'too-many-requests'
            ? 'Too many attempts. Try again later or use email.'
            : 'Could not send the SMS. Use email instead.');
      },
      codeSent: (id, _) {
        if (!mounted) return;
        setState(() {
          _verificationId = id;
          _busy = false;
        });
        _msg('Code sent by SMS');
      },
      codeAutoRetrievalTimeout: (id) => _verificationId = id,
    );
  }

  Future<void> _confirmSms() async {
    final id = _verificationId;
    final sms = _code.text.trim();
    if (id == null) return _msg('Send the code first');
    if (sms.length != 6) return _msg('Enter the 6-digit code');
    setState(() => _busy = true);
    await _link(PhoneAuthProvider.credential(verificationId: id, smsCode: sms));
  }

  Future<void> _link(PhoneAuthCredential cred) async {
    final u = _user;
    if (u == null) return;
    try {
      await u.linkWithCredential(cred);
    } on FirebaseAuthException catch (e) {
      if (e.code != 'provider-already-linked') {
        if (mounted) setState(() => _busy = false);
        _msg(e.code == 'credential-already-in-use'
            ? 'This phone number is already used on another account.'
            : e.code == 'invalid-verification-code'
                ? 'Wrong code. Try again.'
                : 'Could not verify the phone. Use email instead.');
        return;
      }
    }
    try {
      await u.reload();
    } catch (_) {}
    if (mounted) widget.onVerified();
  }

  Future<void> _logout() async {
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginPage()), (_) => false);
  }

  Widget _card(IconData icon, String title, String sub, List<Widget> body) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: _line)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, color: _green, size: 28),
              const SizedBox(width: 12),
              Expanded(child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800))),
            ]),
            const SizedBox(height: 6),
            Text(sub, style: const TextStyle(color: Color(0xFFB5C4C0), fontSize: 13.5, height: 1.35)),
            const SizedBox(height: 12),
            ...body,
          ],
        ),
      );

  Widget _btn(String label, VoidCallback? onTap, {bool outline = false}) => SizedBox(
        width: double.infinity,
        height: 48,
        child: outline
            ? OutlinedButton(
                onPressed: onTap,
                style: OutlinedButton.styleFrom(side: const BorderSide(color: _green), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
                child: Text(label, style: const TextStyle(color: _green, fontWeight: FontWeight.w700)))
            : ElevatedButton(
                onPressed: onTap,
                style: ElevatedButton.styleFrom(backgroundColor: _green, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
                child: Text(label, style: const TextStyle(color: Color(0xFF04201A), fontWeight: FontWeight.w800))),
      );

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF8FA39E)),
        filled: true,
        fillColor: const Color(0xFF0C1C1A),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _line)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _green)),
      );

  @override
  Widget build(BuildContext context) {
    final email = _user?.email ?? 'your email';
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 28),
          children: [
            const Icon(Icons.verified_user, color: _green, size: 54),
            const SizedBox(height: 10),
            const Text('Verify your account',
                textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Verify with your email OR your phone number. One is enough.',
                textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFB5C4C0), fontSize: 14.5)),
            const SizedBox(height: 22),
            _card(Icons.mail_outline, 'Verify with email', 'We send a link to $email. Open it, then come back and tap the second button.', [
              _btn(_emailSent ? 'Send the link again' : 'Send verification link', _busy ? null : _sendEmail, outline: _emailSent),
              const SizedBox(height: 10),
              _btn('I have verified my email', _busy ? null : _checkEmail),
            ]),
            _card(Icons.phone_outlined, 'Verify with phone', 'We send a 6-digit code by SMS to your number.', [
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                style: const TextStyle(color: Colors.white),
                decoration: _dec('+2348012345678'),
              ),
              const SizedBox(height: 10),
              _btn(_verificationId == null ? 'Send code' : 'Send code again', _busy ? null : _sendSms, outline: _verificationId != null),
              if (_verificationId != null) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  style: const TextStyle(color: Colors.white, letterSpacing: 4),
                  decoration: _dec('6-digit code').copyWith(counterText: ''),
                ),
                const SizedBox(height: 10),
                _btn('Verify phone', _busy ? null : _confirmSms),
              ],
            ]),
            if (_busy) const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator(color: _green))),
            TextButton(onPressed: _logout, child: const Text('Log out', style: TextStyle(color: Color(0xFFB5C4C0)))),
          ],
        ),
      ),
    );
  }
}
