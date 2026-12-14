import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;

class ManagerPhoto {
  final Uint8List large;
  final Uint8List preview;
  final String digest;

  ManagerPhoto(this.large, this.preview)
    : digest = sha256.convert(large).toString();

  static ManagerPhoto? prepare(Uint8List bytes) {
    if (bytes.length < 350000 || bytes.length > 24000000) return null;
    final decoder = img.findDecoderForData(bytes);
    final info = decoder?.startDecode(bytes);
    if (info == null ||
        info.numFrames != 1 ||
        info.width * info.height > 25000000)
      return null;
    if (info.width <= 960 && info.height <= 960) return null;
    final decoded = decoder!.decodeFrame(0);
    if (decoded == null) return null;
    if (decoded.hasAlpha && decoded.any((p) => p.a != p.maxChannelValue))
      return null;
    final oriented = img.bakeOrientation(decoded);
    oriented.exif = img.ExifData();
    img.Image fit(int limit) {
      if (oriented.width <= limit && oriented.height <= limit) return oriented;
      return oriented.width >= oriented.height
          ? img.copyResize(
              oriented,
              width: limit,
              interpolation: img.Interpolation.linear,
            )
          : img.copyResize(
              oriented,
              height: limit,
              interpolation: img.Interpolation.linear,
            );
    }

    final large = img.encodeJpg(fit(2048), quality: 92);
    final preview = img.encodeJpg(fit(960), quality: 84);
    if (preview.length >= bytes.length || large.length > 8000000) return null;
    return ManagerPhoto(large, preview);
  }
}
