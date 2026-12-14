import 'trip_attention.dart';
import 'trip_cover.dart';
import 'trip_pricing.dart';
import 'trip_date_utils.dart';

enum TripWorkspaceSort {
  website('Recommended'),
  original('File order'),
  name('Trip name'),
  departure('Next departure'),
  priceLow('Lowest price'),
  priceHigh('Highest price');

  const TripWorkspaceSort(this.label);
  final String label;
}

bool _hiddenOnHomepage(Map<String, dynamic> trip, DateTime now) =>
    TripDateUtils.getUpcomingDateRanges(
      {...trip, 'closedDepartures': const [], 'soldOutDepartures': const []},
      referenceDate: now,
    ).isEmpty;

List<String>? movedExploreOrder(List<Map<String, dynamic>> trips,
    List<String> existing, int from, int to, {required bool hideComingSoon}) {
  final now = DateTime.now();
  if (hideComingSoon && _hiddenOnHomepage(trips[from], now) !=
      _hiddenOnHomepage(trips[to], now)) return null;
  final ids = trips.map((t) => t['id'] as String).toList();
  final order = {...existing, ...ids}.toList();
  order.remove(ids[from]);
  order.insert(order.indexOf(ids[to]) + (from < to ? 1 : 0), ids[from]);
  return order;
}

List<Map<String, dynamic>> sortTripWorkspace(
  List<Map<String, dynamic>> trips,
  TripWorkspaceSort sort, {
  List<String> exploreOrder = const [],
  bool hideComingSoon = false,
  DateTime? referenceDate,
}) {
  if (sort == TripWorkspaceSort.original) return List.of(trips);
  if (sort == TripWorkspaceSort.website) {
    final rank = {
      for (var i = 0; i < exploreOrder.length; i++) exploreOrder[i]: i,
    };
    final now = referenceDate ?? DateTime.now();
    // Explore keeps closed and sold-out dates visible. Keep hidden trips
    // editable below the public cards without changing the stored order.
    final ranked = trips.asMap().entries.map((entry) {
      final trip = entry.value;
      final hidden = hideComingSoon && _hiddenOnHomepage(trip, now);
      return (entry: entry, rank: (rank[trip['id']] ?? exploreOrder.length)
          + (hidden ? exploreOrder.length + 1 : 0));
    }).toList()..sort((a, b) {
      final byRank = a.rank.compareTo(b.rank);
      return byRank == 0 ? a.entry.key.compareTo(b.entry.key) : byRank;
    });
    return ranked.map((item) => item.entry.value).toList();
  }
  final dates = <Map<String, dynamic>, DateTime?>{};
  if (sort == TripWorkspaceSort.departure) {
    for (final trip in trips) {
      final ranges = TripDateUtils.getUpcomingDateRanges(
        trip,
        referenceDate: referenceDate,
      );
      dates[trip] = ranges.isEmpty
          ? null
          : ranges
                .map((range) => range.start)
                .reduce((a, b) => a.isBefore(b) ? a : b);
    }
  }
  final prices = <Map<String, dynamic>, num?>{
    if (sort == TripWorkspaceSort.priceLow ||
        sort == TripWorkspaceSort.priceHigh)
      for (final trip in trips) trip: TripPricing.selling(trip),
  };
  final indexed = trips.asMap().entries.toList();
  indexed.sort((a, b) {
    int comparison;
    if (sort == TripWorkspaceSort.name) {
      String name(Map trip) =>
          (trip['title'] ?? trip['name'] ?? '').toString().trim().toLowerCase();
      comparison = name(a.value).compareTo(name(b.value));
    } else if (prices.isNotEmpty) {
      final first = prices[a.value], second = prices[b.value];
      comparison = first == null || first <= 0
          ? (second == null || second <= 0 ? 0 : 1)
          : second == null || second <= 0
          ? -1
          : sort == TripWorkspaceSort.priceLow
          ? first.compareTo(second)
          : second.compareTo(first);
    } else {
      final first = dates[a.value], second = dates[b.value];
      comparison = first == null
          ? (second == null ? 0 : 1)
          : second == null
          ? -1
          : first.compareTo(second);
    }
    return comparison == 0 ? a.key.compareTo(b.key) : comparison;
  });
  return indexed.map((entry) => entry.value).toList();
}

/// Shared rules keep the filter counts and the visible results consistent.
bool matchesTripWorkspaceFilter(
  Map<String, dynamic> trip,
  String filter, {
  required bool hasDraft,
  DateTime? referenceDate,
}) {
  final active = trip['isActive'] != false;
  switch (filter) {
    case 'Active':
      return active;
    case 'Inactive':
      return !active;
    case 'Draft':
      return hasDraft;
    case 'Needs attention':
      return tripAttention(trip, now: referenceDate).isNotEmpty;
    case 'Needs price':
      final price = TripPricing.selling(trip);
      return active && (price == null || price <= 0);
    case 'Needs photo':
      return trip['image']?.toString().trim().isNotEmpty != true ||
          isPlaceholderTripCover(trip['image']);
    case 'Upcoming':
    case 'Needs dates':
      final upcoming = TripDateUtils.getUpcomingDateRanges(
        trip,
        referenceDate: referenceDate,
      ).isNotEmpty;
      return active && (filter == 'Upcoming' ? upcoming : !upcoming);
    default:
      return true;
  }
}
