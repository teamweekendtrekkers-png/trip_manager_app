import 'package:flutter/material.dart';

typedef Party = Map<String, dynamic>;

enum FollowUp {
  all('All'),
  waiting('Waiting'),
  due('Balance due'),
  unknown('Balance unset'),
  rooms('Room unset'),
  requests('Requests'),
  pickup('No pickup');

  const FollowUp(this.label);
  final String label;
  bool matches(Party p) => switch (this) {
    all => true,
    waiting => boarded(p) != null && boarded(p)! < size(p),
    due => (p['captain_balance_paise'] as int? ?? 0) > 0,
    unknown => p['captain_balance_paise'] == null,
    rooms => blank(p['captain_room']),
    requests => !blank(p['captain_request']),
    pickup => blank(p['stop']),
  };
}

bool blank(Object? v) => v == null || v.toString().trim().isEmpty;
int size(Party p) => (p['party_size'] as num?)?.toInt() ?? 0;
int? boarded(Party p) => (p['boarded_count'] as int?)?.clamp(0, size(p));
String rupees(int paise) =>
    '₹${(paise / 100).toStringAsFixed(paise % 100 == 0 ? 0 : 2)}';

String parties(int n) => n == 1 ? '1 party' : '$n parties';
String travellers(int n) => n == 1 ? '1 traveller' : '$n travellers';

class Readiness {
  Readiness(this.rows);
  final List<Party> rows;
  int get total => rows.fold(0, (n, p) => n + size(p));
  int? get onBoard => rows.any((p) => boarded(p) == null)
      ? null
      : rows.fold<int>(0, (n, p) => n + boarded(p)!);
  int get due => rows
      .where(FollowUp.due.matches)
      .fold(0, (n, p) => n + (p['captain_balance_paise'] as int));
  int count(FollowUp f) => rows.where(f.matches).length;
  String get progress => onBoard == null
      ? 'Boarding unavailable'
      : '$onBoard of $total boarded · ${total - onBoard!} waiting';
  String handover(String title, List<Party> stops) {
    final names = {for (final s in stops) s['id']: s['name']};
    final groups = <Object?, List<Party>>{for (final id in names.keys) id: []};
    for (final p in rows) {
      (groups[p['stop']] ??= []).add(p);
    }
    return [
      title,
      '${travellers(total)} checked in · ${parties(rows.length)}',
      progress,
      for (final e in groups.entries)
        if (e.value.isNotEmpty)
          "${names[e.key] ?? 'Pickup not selected'}: ${travellers(Readiness(e.value).total)}${onBoard == null ? '' : ' · ${Readiness(e.value).onBoard} boarded'}",
    ].join('\n');
  }
}

class DepartureReadiness extends StatelessWidget {
  const DepartureReadiness({
    super.key,
    required this.data,
    required this.filter,
    required this.onFilter,
    required this.auto,
    required this.onAuto,
    required this.updated,
  });
  final Readiness data;
  final FollowUp filter;
  final ValueChanged<FollowUp> onFilter;
  final bool auto;
  final ValueChanged<bool> onAuto;
  final DateTime? updated;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final done = data.onBoard;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Departure readiness', style: theme.textTheme.titleMedium),
            Text(data.progress),
            if (done != null && data.total > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(
                  value: done / data.total,
                  minHeight: 7,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            Text(
              '${rupees(data.due)} to collect · ${parties(data.count(FollowUp.due))}',
              style: theme.textTheme.titleSmall,
            ),
            if (data.count(FollowUp.unknown) > 0)
              Text(
                'Balance missing for ${parties(data.count(FollowUp.unknown))}. Excluded from total.',
              ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              title: const Text('Check departure tasks'),
              subtitle: Text(
                'Room unset · ${data.count(FollowUp.rooms)}   Requests · ${data.count(FollowUp.requests)}',
              ),
              children: [
                const Text(
                  'Choose a task to filter parties. Use Manage → Captain details to update balances, rooms and requests.',
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final f in FollowUp.values)
                      if (f != FollowUp.waiting || done != null)
                        ChoiceChip(
                          label: Text('${f.label} (${data.count(f)})'),
                          selected: filter == f,
                          onSelected: (v) => onFilter(v ? f : FollowUp.all),
                        ),
                  ],
                ),
              ],
            ),
            if (filter != FollowUp.all)
              Align(
                alignment: Alignment.centerLeft,
                child: InputChip(
                  label: Text(filter.label),
                  onDeleted: () => onFilter(FollowUp.all),
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Refresh every 30 seconds'),
              subtitle: updated == null
                  ? null
                  : Text(
                      'Last updated ${TimeOfDay.fromDateTime(updated!).format(context)}',
                    ),
              value: auto,
              onChanged: onAuto,
            ),
          ],
        ),
      ),
    );
  }
}
