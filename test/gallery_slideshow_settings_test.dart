import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/models/homepage_config.dart';

void main() {
  test('older website settings receive gallery defaults', () {
    final data = HomepageConfig.initial().toJson()..remove('tripGallery');
    expect(HomepageConfig.parse(jsonEncode(data)).toJson()['tripGallery'],
        {'autoSlide': true, 'intervalSeconds': 3});
  });
  test('gallery on/off and timing survive publishing serialization', () {
    for (final seconds in [2, 3, 7, 30]) {
      final data = HomepageConfig.initial().toJson();
      data['tripGallery'] = {'autoSlide': false, 'intervalSeconds': seconds};
      final saved = HomepageConfig.parse(jsonEncode(data));
      expect(HomepageConfig.parse(saved.encode()).toJson()['tripGallery'],
          data['tripGallery']);
    }
  });
  test('homepage slider defaults to three and accepts two independently', () {
    final data = HomepageConfig.initial().toJson();
    expect(data['destinationSlider']['intervalSeconds'], 3);
    data['destinationSlider']['intervalSeconds'] = 2;
    final saved = HomepageConfig.parse(jsonEncode(data)).toJson();
    expect(saved['destinationSlider']['intervalSeconds'], 2);
    expect(saved['tripGallery']['intervalSeconds'], 3);
    data['destinationSlider']['intervalSeconds'] = 1;
    expect(() => HomepageConfig.parse(jsonEncode(data)), throwsFormatException);
  });
  test('destination slider has independent on/off and timing settings', () {
    final data = HomepageConfig.initial().toJson();
    data['destinationSlider'] = {'autoSlide': false, 'intervalSeconds': 8};
    final saved = HomepageConfig.parse(jsonEncode(data)).toJson();
    expect(saved['destinationSlider'], {'autoSlide': false, 'intervalSeconds': 8});
    expect(saved['tripGallery'], {'autoSlide': true, 'intervalSeconds': 3});
  });
  test('gallery rejects invalid timing and visibility values', () {
    for (final value in [1, 31, 4.5, '5', null]) {
      final data = HomepageConfig.initial().toJson();
      data['tripGallery']['intervalSeconds'] = value;
      expect(() => HomepageConfig.parse(jsonEncode(data)),
          throwsFormatException);
    }
    final data = HomepageConfig.initial().toJson();
    data['tripGallery']['autoSlide'] = 'true';
    expect(() => HomepageConfig.parse(jsonEncode(data)), throwsFormatException);
  });
}
