import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Parsing and building standard NPCI UPI deep links (upi://pay?...).
/// Works for QR codes from any UPI app (PhonePe, GPay, Paytm, bank apps...).
class UpiPayee {
  final String vpa; // pa
  final String name; // pn
  final double? amount; // am
  final String? note; // tn

  /// Other parameters of a scanned QR (mc, tr, tid, url, mode, orgid, sign ...). Merchant QR codes can be signed,
  /// so they are passed to the UPI app exactly as scanned.
  final Map<String, String> extra;

  const UpiPayee({required this.vpa, required this.name, this.amount, this.note, this.extra = const {}});

  /// A merchant QR carries a merchant code. Those payments must keep the QR's own reference.
  bool get isMerchant => (extra['mc'] ?? '').isNotEmpty || (extra['sign'] ?? '').isNotEmpty;

  /// Returns null if [raw] is not a valid UPI payment link.
  static UpiPayee? parse(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'upi') return null;
    final q = uri.queryParameters;
    final pa = q['pa'];
    if (pa == null || !isValidVpa(pa)) return null;
    const keep = {'mc', 'tr', 'tid', 'url', 'mode', 'orgid', 'sign', 'purpose', 'cu'};
    return UpiPayee(
      vpa: pa.trim(),
      name: (q['pn'] ?? pa).trim(),
      amount: double.tryParse(q['am'] ?? ''),
      note: q['tn'],
      extra: {for (final e in q.entries) if (keep.contains(e.key.toLowerCase()) && e.value.isNotEmpty) e.key.toLowerCase(): e.value},
    );
  }

  static final _vpaRe = RegExp(r'^[a-zA-Z0-9.\-_]{2,256}@[a-zA-Z]{2,64}$');
  static bool isValidVpa(String v) => _vpaRe.hasMatch(v);
}

/// Builds the standard NPCI deep link. Values are percent-encoded (a space is %20, never "+": several apps
/// show a "+" literally or reject the request). The note is cut to 50 characters, the NPCI limit.
/// [txnRef] is added only for merchant payments; a made-up reference on a person-to-person payment makes
/// some apps (Paytm, BHIM, Navi) refuse it.
String buildUpiUri({
  required String vpa,
  required String name,
  double? amount,
  String? note,
  String? txnRef,
  Map<String, String> extra = const {},
}) {
  String enc(String v) => Uri.encodeComponent(v);
  final n = (note ?? '').trim();
  final tn = n.runes.length > 50 ? String.fromCharCodes(n.runes.take(50)) : n;
  final p = <String>[
    'pa=${vpa.trim()}',
    'pn=${enc(name.trim().isEmpty ? vpa.trim() : name.trim())}',
    if (amount != null && amount > 0) 'am=${amount.toStringAsFixed(2)}',
    'cu=INR',
    if (tn.isNotEmpty) 'tn=${enc(tn)}',
    if (txnRef != null && txnRef.isNotEmpty) 'tr=${enc(txnRef)}',
    for (final e in extra.entries)
      if (!const {'pa', 'pn', 'am', 'cu', 'tn', 'tr'}.contains(e.key)) '${e.key}=${enc(e.value)}',
  ];
  return 'upi://pay?${p.join('&')}';
}

/// Remembers names learned from scanned QR codes, so typing the same UPI ID later shows the name.
class VpaNames {
  static const _key = 'vpa_names';
  static Future<Map<String, dynamic>> _load() async {
    final p = await SharedPreferences.getInstance();
    try {
      return jsonDecode(p.getString(_key) ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  static Future<void> save(String vpa, String name) async {
    if (name.trim().isEmpty || name.trim().toLowerCase() == vpa.toLowerCase()) return;
    final m = await _load();
    m[vpa.toLowerCase()] = name.trim();
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(m));
  }

  static Future<String?> get(String vpa) async => (await _load())[vpa.toLowerCase()] as String?;
}
