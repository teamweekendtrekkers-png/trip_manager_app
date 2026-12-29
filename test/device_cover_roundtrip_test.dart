import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/models/trip_card_settings.dart';
import 'package:trip_manager_app/services/trips_parser.dart';

void main() {
  test('independent device crops survive publishing, replacement and reset', () {
    final keys = {
      ...TripCardSettings.deviceCovers.keys,
      ...TripCardSettings.placementCovers,
    };
    Map<String, dynamic> reopen(Map<String, dynamic> trip) =>
        TripsParser.parseTripsDocument(TripsParser.generateTripsDataJs([trip]))
            .trips.single;
    final trip = <String, dynamic>{
      'id': 'coast',
      'title': 'Weekend',
      'image': 'images/trips/base.jpg',
      for (final key in keys) key: 'images/device-covers/desktop/$key.png',
    };
    final restored = reopen(trip);
    for (final key in keys) {
      expect(restored[key], trip[key], reason: key);
    }
    restored['cardCoverTablet'] = 'images/gallery/coast/library.jpg';
    restored.remove('pageCoverDesktop');
    final updated = reopen(restored);
    expect(updated['cardCoverTablet'], restored['cardCoverTablet']);
    expect(updated['pageCoverDesktop'], isNull);
    expect(updated['coverDesktop'], trip['coverDesktop']);
  });
}
