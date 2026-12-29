import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/widgets/business_report.dart';

void main() {
  test(
    'reopened report retains numeric values and fields missing in the first record',
    () {
      final book = buildJourneyWorkbook('Week', 'All trips', 'Android', {
        'Trip value': [
          {'label': 'A', 'bookings': 1},
          {'label': 'B', 'bookings': 2, 'verified_inr': 5998.50},
          {'label': 'C', 'bookings': 1, 'verified_inr': 7000},
        ],
        'No records': [],
      });
      final saved = Excel.decodeBytes(book.encode()!);
      expect(
        saved['Summary'].rows.first[2]!.value.toString(),
        contains('Journey device only'),
      );
      expect(
        saved['Summary'].rows.first[3]!.value.toString(),
        contains('all devices'),
      );
      final rows = saved['Trip value'].rows;
      expect(rows[0][2]!.value.toString(), 'verified_inr');
      expect(rows[1][2]?.value, isNull);
      expect(
        rows
            .skip(1)
            .map((r) => (r[1]!.value as IntCellValue).value)
            .reduce((a, b) => a + b),
        4,
      );
      expect(
        (rows[2][2]!.value as DoubleCellValue).value +
            (rows[3][2]!.value as IntCellValue).value,
        12998.50,
      );
    },
  );
}
