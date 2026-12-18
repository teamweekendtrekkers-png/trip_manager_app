import '../services/trip_date_utils.dart';
import 'homepage_config.dart';

/// Optional website card metadata. Legacy trips retain their original fields.
abstract final class TripCardSettings {
  static const experiences = <String, String>{
    'trek': 'Treks',
    'beach': 'Beaches',
    'heritage': 'Heritage',
    'getaway': 'Relaxed getaways',
    'adventure': 'Adventure',
    'other': 'Other experiences',
  };

  static const deviceCovers = <String, (String, String, int, int)>{
    'coverSmallPhone': ('Small phone', 'small-phone', 800, 500),
    'coverLargePhone': ('Large phone', 'large-phone', 1120, 700),
    'coverTablet': ('Tablet', 'tablet', 1440, 810),
    'coverDesktop': ('Desktop', 'desktop', 1600, 1200),
  };

  static const placementCovers = <String>{
    'cardCoverSmallPhone',
    'cardCoverLargePhone',
    'cardCoverTablet',
    'cardCoverDesktop',
    'pageCoverSmallPhone',
    'pageCoverLargePhone',
    'pageCoverTablet',
    'pageCoverDesktop',
  };

  static const optionalFields = <String>{
    ...placementCovers,
    'cardTitle',
    'cardImage',
    'coverSmallPhone',
    'coverLargePhone',
    'coverTablet',
    'coverDesktop',
    'cardFocalPoint',
    'imageFocalPoint',
    'cardSummary',
    'departureCity',
    'experience',
  };

  static String coverFor(Map<String, dynamic> trip) {
    final cover = trip['cardImage'];
    if (cover is String &&
        cover.isNotEmpty &&
        HomepageConfig.safeImage(cover)) {
      return cover;
    }
    return trip['image'] is String ? (trip['image'] as String).trim() : '';
  }

  static List<String> selectedExperiencesFor(Map<String, dynamic> trip) {
    final values = trip['experiences'];
    if (values is List) {
      return values
          .whereType<String>()
          .where(experiences.containsKey)
          .toSet()
          .toList();
    }
    final legacy = trip['experience'];
    return legacy is String && experiences.containsKey(legacy) ? [legacy] : [];
  }

  static String experienceFor(Map<String, dynamic> trip) {
    final selected = selectedExperiencesFor(trip);
    return selected.isEmpty ? 'other' : selected.first;
  }

  static String? fieldError(String field, Object? value) {
    if (value is! String) return '$field must be text.';
    final text = value.trim();
    switch (placementCovers.contains(field) ? 'coverDesktop' : field) {
      case 'cardFocalPoint':
      case 'imageFocalPoint':
        if (!['center', 'top', 'bottom', 'left', 'right'].contains(value)) {
          return 'Choose a supported photo focus.';
        }
      case 'coverSmallPhone':
      case 'coverLargePhone':
      case 'coverTablet':
      case 'coverDesktop':
        if (!value.startsWith('images/') || !HomepageConfig.safeImage(value)) {
          return 'Choose an image from the website photo library.';
        }
      case 'cardImage':
        if (value.isNotEmpty && !HomepageConfig.safeImage(value)) {
          return 'Use an images/... path or a safe HTTPS image URL.';
        }
      case 'cardTitle':
        if (text.length > 80)
          return 'Display title must be at most 80 characters.';
      case 'cardSummary':
        if (text.length > 160) {
          return 'Card summary must be at most 160 characters.';
        }
      case 'departureCity':
        if (text.length > 80) {
          return 'Departure city must be at most 80 characters.';
        }
      case 'experience':
        if (!experiences.containsKey(value)) {
          return 'Choose a supported experience.';
        }
    }
    return null;
  }

  static List<String> validationErrors(Map<String, dynamic> trip) => [
    if (trip.containsKey('isBestseller') && trip['isBestseller'] is! bool)
      'isBestseller must be true or false.',
    if (trip.containsKey('experiences'))
      if (trip['experiences'] is! List)
        'experiences must be a list.'
      else if ((trip['experiences'] as List).any(
            (value) => value is! String || !experiences.containsKey(value),
          ) ||
          (trip['experiences'] as List).toSet().length !=
              (trip['experiences'] as List).length ||
          (trip['experiences'] as List).length > experiences.length)
        'Choose distinct supported experience categories.',

    for (final field in optionalFields)
      if (trip.containsKey(field))
        if (fieldError(field, trip[field]) case final String error)
          '$field: $error',
  ];

  /// Advisory only: never alters packing text, dates, prices, or publication.
  static List<String> qualityWarnings(
    Map<String, dynamic> trip, {
    DateTime? referenceDate,
  }) {
    final title = '${trip['title'] ?? trip['name'] ?? ''}'.trim();
    final packing = trip['thingsToCarry'];
    return [
      if (coverFor(trip).isEmpty)
        'Add a clear card photo. An empty cover uses the display image.',
      if (title.length > 80)
        'This title is long for a mobile card. Consider a shorter, descriptive name.',
      if (trip['isActive'] != false &&
          TripDateUtils.getUpcomingDateRanges(
            trip,
            referenceDate: referenceDate,
          ).isEmpty)
        'No current or upcoming dates. Visitors will see “New dates coming soon.”',
      if (packing is List &&
          packing.length == 1 &&
          packing.single is String &&
          (packing.single as String).length > 180)
        'The packing checklist is one long item. Use Things to Carry in this editor to add separate checklist items.',
    ];
  }
}
