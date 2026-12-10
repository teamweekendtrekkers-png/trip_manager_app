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

  @override
  State<DeviceCoverEditor> createState() => _DeviceCoverEditorState();
}

enum _CoverSource { upload, library, defaultPhoto }

class _DeviceCoverEditorState extends State<DeviceCoverEditor> {
  late String field = widget.slots.keys.first;
  bool busy = false;

  Future<void> choose(_CoverSource source) async {
    final selected = field;
    final (_, folder, width, height) = widget.slots[selected]!;
    final settings = context.read<SettingsProvider>().settings.copyWith();
    setState(() => busy = true);
    try {
      if (source == _CoverSource.library) {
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
          widget.onChanged(selected, path);
        }
        return;
      }

      final tripId = widget.placement ?? widget.trip['id']?.toString() ?? '';
      if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(tripId)) {
        throw StateError('Save the trip before uploading a device cover.');
      }
      final bytes = source == _CoverSource.defaultPhoto
          ? await _readDefaultPhoto()
          : await (await ImagePicker().pickImage(source: ImageSource.gallery))
              ?.readAsBytes();
      if (bytes == null || !mounted) return;
      final alignment = await showDialog<Alignment>(
        context: context,
        builder: (_) => _CropDialog(bytes: bytes, ratio: width / height),
      );
      if (alignment == null || !mounted) return;
      final current = context.read<SettingsProvider>().settings;
      if (current.repositoryOwner != settings.repositoryOwner ||
          current.repositoryName != settings.repositoryName ||
          current.branch != settings.branch ||
          current.githubToken != settings.githubToken) {
        throw StateError('Repository settings changed. Reopen the trip and try again.');
      }

      final dir = await Directory.systemTemp.createTemp('trip-cover-');
      final file = File('${dir.path}${Platform.pathSeparator}cover.png');
      try {
        await file.writeAsBytes(await _crop(bytes, width, height, alignment));
        if (!mounted) return;
        final result = await ImageUploadService(settings: settings).uploadImage(
          imageFile: file,
          tripId: tripId,
          coverFolder: folder,
        );
        if (!result.success || result.imagePath == null) {
          throw StateError(result.error ?? 'Upload failed.');
        }
        if (mounted) widget.onChanged(selected, result.imagePath);
      } finally {
        if (await file.exists()) await file.delete();
        await dir.delete();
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

  Future<Uint8List> _readDefaultPhoto() async {
    final path = widget.defaultImage.trim();
    final local = widget.localPhotoBytes?.call(path);
    if (local != null) return local;
    final uri = Uri.tryParse(widget.imageUrl(path));
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw StateError('Select a valid default photo first.');
    }
    final response = await http.get(uri).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      throw StateError('The default photo could not be loaded.');
    }
    return response.bodyBytes;
  }

  Future<Uint8List> _crop(
    Uint8List bytes, int width, int height, Alignment alignment,
  ) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      final original = frame.image;
      try {
        final originalSize = Size(original.width.toDouble(), original.height.toDouble());
        final target = Size(width.toDouble(), height.toDouble());
        final fit = applyBoxFit(BoxFit.cover, originalSize, target);
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawImageRect(
          original,
          alignment.inscribe(fit.source, Offset.zero & originalSize),
          Offset.zero & target,
          Paint()..filterQuality = FilterQuality.high,
        );
        final picture = recorder.endRecording();
        try {
          final output = await picture.toImage(width, height);
          try {
            final data = await output.toByteData(format: ui.ImageByteFormat.png);
            if (data == null) throw StateError('The crop could not be encoded.');
            return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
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

  Widget preview(String label, String path, double ratio, Object? focus) => SizedBox(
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
              child: switch (widget.localPhotoBytes?.call(path)) {
                final Uint8List bytes => Image.memory(bytes, fit: BoxFit.cover),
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
                errorBuilder: (_, _, _) => const Center(child: Text('Preview unavailable')),
              ),
              },
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final (_, _, width, height) = widget.slots[field]!;
    final divisor = width.gcd(height);
    final value = widget.trip[field];
    final deviceImage = value is String && value.isNotEmpty ? value : null;
    final gallery = (widget.trip['galleryImages'] as List? ?? []).whereType<String>();
    final card = (widget.trip['cardImage']?.toString())?.trim() ?? '';
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.singlePreviewLabel ?? 'Device covers', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final entry in widget.slots.entries)
                  ChoiceChip(
                    label: Text(entry.value.$1),
                    selected: field == entry.key,
                    selectedColor: colors.secondaryContainer,
                    onSelected: busy ? null : (_) => setState(() => field = entry.key),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Recommended: ${width ~/ divisor}:${height ~/ divisor} · $width × $height px'),
            Text(deviceImage == null ? 'Using default covers' : 'Custom cover selected'),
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
                if (deviceImage != null)
                  TextButton(
                    onPressed: busy ? null : () => widget.onChanged(field, null),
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
                  deviceImage ?? (card.isEmpty ? widget.defaultImage : card),
                  16 / 9,
                  deviceImage == null ? widget.trip['cardFocalPoint'] : null,
                ),
                preview(
                  'Trip page',
                  deviceImage ?? gallery.firstOrNull ?? widget.defaultImage,
                  width / height,
                  deviceImage == null ? widget.trip['imageFocalPoint'] : null,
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
  const _CropDialog({required this.bytes, required this.ratio});
  final Uint8List bytes;
  final double ratio;

  @override
  State<_CropDialog> createState() => _CropDialogState();
}

class _CropDialogState extends State<_CropDialog> {
  Alignment alignment = Alignment.center;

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
            AspectRatio(
              aspectRatio: widget.ratio,
              child: Image.memory(widget.bytes, fit: BoxFit.cover, alignment: alignment),
            ),
            const Text('Horizontal position'),
            Slider(
              min: -1,
              max: 1,
              value: alignment.x,
              onChanged: (x) => setState(() => alignment = Alignment(x, alignment.y)),
            ),
            const Text('Vertical position'),
            Slider(
              min: -1,
              max: 1,
              value: alignment.y,
              onChanged: (y) => setState(() => alignment = Alignment(alignment.x, y)),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        onPressed: () => Navigator.pop(context, alignment),
        child: const Text('Save crop'),
      ),
    ],
  );
}
