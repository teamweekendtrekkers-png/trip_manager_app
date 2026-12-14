import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/services/trip_workspace_filter.dart';

void main() {
  test('moving a recommendation preserves other IDs and source order', () {
    final rows = <Map<String,dynamic>>[
      for (final id in ['a','b','c']) {'id':id},
    ];
    expect(movedExploreOrder(rows,['a','outside','b'],2,0,hideComingSoon:false),
      ['c','a','outside','b']);
    expect(movedExploreOrder(rows,['a','b','c'],0,2,hideComingSoon:false),
      ['b','c','a']);
    expect(rows.first['id'],'a');
  });
  test('Recommended matches Explore, keeping hidden trips and stable ties', () {
    final trips = <Map<String, dynamic>>[
      for (final id in ['hidden', 'new', 'cruise', 'closed', 'theyyam', 'other'])
        {
          'id': id,
          'availableDates': ['Dec 18-20, 2026'],
          'isActive': id != 'hidden',
          if (id == 'closed') 'closedDepartures': ['2026-12-18'],
        },
      {'id': 'expired', 'availableDates': ['Dec 1-2, 2026']},
    ];
    Iterable<Object?> ids(bool hide) => sortTripWorkspace(
      trips, TripWorkspaceSort.website,
      exploreOrder: ['hidden', 'theyyam', 'missing', 'closed', 'cruise'],
      hideComingSoon: hide, referenceDate: DateTime.utc(2026, 12, 15),
    ).map((t) => t['id']);
    expect(ids(true), ['theyyam','closed','cruise','new','other','hidden','expired']);
    expect(ids(false).first, 'hidden');
    expect(sortTripWorkspace(trips, TripWorkspaceSort.original).first['id'], 'hidden');
  });
  test('price order uses the selling fare and puts unknown fares last', () {
    final trips = <Map<String, dynamic>>[
      {'id': 'unknown'},
      {'id': 'discount', 'price': 6000, 'discountedPrice': 4000},
      {'id': 'standard', 'price': 4500},
    ];
    Iterable<Object?> order(TripWorkspaceSort mode) =>
        sortTripWorkspace(trips, mode).map((trip) => trip['id']);
    expect(order(TripWorkspaceSort.priceLow), [
      'discount',
      'standard',
      'unknown',
    ]);
    expect(order(TripWorkspaceSort.priceHigh), [
      'standard',
      'discount',
      'unknown',
    ]);
    expect(trips.first['id'], 'unknown');
  });
  test(
    'attention and price filters respect active trips and selling fares',
    () {
      bool matches(Map<String, dynamic> trip, String filter) =>
          matchesTripWorkspaceFilter(
            trip,
            filter,
            hasDraft: false,
            referenceDate: DateTime.utc(2026, 11, 16),
          );
      for (final fare in [null, '', 'invalid', 0]) {
        expect(matches({'price': fare}, 'Needs price'), isTrue);
      }
      expect(
        matches({'price': '₹6,000', 'discountedPrice': 5000}, 'Needs price'),
        isFalse,
      );
      expect(matches({'price': 0, 'isActive': false}, 'Needs price'), isFalse);
      expect(matches({'isActive': false}, 'Needs attention'), isFalse);
      final complete = <String, dynamic>{
        'price': 5000,
        'image': 'images/real.jpg',
        'availableDates': ['Dec 20-22, 2026'],
      };
      expect(matches(complete, 'Needs attention'), isFalse);
      expect(matches({...complete, 'price': 0}, 'Needs attention'), isTrue);
      expect(
        matches({...complete, 'availableDates': []}, 'Needs attention'),
        isTrue,
      );
    },
  );
  final now = DateTime.utc(2026, 11, 12);
  Map<String, dynamic> trip(
    String title, {
    List<String> dates = const [],
    bool active = true,
  }) => {'title': title, 'availableDates': dates, 'isActive': active};
  test(
    'photo filter catches missing and legacy covers without excluding drafts',
    () {
      for (final image in [null, '', '  ', '/images/trips/default.jpg']) {
        expect(
          matchesTripWorkspaceFilter(
            {'image': image},
            'Needs photo',
            hasDraft: false,
          ),
          isTrue,
        );
      }
      expect(
        matchesTripWorkspaceFilter(
          {'image': 'images/real.jpg'},
          'Needs photo',
          hasDraft: true,
        ),
        isFalse,
      );
      expect(matchesTripWorkspaceFilter({}, 'Draft', hasDraft: true), isTrue);
    },
  );
  test(
    'departure sorting puts bookable trips first and preserves ties and source order',
    () {
      final late = trip('Late', dates: ['Dec 20-22, 2026']);
      final early = trip('Early', dates: ['Dec 01-03, 2026']);
      final closed = trip('Closed', dates: ['Nov 01-02, 2026']);
      final hidden = trip('Hidden', dates: ['Nov 20-22, 2026'], active: false);
      final source = [late, closed, early, hidden];
      final sorted = sortTripWorkspace(
        source,
        TripWorkspaceSort.departure,
        referenceDate: now,
      );
      expect(sorted, [early, late, closed, hidden]);
      expect(source, [late, closed, early, hidden]);
      expect(
        matchesTripWorkspaceFilter(
          early,
          'Upcoming',
          hasDraft: false,
          referenceDate: now,
        ),
        isTrue,
      );
      expect(
        matchesTripWorkspaceFilter(
          hidden,
          'Needs dates',
          hasDraft: false,
          referenceDate: now,
        ),
        isFalse,
      );
    },
  );
  test('name sort ignores case and retains website order for equal names', () {
    final source = [trip('zebra'), trip('ALPHA'), trip('alpha')];
    expect(sortTripWorkspace(source, TripWorkspaceSort.name), [
      source[1],
      source[2],
      source[0],
    ]);
  });
}
