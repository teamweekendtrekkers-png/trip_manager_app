import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/widgets/departure_readiness.dart';

void main() {
  final data = Readiness([
    {
      'party_size': 3,
      'boarded_count': 1,
      'stop': 'b',
      'lead_name': 'Private',
      'phone': '12345',
      'captain_balance_paise': 12550,
      'captain_room': 'Suite',
      'captain_request': 'Diet',
    },
    {
      'party_size': 2,
      'boarded_count': 4,
      'stop': 'a',
      'captain_balance_paise': 0,
    },
    {'party_size': 1, 'boarded_count': 0, 'stop': null},
  ]);
  test(
    'counts people separately from parties and handles unknown balances',
    () {
      expect(data.total, 6);
      expect(data.onBoard, 3);
      expect(data.count(FollowUp.waiting), 2);
      expect(data.count(FollowUp.unknown), 1);
      expect(data.count(FollowUp.due), 1);
      expect(data.count(FollowUp.rooms), 2);
      expect(data.count(FollowUp.requests), 1);
      expect(data.count(FollowUp.pickup), 1);
      expect(rupees(data.due), '₹125.50');
      expect(
        Readiness([
          {'party_size': 2},
        ]).onBoard,
        isNull,
      );
    },
  );
  test('handover follows pickup order and only includes counts', () {
    final text = data.handover('Trip', [
      {'id': 'a', 'name': 'First'},
      {'id': 'b', 'name': 'Next'},
    ]);
    expect(
      text,
      'Trip\n6 travellers checked in · 3 parties\n3 of 6 boarded · 3 waiting\nFirst: 2 travellers · 2 boarded\nNext: 3 travellers · 1 boarded\nPickup not selected: 1 traveller · 0 boarded',
    );
  });
  testWidgets('checklist fits a small phone and selects a task', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var selected = FollowUp.all;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              DepartureReadiness(
                data: data,
                filter: selected,
                onFilter: (v) => selected = v,
                auto: false,
                onAuto: (_) {},
                updated: null,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Check departure tasks'));
    await tester.pumpAndSettle();
    final due = find.text('Balance due (1)');
    await tester.ensureVisible(due);
    await tester.tap(due);
    expect(selected, FollowUp.due);
    expect(tester.takeException(), isNull);
  });
}
