import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/widgets/business_report.dart';
import 'analytics_screen_test.dart' show FakeAnalytics;

class Reports extends FakeAnalytics {
  @override
  Future<Map<String, dynamic>> businessReport({
    required String start,
    required String end,
    String trip = '',
    String device = '',
  }) async {
    selectedStart = start;
    selectedEnd = end;
    return {
      'current': 1,
      'previous': 2,
      'bookings': [],
      'conversion': [],
      'timelines': [],
      'scheduled': [
        {
          'period_type': 'week',
          'first_date': '2026-12-07',
          'last_date': '2026-12-13',
          'previous_sessions': 100,
          'sessions': 65,
          'bookings': 4,
          'verified_inr': 6000,
        },
      ],
    };
  }
}

void main() {
  test('compares views and bookings even when one side has no record', () {
    final ranked = compareTripActivity(
      [
        {'label': 'A', 'journeys': 9},
        {'label': 'B', 'journeys': 11},
      ],
      [
        {'label': 'C', 'bookings': 3},
        {'label': 'A', 'bookings': 1},
      ],
    );
    expect(ranked.map((r) => r['label']), ['B', 'A', 'C']);
    expect(ranked.map((r) => r['bookings']), [0, 1, 3]);
  });
  testWidgets('Completed period drop alert and weekly selection', (
    tester,
  ) async {
    final service = Reports();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BusinessReport(service, '2026-12-10', '2026-12-11', '', ''),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Traffic down 30%'), findsOneWidget);
    expect(find.text('Export Excel'), findsOneWidget);
    await tester.tap(find.text('Last week'));
    await tester.pumpAndSettle();
    expect(DateTime.parse(service.selectedStart).weekday, 1);
    expect(
      DateTime.parse(
        service.selectedEnd,
      ).difference(DateTime.parse(service.selectedStart)).inDays,
      6,
    );
    service.dispose();
  });
}
