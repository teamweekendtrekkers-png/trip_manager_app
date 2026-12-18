import 'dart:io';
import 'package:image_picker/image_picker.dart';
import '../services/image_upload_service.dart';
import 'package:flutter/material.dart';
import '../services/photo_index.dart';
import '../services/draft_store.dart';
import '../services/github_service.dart';
import '../providers/trips_provider.dart';
import '../models/trip_card_settings.dart';

class PhotoLibrary extends StatefulWidget {
  const PhotoLibrary({
    super.key,
    required this.files,
    required this.home,
    required this.provider,
    required this.service,
    required this.picker,
    required this.complete,
  });
  final List<String> files;
  final Map? home;
  final TripsProvider provider;
  final GitHubService service;
  final bool picker, complete;
  @override
  State<PhotoLibrary> createState() => _PhotoLibraryState();
}

class _PhotoLibraryState extends State<PhotoLibrary> {
  String query = '', filter = 'All photos';
  String? slot, replacing;
  int limit = 16;
  final selected = <String>{};
  final search = TextEditingController();
  final added = <String>{};
  final failed = <XFile>[];
  int done = 0, total = 0;
  bool sending = false;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void reset() {
    search.clear();
    query = '';
    filter = 'All photos';
    slot = null;
    limit = 16;
    selected.clear();
  }

  Future<void> upload({bool retry = false}) async {
    final settings = widget.service.settings.copyWith();
    final target = scope;
    setState(() {
      sending = true;
      done = total = 0;
    });
    try {
      final files = retry
          ? failed.toList()
          : await ImagePicker().pickMultiImage();
      if (!mounted || files.isEmpty) return;
      final confirm =
          retry ||
          await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text('Upload ${files.length} photos?'),
                  content: const Text(
                    'Trip card 16:9 · 1600 × 900 px. Gallery 4:3 · 1600 × 1200 px. Hero 16:7 · 1600 × 700 px. Story 1:1 · 800 × 800 px. Only upload public trip photos. Files are stored immediately. Choose a photo in an editor and publish to display it on the website.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Upload'),
                    ),
                  ],
                ),
              ) ==
              true;
      if (!mounted || !confirm) return;
      setState(() {
        failed.clear();
        total = files.length;
        reset();
      });
      final uploader = ImageUploadService(settings: settings);
      for (final file in files) {
        if (!mounted || target != widget.provider.draftScope) return;
        final result =
            RegExp(
              r'\.(jpg|jpeg|png|webp|avif)$',
              caseSensitive: false,
            ).hasMatch(file.path)
            ? await uploader.uploadImage(
                imageFile: File(file.path),
                tripId: 'library',
              )
            : null;
        if (!mounted) return;
        setState(() {
          done++;
          if (result?.success == true && result?.imagePath != null) {
            added.add(result!.imagePath!);
          } else {
            failed.add(file);
          }
        });
      }
      notify('${done - failed.length} of $total uploaded');
      if (mounted && target == scope) await widget.service.listPhotoPaths();
    } catch (_) {
      notify(
        'Upload or refresh interrupted. Refresh the library to check saved photos.',
      );
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  String get scope => DraftStore.scope(widget.service.settings);
  Map<String, dynamic> data(String name) => Map<String, dynamic>.from(
    DraftStore.read(scope, name)?['data'] as Map? ?? {},
  );
  List<Map<String, dynamic>> get history => [
    for (final row in data('photo-history')['items'] ?? [])
      Map<String, dynamic>.from(row as Map),
  ];
  String url(String path) {
    final s = widget.service.settings;
    return path.startsWith('https://')
        ? path
        : 'https://raw.githubusercontent.com/${s.repositoryOwner}/${s.repositoryName}/${s.branch}/$path';
  }

  Widget image(String path, {bool full = false}) => Image.network(
    url(path),
    fit: full ? BoxFit.contain : BoxFit.cover,
    cacheWidth: full ? null : 480,
    errorBuilder: (_, __, ___) =>
        const Center(child: Icon(Icons.broken_image_outlined)),
  );
  void notify(String message) {
    if (mounted)
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> metadata(
    String name,
    Set<String> paths, {
    bool restore = false,
  }) async {
    if (!DraftStore.available) {
      notify('Local storage unavailable. Try again after restarting.');
      return;
    }
    final values = data(name);
    if (name == 'photo-tags') {
      var tag = paths.length == 1 ? values[paths.first]?.toString() ?? '' : '';
      final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            paths.length == 1
                ? 'Edit tags'
                : 'Add tags to ${paths.length} photos',
          ),
          content: TextFormField(
            initialValue: tag,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Comma-separated tags',
            ),
            onChanged: (v) => tag = v,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save tags'),
            ),
          ],
        ),
      );
      if (!mounted || saved != true) return;
      for (final p in paths) {
        values[p] = {
          if (paths.length > 1) ...(values[p] ?? '').toString().split(','),
          ...tag.split(','),
        }.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet().join(', ');
      }
    } else {
      for (final p in paths) {
        if (restore) {
          values.remove(p);
        } else {
          values[p] = true;
        }
      }
    }
    try {
      await DraftStore.write(scope, name, values);
      if (mounted) setState(selected.clear);
    } catch (_) {
      notify('Could not save library preferences.');
    }
  }

  Future<void> change(
    String before,
    String after,
    List<PhotoUse> uses, {
    Map<String, dynamic>? restore,
  }) async {
    final targets = uses.where((u) => u.tripId != null).toSet();
    final picked = {...targets};
    final reverse = restore != null;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(
            reverse ? 'Restore previous photo?' : 'Replace trip photos',
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 120,
                    child: Row(
                      children: [
                        Expanded(child: image(before, full: true)),
                        const Icon(Icons.arrow_forward),
                        Expanded(child: image(after, full: true)),
                      ],
                    ),
                  ),
                  const Text(
                    'Changes are saved to trip drafts. Review and publish separately.',
                  ),
                  if (reverse)
                    Text(
                      'Restore ${(restore['edits'] as List).length} placements only if they still match.',
                    ),
                  if (uses.any((u) => u.tripId == null))
                    const Text(
                      'Homepage photos stay unchanged. Edit those in Homepage.',
                    ),
                  for (final u in targets)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(u.title),
                      subtitle: Text(u.label),
                      value: picked.contains(u),
                      onChanged: (v) => update(() {
                        if (v == true) {
                          picked.add(u);
                        } else {
                          picked.remove(u);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: !reverse && picked.isEmpty
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: Text(reverse ? 'Restore draft' : 'Apply to drafts'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || confirmed != true) return;
    final p = widget.provider;
    if (p.isLoading ||
        !p.hasCompleteRemoteSnapshot ||
        scope != p.draftScope ||
        !DraftStore.available) {
      notify('Workspace unavailable. Refresh and retry.');
      return;
    }
    final edits = reverse
        ? [
            for (final e in restore['edits'] as List)
              Map<String, dynamic>.from(e as Map),
          ]
        : picked.map((u) => u.record(before, after)).toList();
    try {
      final next = PhotoIndex.apply(p.trips, edits, reverse: reverse);
      final records = history;
      if (reverse) {
        records.removeWhere((r) => r['time'] == restore['time']);
      } else {
        records.insert(0, {
          'before': before,
          'after': after,
          'time': DateTime.now().toIso8601String(),
          'edits': edits,
        });
      }
      p.restoreVersion(next);
      setState(() {
        replacing = null;
        selected.clear();
      });
      await DraftStore.write(scope, 'photo-history', {
        'items': records.take(30).toList(),
      });
      await p.flushDraft();
      if (mounted) setState(() {});
      notify(
        'Updated ${edits.length} placements. Review & publish from Trips.',
      );
    } on StateError {
      notify(
        'A placement changed or this gallery already includes that photo. Review your selection.',
      );
    } catch (_) {
      notify(
        'Check your trip drafts. The local edit or history could not be saved.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final index = PhotoIndex(
      [...added, ...widget.files],
      widget.provider.trips,
      widget.home,
    );
    final tags = data('photo-tags'), hidden = data('photo-hidden');
    final hashes = widget.service.photoHashes;
    final counts = <String, int>{};
    for (final path in index.uses.keys) {
      final h = hashes[path];
      if (h != null) counts[h] = (counts[h] ?? 0) + 1;
    }
    final device = TripCardSettings.deviceCovers[slot];
    final paths =
        index.uses.keys.where((path) {
          final uses = index.uses[path]!;
          if (path == replacing ||
              hidden.containsKey(path) != (filter == 'Hidden'))
            return false;
          if (replacing != null && !path.startsWith('images/')) return false;
          if (device != null &&
              !path.startsWith('images/device-covers/${device.$2}/') &&
              !uses.any((u) => u.field == slot))
            return false;
          if (filter == 'In use' && uses.isEmpty ||
              filter == 'Unused' && uses.isNotEmpty ||
              filter == 'Duplicates' && (counts[hashes[path]] ?? 0) < 2 ||
              filter == 'Homepage' && !uses.any((u) => u.tripId == null))
            return false;
          return '$path ${tags[path] ?? ''} ${uses.map((u) => u.title + ' ' + u.label).join(' ')}'
              .toLowerCase()
              .contains(query.toLowerCase().trim());
        }).toList()..sort((a, b) {
          if (filter == 'Duplicates') return hashes[a]!.compareTo(hashes[b]!);
          if (added.contains(a) != added.contains(b))
            return added.contains(a) ? -1 : 1;
          return a.compareTo(b);
        });
    final records = history;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.picker && records.isNotEmpty)
          ExpansionTile(
            leading: const Icon(Icons.history),
            title: const Text('Photo replacement history'),
            subtitle: const Text('Last 30 on this device'),
            children: [
              for (final r in records)
                ListTile(
                  leading: SizedBox(width: 56, child: image(r['before'])),
                  title: Text(
                    r['before'].split('/').last,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${r['time'].toString().substring(0, 16).replaceFirst('T', ' ')} · ${r['edits'].length} placements',
                  ),
                  trailing: TextButton(
                    onPressed: () =>
                        change(r['after'], r['before'], [], restore: r),
                    child: const Text('Restore'),
                  ),
                ),
            ],
          ),
        if (replacing != null)
          Card(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: ListTile(
              leading: SizedBox(width: 48, child: image(replacing!)),
              title: const Text('Choose a replacement'),
              trailing: TextButton(
                onPressed: () => setState(() => replacing = null),
                child: const Text('Cancel'),
              ),
            ),
          ),
        if (!widget.picker)
          Wrap(
            spacing: 8,
            children: [
              FilledButton.icon(
                onPressed: sending ? null : () => upload(),
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: const Text('Upload photos'),
              ),
              if (failed.isNotEmpty && !sending)
                TextButton(
                  onPressed: () => upload(retry: true),
                  child: Text('Retry ${failed.length} failed'),
                ),
            ],
          ),
        if (sending && total > 0) ...[
          Text('Uploading $done of $total'),
          LinearProgressIndicator(value: done / total),
        ],
        if (failed.isNotEmpty && !sending)
          Text(
            'Could not upload ${failed.map((f) => f.name).join(', ')}. Check the connection and file format (JPG, PNG, WebP or AVIF).',
          ),
        const SizedBox(height: 10),
        TextField(
          controller: search,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            labelText: 'Search photos, trips or tags',
          ),
          onChanged: (v) => setState(() {
            query = v;
            limit = 16;
          }),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            for (final label in [
              'All photos',
              'In use',
              if (widget.complete) 'Unused',
              'Duplicates',
              'Homepage',
              'Hidden',
            ])
              ChoiceChip(
                label: Text(label),
                selected: filter == label,
                onSelected: (_) => setState(() {
                  filter = label;
                  limit = 16;
                  selected.clear();
                }),
              ),
          ],
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final entry in TripCardSettings.deviceCovers.entries)
              FilterChip(
                label: Text(entry.value.$1),
                selected: slot == entry.key,
                onSelected: (v) => setState(() {
                  slot = v ? entry.key : null;
                  limit = 16;
                  selected.clear();
                }),
              ),
          ],
        ),
        if (device != null)
          Text('Suggested crop: ${device.$3} × ${device.$4} px'),
        if (!widget.complete)
          const Text('Usage scan incomplete. Refresh to check unused photos.'),
        if (filter == 'Unused')
          const Text(
            'No references in current trip drafts or homepage settings. Other pages may still use these files.',
          ),
        if (filter == 'Hidden')
          const Text(
            'Hidden on this device only. Website files remain unchanged.',
          ),
        if (selected.isNotEmpty)
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${selected.length} selected'),
              TextButton(
                onPressed: () => metadata('photo-tags', {...selected}),
                child: const Text('Tag'),
              ),
              TextButton(
                onPressed: () => metadata('photo-hidden', {
                  ...selected,
                }, restore: filter == 'Hidden'),
                child: Text(filter == 'Hidden' ? 'Unhide' : 'Hide locally'),
              ),
              TextButton(
                onPressed: () => setState(selected.clear),
                child: const Text('Clear'),
              ),
            ],
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            '${paths.length} photos',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        if (paths.isEmpty)
          const Text('No photos match. Try another filter or search.'),
        LayoutBuilder(
          builder: (context, box) {
            final columns = (box.maxWidth / 235).floor().clamp(1, 4);
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final path in paths.take(limit))
                  SizedBox(
                    width: (box.maxWidth - 10 * (columns - 1)) / columns,
                    child: card(
                      path,
                      index.uses[path]!,
                      tags[path]?.toString() ?? '',
                      index,
                    ),
                  ),
              ],
            );
          },
        ),
        if (paths.length > limit)
          OutlinedButton(
            onPressed: () => setState(() => limit += 16),
            child: const Text('Show more photos'),
          ),
      ],
    );
  }

  Widget card(String path, List<PhotoUse> uses, String tags, PhotoIndex index) {
    final choosing = widget.picker || replacing != null;
    final name = path.split('/').last;
    void tap() {
      if (widget.picker) {
        Navigator.pop(context, path);
        return;
      }
      if (replacing != null) {
        final targets = index.uses[replacing!];
        if (targets == null) {
          setState(() => replacing = null);
          notify('Photo selection changed. Select the original again.');
          return;
        }
        change(replacing!, path, targets);
        return;
      }
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Photo details'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 220,
                    child: Center(child: image(path, full: true)),
                  ),
                  SelectableText(path),
                  for (final u in uses)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(u.title),
                      subtitle: Text(u.label),
                    ),
                  if (uses.isEmpty) const Text('No known placements.'),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                metadata('photo-tags', {path});
              },
              child: const Text('Edit tags'),
            ),
            if (uses.any((u) => u.tripId != null))
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  setState(() {
                    replacing = path;
                    reset();
                  });
                },
                child: const Text('Replace in trips'),
              ),
          ],
        ),
      );
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: tap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(aspectRatio: 16 / 9, child: image(path)),
            ListTile(
              contentPadding: const EdgeInsets.only(left: 12, right: 4),
              title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                '${uses.length} placements${tags.isEmpty ? '' : ' · ' + tags}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: choosing
                  ? IconButton(
                      tooltip: 'Use this photo',
                      onPressed: tap,
                      icon: const Icon(Icons.check_circle_outline),
                    )
                  : Checkbox(
                      semanticLabel: 'Select $name',
                      value: selected.contains(path),
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          selected.add(path);
                        } else {
                          selected.remove(path);
                        }
                      }),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
