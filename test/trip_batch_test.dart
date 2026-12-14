import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/services/trip_batch.dart';
import 'package:trip_manager_app/services/trip_pricing.dart';
import 'package:trip_manager_app/widgets/batch_editor.dart';
import 'trips_provider_publication_test.dart' as fixtures;

void main() {
  const key = '2030-01-11/2030-01-13';
  final trip = <String, dynamic>{
    'id': 'a',
    'price': '₹6,000',
    'discountedPrice': 5000,
    'featured': true,
    'availableDates': ['Jan 11-13, 2030'],
    'departurePricing': {
      key: {'price': 7000, 'note': 'Festival'},
    },
  };
  test(
    'bulk standard prices keep discounts valid and do not touch overrides',
    () {
      final lower = TripBatch.preview(trip, BatchAction.decrease, 500);
      expect(TripPricing.selling(lower), 4500);
      expect(TripPricing.original(lower), 6000);
      expect(TripBatch.fare(lower, key), 7000);
      expect(
        TripPricing.hasDiscount(
          TripBatch.preview(trip, BatchAction.increase, 1200),
        ),
        isFalse,
      );
      expect(
        () => TripBatch.preview(trip, BatchAction.decrease, 5000),
        throwsArgumentError,
      );
    },
  );
  test(
    'departure adjustments use the existing special price and preserve notes',
    () {
      final next = TripBatch.preview(
        trip,
        BatchAction.increase,
        100,
        dateKey: key,
      );
      expect(TripBatch.fare(next, key), 7100);
      expect(next['departurePricing'][key]['note'], 'Festival');
      expect(TripBatch.fare(trip, key), 7000);
      expect(TripPricing.selling(next), 5000);
      expect(
        () => TripBatch.preview(
          trip,
          BatchAction.setFare,
          6000,
          dateKey: 'absent',
        ),
        throwsArgumentError,
      );
    },
  );
  test('deactivation clears featured status without removing dates', () {
    final next = TripBatch.preview(trip, BatchAction.disable, 0);
    expect(next['featured'], isFalse);
    expect(next['isActive'], isFalse);
    expect(next['availableDates'], trip['availableDates']);
  });
  test('copies omit special fares and unselected sections', () async {
    final service = fixtures.FakeGitHubService()
      ..queueSnapshot(
        [fixtures.trip('a', title: 'One')],
        tripsSha: 't',
        featuredSha: 'f',
      );
    final p = fixtures.providerFor(service);
    await p.loadTrips();
    p.updateTrip(0, {
      ...p.trips.first,
      ...trip,
      'image': 'images/trips/a.jpg',
      'highlights': ['Good'],
    });
    final copy = p.getTripById(
      p.duplicateTrip('a', groups: {'Highlights and itinerary'})!,
    )!;
    expect(copy['image'], isNull);
    expect(copy['highlights'], ['Good']);
    expect(copy['departurePricing'], isNull);
    expect(copy['isActive'], isFalse);
    p.applyBulkDates({'a'}, 'Jan 11-13, 2030', remove: true);
    expect(p.getTripById('a')!['departurePricing'], isEmpty);
    p.dispose();
  });
  testWidgets('bulk price review at phone width saves one undoable draft', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final service = fixtures.FakeGitHubService()
      ..queueSnapshot(
        [fixtures.trip('a', title: 'One'), fixtures.trip('b', title: 'Two')],
        tripsSha: 't',
        featuredSha: 'f',
      );
    final p = fixtures.providerFor(service);
    await p.loadTrips();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => editBatch(ctx, p),
              child: const Text('Prices'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Prices'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '4899');
    await tester.tap(find.text('Select visible'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review (2)'));
    await tester.pumpAndSettle();
    expect(p.changes, isEmpty);
    await tester.tap(find.text('Save to draft'));
    await tester.pumpAndSettle();
    expect(p.trips.map(TripPricing.selling), [4899, 4899]);
    expect(service.atomicCalls, isEmpty);
    p.undo();
    expect(p.changes, isEmpty);
    p.dispose();
  });
}
