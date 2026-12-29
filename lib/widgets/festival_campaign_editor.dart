import 'dart:convert';
import 'package:flutter/material.dart';
import '../services/trip_date_utils.dart';

bool automaticBanner(Map value) =>
    value['id'].toString().startsWith('auto-trip-');

Map<String, dynamic>? tripBanner(Map<String, dynamic> trip, DateTime instant) {
  final id = trip['id']?.toString() ?? '';
  final photo = trip['image']?.toString() ?? '';
  final name = (trip['title'] ?? trip['name'] ?? '').toString().trim();
  if (!RegExp(r'^[a-zA-Z0-9_-]{1,70}$').hasMatch(id) ||
      name.isEmpty ||
      !RegExp(r'^images/[a-zA-Z0-9_./-]+$').hasMatch(photo) ||
      photo.contains('..'))
    return null;
  final now = instant.toUtc();
  final counts = trip['seatCounts'];
  try {
    final seats = counts is String && counts.isNotEmpty
        ? jsonDecode(counts)
        : counts;
    for (final range in TripDateUtils.getUpcomingDateRanges(
      trip,
      referenceDate: now,
    )) {
      if (seats is Map && seats[range.key] == 0) continue;
      final departure = TripDateUtils.bookingCutoff(
        range,
        trip,
      ).subtract(const Duration(days: 1));
      if (!departure.isAfter(now)) continue;
      return {
        ...VarkalaCampaignPreset.campaign,
        'id': 'auto-trip-$id',
        'title': '',
        'festival': range.originalLabel,
        'image': photo,
        'imageAlt': name,
        'description': (trip['location'] ?? '').toString(),
        'offer': '',
        'buttonUrl': 'trips/$id/',
        'countdownLabel': 'Departure in',
        'countdownAt': departure.toIso8601String(),
        'startsAt': now.toIso8601String(),
        'endsAt': now.add(const Duration(days: 365)).toIso8601String(),
      };
    }
  } on FormatException {
    return null;
  }
  return null;
}

class TripBannerPicker extends StatelessWidget {
  const TripBannerPicker({
    super.key,
    this.after,
    required this.trips,
    required this.onLoad,
  });
  final DateTime? after;
  final List<Map<String, dynamic>> trips;
  final ValueChanged<Map<String, dynamic>> onLoad;
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    icon: const Icon(Icons.travel_explore),
    label: Text(
      after == null ? 'Choose trip for banner' : 'Schedule next banner',
    ),
    onPressed: () async {
      final now = DateTime.now();
      final reference = after != null && after!.isAfter(now) ? after! : now;
      final selected = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialog) => SimpleDialog(
          title: const Text('Choose a trip'),
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                after != null
                    ? 'Keep the current banner. The selected trip will appear after it ends and stop at departure. Review and publish to confirm.'
                    : 'Selecting a trip replaces the banner draft and switches it off. The website follows the next available departure for one year unless you change the end date.',
              ),
            ),
            for (final trip in trips)
              Builder(
                builder: (_) {
                  final draft = tripBanner(trip, reference);
                  return ListTile(
                    title: Text(
                      (trip['title'] ?? trip['name'] ?? trip['id']).toString(),
                    ),
                    subtitle: Text(
                      draft?['festival'] ??
                          'Needs an active trip, cover and available departure',
                    ),
                    enabled: draft != null,
                    onTap: () => Navigator.pop(dialog, draft),
                  );
                },
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );
      if (context.mounted && selected != null) {
        if (after != null) {
          selected['enabled'] = true;
          selected['startsAt'] = after!.toUtc().toIso8601String();
          selected['endsAt'] = selected['countdownAt'];
        }
        onLoad(selected);
      }
    },
  );
}

/// Match the website's linked-trip headline, including previously shared slugs.
String festivalHeadline(Map campaign, List<Map<String, dynamic>> trips) {
  final manual = (campaign['title'] as String? ?? '').trim();
  if (campaign['id'] != VarkalaCampaignPreset.campaign['id'] &&
      manual.isNotEmpty) {
    return manual;
  }
  final path = Uri.tryParse(
    campaign['buttonUrl'] as String? ?? '',
  )?.pathSegments.where((part) => part.isNotEmpty).toList();
  if (path != null && path.length == 2 && path.first == 'trips') {
    for (final trip in trips) {
      if (trip['publicSlug'] == path.last ||
          trip['id'] == path.last ||
          (trip['previousSlugs'] is List &&
              (trip['previousSlugs'] as List).contains(path.last))) {
        final name = (trip['title'] ?? trip['name'] ?? '').toString().trim();
        if (name.isNotEmpty) return name;
      }
    }
  }
  return 'Link a trip to show its name';
}

class VarkalaCampaignPreset extends StatelessWidget {
  const VarkalaCampaignPreset({super.key, required this.onLoad});
  final ValueChanged<Map<String, dynamic>> onLoad;

  static const campaign = <String, dynamic>{
    'enabled': false,
    'id': 'varkala-january-2027',
    'festival': 'KERALA · 13–16 JAN 2027',
    'title': '',
    'description': 'Fort Kochi · Alleppey backwaters · Varkala cliffs',
    'offer': 'Bengaluru pickup · 13 Jan, 8:50 pm',
    'image': 'images/gallery/varkala-kochi-christmas/img_1771676347433.webp',
    'imageAlt': 'Sunset over the Kerala coast with birds above the waves',
    'startsAt': '2027-01-01T00:00:00+05:30',
    'endsAt': '2027-01-13T20:50:00+05:30',
    'countdownAt': '2027-01-13T20:50:00+05:30',
    'countdownLabel': 'First pickup in',
    'showCountdown': true,
    'animation': 'sparkles',
    'buttonLabel': 'Explore the trip →',
    'buttonUrl': 'trips/varkala-kochi-christmas/',
    'delaySeconds': 4,
    'mobileImage': '',
    'imagePosition': 'center',
    'mobileImagePosition': 'center',
    'conditions': '',
    'priceLabel': '',
    'frequency': 'session',
  };

  Future<void> _load(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Load the Varkala banner?'),
        content: const Text(
          'This replaces the festival section of your draft. The new banner starts switched off. Your live homepage stays the same until you publish.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Load draft'),
          ),
        ],
      ),
    );
    if (context.mounted && confirmed == true) {
      onLoad(Map<String, dynamic>.from(campaign));
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Varkala · 13–16 Jan 2027',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Text(
            'Sunset banner with a countdown to the first pickup. Off by default.',
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _load(context),
            icon: const Icon(Icons.waves),
            label: const Text('Load Varkala'),
          ),
        ],
      ),
    ),
  );
}

/// Edits only the local homepage draft; publishing uses the existing review flow.
class FestivalCampaignEditor extends StatelessWidget {
  const FestivalCampaignEditor({
    super.key,
    this.trips = const [],
    required this.value,
    required this.onChanged,
    required this.choosePhoto,
  });
  final List<Map<String, dynamic>> trips;
  final Map<String, dynamic> value;
  final ValueChanged<Map<String, dynamic>> onChanged;
  final Future<String?> Function() choosePhoto;
  void put(String key, Object next) => onChanged({...value, key: next});
  Widget field(String key, String label, {int lines = 1}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: TextFormField(
      key: ValueKey('festival-$key'),
      initialValue: value[key]?.toString() ?? '',
      maxLines: lines,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      onChanged: (v) => put(key, v),
    ),
  );
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Festival campaign',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const Text(
        'Reusable for New Year or any festival. Changes remain a draft until you review and publish homepage settings.',
      ),
      SwitchListTile(
        title: const Text('Enable festival pop-up'),
        subtitle: const Text(
          'Off keeps the campaign hidden. Start and end dates also control visibility.',
        ),
        value: value['enabled'] == true,
        onChanged: (v) => put('enabled', v),
      ),
      if (automaticBanner(value)) ...[
        Text(
          festivalHeadline(value, trips),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text('Next departure · ${value["festival"]} · ${value["image"]}'),
        const Text(
          'The website updates the name, cover, date and countdown automatically. It hides the banner when no departures are available.',
        ),
        TextButton(
          onPressed: () => put('id', 'manual-trip'),
          child: const Text('Switch to manual banner'),
        ),
      ] else ...[
        field('id', 'Campaign ID (change for a new festival)'),
        field('festival', 'Festival name'),
        if (value['id'] == VarkalaCampaignPreset.campaign['id'])
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(festivalHeadline(value, trips)),
            subtitle: const Text(
              'The banner uses the linked trip name. Publish trip edits to update it automatically.',
            ),
          )
        else ...[
          field('title', 'Headline'),
          const Text('Leave blank to use the name from a direct trip link.'),
        ],
        field('description', 'Message', lines: 3),
        field('offer', 'Approved offer / benefit and conditions', lines: 2),
        OutlinedButton.icon(
          onPressed: () async {
            final photo = await choosePhoto();
            if (photo != null) put('image', photo);
          },
          icon: const Icon(Icons.photo_library_outlined),
          label: const Text('Choose existing library picture'),
        ),
        Text('Picture: ${value['image']}'),
        field('imageAlt', 'Picture description for screen readers'),
        OutlinedButton.icon(
          onPressed: () async {
            final photo = await choosePhoto();
            if (photo != null) put('mobileImage', photo);
          },
          icon: const Icon(Icons.smartphone),
          label: const Text('Choose mobile crop from library'),
        ),
        Text('Mobile picture: ' + (value['mobileImage'] as String? ?? '')),
        for (final entry in {
          'imagePosition': 'Desktop photo focus',
          'mobileImagePosition': 'Mobile photo focus',
        }.entries)
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: value[entry.key] as String? ?? 'center',
            decoration: InputDecoration(labelText: entry.value),
            items: const [
              DropdownMenuItem(value: 'top', child: Text('Top')),
              DropdownMenuItem(value: 'center', child: Text('Centre')),
              DropdownMenuItem(value: 'bottom', child: Text('Bottom')),
            ],
            onChanged: (v) {
              if (v != null) put(entry.key, v);
            },
          ),
        field('priceLabel', 'Approved price label (optional)'),
        field('conditions', 'Offer conditions', lines: 2),
      ],
      DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: value['frequency'] as String? ?? 'session',
        decoration: const InputDecoration(
          labelText: 'Automatic display frequency',
        ),
        items: const [
          DropdownMenuItem(value: 'session', child: Text('Once per session')),
          DropdownMenuItem(value: 'daily', child: Text('Once per UTC day')),
        ],
        onChanged: (v) {
          if (v != null) put('frequency', v);
        },
      ),
      field(
        'startsAt',
        'Show from (ISO date with timezone, e.g. 2026-12-24T09:00:00+05:30)',
      ),
      field('endsAt', 'Hide after (ISO date with timezone)'),
      if (DateTime.tryParse(value['endsAt'].toString())
          case final DateTime end) ...[
        Text(
          'Next banner starts at ${end.toUtc().add(const Duration(minutes: 330)).toString().substring(0, 16)} IST. Keep the pop-up enabled.',
        ),
        if (value['nextBanner'] case final Map next)
          ListTile(
            title: Text(festivalHeadline(next, trips)),
            subtitle: Text('Scheduled until departure · ${next["festival"]}'),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Remove scheduled banner',
              onPressed: () => onChanged({...value}..remove('nextBanner')),
            ),
          ),
        TripBannerPicker(
          trips: trips,
          after: end,
          onLoad: (next) => put('nextBanner', next),
        ),
      ],
      SwitchListTile(
        title: const Text('Show countdown'),
        value: value['showCountdown'] == true,
        onChanged: (v) => put('showCountdown', v),
      ),
      field('countdownLabel', 'Countdown label'),
      if (!automaticBanner(value))
        field('countdownAt', 'Countdown target (ISO date with timezone)'),
      DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: value['animation'] as String? ?? 'none',
        decoration: const InputDecoration(labelText: 'Festival animation'),
        items: const [
          DropdownMenuItem(value: 'none', child: Text('None')),
          DropdownMenuItem(
            value: 'sparkles',
            child: Text('Gold sparkles (4.5 seconds)'),
          ),
          DropdownMenuItem(
            value: 'confetti',
            child: Text('Confetti (4.5 seconds)'),
          ),
          DropdownMenuItem(
            value: 'fireworks',
            child: Text('Fireworks (4.5 seconds)'),
          ),
        ],
        onChanged: (v) {
          if (v != null) put('animation', v);
        },
      ),
      field('buttonLabel', 'Button label'),
      if (!automaticBanner(value))
        field('buttonUrl', 'Trip link (trips/…/ or trips.html?…)'),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: TextFormField(
          initialValue: value['delaySeconds'].toString(),
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Delay before opening (0–60 seconds)',
          ),
          onChanged: (v) {
            final n = int.tryParse(v);
            if (n != null) put('delaySeconds', n);
          },
        ),
      ),
      const Text(
        'Display: homepage only, once per browser session, with a campaign-specific “Don’t show again” option. Hidden on checkout and booking pages. Reduced-motion visitors see no decorative animation.',
      ),
    ],
  );
}
