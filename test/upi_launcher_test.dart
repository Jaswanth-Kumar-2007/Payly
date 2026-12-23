import 'package:flutter_test/flutter_test.dart';
import 'package:payly/upi.dart';
import 'package:payly/upi_launcher.dart';

void main() {
  upiLinkTests();
  test('parses a success response', () {
    final r = UpiLauncher.parse('txnId=AXI123&responseCode=00&Status=SUCCESS&txnRef=PLY1');
    expect(r.outcome, UpiOutcome.success);
    expect(r.txnId, 'AXI123');
  });
  test('parses failure and submitted', () {
    expect(UpiLauncher.parse('Status=FAILURE&responseCode=U30').outcome, UpiOutcome.failure);
    expect(UpiLauncher.parse('Status=SUBMITTED').outcome, UpiOutcome.pending);
  });
  test('empty or odd responses are unknown (user must confirm)', () {
    expect(UpiLauncher.parse('').outcome, UpiOutcome.unknown);
    expect(UpiLauncher.parse('hello').outcome, UpiOutcome.unknown);
  });
}

void upiLinkTests() {
  group('upi link', () {
    test('spaces become %20, never +', () {
      final u = buildUpiUri(vpa: 'ravi@okhdfc', name: 'Ravi Kumar', amount: 250, note: 'lunch with team');
      expect(u, 'upi://pay?pa=ravi@okhdfc&pn=Ravi%20Kumar&am=250.00&cu=INR&tn=lunch%20with%20team');
      expect(u.contains('+'), false);
    });
    test('person-to-person gets no made-up reference, note cut to 50', () {
      final u = buildUpiUri(vpa: 'a@paytm', name: 'A', amount: 1.5, note: 'x' * 80);
      expect(u.contains('tr='), false);
      expect(Uri.parse(u).queryParameters['tn']!.length, 50);
      expect(Uri.parse(u).queryParameters['am'], '1.50');
    });
    test('merchant QR parameters survive', () {
      final p = UpiPayee.parse('upi://pay?pa=shop@ybl&pn=My%20Shop&mc=5411&tr=ORD123&sign=abc%3D%3D')!;
      expect(p.isMerchant, true);
      final u = buildUpiUri(vpa: p.vpa, name: p.name, amount: 99, txnRef: p.extra['tr'], extra: p.extra);
      final q = Uri.parse(u).queryParameters;
      expect(q['mc'], '5411');
      expect(q['tr'], 'ORD123');
      expect(q['sign'], 'abc==');
      expect(q['pn'], 'My Shop');
    });
    test('apps that answer with separate extras', () {
      expect(UpiLauncher.parse('Status=SUCCESS&txnId=T1&responseCode=00').outcome, UpiOutcome.success);
      expect(UpiLauncher.parse('txnId=T2&txnRef=R&Status=FAILURE').outcome, UpiOutcome.failure);
      expect(UpiLauncher.parse('responseCode=00&txnRef=R9').outcome, UpiOutcome.success);
      expect(UpiLauncher.parse('Status=SUBMITTED').outcome, UpiOutcome.pending);
      expect(UpiLauncher.parse('txnRef=R9&Status=SUCCESS').txnId, 'R9');
    });
  });
}
