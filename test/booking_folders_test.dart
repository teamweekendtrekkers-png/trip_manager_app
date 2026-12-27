import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/screens/booking_review_screen.dart';
import 'manager_usability_test.dart' show ReviewFixture, payment;

class QueueFixture extends ReviewFixture {
  String folder = 'active';
  @override
  Future<List<Map<String, dynamic>>> load({
    String search = '',
    int offset = 0,
  }) async => [
    {
      ...payment('verified'),
      'id': 'id',
      'queue_revision': 0,
      'queue_folder': folder,
    },
  ];
  @override
  Future<bool> moveBooking(Map<String, dynamic> booking, String target) async {
    folder = target;
    return true;
  }
}

void main() {
  testWidgets(
    'verified booking can be marked duplicate, deleted and restored',
    (t) async {
      final service = QueueFixture();
      t.view.physicalSize = const Size(390, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(home: BookingReviewScreen(service: service)),
      );
      Future<void> tap(String s) async {
        final f = find.text(s).last;
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      const title = 'TEST-verified · Test Customer';
      await tap('Refresh bookings');
      await tap(title);
      await tap('Delete booking');
      await tap('Cancel');
      expect(service.folder, 'active');
      await tap('Mark as duplicate');
      await tap('Mark as duplicate');
      expect(find.text(title), findsNothing);
      await tap('Duplicates');
      await tap(title);
      await tap('Delete booking');
      await tap('Delete booking');
      await tap('Deleted');
      await tap(title);
      await tap('Restore booking');
      await tap('Restore booking');
      await tap('All');
      expect(find.text(title), findsOneWidget);
      expect(service.folder, 'active');
    },
  );
}
