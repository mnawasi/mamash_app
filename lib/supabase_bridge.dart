import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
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
      await Supabase.initialize(url: kSupabaseUrl, publishableKey: kSupabaseKey);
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
    Map<String, dynamic>? extra,
  }) async {
    if (!ready) return false;
    try {
      return await _run(email, pin, name, phone, extra)
          .timeout(const Duration(seconds: 12));
    } catch (e) {
      debugPrint('Supabase sign-in skipped: $e');
      return false;
    }
  }

  /// Turns a Firebase user document into the matching Supabase profile columns.
  static Map<String, dynamic> fromFirestore(Map<String, dynamic>? d) {
    if (d == null) return {};
    String? t(String k) {
      final v = d[k];
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    // Keep the real sign-up date and time from the old account.
    final ts = d['createdAt'];
    final created =
        ts is Timestamp ? ts.toDate().toUtc().toIso8601String() : null;
    return {
      'created_at': created,
      'country': t('country'),
      'currency': t('currency'),
      'gender': t('gender'),
      'date_of_birth': t('dateOfBirth'),
      'address': t('address'),
      'account_number': t('accountNumber'),
      'dollar_account_number': t('dollarAccountNumber'),
      'invite_code': t('referralCode'),
      'invited_by_code': t('invitedByCode'),
    };
  }

  static Future<bool> _run(String email, String pin, String? name,
      String? phone, Map<String, dynamic>? extra) async {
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
      if (extra != null)
        for (final e in extra.entries)
          if (e.value != null && e.value.toString().trim().isNotEmpty)
            e.key: e.value,
    });
    return true;
  }

  /// Updates fields on my own profile row (best-effort, never throws).
  static Future<void> updateProfile(Map<String, dynamic> values) async {
    if (!ready) return;
    try {
      final u = client.auth.currentUser;
      if (u == null) return;
      final clean = {
        for (final e in values.entries)
          if (e.value != null) e.key: e.value
      };
      if (clean.isEmpty) return;
      await client.from('profiles').update(clean).eq('id', u.id);
    } catch (e) {
      debugPrint('Supabase profile update skipped: $e');
    }
  }

  static Future<void> signOut() async {
    try {
      await client.auth.signOut();
    } catch (_) {}
  }
}
