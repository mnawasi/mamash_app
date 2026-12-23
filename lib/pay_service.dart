import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'country_config.dart';
import 'receipt_page.dart';
import 'tx_pin.dart';

/// The wallet currency code for a country name (Nigeria -> NGN, Ghana -> GHS ...).
String currencyForCountry(String countryName) {
  for (final c in CountryConfig.all) {
    if (c.name == countryName) return c.currencyCode;
  }
  return CountryConfig.current.currencyCode;
}

bool _paying = false;

void _snack(BuildContext context, String t) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
}

/// Asks for the 4-digit PIN, then pays on the server (PIN check, balance check,
/// wallet debit, history and notification in one step) and shows the receipt.
/// Returns true when the payment went through.
Future<bool> payService(
  BuildContext context, {
  required String kind,
  required String title,
  String subtitle = '',
  required num amount,
  required String currency,
  Map<String, String> details = const {},
}) async {
  if (_paying) return false;
  final pin = await askTxPin(context);
  if (pin == null || !context.mounted) return false;
  _paying = true;
  try {
    final res = await Supabase.instance.client.rpc('pay_service', params: {
      'p_kind': kind,
      'p_title': title,
      'p_subtitle': subtitle,
      'p_amount': amount,
      'p_currency': currency,
      'p_details': details,
      'p_pin': pin,
    });
    if (!context.mounted) return false;
    if (res is Map && res['ok'] == true) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => PaymentReceiptPage(data: Map<String, dynamic>.from(res))),
      );
      return true;
    }
    _snack(context, (res is Map ? res['error'] : null)?.toString() ?? 'Payment failed');
  } on PostgrestException catch (e) {
    if (context.mounted) _snack(context, e.message);
  } catch (_) {
    if (context.mounted) _snack(context, 'Could not complete the payment. Check your connection and try again.');
  } finally {
    _paying = false;
  }
  return false;
}

/// Pays a bill (electricity, internet, water, education, insurance) from the wallet.
/// The server checks the PIN and balance, takes the money, saves the order and the
/// history entry, and returns a receipt. The order starts as "pending".
Future<bool> payBill(
  BuildContext context, {
  required String category,
  required String provider,
  required String number,
  required num amount,
  required String currency,
  String note = '',
  String meterType = '',
}) async {
  if (_paying) return false;
  final pin = await askTxPin(context);
  if (pin == null || !context.mounted) return false;
  _paying = true;
  try {
    final res = await Supabase.instance.client.rpc('pay_bill', params: {
      'p_category': category,
      'p_provider': provider,
      'p_number': number,
      'p_amount': amount,
      'p_currency': currency,
      'p_note': note,
      'p_meter_type': meterType,
      'p_pin': pin,
    });
    if (!context.mounted) return false;
    if (res is Map && res['ok'] == true) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => PaymentReceiptPage(data: Map<String, dynamic>.from(res))),
      );
      return true;
    }
    _snack(context, (res is Map ? res['error'] : null)?.toString() ?? 'Payment failed');
  } on PostgrestException catch (e) {
    if (context.mounted) _snack(context, e.message);
  } catch (_) {
    if (context.mounted) _snack(context, 'Could not complete the payment. Check your connection and try again.');
  } finally {
    _paying = false;
  }
  return false;
}
