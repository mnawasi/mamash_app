import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Supabase project. The publishable key is safe inside the app: what it can
// do is decided by the Row Level Security rules in the database.
const String kSupabaseUrl = 'https://bbzxtsosmbspcppjqcii.supabase.co';
const String kSupabaseKey = 'sb_publishable_9bYWzx7FshyJlxKl2mi-3A_jjYPuj_0';

/// Keeps a Supabase session next to the existing Firebase one while the app
/// is being moved over. Every call is best-effort and never throws, so a
/// Supabase problem can never block a user from logging in.
class SupaBridge {
  static bool ready = false;

  static SupabaseClient get client => Supabase.instance.client;

  static Future<void> init() async {
    try {
      await Supabase.initialize(url: kSupabaseUrl, anonKey: kSupabaseKey);
      ready = true;
    } catch (e) {
      debugPrint('Supabase init failed: $e');
    }
  }

  /// Signs in to Supabase with the same email + PIN. If this user has no
  /// Supabase account yet (accounts made before the move), one is created.
  static Future<bool> ensureSignedIn({
    required String email,
    required String pin,
    String? name,
    String? phone,
  }) async {
    if (!ready) return false;
    try {
      return await _run(email, pin, name, phone)
          .timeout(const Duration(seconds: 12));
    } catch (e) {
      debugPrint('Supabase sign-in skipped: $e');
      return false;
    }
  }

  static Future<bool> _run(
      String email, String pin, String? name, String? phone) async {
    final auth = client.auth;
    try {
      await auth.signInWithPassword(email: email, password: pin);
    } on AuthException {
      final r = await auth.signUp(email: email, password: pin);
      if (r.session == null) return false; // email confirmation still ON
    }
    final user = auth.currentUser;
    if (user == null) return false;
    await client.from('profiles').upsert({
      'id': user.id,
      'email': email,
      if (name != null && name.trim().isNotEmpty) 'full_name': name.trim(),
      if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
    });
    return true;
  }

  static Future<void> signOut() async {
    try {
      await client.auth.signOut();
    } catch (_) {}
  }
}
