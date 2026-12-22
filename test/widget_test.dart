import 'package:flutter_test/flutter_test.dart';
import 'package:payly/upi.dart';

void main() {
  test('parses a standard UPI QR', () {
    final p = UpiPayee.parse('upi://pay?pa=shop@ybl&pn=My%20Shop&am=120.50&cu=INR&tn=Tea');
    expect(p, isNotNull);
    expect(p!.vpa, 'shop@ybl');
    expect(p.name, 'My Shop');
    expect(p.amount, 120.5);
    expect(p.note, 'Tea');
  });

  test('rejects non-UPI data', () {
    expect(UpiPayee.parse('https://example.com'), isNull);
    expect(UpiPayee.parse('upi://pay?pn=NoVpa'), isNull);
  });

  test('build then parse round-trips', () {
    final uri = buildUpiUri(vpa: 'a.b@okaxis', name: 'A B', amount: 10, note: 'hi there');
    final p = UpiPayee.parse(uri)!;
    expect(p.vpa, 'a.b@okaxis');
    expect(p.name, 'A B');
    expect(p.amount, 10.0);
  });
}
