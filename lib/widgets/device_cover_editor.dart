import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../models/trip_card_settings.dart';
import '../providers/settings_provider.dart';
import '../screens/manager_tools_screen.dart';
import '../services/image_upload_service.dart';
import 'manager_navigation.dart';

class DeviceCoverEditor extends StatefulWidget {
  const DeviceCoverEditor({
    super.key,
    required this.trip,
    required this.defaultImage,
    required this.imageUrl,
    required this.onChanged,
    this.placement,
    this.slots = TripCardSettings.deviceCovers,
    this.singlePreviewLabel,
    this.localPhotoBytes,
  });

  final Map<String, dynamic> trip;
  final String? placement;
  final Map<String, (String, String, int, int)> slots;
  final String? singlePreviewLabel;
  final Uint8List? Function(String)? localPhotoBytes;
  final String defaultImage;
  final String Function(String) imageUrl;
  final void Function(String, String?) onChanged;

  static Future<Uint8List> cropPhoto(
    Uint8List bytes,
    int width,
    int height,
    Alignment alignment,
    double zoom,
  ) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      final original = frame.image;
      try {
        final originalSize = Size(
          original.width.toDouble(),
          original.height.toDouble(),
        );
        final target = Size(width.toDouble(), height.toDouble());
        final fit = applyBoxFit(BoxFit.cover, originalSize, target);
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawImageRect(
          original,
          alignment.inscribe(fit.source / zoom, Offset.zero & originalSize),
          Offset.zero & target,
          Paint()..filterQuality = FilterQuality.high,
        );
        final picture = recorder.endRecording();
        try {
          final output = await picture.toImage(width, height);
          try {
            final data = await output.toByteData(
              format: ui.ImageByteFormat.png,
            );
            if (data == null)
              throw StateError('The crop could not be encoded.');
            return data.buffer.asUint8List(
              data.offsetInBytes,
              data.lengthInBytes,
            );
          } finally {
            output.dispose();
          }
        } finally {
          picture.dispose();
        }
      } finally {
        original.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  @override
  State<DeviceCoverEditor> createState() => _DeviceCoverEditorState();
}

enum _CoverSource { upload, library, cropLibrary, current, defaultPhoto }

class _DeviceCoverEditorState extends State<DeviceCoverEditor> {
  late String slot = widget.slots.keys.first;
  String placement = '';
  String keyFor(String prefix) =>
      prefix.isEmpty ? slot : prefix + 'C' + slot.substring(1);
  String get field => keyFor(placement);
  (String, String, int, int) get dimensions {
    final (name, folder, w, h) = widget.slots[slot]!;
    return (name, folder, w, placement == 'card' ? w * 9 ~/ 16 : h);
  }

  String? selectedPath(String prefix) {
    final path = widget.trip[keyFor(prefix)];
    return path is String && path.isNotEmpty ? path : null;
  }

  bool busy = false;
  final _savedPreviews = <String, Uint8List>{};

  Future<void> choose(_CoverSource source) async {
    final selected = field;
    final (_, folder, width, height) = dimensions;
    final settings = context.read<SettingsProvider>().settings.copyWith();
    setState(() => busy = true);
    try {
      String? libraryPath;
      if (source == _CoverSource.library ||
          source == _CoverSource.cropLibrary) {
        final path = await Navigator.push<String>(
          context,
          MaterialPageRoute(
            builder: (_) => const ManagerToolsScreen(
              tool: ManagerDestination.library,
              choosePhoto: true,
            ),
          ),
        );
        if (mounted && path != null) {
          final error = TripCardSettings.fieldError(selected, path);
          if (error != null) throw StateError(error);
          if (source == _CoverSource.library) {
            widget.onChanged(selected, path);
            return;
          }
          libraryPath = path;
        } else {
          return;
        }
      }

      final tripId = widget.placement ?? widget.trip['id']?.toString() ?? '';
      if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(tripId)) {
        throw StateError('Save the trip before uploading a device cover.');
      }
      final bytes = source != _CoverSource.upload
          ? await _readPhoto(
              libraryPath ??
                  (source == _CoverSource.current
                      ? widget.trip[selected] as String
                      : widget.defaultImage.trim()),
            )
          : await (await ImagePicker().pickImage(
              source: ImageSource.gallery,
            ))?.readAsBytes();
      if (bytes == null || !mounted) return;
      final savedPath = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _CropDialog(
          bytes: bytes,
          ratio: width / height,
          target: '${dimensions.$1} · $width × $height px',
          save: (alignment, zoom) async {
            final cropped = await DeviceCoverEditor.cropPhoto(bytes, width, height, alignment, zoom);
            if (!mounted) throw StateError('Reopen this editor and try again.');
            final current = context.read<SettingsProvider>().settings;
            if (current.repositoryOwner != settings.repositoryOwner ||
                current.repositoryName != settings.repositoryName ||
                current.branch != settings.branch ||
                current.githubToken != settings.githubToken) {
              throw StateError(
                'Repository settings changed. Reopen the editor and try again.',
              );
            }
            final dir = await Directory.systemTemp.createTemp('trip-cover-');
            final file = File('${dir.path}${Platform.pathSeparator}cover.png');
            try {
              await file.writeAsBytes(cropped);
              final result = await ImageUploadService(settings: settings)
                  .uploadImage(
                    imageFile: file,
                    tripId: tripId,
                    coverFolder: folder,
                  );
              final path = result.imagePath;
              if (!result.success || path == null) {
                throw StateError(result.error ?? 'Upload failed.');
              }
              if (mounted) _savedPreviews[path] = cropped;
              return path;
            } finally {
              if (await file.exists()) await file.delete();
              await dir.delete();
            }
          },
        ),
      );
      if (savedPath != null && mounted) {
        widget.onChanged(selected, savedPath);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Crop applied. Save and publish to update the website.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not set the device cover. $error')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<Uint8List> _readPhoto(String path) async {
    final local = _savedPreviews[path] ?? widget.localPhotoBytes?.call(path);
    if (local != null) return local;
    final hash = RegExp(r'r2-([a-f0-9]{64})\.jpg$').firstMatch(path)?.group(1);
    if (hash != null) {
      try {
        final large = await http
            .get(
              Uri.https('images.teamweekendtrekkers.com', '/manager/$hash.jpg'),
            )
            .timeout(const Duration(seconds: 6));
        if (large.statusCode == 200 && large.bodyBytes.isNotEmpty)
          return large.bodyBytes;
      } catch (_) {
        /* Use the repository copy below. */
      }
    }
    final uri = Uri.tryParse(widget.imageUrl(path));
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw StateError('Select a valid default photo first.');
    }
    final response = await http.get(uri).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      throw StateError('The default photo could not be loaded.');
    }
    return response.bodyBytes;
  }

  Widget preview(String label, String path, double ratio, Object? focus) =>
      SizedBox(
        width: 300,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label),
            const SizedBox(height: 4),
            if (path.isEmpty)
              const Text('Choose a default trip image to see a preview.')
            else
              AspectRatio(
                aspectRatio: ratio,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: switch (_savedPreviews[path] ??
                      widget.localPhotoBytes?.call(path)) {
                    final Uint8List bytes => Image.memory(
                      bytes,
                      fit: BoxFit.cover,
                    ),
                    null => Image.network(
                      widget.imageUrl(path),
                      fit: BoxFit.cover,
                      alignment: switch (focus) {
                        'top' => Alignment.topCenter,
                        'bottom' => Alignment.bottomCenter,
                        'left' => Alignment.centerLeft,
                        'right' => Alignment.centerRight,
                        _ => Alignment.center,
                      },
                      errorBuilder: (_, _, _) =>
                          const Center(child: Text('Preview unavailable')),
                    ),
                  },
                ),
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final (_, _, width, height) = dimensions;
    final divisor = width.gcd(height);
    final value = widget.trip[field];
    final deviceImage = value is String && value.isNotEmpty ? value : null;
    final cardCover = selectedPath('card') ?? selectedPath('');
    final pageCover = selectedPath('page') ?? selectedPath('');
    final gallery = (widget.trip['galleryImages'] as List? ?? [])
        .whereType<String>();
    final card = (widget.trip['cardImage']?.toString())?.trim() ?? '';
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.singlePreviewLabel ?? 'Device covers',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final entry in widget.slots.entries)
                  ChoiceChip(
                    label: Text(entry.value.$1),
                    selected: slot == entry.key,
                    selectedColor: colors.secondaryContainer,
                    onSelected: busy
                        ? null
                        : (_) => setState(() => slot = entry.key),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (widget.singlePreviewLabel == null) ...[
              Wrap(
                spacing: 6,
                children: [
                  for (final item in const {
                    '': 'Shared',
                    'card': 'Card only',
                    'page': 'Page only',
                  }.entries)
                    ChoiceChip(
                      label: Text(item.value),
                      selected: placement == item.key,
                      onSelected: busy
                          ? null
                          : (_) => setState(() => placement = item.key),
                    ),
                ],
              ),
              const Text(
                'Card and page crops override the shared photo for this screen size.',
              ),
            ],
            Text(
              'Recommended: ${width ~/ divisor}:${height ~/ divisor} · $width × $height px',
            ),
            Text(
              deviceImage == null
                  ? (placement.isNotEmpty && selectedPath('') != null
                        ? 'Using shared cover'
                        : 'Using default covers')
                  : 'Custom cover selected',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton.icon(
                  onPressed: busy ? null : () => choose(_CoverSource.upload),
                  icon: const Icon(Icons.crop),
                  label: const Text('Upload and crop'),
                ),
                OutlinedButton.icon(
                  onPressed: busy ? null : () => choose(_CoverSource.library),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Select from library'),
                ),
                OutlinedButton.icon(
                  onPressed: busy || widget.defaultImage.trim().isEmpty
                      ? null
                      : () => choose(_CoverSource.defaultPhoto),
                  icon: const Icon(Icons.crop_original_outlined),
                  label: const Text('Crop default photo'),
                ),
                OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () => choose(_CoverSource.cropLibrary),
                  icon: const Icon(Icons.crop),
                  label: const Text('Crop library photo'),
                ),
                if (deviceImage != null)
                  OutlinedButton.icon(
                    onPressed: busy ? null : () => choose(_CoverSource.current),
                    icon: const Icon(Icons.tune),
                    label: const Text('Adjust this crop'),
                  ),
                if (deviceImage != null)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => widget.onChanged(field, null),
                    child: const Text('Use default covers'),
                  ),
              ],
            ),
            if (busy) const LinearProgressIndicator(),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                if (widget.singlePreviewLabel != null)
                  preview(
                    'Preview',
                    deviceImage ?? widget.defaultImage,
                    width / height,
                    null,
                  )
                else ...[
                  preview(
                    'Trip card',
                    cardCover ?? (card.isEmpty ? widget.defaultImage : card),
                    16 / 9,
                    cardCover == null ? widget.trip['cardFocalPoint'] : null,
                  ),
                  preview(
                    'Trip page',
                    pageCover ?? gallery.firstOrNull ?? widget.defaultImage,
                    widget.slots[slot]!.$3 / widget.slots[slot]!.$4,
                    pageCover == null ? widget.trip['imageFocalPoint'] : null,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CropDialog extends StatefulWidget {
  const _CropDialog({
    required this.bytes,
    required this.ratio,
    required this.target,
    required this.save,
  });
  final Uint8List bytes;
  final double ratio;
  final String target;
  final Future<String> Function(Alignment, double) save;

  @override
  State<_CropDialog> createState() => _CropDialogState();
}

class _CropDialogState extends State<_CropDialog> {
  Alignment alignment = Alignment.center;
  double zoom = 1;
  bool saving = false;
  String? error;

  Future<void> _save() async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final path = await widget.save(alignment, zoom);
      if (mounted) Navigator.pop(context, path);
    } catch (failure) {
      if (mounted)
        setState(() {
          error = failure.toString();
          saving = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Crop device cover'),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.target),
            const SizedBox(height: 8),
            AspectRatio(
              aspectRatio: widget.ratio,
              child: ClipRect(
                child: Transform.scale(
                  alignment: alignment,
                  scale: zoom,
                  child: Image.memory(
                    widget.bytes,
                    fit: BoxFit.cover,
                    alignment: alignment,
                  ),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(child: Text('Zoom ${zoom.toStringAsFixed(1)}×')),
                TextButton(
                  onPressed: saving
                      ? null
                      : () => setState(() {
                          zoom = 1;
                          alignment = Alignment.center;
                        }),
                  child: const Text('Reset'),
                ),
              ],
            ),
            Slider(
              min: 1,
              max: 3,
              value: zoom,
              onChanged: saving
                  ? null
                  : (value) => setState(() => zoom = value),
            ),
            const Text('Horizontal position'),
            Slider(
              min: -1,
              max: 1,
              value: alignment.x,
              onChanged: saving
                  ? null
                  : (x) =>
                        setState(() => alignment = Alignment(x, alignment.y)),
            ),
            const Text('Vertical position'),
            Slider(
              min: -1,
              max: 1,
              value: alignment.y,
              onChanged: saving
                  ? null
                  : (y) =>
                        setState(() => alignment = Alignment(alignment.x, y)),
            ),
            if (saving) const LinearProgressIndicator(),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: saving ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: saving ? null : _save,
        child: Text(saving ? 'Saving crop…' : 'Save crop'),
      ),
    ],
  );
}
