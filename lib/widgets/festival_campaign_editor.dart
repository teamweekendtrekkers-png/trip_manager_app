import 'package:flutter/material.dart';

/// Edits only the local homepage draft; publishing uses the existing review flow.
class FestivalCampaignEditor extends StatelessWidget {
  const FestivalCampaignEditor({
    super.key,
    required this.value,
    required this.onChanged,
    required this.choosePhoto,
  });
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
      field('id', 'Campaign ID (change for a new festival)'),
      field('festival', 'Festival name'),
      field('title', 'Headline'),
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
      SwitchListTile(
        title: const Text('Show countdown'),
        value: value['showCountdown'] == true,
        onChanged: (v) => put('showCountdown', v),
      ),
      field('countdownLabel', 'Countdown label'),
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
