import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import 'package:trip_manager_app/services/manager_photo.dart';

void main() {
  test('large photo keeps its aspect ratio and stable content identifier', () {
    final pixels = img.Image(width: 2200, height: 1100);
    final jpg = img.encodeJpg(pixels);
    final data = Uint8List(400000)..setAll(0, jpg);
    final result = ManagerPhoto.prepare(data)!;
    expect(result.digest, sha256.convert(result.large).toString());
    final small = img.decodeJpg(result.preview)!;
    expect([small.width, small.height], [960, 480]);
    expect(img.decodeJpg(result.large)!.width, 2048);
    expect(ManagerPhoto.prepare(data)!.digest, result.digest);
  });
  test('small or transparent artwork stays unchanged', () {
    expect(ManagerPhoto.prepare(Uint8List(64)), isNull);
    final png = img.encodePng(
      img.Image(width: 1200, height: 700, numChannels: 4),
    );
    expect(ManagerPhoto.prepare(Uint8List(400000)..setAll(0, png)), isNull);
  });
}
