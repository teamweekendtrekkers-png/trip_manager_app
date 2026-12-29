import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trip_manager_app/services/pickup_service.dart';
import 'package:trip_manager_app/screens/pickup_manifest_screen.dart';

http.Response reply(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  testWidgets('refreshes captain counts only when enabled', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final service = _FixturePickupService();
    await tester.pumpWidget(MaterialApp(home: PickupManifestScreen(
      initialDeparture: 'closed-trip', service: service)));
    await tester.pumpAndSettle();
    final toggle = find.text('Refresh every 30 seconds');
    await tester.scrollUntilVisible(toggle, 120, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    service.boarding = 2;
    await tester.pump(const Duration(seconds: 31));
    expect(find.textContaining('0 of 3 boarded ·'), findsOneWidget);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,isTrue);
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(find.textContaining('2 of 3 boarded ·'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('combined check-ins include closed trips and match companions', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PickupManifestScreen(
          service: _FixturePickupService(),
          history: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 departures'), findsOneWidget);
    expect(find.text('Men 1 · Women 1 · Not provided 2'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Second fixture');
    await tester.pumpAndSettle();
    expect(find.descendant(of:find.byType(ExpansionTile), matching:find.textContaining('Closed trek')), findsOneWidget);
    expect(find.textContaining('Closed trek'), findsNWidgets(2));
    expect(find.textContaining('Other trek'), findsNothing);
  });
  testWidgets('shows the selected departure and submitted traveller details', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PickupManifestScreen(
          initialDeparture: 'closed-trip',
          service: _FixturePickupService(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Closed trek'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Fixture traveller · 3 travelling'), 160,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.text('3 travellers checked in'), findsOneWidget);
    expect(find.text('Men 1 · Women 1 · Not provided 1'), findsOneWidget);
    expect(find.text('Fixture traveller · 3 travelling'), findsOneWidget);
    expect(find.text('9000000001'), findsOneWidget);
    expect(find.text('Second fixture traveller'), findsOneWidget);
    expect(find.byTooltip('Call Fixture traveller'), findsOneWidget);

    final search = find.byType(TextField);
    await tester.enterText(search, '9000 000001');
    await tester.pumpAndSettle();
    expect(find.text('Fixture traveller · 3 travelling'), findsOneWidget);

    await tester.enterText(search, 'Missing traveller');
    await tester.pumpAndSettle();
    expect(find.text('No check-ins match your filters.'), findsOneWidget);
    await tester.ensureVisible(find.text('Clear roster filters'));
    await tester.tap(find.text('Clear roster filters'));
    await tester.pumpAndSettle();
    expect(find.text('Fixture traveller · 3 travelling'), findsOneWidget);
  });
  test(
    'signs in separately and loads the selected departure’s private list',
    () async {
      final service = PickupService(
        client: MockClient((request) async {
          if (request.url.path == '/pickup/config.json') {
            return reply({
              'url': 'https://rllukahyjluwcsttpcdl.supabase.co',
              'key': 'sb_publishable_test',
            });
          }
          expect(request.url.host, 'rllukahyjluwcsttpcdl.supabase.co');
          if (request.url.path == '/auth/v1/token') {
            expect(jsonDecode(request.body)['email'], 'organizer@example.test');
            return reply({
              'access_token': 'fixture-token',
              'refresh_token': 'fixture-refresh',
              'expires_in': 3600,
              'user': {
                'app_metadata': {'pickup_captain': true},
              },
            });
          }
          expect(request.headers['authorization'], 'Bearer fixture-token');
          if (request.url.path == '/rest/v1/pickup_departures') {
            return reply([
              {
                'slug': 'closed-trip',
                'title': 'Closed trek',
                'departure_date': '2026-11-23',
                'open': false,
              },
            ]);
          }
          if (request.url.path == '/auth/v1/logout') return reply({});
          expect(request.url.path, '/rest/v1/pickup_checkins');
          if (request.method == 'POST') {
            final data = jsonDecode(request.body) as Map;
            expect(data['departure'], 'closed-trip');
            expect(data['shared_phone_key'], '9000000001');
            expect(data['passenger_names'], ['Another traveller']);
            return reply([
              {'code': 'fixture-code'},
            ], 201);
          }
          expect(request.url.queryParameters['departure'], 'eq.closed-trip');
          if (request.method == 'PATCH') {
            expect(request.url.queryParameters['code'], 'eq.fixture-code');
            expect(request.url.queryParameters['updated_at'], 'not.is.null');
            final data = jsonDecode(request.body) as Map;
            expect(data['updated_at'], isNull);
            expect(data['shared_phone_key'], isNull);
            return reply([
              {'code': 'fixture-code'},
            ]);
          }
          expect(request.url.queryParameters['select'], contains('traveller_genders'));
          expect(request.url.queryParameters['updated_at'], 'not.is.null');
          return reply([
            {
              'lead_name': 'Fixture traveller',
              'phone': '9000000001',
              'party_size': 3,
              'stop': 'fixture',
            },
          ]);
        }),
      );
      await expectLater(service.checkIns('closed-trip'), throwsStateError);
      await service.signIn('organizer@example.test', 'fixture-password');
      expect((await service.departures()).single.open, isFalse);
      expect(service.idUploads('closed-trip'),isFalse);
      expect((await service.checkIns('closed-trip')).single['party_size'], 3);
      await service.saveCheckIn(
        'closed-trip',
        name: 'Fixture traveller',
        phone: '+91 9000000001',
        people: 2,
        stop: 'fixture',
        passengers: ['Another traveller'],
      );
      await service.removeCheckIn('closed-trip', 'fixture-code');
      await service.signOut();
      expect(service.signedIn, isFalse);
      await expectLater(service.checkIns('closed-trip'), throwsStateError);
    },
  );
}

class _FixturePickupService extends PickupService {
  int boarding = 0;
  @override
  bool get signedIn => true;

  @override
  Future<List<Map<String, dynamic>>> history() async => [
    {
      ...(await checkIns('closed-trip')).first,
      'departure': 'closed-trip',
      'pickup_departures': {
        'title': 'Closed trek',
        'departure_date': '2026-11-23',
      },
    },
    {
      'departure': 'other-trip',
      'pickup_departures': {
        'title': 'Other trek',
        'departure_date': '2026-11-30',
      },
      'party_size': 1,
      'lead_name': 'Someone else',
    },
  ];

  @override
  Future<List<PickupDeparture>> departures() async => [
    (
      slug: 'closed-trip',
      title: 'Closed trek',
      date: '2026-11-23',
      open: false,
    ),
    (slug: 'other-trip', title: 'Other trek', date: '2026-11-30', open: true),
  ];

  @override
  Future<List<Map<String, dynamic>>> stops(String slug) async => [
    if (slug == 'closed-trip')
      {'id': 'fixture', 'name': 'Majestic', 'pickup_time': '9 PM'},
  ];

  @override
  Future<List<Map<String, dynamic>>> checkIns(String slug) async => [
    if (slug == 'closed-trip')
      {
        'lead_name': 'Fixture traveller',
        'phone': '9000000001',
        'passenger_names': ['Second fixture traveller'],
        'traveller_genders': ['woman', 'man'],
        'party_size': 3,
        'boarded_count': boarding,
        'stop': 'fixture',
      },
  ];
}
