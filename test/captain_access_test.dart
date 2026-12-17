import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/screens/pickup_manifest_screen.dart';
import 'package:trip_manager_app/services/pickup_service.dart';

class _Organizer extends PickupService {
  @override
  bool get signedIn => true;
  int writes = 0;
  @override
  Future<List<PickupDeparture>> departures() async => [
    (slug: 'demo', title: 'Test departure', date: '2099-01-01', open: true),
    (slug: 'old', title: 'Old departure', date: '2020-01-01', open: true),
  ];
  @override
  Future<Map<String, dynamic>?> captainAccess(
    String slug, {
    String? username,
    String? password,
    bool generate = false,
    bool reveal = false,
  }) async {
    expect(slug, 'demo');
    if (generate || username != null) writes++;
    if (writes == 0) return null;
    return {
      'username': 'fixture',
      'saved': true,
      if (reveal) 'password': 'demo123',
    };
  }
}

void main() {
  testWidgets(
    'select departure and create access without replacing credentials silently',
    (tester) async {
      final service = _Organizer();
      await tester.pumpWidget(
        MaterialApp(
          home: PickupManifestScreen(service: service, openAccess: true),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test departure'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'fixture');
      await tester.enterText(find.byType(TextField).last, 'demo123');
      await tester.ensureVisible(find.text('Save captain access'));
      await tester.tap(find.text('Save captain access'));
      await tester.pumpAndSettle();
      expect(service.writes, 1);
      expect(find.text('Copy captain link'), findsOneWidget);
      expect(find.text('Password: demo123'), findsNothing);
      await tester.tap(find.text('Show password'));
      await tester.pumpAndSettle();
      expect(find.text('Password: demo123'), findsOneWidget);
      await tester.ensureVisible(find.text('Generate username and password'));
      await tester.tap(find.text('Generate username and password'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(service.writes, 1);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Old departure'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Access expired'), findsOneWidget);
      expect(find.text('Save captain access'), findsNothing);
    },
  );
}
