import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/services/booking_review_filter.dart';

void main() {
  test('only valid receipts within the group total can be verified', () {
    for (final input in ['0','-1','6000.01','10.456','1e3','','NaN']) {
      expect(validReceipt(input, 6000), isNull);
    }
    expect(validReceipt('3000.50',6000),3000.5);
    expect(validReceipt('6000',6000),6000);
    expect(verifiedReceipt({'amount_paid':2500}),2500);
  });
}
