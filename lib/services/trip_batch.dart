import 'trip_date_utils.dart';
import 'trip_pricing.dart';

enum BatchAction { setFare, increase, decrease, enable, disable }

class TripBatch {
  static const optionalGroups = <String, List<String>>{
    'Photos and video': [
      'image',
      'cardImage',
      'galleryImages',
      'coverSmallPhone',
      'coverLargePhone',
      'coverTablet',
      'coverDesktop',
      'cardCoverSmallPhone',
      'cardCoverLargePhone',
      'cardCoverTablet',
      'cardCoverDesktop',
      'pageCoverSmallPhone',
      'pageCoverLargePhone',
      'pageCoverTablet',
      'pageCoverDesktop',
      'imageFocalPoint',
      'cardFocalPoint',
      'videoUrl',
    ],
    'Highlights and itinerary': [
      'highlights',
      'itinerary',
      'about',
      'description',
      'perfectFor',
      'cardSummary',
      'contentSections',
    ],
    'Pickup points': ['boardingLocations', 'pickupPoint', 'departureTime'],
    'Inclusions and exclusions': [
      'includes',
      'inclusions',
      'excludes',
      'exclusions',
    ],
    'Things to carry': ['thingsToCarry'],
  };
  static List<TripDateRange> dates(Map trip) => [
    for (final raw in trip['availableDates'] as List? ?? [])
      if (TripDateUtils.parse(raw.toString()) case final TripDateRange date)
        date,
  ];
  static num? fare(Map<String, dynamic> t, String? key) => key == null
      ? TripPricing.selling(t)
      : TripPricing.amount(t['departurePricing']?[key]?['price']) ??
            TripPricing.selling(t);
  static Map<String, dynamic> preview(
    Map<String, dynamic> t,
    BatchAction action,
    int amount, {
    String? dateKey,
    String? note,
  }) {
    final next = {...t};
    if (action == BatchAction.enable || action == BatchAction.disable) {
      final active = action == BatchAction.enable;
      if (active && (TripPricing.selling(t) ?? 0) <= 0)
        throw ArgumentError('Add a valid fare before enabling this trip.');
      next['isActive'] = active;
      if (!active) next['featured'] = false;
      return next;
    }
    if (amount < 1 || amount > 1000000000)
      throw ArgumentError('Enter a positive whole rupee amount.');
    final current = fare(t, dateKey);
    if (current == null && action != BatchAction.setFare)
      throw ArgumentError('Set a fare first.');
    final value = switch (action) {
      BatchAction.increase => current! + amount,
      BatchAction.decrease => current! - amount,
      _ => amount,
    };
    if (value <= 0 || value > 1000000000)
      throw ArgumentError('The resulting fare is outside the allowed range.');
    if (dateKey != null) {
      if (!dates(t).any((d) => d.key == dateKey) || value != value.toInt())
        throw ArgumentError('Check the departure and use whole rupees.');
      final pricing = Map<String, dynamic>.from(
        t['departurePricing'] as Map? ?? {},
      );
      final reason = note?.trim() ?? '';
      if (reason.length > 120)
        throw ArgumentError('Use 120 characters or fewer.');
      pricing[dateKey] = {
        ...?pricing[dateKey] as Map?,
        'price': value.toInt(),
        if (reason.isNotEmpty) 'note': reason,
      };
      next['departurePricing'] = pricing;
    } else {
      final original = TripPricing.original(t);
      next.remove('originalPrice');
      next.remove('discountedPrice');
      next['priceNumeric'] = value;
      next['price'] = TripPricing.money(value);
      if (TripPricing.lower(original, value)) next['originalPrice'] = original;
    }
    return next;
  }
}
