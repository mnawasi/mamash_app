import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

SupabaseClient get _sb => Supabase.instance.client;

/// Turns a value into plain JSON-safe data (dates become text).
dynamic _plain(dynamic v) {
  if (v is DateTime) return v.toUtc().toIso8601String();
  if (v is Map) {
    return {for (final e in v.entries) e.key.toString(): _plain(e.value)};
  }
  if (v is Iterable) return [for (final x in v) _plain(x)];
  return v;
}

num _num(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);

String _newId() {
  final r = Random.secure();
  return DateTime.now().microsecondsSinceEpoch.toRadixString(36) +
      r.nextInt(0x7fffffff).toRadixString(36);
}

/// Replacement for the old Firestore calls. Data comes back in the same
/// shape the pages already expect (same field names).
class MamashDb {
  static String? get uid => _sb.auth.currentUser?.id;

  // Old field name -> Supabase column on `profiles`
  static const Map<String, String> _cols = {
    'fullName': 'full_name',
    'email': 'email',
    'phone': 'phone',
    'country': 'country',
    'currency': 'currency',
    'gender': 'gender',
    'dateOfBirth': 'date_of_birth',
    'address': 'address',
    'accountNumber': 'account_number',
    'dollarAccountNumber': 'dollar_account_number',
    'referralCode': 'invite_code',
    'invitedByCode': 'invited_by_code',
  };
  static const Map<String, String> _alias = {
    'name': 'fullName',
    'phoneNumber': 'phone',
  };
  // Only the server may change these.
  static const Set<String> _readOnly = {
    'id', 'createdAt', 'tier', 'verified', 'kycVerified', 'isVerified',
    'tier3Status', 'kycStatus',
  };

  static Map<String, dynamic> _fromRow(Map<String, dynamic> r) {
    final out = <String, dynamic>{};
    final extra = r['data'];
    if (extra is Map) out.addAll(Map<String, dynamic>.from(extra));
    _cols.forEach((k, col) {
      final v = r[col];
      if (v != null) out[k] = v;
    });
    if (out['fullName'] != null) out['name'] = out['fullName'];
    if (out['phone'] != null) out['phoneNumber'] = out['phone'];
    final verified = r['verified'] == true;
    out['verified'] = verified;
    out['kycVerified'] = verified;
    out['isVerified'] = verified;
    out['tier'] = r['tier'] ?? 1;
    if (r['kyc_status'] != null) out['kycStatus'] = r['kyc_status'];
    if (r['tier3_status'] != null) out['tier3Status'] = r['tier3_status'];
    final ca = r['created_at'];
    if (ca is String) out['createdAt'] = DateTime.tryParse(ca)?.toLocal();
    out['id'] = r['id'];
    return out;
  }

  /// My profile as one map (same keys the Firestore document had).
  static Future<Map<String, dynamic>> getUser() async {
    final id = uid;
    if (id == null) return {};
    try {
      final r = await _sb.from('profiles').select().eq('id', id).maybeSingle();
      return r == null ? {} : _fromRow(r);
    } catch (e) {
      debugPrint('getUser failed: $e');
      return {};
    }
  }

  /// Live version of [getUser].
  static Stream<Map<String, dynamic>> userStream() {
    final id = uid;
    if (id == null) return Stream<Map<String, dynamic>>.empty();
    return _sb
        .from('profiles')
        .stream(primaryKey: ['id'])
        .eq('id', id)
        .map((rows) => rows.isEmpty ? <String, dynamic>{} : _fromRow(rows.first));
  }

  /// Like Firestore set(..., merge: true) on my profile.
  static Future<void> mergeUser(Map<String, dynamic> fields) async {
    final id = uid;
    if (id == null) throw StateError('Please sign in first');
    final cols = <String, dynamic>{};
    final extra = <String, dynamic>{};
    fields.forEach((k0, v) {
      final k = _alias[k0] ?? k0;
      if (_readOnly.contains(k)) return;
      final col = _cols[k];
      if (col != null) {
        cols[col] = _plain(v);
      } else {
        extra[k] = _plain(v);
      }
    });
    if (cols.isNotEmpty) {
      await _sb.from('profiles').update(cols).eq('id', id);
    }
    if (extra.isNotEmpty) {
      await _sb.rpc('merge_profile_data', params: {'p_patch': extra});
    }
  }

  static Map<String, dynamic> _walletFromRow(Map<String, dynamic> r) {
    final out = <String, dynamic>{};
    final x = r['extra'];
    if (x is Map) out.addAll(Map<String, dynamic>.from(x));
    out['ngn'] = _num(r['ngn']);
    out['usd'] = _num(r['usd']);
    return out;
  }

  /// My wallet balances: {'ngn': .., 'usd': ..}
  static Future<Map<String, dynamic>> getWallet() async {
    final id = uid;
    if (id == null) return {};
    try {
      final r =
          await _sb.from('wallets').select().eq('user_id', id).maybeSingle();
      return r == null ? {} : _walletFromRow(r);
    } catch (e) {
      debugPrint('getWallet failed: $e');
      return {};
    }
  }

  static Stream<Map<String, dynamic>> walletStream() {
    final id = uid;
    if (id == null) return Stream<Map<String, dynamic>>.empty();
    return _sb
        .from('wallets')
        .stream(primaryKey: ['user_id'])
        .eq('user_id', id)
        .map((rows) =>
            rows.isEmpty ? <String, dynamic>{} : _walletFromRow(rows.first));
  }

  /// A per-user list, e.g. MamashDb.docs('contacts').
  static DocStore docs(String kind) => DocStore(kind);
}

/// Small lists that used to be Firestore sub-collections.
class DocStore {
  final String kind;
  DocStore(this.kind);

  Map<String, dynamic> _fromRow(Map<String, dynamic> r) {
    final out = <String, dynamic>{};
    final d = r['data'];
    if (d is Map) out.addAll(Map<String, dynamic>.from(d));
    out['id'] = r['doc_id'];
    final ca = r['created_at'];
    if (ca is String) out['createdAt'] = DateTime.tryParse(ca)?.toLocal();
    return out;
  }

  /// Add a new item, returns its id.
  Future<String> add(Map<String, dynamic> data) async {
    final id = MamashDb.uid;
    if (id == null) throw StateError('Please sign in first');
    final docId = _newId();
    await _sb.from('user_docs').insert({
      'user_id': id,
      'kind': kind,
      'doc_id': docId,
      'data': _plain(data),
    });
    return docId;
  }

  /// Create or replace an item with a known id. merge: true keeps old fields.
  Future<void> set(String docId, Map<String, dynamic> data,
      {bool merge = false}) async {
    final id = MamashDb.uid;
    if (id == null) throw StateError('Please sign in first');
    var body = <String, dynamic>{..._plain(data) as Map<String, dynamic>};
    if (merge) {
      final cur = await get(docId);
      if (cur != null) {
        cur.remove('id');
        cur.remove('createdAt');
        body = {...cur, ...body};
      }
    }
    await _sb.from('user_docs').upsert({
      'user_id': id,
      'kind': kind,
      'doc_id': docId,
      'data': body,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'user_id,kind,doc_id');
  }

  Future<Map<String, dynamic>?> get(String docId) async {
    final id = MamashDb.uid;
    if (id == null) return null;
    final r = await _sb
        .from('user_docs')
        .select()
        .eq('user_id', id)
        .eq('kind', kind)
        .eq('doc_id', docId)
        .maybeSingle();
    return r == null ? null : _fromRow(r);
  }

  Future<List<Map<String, dynamic>>> list(
      {int? limit, bool newestFirst = true}) async {
    final id = MamashDb.uid;
    if (id == null) return [];
    final ordered = _sb
        .from('user_docs')
        .select()
        .eq('user_id', id)
        .eq('kind', kind)
        .order('created_at', ascending: !newestFirst);
    final rows = await (limit == null ? ordered : ordered.limit(limit));
    return [for (final r in rows) _fromRow(r)];
  }

  /// Live list, newest first.
  Stream<List<Map<String, dynamic>>> stream() {
    final id = MamashDb.uid;
    if (id == null) {
      return Stream<List<Map<String, dynamic>>>.value(const []);
    }
    return _sb
        .from('user_docs')
        .stream(primaryKey: ['id'])
        .eq('user_id', id)
        .order('created_at', ascending: false)
        .map((rows) => [
              for (final r in rows)
                if (r['kind'] == kind) _fromRow(r)
            ]);
  }

  /// Live single item (null when it does not exist).
  Stream<Map<String, dynamic>?> streamOne(String docId) {
    return stream().map((list) {
      for (final d in list) {
        if (d['id'] == docId) return d;
      }
      return null;
    });
  }

  Future<void> delete(String docId) async {
    final id = MamashDb.uid;
    if (id == null) return;
    await _sb
        .from('user_docs')
        .delete()
        .eq('user_id', id)
        .eq('kind', kind)
        .eq('doc_id', docId);
  }
}
