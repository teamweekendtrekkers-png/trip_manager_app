import '../models/trip_card_settings.dart';

class PhotoUse {
  final String? tripId;
  final String title;
  final String field;
  final int? index;
  const PhotoUse(this.tripId, this.title, this.field, [this.index]);
  String get label => index != null
      ? 'Gallery ${index! + 1}'
      : TripCardSettings.deviceCovers[field]?.$1 ??
            const {'image': 'Main photo', 'cardImage': 'Trip card'}[field] ??
            field;
  Map<String, dynamic> record(String before, String after) => {
    'trip': tripId,
    'field': field,
    'index': index,
    'before': before,
    'after': after,
  };
}

class PhotoIndex {
  final uses = <String, List<PhotoUse>>{};
  static bool allowed(String path) =>
      (path.startsWith('images/') || path.startsWith('https://')) &&
      !RegExp(
        r'payment[_-]?qr|/qr[_-]|/upi[_-]',
        caseSensitive: false,
      ).hasMatch(path);
  PhotoIndex(
    Iterable<String> files,
    List<Map<String, dynamic>> trips,
    Map? home,
  ) {
    void add(dynamic value, PhotoUse use) {
      if (value is String && allowed(value)) (uses[value] ??= []).add(use);
    }

    for (final file in files) {
      if (allowed(file)) uses[file] = [];
    }
    for (final trip in trips) {
      final id = trip['id']?.toString();
      final title = trip['title']?.toString() ?? id ?? 'Trip';
      for (final field in [
        'image',
        'cardImage',
        ...TripCardSettings.deviceCovers.keys,
        ...TripCardSettings.placementCovers,
      ]) {
        add(trip[field], PhotoUse(id, title, field));
      }
      final gallery = trip['galleryImages'];
      if (gallery is List) {
        for (var i = 0; i < gallery.length; i++) {
          add(gallery[i], PhotoUse(id, title, 'galleryImages', i));
        }
      }
    }
    void visit(dynamic value, String section) {
      if (value is Map) {
        value.forEach((k, v) => visit(v, '$section / $k'));
      } else if (value is List) {
        for (var i = 0; i < value.length; i++) {
          visit(value[i], '$section ${i + 1}');
        }
      } else if (value is String &&
          (value.startsWith('images/') ||
              RegExp(
                r'\.(jpe?g|png|webp|avif)([?#]|$)',
                caseSensitive: false,
              ).hasMatch(value))) {
        add(value, PhotoUse(null, 'Homepage', section.replaceFirst(' / ', '')));
      }
    }

    visit(home, '');
  }

  // A stale restore must never replace an intervening change or another slot.
  static List<Map<String, dynamic>> apply(
    List<Map<String, dynamic>> trips,
    List<Map<String, dynamic>> edits, {
    bool reverse = false,
  }) {
    final result = trips.map((t) => Map<String, dynamic>.from(t)).toList();
    for (final edit in edits) {
      final trip = result.singleWhere((t) => t['id'] == edit['trip']);
      final field = edit['field'] as String;
      final from = edit[reverse ? 'after' : 'before'] as String;
      final to = edit[reverse ? 'before' : 'after'] as String;
      if (!allowed(to)) throw StateError('Invalid photo');
      if (field == 'galleryImages') {
        final items = List<String>.from(trip[field] as List);
        final i = edit['index'] as int;
        if (i < 0 ||
            i >= items.length ||
            items[i] != from ||
            items.contains(to))
          throw StateError('Gallery conflict');
        items[i] = to;
        trip[field] = items;
      } else {
        if (![
              'image',
              'cardImage',
              ...TripCardSettings.deviceCovers.keys,
              ...TripCardSettings.placementCovers,
            ].contains(field) ||
            trip[field] != from)
          throw StateError('Photo changed');
        if ((TripCardSettings.deviceCovers.containsKey(field) ||
                TripCardSettings.placementCovers.contains(field)) &&
            TripCardSettings.fieldError(field, to) != null)
          throw StateError('Invalid device cover');
        trip[field] = to;
      }
    }
    return result;
  }
}
