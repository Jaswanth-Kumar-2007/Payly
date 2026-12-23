import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// What the UPI app told us after the user came back.
enum UpiOutcome { success, failure, pending, unknown, noApp }

class UpiResult {
  final UpiOutcome outcome;
  final String? txnId; // bank reference (UTR) when the app reports one
  const UpiResult(this.outcome, {this.txnId});
}

/// A UPI app installed on this phone (PhonePe, Paytm, Navi, Google Pay, BHIM ...).
class UpiApp {
  final String package, label;
  final Uint8List? icon;
  const UpiApp(this.package, this.label, this.icon);
}

/// Opens one specific UPI app and waits for its result. Apps that report nothing
/// (PhonePe often) give [UpiOutcome.unknown]; the caller then asks the user to confirm.
class UpiLauncher {
  static const _ch = MethodChannel('payly/upi');

  /// Apps on this phone that can handle upi://pay, most popular first.
  static Future<List<UpiApp>> installedApps() async {
    try {
      final l = await _ch.invokeMethod<List<dynamic>>('apps') ?? [];
      return [
        for (final m in l)
          UpiApp((m as Map)['package'] as String, m['label'] as String, (m['icon'] as String?)?.isNotEmpty == true ? base64Decode(m['icon'] as String) : null),
      ];
    } catch (_) {
      return [];
    }
  }

  /// [package] opens exactly that app (no system chooser, which can lose the result).
  static Future<UpiResult> pay(String uri, {String? package}) async {
    try {
      final r = Map<String, dynamic>.from(await _ch.invokeMethod('pay', {'uri': uri, 'package': package}) as Map);
      if (r['status'] == 'NOAPP') return const UpiResult(UpiOutcome.noApp);
      if (r['status'] == 'BUSY') return const UpiResult(UpiOutcome.unknown);
      return parse((r['response'] ?? '') as String);
    } on MissingPluginException {
      final ok = await launchUrl(Uri.parse(uri), mode: LaunchMode.externalApplication).catchError((_) => false);
      return UpiResult(ok ? UpiOutcome.unknown : UpiOutcome.noApp);
    } catch (_) {
      return const UpiResult(UpiOutcome.unknown);
    }
  }

  /// Parses "txnId=..&responseCode=00&Status=SUCCESS&txnRef=.." (what the apps return, in any key case).
  static UpiResult parse(String response) {
    if (response.trim().isEmpty) return const UpiResult(UpiOutcome.unknown);
    final m = <String, String>{};
    for (final part in response.split('&')) {
      final i = part.indexOf('=');
      if (i > 0) m[part.substring(0, i).trim().toLowerCase()] = Uri.decodeComponent(part.substring(i + 1).trim().replaceAll('+', ' '));
    }
    final code = m['responsecode'] ?? '';
    final st = (m['status'] ?? m['txnstatus'] ?? (response.contains('=') ? '' : response)).toLowerCase();
    final id = [m['txnid'], m['approvalrefno'], m['txnref'], m['utr']].firstWhere((e) => e != null && e.isNotEmpty, orElse: () => null);
    if (st.contains('success')) return UpiResult(UpiOutcome.success, txnId: id);
    if (st.contains('fail') || st.contains('declin') || st.contains('cancel')) return UpiResult(UpiOutcome.failure, txnId: id);
    if (st.contains('submit') || st.contains('pending') || st.contains('process')) return UpiResult(UpiOutcome.pending, txnId: id);
    // Some apps send only a response code: "00" is NPCI's success code.
    if (st.isEmpty && code == '00') return UpiResult(UpiOutcome.success, txnId: id);
    return const UpiResult(UpiOutcome.unknown);
  }
}
