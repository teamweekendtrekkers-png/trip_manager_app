import 'website_page_defaults.dart';
import 'home_designer.dart';
import 'dart:convert';
import '../services/trip_date_utils.dart';
import 'homepage_section_defaults.dart';
import 'homepage_sections.dart';
import 'footer_config.dart';

/// Website-only configuration. Trip records and local app settings stay separate.
class HomepageConfig {
  HomepageConfig._(this._data);
  final Map<String, dynamic> _data;

  static const emptyDeviceImages = <String, String>{
    'coverSmallPhone': '',
    'coverLargePhone': '',
    'coverTablet': '',
    'coverDesktop': '',
  };

  static bool validDeviceImages(Object? value) =>
      value is Map &&
      value.entries.every((entry) =>
          emptyDeviceImages.containsKey(entry.key) &&
          (entry.value == '' ||
              (entry.value is String &&
                  (entry.value as String).startsWith('images/') &&
                  safeImage(entry.value as String))));

  static const defaults = <String, dynamic>{
    'version': 1,
    'festival': {
      'enabled': false,
      'id': 'new-year-2027',
      'title': 'New year. New shores.',
      'festival': 'NEW YEAR 2027',
      'description':
          'Welcome 2027 with beach nights, new friends and a sunset cruise in Gokarna.',
      'offer': 'Explore our New Year departures',
      'image':
          'images/trips/scuba-day-trip_r2-b6a6e5f77f9e64b87468ef29a42c0492d471175c5b4dd701e537b7b422f17b8e.jpg',
      'imageAlt': 'Gokarna New Year trip from our photo library',
      'startsAt': '2026-10-23T00:00:00+05:30',
      'endsAt': '2026-12-30T22:00:00+05:30',
      'countdownAt': '2027-01-01T00:00:00+05:30',
      'countdownLabel': 'New Year begins in',
      'showCountdown': true,
      'animation': 'sparkles',
      'buttonLabel': 'Explore the New Year trip',
      'buttonUrl': 'trips/new-year-cruise-party/',
      'delaySeconds': 4,
      'mobileImage': '',
      'imagePosition': 'center',
      'mobileImagePosition': 'center',
      'conditions':
          'See the trip page for departure dates, inclusions and booking terms.',
      'priceLabel': '',
      'frequency': 'session',
    },
    'storyHighlights': {'enabled': false, 'items': <Object>[]},
    'pages': websitePagesDefaults,
    'tripGallery': {'autoSlide': true, 'intervalSeconds': 3},
    'destinationSlider': {'autoSlide': true, 'intervalSeconds': 3},
    'calendarHolidays': [
      {'date': '2026-12-25', 'name': 'Christmas Day'},
      {'date': '2027-01-01', 'name': 'New Year’s Day'},
      {'date': '2027-01-26', 'name': 'Republic Day'},
    ],
    'tripDisplayOrder': {
      'explore': <String>[],
      'weekend': <String>[],
      'all': <String>[],
    },
    'discovery': {
      'enabled': true,
      'showSearch': true,
      'showExperienceFilter': true,
      'showTripTypeFilter': true,
      'hideComingSoonTrips': false,
      'showWeekendFilter': true,
    },
    'presentation': {
      'partColours': {
        'dateFirst': 'default',
        'dateSecond': 'default',
        'dateThird': 'default',
        'cardPrice': 'default',
        'cardDetails': 'default',
        'cardHelp': 'default',
        'navHome': 'default',
        'navWeekend': 'default',
        'navCalendar': 'default',
        'navAll': 'default',
        'navWhatsapp': 'default',
      },
      'preset': 'forest',
      'heroMobileImage': '',
      'heroFocalPoint': 'center',
      'heroMobileFocalPoint': 'center',
      'heroSlides': <String>[],
      'heroMotion': false,
      'animationsEnabled': true,
    },
    'hero': {
      'backgroundImage': 'images/wix/hero1.jpg',
      'title': 'Explore. Travel. Experience.',
      'tagline': '🧗 Trips | Tours | Unique Experiences 🏕️',
      'description': 'A travel community for travellers, by travellers',
    },
    'upcomingBatches': {
      'enabled': true,
      'title': 'Upcoming Batches',
      'subtitle': 'Plan your next escape with our nearest available trip dates',
      'maxBatches': 3,
      'tripSelection': 'all',
      'tripIds': <String>[],
      'departureSelection': 'all',
      'departures': <Map<String, String>>[],
      'fields': {
        'price': true,
        'status': true,
        'weekday': true,
        'location': false,
        'duration': false,
        'difficulty': false,
        'image': false,
      },
    },
  };

  factory HomepageConfig.initial() =>
      HomepageConfig.parse(jsonEncode(defaults));

  factory HomepageConfig.parse(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic> || decoded['version'] != 1) {
      throw const FormatException(
        'Unsupported homepage configuration version.',
      );
    }
    Map<String, dynamic> fill(
      Map<String, dynamic> template,
      Map value,
      String path,
    ) {
      final unknown = value.keys.where((key) => !template.containsKey(key));
      if (unknown.isNotEmpty) {
        throw FormatException(
          'Unsupported fields in $path: ${unknown.join(', ')}',
        );
      }
      return {
        for (final entry in template.entries)
          entry.key: entry.value is Map<String, dynamic>
              ? fill(
                  entry.value as Map<String, dynamic>,
                  value[entry.key] is Map
                      ? value[entry.key] as Map
                      : value.containsKey(entry.key)
                      ? throw FormatException(
                          '$path.${entry.key} must be an object.',
                        )
                      : {},
                  '$path.${entry.key}',
                )
              : value.containsKey(entry.key)
              ? value[entry.key]
              : entry.value,
      };
    }

    if (decoded.containsKey('exploreDefaultSort') &&
        !const ['next', 'manager'].contains(decoded['exploreDefaultSort'])) {
      throw const FormatException('Unsupported homepage trip sort.');
    }
    final rawHero = decoded['hero'];
    if (decoded.containsKey('tripPageLayout') &&
        !const ['classic', 'cinematic'].contains(decoded['tripPageLayout'])) {
      throw const FormatException('Choose Classic or Cinematic.');
    }
    final data = fill(
      {
        ...defaults,
        if (decoded['festival'] is Map && (decoded['festival'] as Map).containsKey('nextBanner'))
          'festival': <String,dynamic>{
            ...(defaults['festival'] as Map),
            'nextBanner': defaults['festival'],
          },
        if(decoded.containsKey('homeLayout')) 'homeLayout':'classic',
        if(decoded.containsKey('explorer')) 'explorer':explorerDefaults(),
        if (decoded.containsKey('tripPageLayout')) 'tripPageLayout': 'classic',
        if (decoded.containsKey('exploreDefaultSort')) 'exploreDefaultSort': 'next',
        if (rawHero is Map)
          'hero': {
            ...(defaults['hero'] as Map<String, dynamic>),
            if (rawHero.containsKey('deviceImages'))
              'deviceImages': emptyDeviceImages,
            if (rawHero.containsKey('collage'))
              'collage': {
                'lead': emptyDeviceImages,
                'left': emptyDeviceImages,
                'right': emptyDeviceImages,
              },
          },
        'sections': homepageSectionDefaults(),
        'footer': FooterConfig.defaults(),
      },
      decoded,
      'homepage',
    );
    final festival = data['festival'] as Map;
    if(festival.containsKey('nextBanner')){
      final next=festival['nextBanner'] as Map;
      final end=DateTime.tryParse(festival['endsAt'].toString());
      final until=DateTime.tryParse(next['endsAt'].toString());
      if(end==null || until==null || !until.isAfter(end) ||
          !next['id'].toString().startsWith('auto-trip-')){
        throw const FormatException('Choose a trip departing after the current banner ends.');
      }
      next['startsAt']=festival['endsAt'];
      HomepageConfig.parse(jsonEncode({'version':1,'festival':next}));
    }
    for (final key in ['enabled', 'showCountdown']) {
      if (festival[key] is! bool)
        throw FormatException('Festival $key must be on or off.');
    }
    for (final key in [
      'id', 'festival', 'title', 'description', 'offer', 'image', 'imageAlt',
      'startsAt', 'endsAt', 'countdownAt', 'countdownLabel', 'animation',
      'buttonLabel', 'buttonUrl', 'mobileImage', 'imagePosition',
      'mobileImagePosition', 'conditions', 'priceLabel', 'frequency',
    ]) {
      if (festival[key] is! String)
        throw FormatException('Festival $key must be text.');
    }
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,80}$').hasMatch(festival['id'] as String))
      throw const FormatException('Use a simple campaign ID.');
    for (final key in ['image', 'mobileImage']) {
      final path = festival[key] as String;
      if (path.isNotEmpty && (!path.startsWith('images/') || !safeImage(path)))
        throw const FormatException('Choose a library photo.');
    }
    if ((festival['image'] as String).isEmpty)
      throw const FormatException('Choose a festival picture.');
    for (final key in ['startsAt', 'endsAt', 'countdownAt']) {
      if (DateTime.tryParse(festival[key] as String) == null ||
          !RegExp(r'(Z|[+-][0-9]{2}:[0-9]{2})$')
              .hasMatch(festival[key] as String))
        throw FormatException('Festival $key needs a date with timezone.');
    }
    if (!DateTime.parse(festival['endsAt'] as String)
        .isAfter(DateTime.parse(festival['startsAt'] as String)))
      throw const FormatException('End must follow start.');
    if (!const ['none', 'sparkles', 'confetti', 'fireworks']
            .contains(festival['animation']) ||
        !const ['session', 'daily'].contains(festival['frequency']))
      throw const FormatException('Unsupported campaign options.');
    final link = festival['buttonUrl'] as String;
    if ((!link.startsWith('trips/') &&
            link != 'trips.html' &&
            !link.startsWith('trips.html?')) ||
        link.contains('..') ||
        link.contains(':') ||
        link.contains('\\'))
      throw const FormatException('Choose a local trip link.');
    if (festival['delaySeconds'] is! int ||
        (festival['delaySeconds'] as int) < 0 ||
        (festival['delaySeconds'] as int) > 60)
      throw const FormatException('Delay must be 0–60 seconds.');
    validateDesigner(data);
    final rawSections = decoded['sections'];
    if (rawSections is Map &&
        rawSections['whyUs'] is Map &&
        rawSections['whyUs']['enabled'] == false) {
      for (final name in ['howItWorks', 'whyChooseUs']) {
        if (!rawSections.containsKey(name)) {
          data['sections'][name]['enabled'] = false;
        }
      }
    }
    HomepageSections.validate(data['sections'] as Map<String, dynamic>);
    FooterConfig.validate(data['footer'] as Map<String, dynamic>);
    if ((data['discovery'] as Map).values.any((value) => value is! bool)) {
      throw const FormatException('Discovery settings must be booleans.');
    }
    final stories = data['storyHighlights'] as Map<String, dynamic>;
    final storyItems = stories['items'];
    if (stories['enabled'] is! bool || storyItems is! List || storyItems.length > 12 ||
        storyItems.any((item) => item is! Map ||
          item['name'] is! String || item['image'] is! String || item['url'] is! String ||
          (item.containsKey('deviceImages') && !validDeviceImages(item['deviceImages'])) ||
          !isValidStory(item['name'] as String, item['image'] as String, item['url'] as String))) {
      throw const FormatException(
        'Each story needs a name, a cover image and an Instagram Highlight link.',
      );
    }
    final holidays = data['calendarHolidays'];
    final holidayDates = <String>{};
    if (holidays is! List || holidays.any((item) {
      if (item is! Map || item['date'] is! String || item['name'] is! String) return true;
      final day = item['date'] as String;
      final name = (item['name'] as String).trim();
      final parsed = DateTime.tryParse(day);
      return !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day) ||
          parsed == null || parsed.toIso8601String().substring(0, 10) != day ||
          name.isEmpty || name.length > 80 || !holidayDates.add(day);
    })) {
      throw const FormatException('Calendar holidays need a valid date and name.');
    }
    for (final order in (data['tripDisplayOrder'] as Map).values) {
      if (order is! List ||
          order.any((id) => id is! String || !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id)) ||
          order.toSet().length != order.length) {
        throw const FormatException('Trip display orders need unique trip IDs.');
      }
    }
    for (final section in ['tripGallery', 'destinationSlider']) {
      final gallery = data[section] as Map;
      const minimum = 2;
      if (gallery['autoSlide'] is! bool ||
          gallery['intervalSeconds'] is! int ||
          (gallery['intervalSeconds'] as int) < minimum ||
          (gallery['intervalSeconds'] as int) > 30) {
        throw FormatException(
          'Gallery slideshow needs an on/off choice and an interval from $minimum to 30 seconds.',
        );
      }
      }
    if ((data['pages'] as Map).values.any((value) => value is! String || value.length > 4000)) {
      throw const FormatException('Website page fields must be text up to 4000 characters.');
    }
    final presentation = data['presentation'] as Map<String, dynamic>;
    const allowedColours = ['default', 'teal', 'blue', 'purple', 'orange', 'gold', 'rose', 'green'];
    if ((presentation['partColours'] as Map).values.any((value) => !allowedColours.contains(value))) {
      throw const FormatException('Choose a colour from the available palette.');
    }
    if (!['forest', 'ocean', 'earth'].contains(presentation['preset']) ||
        !['center', 'top', 'bottom', 'left', 'right'].contains(presentation['heroFocalPoint']) ||
        !['center', 'top', 'bottom', 'left', 'right'].contains(presentation['heroMobileFocalPoint']) ||
        presentation['heroMotion'] is! bool ||
        presentation['animationsEnabled'] is! bool ||
        presentation['heroMobileImage'] is! String ||
        (presentation['heroMobileImage'] != '' && !safeImage(presentation['heroMobileImage'] as String)) ||
        presentation['heroSlides'] is! List ||
        (presentation['heroSlides'] as List).length > 2 ||
        (presentation['heroSlides'] as List).any((image) => image is! String || !safeImage(image))) {
      throw const FormatException('Choose an approved appearance, safe images and at most two additional hero photos.');
    }
    final hero = data['hero'] as Map<String, dynamic>;
    final batches = data['upcomingBatches'] as Map<String, dynamic>;
    for (final entry in {
      for (final key in ['backgroundImage', 'title', 'tagline', 'description'])
        key: hero[key],
      'batch title': batches['title'],
      'batch subtitle': batches['subtitle'],
    }.entries) {
      if (entry.value is! String ||
          (entry.value as String).trim().isEmpty ||
          (entry.value as String).length > 2000) {
        throw FormatException(
          '${entry.key} must be non-empty text (up to 2000 characters).',
        );
      }
    }
    if ((hero.containsKey('deviceImages') &&
            !validDeviceImages(hero['deviceImages'])) ||
        (hero['collage'] as Map?)?.values.any((images) => !validDeviceImages(images)) == true) {
      throw const FormatException('Choose valid homepage device photos.');
    }
    if (!safeImage(hero['backgroundImage'] as String)) {
      throw const FormatException(
        'Use an images/... path or a valid HTTPS image URL.',
      );
    }
    if (batches['enabled'] is! bool ||
        batches['maxBatches'] is! int ||
        (batches['maxBatches'] as int) < 1 ||
        (batches['maxBatches'] as int) > 12) {
      throw const FormatException(
        'Batch count must be between 1 and 12; visibility must be a boolean.',
      );
    }
    for (final key in ['tripSelection', 'departureSelection']) {
      if (!['all', 'selected'].contains(batches[key])) {
        throw FormatException('Invalid $key.');
      }
    }
    final ids = batches['tripIds'];
    if (ids is! List || ids.any((id) => id is! String || id.trim().isEmpty)) {
      throw const FormatException('Selected trip IDs must be a string list.');
    }
    batches['tripIds'] = ids.toSet().toList();
    final departures = batches['departures'];
    if (departures is! List) {
      throw const FormatException('Departures must be a list.');
    }
    final seen = <String>{};
    final normalized = <Map<String, String>>[];
    for (final item in departures) {
      if (item is! Map ||
          item.keys.any((key) => !['tripId', 'date'].contains(key)) ||
          item['tripId'] is! String ||
          (item['tripId'] as String).trim().isEmpty ||
          item['date'] is! String) {
        throw const FormatException(
          'Each departure needs a tripId and a valid date.',
        );
      }
      final range = TripDateUtils.parse(item['date'] as String);
      if (range == null) {
        throw FormatException('Invalid selected departure: ${item['date']}');
      }
      if (seen.add('${item['tripId']}|${range.key}')) {
        normalized.add({
          'tripId': item['tripId'] as String,
          'date': TripDateUtils.formatCanonical(range),
        });
      }
    }
    batches['departures'] = normalized;
    if ((batches['fields'] as Map).values.any((value) => value is! bool)) {
      throw const FormatException('Detail visibility values must be booleans.');
    }
    return HomepageConfig._(
      Map<String, dynamic>.from(jsonDecode(jsonEncode(data)) as Map),
    );
  }

  static bool isValidStory(String name, String image, String url) =>
      name.trim().isNotEmpty && name.length <= 32 && safeImage(image) &&
      RegExp(r'^https://(?:www\.)?instagram\.com/stories/highlights/\d+/?(?:\?[^\s]*)?$',
        caseSensitive: false).hasMatch(url);

  static bool safeImage(String value) {
    if (RegExp(r'''[\s"'()<>\\\x00-\x1f]''').hasMatch(value)) return false;
    final uri = Uri.tryParse(value);
    if (uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        uri.path.startsWith('/')) {
      return true;
    }
    return RegExp(r'^images/[A-Za-z0-9_./-]+$').hasMatch(value) &&
        !value.split('/').any((part) => part == '..' || part == '.');
  }

  List<String> get exploreOrder =>
      ((_data['tripDisplayOrder'] as Map)['explore'] as List).cast<String>();
  bool get hideComingSoon => (_data['discovery'] as Map)['hideComingSoonTrips'] == true;

  Map<String, dynamic> toJson() {
    final data = Map<String, dynamic>.from(jsonDecode(jsonEncode(_data)) as Map);
    final hero = data['hero'] as Map;
    bool emptySlots(Object? slots) =>
        slots is! Map || slots.values.every((value) => value == '');
    if (emptySlots(hero['deviceImages'])) hero.remove('deviceImages');
    final collage = hero['collage'] as Map?;
    collage?.removeWhere((_, slots) => emptySlots(slots));
    if (collage?.isEmpty == true) hero.remove('collage');
    return data;
  }
  String encode() {
    final data = toJson();
    final stories = data['storyHighlights'];
    if (stories['enabled'] == false && (stories['items'] as List).isEmpty) {
      data.remove('storyHighlights');
    }
    if (data['sections']['reviews']['source'] == 'manual') {
      (data['sections']['reviews'] as Map).remove('source');
    }
    // Keep the default document compatible with older manager installations.
    if (data['presentation']['animationsEnabled'] == true) {
      (data['presentation'] as Map).remove('animationsEnabled');
    }
    return '${const JsonEncoder.withIndent('  ').convert(data)}\n';
  }

  List<Map<String, dynamic>> selectedTrips(
    List<Map<String, dynamic>> trips, {
    DateTime? referenceDate,
  }) {
    final options = _data['upcomingBatches'] as Map;
    return [
      for (final trip in trips)
        if (options['tripSelection'] == 'all' ||
            (options['tripIds'] as List).contains(trip['id']))
          {
            ...trip,
            'availableDates': [
              for (final range in TripDateUtils.getUpcomingDateRanges(
                trip,
                referenceDate: referenceDate,
              ))
                if (options['departureSelection'] == 'all' ||
                    (options['departures'] as List).any(
                      (item) =>
                          item['tripId'] == trip['id'] &&
                          TripDateUtils.parse(item['date'] as String)?.key ==
                              range.key,
                    ))
                  TripDateUtils.formatCanonical(range),
            ],
          },
    ];
  }

  List<UpcomingBatch> buildBatches(
    List<Map<String, dynamic>> trips, {
    DateTime? referenceDate,
  }) {
    final options = _data['upcomingBatches'] as Map;
    if (options['enabled'] == false) return [];
    return TripDateUtils.buildUpcomingBatches(
      selectedTrips(trips, referenceDate: referenceDate),
      referenceDate: referenceDate,
      limit: options['maxBatches'] as int,
    );
  }
}
