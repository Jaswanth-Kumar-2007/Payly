/// Parsing and building standard NPCI UPI deep links (upi://pay?...).
/// Works for QR codes from any UPI app (PhonePe, GPay, Paytm, bank apps...).
class UpiPayee {
  final String vpa; // pa
  final String name; // pn
  final double? amount; // am
  final String? note; // tn

  const UpiPayee({required this.vpa, required this.name, this.amount, this.note});

  /// Returns null if [raw] is not a valid UPI payment link.
  static UpiPayee? parse(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'upi') return null;
    final q = uri.queryParameters;
    final pa = q['pa'];
    if (pa == null || !isValidVpa(pa)) return null;
    return UpiPayee(
      vpa: pa,
      name: (q['pn'] ?? pa).trim(),
      amount: double.tryParse(q['am'] ?? ''),
      note: q['tn'],
    );
  }

  static final _vpaRe = RegExp(r'^[a-zA-Z0-9.\-_]{2,256}@[a-zA-Z]{2,64}$');
  static bool isValidVpa(String v) => _vpaRe.hasMatch(v);
}

String buildUpiUri({
  required String vpa,
  required String name,
  double? amount,
  String? note,
  String? txnRef,
}) {
  final params = <String, String>{
    'pa': vpa,
    'pn': name,
    'am': ?amount?.toStringAsFixed(2),
    'cu': 'INR',
    if (note != null && note.isNotEmpty) 'tn': note,
    'tr': ?txnRef,
  };
  return Uri(scheme: 'upi', host: 'pay', queryParameters: params).toString();
}
