import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/services/booking_review_service.dart';
import 'package:trip_manager_app/widgets/confirmation_email.dart';

class FakeMail implements BookingReviewService {
  final actions = <String>[];
  @override
  Future<Map<String, dynamic>> confirmationEmail(
    String action,
    String? id,
  ) async {
    actions.add(action);
    return {
      'enabled': action != 'pause',
      'ready': true,
      'eligible': true,
      'email': 'test@example.invalid',
      'preview': 'Trip example',
      'state': action == 'send' ? 'queued' : 'accepted',
      'queued': 0,
      'failed': 0,
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Preview and resend require confirmation', (tester) async {
    final service = FakeMail();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConfirmationEmail(service: service, id: 'test'),
        ),
      ),
    );
    for (final text in [
      'Email & calendar invite',
      'Resend confirmation',
      'Confirm send to this address',
    ]) {
      expect(service.actions, isNot(contains('send')));
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }
    expect(service.actions, ['status', 'send']);
    expect(find.textContaining('Status: queued'), findsOneWidget);
  });
  testWidgets('Pause automatic mail', (tester) async {
    final service = FakeMail();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ConfirmationEmail(service: service)),
      ),
    );
    await tester.tap(find.text('Confirmation email settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Automatic confirmations'));
    await tester.pumpAndSettle();
    expect(service.actions, ['status', 'pause']);
  });
}
