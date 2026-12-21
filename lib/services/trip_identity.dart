/// Permanent IDs are assigned on creation only. Published links are reserved too.
abstract final class TripIdentity {
  static String stem(String value) {
    final words = RegExp('[a-z0-9]+').allMatches(value.toLowerCase())
        .map((m) => m.group(0)!).toList();
    final raw = words.join('-');
    if (raw.isEmpty || const {'constructor','prototype','proto'}.contains(raw)) {
      return 'new-trip';
    }
    if (raw.length <= 54) return raw;
    final cut = raw.lastIndexOf('-', 54);
    return raw.substring(0, cut < 12 ? 54 : cut);
  }

  static String suggest(String title, Iterable<Map<String, dynamic>> trips) {
    final used = <String>{};
    for (final row in trips) {
      used.addAll([row['id'], row['publicSlug'],
        if (row['previousSlugs'] is List) ...row['previousSlugs'] as List,
      ].whereType<String>());
    }
    final base = stem(title);
    var candidate = base;
    for (var n = 2; used.contains(candidate); n++) {
      candidate = '$base-$n';
    }
    return candidate;
  }

  static bool needsReview(String id, String title) {
    if (id.isEmpty || title.trim().isEmpty) return false;
    if (RegExp(r'^trip_\d+$').hasMatch(id)) return true;
    Set<String> keywords(String text) => RegExp('[a-z]{3,}')
        .allMatches(text.toLowerCase()).map((m) => m.group(0)!)
        .where((w) => !const {'trip','tour','the','trek','weekend','with',
          'day','days','night','nights','and','copy','new','special','from',
          'adventure','road','party','escape','falls'}.contains(w)).toSet();
    final tokens = keywords(id);
    final names = keywords(title);
    return tokens.isNotEmpty && names.isNotEmpty && tokens.intersection(names).isEmpty;
  }
}
