import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/widgets/device_cover_editor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'saved PNG keeps selected edge and zoom instead of resetting to centre',
    () async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      for (var i = 0; i < 3; i++) {
        canvas.drawRect(
          Rect.fromLTWH(i * 40.0, 0, 40, 80),
          Paint()..color = const [Colors.red, Colors.green, Colors.blue][i],
        );
      }
      final picture = recorder.endRecording();
      final source = await picture.toImage(120, 80);
      final bytes = (await source.toByteData(
        format: ui.ImageByteFormat.png,
      ))!.buffer.asUint8List();
      source.dispose();
      picture.dispose();
      for (final (alignment, zoom, expected) in [
        (Alignment.centerLeft, 2.0, Colors.red),
        (Alignment.center, 1.0, Colors.green),
        (Alignment.centerRight, 2.0, Colors.blue),
      ]) {
        final png = await DeviceCoverEditor.cropPhoto(
          bytes,
          80,
          80,
          alignment,
          zoom,
        );
        final codec = await ui.instantiateImageCodec(png);
        final output = (await codec.getNextFrame()).image;
        expect([output.width, output.height], [80, 80]);
        final pixel = await output.toByteData();
        expect(
          pixel!.getUint32((40 * 80 + 40) * 4),
          (expected.toARGB32() << 8 | 255) & 0xffffffff,
        );
        output.dispose();
        codec.dispose();
      }
    },
  );
}
