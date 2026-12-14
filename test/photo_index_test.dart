import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/services/photo_index.dart';

void main() {
  const a = 'images/trips/a.jpg', b = 'images/trips/b.jpg';
  final trips = <Map<String, dynamic>>[
    {
      'id': 'one',
      'title': 'One',
      'image': a,
      'galleryImages': [b, a],
    },
    {'id': 'two', 'coverDesktop': a, 'cardImage': b},
  ];
  final index = PhotoIndex(
    [a, b, 'images/trips/payment_qr_1.png', 'images/empty.jpg'],
    trips,
    {
      'stories': [
        {'cover': a},
      ],
      'hero': {'image': 'images/trips/a.jpg2'},
    },
  );
  test('exact nested references, galleries and payment exclusions', () {
    expect(index.uses[a], hasLength(4));
    expect(index.uses[a]!.last.title, 'Homepage');
    expect(index.uses[a]![1].label, 'Gallery 2');
    expect(index.uses['images/empty.jpg'], isEmpty);
    expect(index.uses.containsKey('images/trips/payment_qr_1.png'), isFalse);
  });
  test(
    'replace selected fields and restore without overwriting other edits',
    () {
      final edits = [
        index.uses[a]!.first.record(a, b),
        index.uses[a]![2].record(a, b),
      ];
      final next = PhotoIndex.apply(trips, edits);
      expect(next[0]['image'], b);
      expect(next[1]['coverDesktop'], b);
      expect(next[0]['galleryImages'], [b, a]);
      next[0]['title'] = 'New';
      final previous = PhotoIndex.apply(next, edits, reverse: true);
      expect(previous[0]['title'], 'New');
      expect(previous[1]['cardImage'], b);
      expect(previous[1]['coverDesktop'], a);
      next[0]['image'] = 'images/other.jpg';
      expect(
        () => PhotoIndex.apply(next, edits, reverse: true),
        throwsStateError,
      );
    },
  );
  test('duplicate gallery replacement fails atomically', () {
    expect(
      () => PhotoIndex.apply(trips, [
        index.uses[a]!.first.record(a, b),
        index.uses[a]![1].record(a, b),
      ]),
      throwsStateError,
    );
    expect(trips.first['image'], a);
  });
}
