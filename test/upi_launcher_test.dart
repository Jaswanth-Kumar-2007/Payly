import 'package:flutter_test/flutter_test.dart';
import 'package:payly/upi_launcher.dart';

void main() {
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
