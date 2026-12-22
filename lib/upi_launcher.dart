import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// What the UPI app told us after the user came back.
enum UpiOutcome { success, failure, pending, unknown, noApp }

class UpiResult {
  final UpiOutcome outcome;
  final String? txnId; // bank reference (UTR) when the app reports one
  const UpiResult(this.outcome, {this.txnId});
}

/// Opens the user's UPI app and waits for its result.
/// Some apps (PhonePe included) return nothing when the user taps back or the app doesn't
/// report a status; that case is [UpiOutcome.unknown] and the user is asked to confirm.
class UpiLauncher {
  static const _ch = MethodChannel('payly/upi');

  static Future<UpiResult> pay(String uri) async {
    try {
      final r = Map<String, dynamic>.from(await _ch.invokeMethod('pay', {'uri': uri}) as Map);
      final st = r['status'];
      if (st == 'NOAPP') return const UpiResult(UpiOutcome.noApp);
      return parse((r['response'] ?? '') as String);
    } on MissingPluginException {
      final ok = await launchUrl(Uri.parse(uri), mode: LaunchMode.externalApplication).catchError((_) => false);
      return UpiResult(ok ? UpiOutcome.unknown : UpiOutcome.noApp);
    } catch (_) {
      return const UpiResult(UpiOutcome.unknown);
    }
  }

  /// Parses "txnId=..&responseCode=00&Status=SUCCESS&txnRef=.." returned by UPI apps.
  static UpiResult parse(String response) {
    if (response.trim().isEmpty) return const UpiResult(UpiOutcome.unknown);
    final m = <String, String>{};
    for (final part in response.split('&')) {
      final i = part.indexOf('=');
      if (i > 0) m[part.substring(0, i).trim().toLowerCase()] = part.substring(i + 1).trim();
    }
    final st = (m['status'] ?? (response.contains('=') ? '' : response)).toLowerCase();
    final id = m['txnid'] ?? m['approvalrefno'];
    if (st.contains('success')) return UpiResult(UpiOutcome.success, txnId: id);
    if (st.contains('fail')) return UpiResult(UpiOutcome.failure, txnId: id);
    if (st.contains('submit') || st.contains('pending')) return UpiResult(UpiOutcome.pending, txnId: id);
    return const UpiResult(UpiOutcome.unknown);
  }
}
