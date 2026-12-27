import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/screens/checkout_leads_screen.dart';
import 'package:trip_manager_app/services/booking_review_service.dart';
import 'package:excel/excel.dart' as x;

class FakeLeads extends Fake implements BookingReviewService {
  bool converted = false;
  String current = 'Active';
  @override
  Future<bool> moveLead(Lead lead, String folder) async {
    current = folder;
    return true;
  }

  @override
  Future<Lead> convertLead(
    Lead lead,
    num amount,
    String method,
    String reference,
    String note,
  ) async {
    expect(amount, 3000);
    expect(method, 'Cash');
    expect(reference, '');
    converted = true;
    return {'created': true, 'reference': 'TEST-01'};
  }

  @override
  Future<List<Lead>> checkoutLeads({String folder = 'Active'}) async => [
    if (folder == current)
      {
        'lead_id': 'abc',
        'created_at': '2026-12-01T00:00:00Z',
        'trip_name': 'Weekend',
        'departure_label': 'Jan 1',
        'full_name': 'Example',
        'phone': '0000000000',
        'telegram_status': 'sent',
        'staff_note': '',
        'total_amount': '7000',
        'follow_up': converted ? 'Converted' : 'New',
        if (converted) 'booking_reference': 'TEST-01',
        'traveller_details': [
          {'name': 'A'},
          {'name': 'B', 'pickup': 'Stop B'},
        ],
      },
  ];
  @override
  Future<int> followUp(Lead r, String status, String note) async => 1;
}

void main() {
  testWidgets('cancel, mark duplicate, delete and restore enquiry', (t) async {
    final service = FakeLeads();
    await t.pumpWidget(
      MaterialApp(home: CheckoutLeadsScreen(service: service)),
    );
    await t.pumpAndSettle();
    Future<void> tap(String s) async {
      final f = find.text(s).last;
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap('Example · New');
    await tap('Delete enquiry');
    await tap('Cancel');
    expect(service.current, 'Active');
    await tap('Mark as duplicate');
    await tap('Mark as duplicate');
    expect(find.text('0 of 0 leads'), findsOneWidget);
    await tap('Duplicates');
    await tap('Example · New');
    expect(find.text('Verify payment & create booking'), findsNothing);
    await tap('Delete enquiry');
    await tap('Delete enquiry');
    await tap('Deleted');
    await tap('Example · New');
    await tap('Restore enquiry');
    await tap('Restore enquiry');
    await tap('Active');
    expect(find.text('Example · New'), findsOneWidget);
  });
  testWidgets('cash advance is confirmed once and becomes read only', (
    t,
  ) async {
    final service = FakeLeads();
    await t.pumpWidget(
      MaterialApp(home: CheckoutLeadsScreen(service: service)),
    );
    await t.pumpAndSettle();
    Future<void> tap(String text) async {
      final f = find.text(text).last;
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap('Example · New');
    await tap('Verify payment & create booking');
    await tap('Full payment');
    await tap('Advance');
    await t.enterText(find.byType(TextFormField).first, '3000');
    await t.pumpAndSettle();
    expect(find.text('Balance due · ₹4000.00'), findsOneWidget);
    await tap('UPI');
    await tap('Cash');
    await tap('I verified the payment and can confirm these seats.');
    await tap('Confirm & create booking');
    expect(service.converted, true);
    expect(find.text('Converted (1)'), findsOneWidget);
    await tap('Converted (1)');
    expect(find.text('Example · Converted'), findsOneWidget);
    await tap('Example · Converted');
    expect(find.text('Delete enquiry'), findsNothing);
    expect(find.text('Mark as duplicate'), findsNothing);
    expect(find.text('Verify payment & create booking'), findsNothing);
  });
  test('date sort keeps trips together across years', () {
    final a = {'trip_name': 'A', 'departure_date': '2026-12-31'};
    final b = {'trip_name': 'A', 'departure_date': '2027-01-01'};
    expect(leadOrder(a, b, true), lessThan(0));
    expect(leadOrder(a, b, false), greaterThan(0));
    expect(leadOrder(a, {'trip_name': 'B'}, false), lessThan(0));
  });
  test('group export includes both travellers', () async {
    final sheet = x.Excel.decodeBytes(
      leadExcel(await FakeLeads().checkoutLeads()),
    ).tables.values.first;
    expect(sheet.rows.length, 3);
    expect(sheet.rows.last.last!.value.toString(), 'Stop B');
  });
  for (final width in [360.0, 1200.0]) {
    testWidgets('search and edit at $width', (tester) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(home: CheckoutLeadsScreen(service: FakeLeads())),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Booked (0)'));
      await tester.pumpAndSettle();
      expect(find.text('0 of 1 leads'), findsOneWidget);
      await tester.tap(find.text('Booked (0)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Other');
      await tester.pump();
      expect(find.text('0 of 1 leads'), findsOneWidget);
      await tester.tap(find.text('Reset filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Latest first'));
      await tester.pumpAndSettle();
      expect(find.text('Earliest first'), findsOneWidget);
      await tester.ensureVisible(find.text('Example · New'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Example · New'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Edit follow-up'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit follow-up'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Booked').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Check reference');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Staff note · Check reference'), findsOneWidget);
      expect(find.text('Example · Booked'), findsOneWidget);
    });
  }
}
