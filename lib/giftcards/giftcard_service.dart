import 'package:supabase_flutter/supabase_flutter.dart';

class GiftcardException implements Exception {
  final String message;
  GiftcardException(this.message);
  @override
  String toString() => message;
}

/// Buying and redeeming Mamash gift cards. The work is done by database
/// functions in Supabase, so the balance can never be changed from the phone.
class GiftcardService {
  SupabaseClient get _c => Supabase.instance.client;

  Future<Map<String, dynamic>> buy({required int amount, required String type}) async {
    try {
      final res = await _c.rpc('create_giftcard', params: {'p_amount': amount, 'p_type': type});
      return Map<String, dynamic>.from(res as Map);
    } on PostgrestException catch (e) {
      throw GiftcardException(e.message);
    } catch (_) {
      throw GiftcardException('Could not reach the server. Check your connection.');
    }
  }

  Future<Map<String, dynamic>> redeem(String code) async {
    try {
      final res = await _c.rpc('redeem_giftcard', params: {'p_code': code});
      return Map<String, dynamic>.from(res as Map);
    } on PostgrestException catch (e) {
      throw GiftcardException(e.message);
    } catch (_) {
      throw GiftcardException('Could not reach the server. Check your connection.');
    }
  }
}
