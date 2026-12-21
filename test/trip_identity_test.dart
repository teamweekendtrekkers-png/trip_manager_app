import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/services/trip_identity.dart';

void main() {
  test('ID suggestions reserve public URLs, IDs and old links', () {
    expect(TripIdentity.suggest('Badami & Hampi!', [
      {'id':'badami-hampi', 'publicSlug':'badami-hampi-2',
       'previousSlugs':['badami-hampi-3']},
    ]), 'badami-hampi-4');
    expect(TripIdentity.suggest('constructor', []), 'new-trip');
  });
  test('review flags unrelated IDs without renaming similar trips', () {
    expect(TripIdentity.needsReview('wayanad-pool-party','Kodachadri Trek'), isTrue);
    expect(TripIdentity.needsReview('trip_1792519339566','Srisailam'), isTrue);
    expect(TripIdentity.needsReview('kannur-theyyam','Theyyam Experience'), isFalse);
    expect(TripIdentity.needsReview('scuba-day-trip','Gokarna 3 Day Trip'), isTrue);
  });
}
