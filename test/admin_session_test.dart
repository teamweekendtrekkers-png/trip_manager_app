import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trip_manager_app/services/pickup_service.dart';
import 'package:trip_manager_app/services/booking_review_service.dart';
import 'package:trip_manager_app/screens/booking_review_screen.dart';
import 'booking_review_service_test.dart' show BookingConfig, MemoryJourney;

void main() {
  test('admin tools use one session owner', () {
    expect(
      identical(
        BookingReviewService.shared(BookingConfig()),
        BookingReviewService.shared(BookingConfig()),
      ),
      true,
    );
  });
  testWidgets('Bookings restores Journey session and clears it on logout', (
    t,
  ) async {
    final store = MemoryJourney()..value = 'previous';
    final service = BookingReviewService(
      BookingConfig(),
      store: store,
      client: MockClient((r) async {
        if (r.url.path.endsWith('/token')) {
          expect(jsonDecode(r.body), {'refresh_token': 'previous'});
          return http.Response(
            jsonEncode({
              'access_token': 'ok',
              'refresh_token': 'new',
              'user': {
                'app_metadata': {'trip_manager_admin': true},
              },
            }),
            200,
          );
        }
        return http.Response('{"rows":[],"total":0}', 200);
      }),
    );
    await t.pumpWidget(
      MaterialApp(home: BookingReviewScreen(service: service)),
    );
    await t.pumpAndSettle();
    expect(find.text('Booking queue'), findsOneWidget);
    expect(store.value, 'new');
    await t.tap(find.text('Sign out'));
    await t.pumpAndSettle();
    expect(store.value, isNull);
    expect(find.text('Sign in'), findsOneWidget);
  });
  test(
    'Pickup rotates once after restart, survives offline, clears on logout and denial',
    () async {
      final store = MemoryJourney();
      var status = 200;
      var count = 0;
      PickupService open() => PickupService(
        store: store,
        client: MockClient((r) async {
          if (r.url.path.endsWith('config.json'))
            return http.Response(
              '{"key":"sb_publishable_test","url":"https://rllukahyjluwcsttpcdl.supabase.co"}',
              200,
            );
          if (r.url.path.endsWith('/logout')) return http.Response('{}', 200);
          if (status != 200) return http.Response('{}', status);
          if (count > 0) expect(jsonDecode(r.body), {'refresh_token': 'p1'});
          count++;
          return http.Response(
            jsonEncode({
              'access_token': 'ok',
              'refresh_token': 'p$count',
              'expires_in': 3600,
              'user': {
                'app_metadata': {'pickup_captain': true},
              },
            }),
            200,
          );
        }),
      );
      await open().signIn('test@example.com', 'example');
      expect(store.value, 'p1');
      final next = open();
      status = 503;
      await expectLater(next.restore(), throwsStateError);
      expect(store.value, 'p1');
      status = 200;
      expect(await Future.wait([next.restore(), next.restore()]), [true, true]);
      expect(store.value, 'p2');
      await next.signOut();
      expect(await open().restore(), false);
      store.value = 'invalid';
      status = 400;
      await expectLater(open().restore(), throwsStateError);
      expect(store.value, isNull);
    },
  );
}
