import 'package:supabase_flutter/supabase_flutter.dart';

/// The signed-in user (replacement for FirebaseAuth.instance.currentUser).
class AppUser {
  final String uid;
  final String? email;
  final String? displayName;
  const AppUser(this.uid, this.email, this.displayName);
}

class AppAuth {
  static AppUser? get currentUser {
    final u = Supabase.instance.client.auth.currentUser;
    if (u == null) return null;
    final meta = u.userMetadata;
    final name = meta == null ? null : meta['full_name'] as String?;
    return AppUser(u.id, u.email, name);
  }

  static bool get signedIn => currentUser != null;
}
