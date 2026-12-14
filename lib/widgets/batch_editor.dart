import 'dart:convert';
import 'package:flutter/material.dart';
import '../providers/trips_provider.dart';
import '../services/trip_batch.dart';
import '../services/trip_date_utils.dart';
import '../services/trip_pricing.dart';

Future<void> editBatch(
  BuildContext context,
  TripsProvider p, {
  DateTime? day,
  bool visibility = false,
}) async {
  final scope = p.draftScope;
  final snapshot = jsonEncode(p.trips);
  final chosen = <String>{};
  final rows =
      <({String id, String? key, String title, Map<String, dynamic> trip})>[];
  for (final trip in p.trips) {
    final id = trip['id'] as String;
    final title = (trip['title'] ?? id).toString();
    if (day == null) {
      rows.add((id: id, key: null, title: title, trip: trip));
    } else if (trip['isActive'] != false) {
      for (final date in TripBatch.dates(trip)) {
        if (date.start == day &&
            TripDateUtils.bookingCutoff(date, trip).isAfter(DateTime.now()) &&
            !rows.any((row) => row.id == id && row.key == date.key)) {
          rows.add((
            id: id,
            key: date.key,
            title: '$title · ${date.shortLabel}',
            trip: trip,
          ));
        }
      }
    }
  }
  if (rows.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('No eligible trips before the booking cutoff.'),
      ),
    );
    return;
  }
  var action = visibility ? BatchAction.disable : BatchAction.setFare;
  const names = {
    BatchAction.setFare: 'Set fare',
    BatchAction.increase: 'Increase by',
    BatchAction.decrease: 'Decrease by',
    BatchAction.enable: 'Activate trips',
    BatchAction.disable: 'Deactivate trips',
  };
  String query = '', entered = '', reason = '';
  String? error;
  bool reviewing = false;
  final changes = <String, Map<String, dynamic>>{};
  final summaries = <String>[];
  String identifier(String id, String? key) => jsonEncode([id, key]);
  String describe(Map<String, dynamic> t, String? key) {
    if (visibility)
      return t['isActive'] == false
          ? 'Inactive'
          : t['featured'] == true
          ? 'Active (featured)'
          : 'Active';
    final price = TripBatch.fare(t, key);
    return price == null ? 'No fare' : TripPricing.money(price);
  }

  final apply = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) {
        final shown = rows
            .where((r) => r.title.toLowerCase().contains(query.toLowerCase()))
            .toList();
        final amount = int.tryParse(entered.trim()) ?? 0;
        void review() {
          changes.clear();
          summaries.clear();
          try {
            for (final row in rows.where(
              (r) => chosen.contains(identifier(r.id, r.key)),
            )) {
              final before = changes[row.id] ?? row.trip;
              final next = TripBatch.preview(
                before,
                action,
                amount,
                dateKey: row.key,
                note: reason,
              );
              if (jsonEncode(before) == jsonEncode(next)) continue;
              changes[row.id] = next;
              final wasDiscount =
                  TripPricing.hasDiscount(before) &&
                  !TripPricing.hasDiscount(next);
              summaries.add(
                '${row.title}\n${describe(before, row.key)} → ${describe(next, row.key)}${wasDiscount ? ' · discount removed' : ''}',
              );
            }
            update(() {
              reviewing = changes.isNotEmpty;
              error = reviewing ? null : 'No changes for these trips.';
            });
          } on ArgumentError catch (e) {
            update(() => error = e.message.toString());
          }
        }

        return AlertDialog(
          title: Text(
            reviewing
                ? 'Review draft changes'
                : visibility
                ? 'Trip visibility'
                : day == null
                ? 'Standard fares'
                : 'Fares for ${day.day}/${day.month}/${day.year}',
          ),
          content: SizedBox(
            width: 530,
            child: SingleChildScrollView(
              key: ValueKey(reviewing),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (reviewing) ...[
                    Text(
                      'Only selected trips will change. Publish separately when ready.',
                    ),
                    if (reason.trim().isNotEmpty) Text('Note · $reason'),
                    for (final text in summaries)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(text),
                      ),
                  ] else ...[
                    Text(
                      visibility
                          ? 'Deactivating also removes featured status.'
                          : day == null
                          ? 'Update the standard selling price per traveller. Special date prices stay unchanged.'
                          : 'Only these departures change. Leave the note blank to keep existing notes.',
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<BatchAction>(
                      initialValue: action,
                      isExpanded: true,
                      items: [
                        for (final a in names.entries)
                          if (visibility ==
                              (a.key == BatchAction.enable ||
                                  a.key == BatchAction.disable))
                            DropdownMenuItem(
                              value: a.key,
                              child: Text(a.value),
                            ),
                      ],
                      onChanged: (v) => update(() {
                        action = v!;
                        error = null;
                      }),
                    ),
                    if (!visibility) ...[
                      TextFormField(
                        initialValue: entered,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Amount in whole rupees',
                          prefixText: '₹ ',
                        ),
                        onChanged: (v) => update(() {
                          entered = v;
                          error = null;
                        }),
                      ),
                      if (day != null)
                        TextFormField(
                          initialValue: reason,
                          maxLength: 120,
                          decoration: const InputDecoration(
                            labelText: 'Departure note (optional)',
                          ),
                          onChanged: (v) => reason = v,
                        ),
                    ],
                    TextFormField(
                      initialValue: query,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        labelText: 'Find trips',
                      ),
                      onChanged: (v) => update(() => query = v),
                    ),
                    Wrap(
                      children: [
                        TextButton(
                          onPressed: () => update(
                            () => chosen.addAll(
                              shown.map((r) => identifier(r.id, r.key)),
                            ),
                          ),
                          child: const Text('Select visible'),
                        ),
                        TextButton(
                          onPressed: () => update(chosen.clear),
                          child: const Text('Clear all'),
                        ),
                      ],
                    ),
                    for (final r in shown)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: chosen.contains(identifier(r.id, r.key)),
                        title: Text(r.title),
                        subtitle: Text(describe(r.trip, r.key)),
                        onChanged: (v) => update(() {
                          final k = identifier(r.id, r.key);
                          if (v == true) {
                            chosen.add(k);
                          } else {
                            chosen.remove(k);
                          }
                        }),
                      ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(ctx).colorScheme.error),
              ),
            TextButton(
              onPressed: () {
                if (reviewing) {
                  update(() => reviewing = false);
                } else {
                  Navigator.pop(ctx);
                }
              },
              child: Text(reviewing ? 'Back' : 'Cancel'),
            ),
            FilledButton(
              onPressed: reviewing
                  ? () => Navigator.pop(ctx, true)
                  : chosen.isEmpty || (!visibility && amount < 1)
                  ? null
                  : review,
              child: Text(
                reviewing ? 'Save to draft' : 'Review (${chosen.length})',
              ),
            ),
          ],
        );
      },
    ),
  );
  if (apply != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  if (p.isLoading || p.draftScope != scope || jsonEncode(p.trips) != snapshot) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Trips changed. Review your selection again.'),
      ),
    );
    return;
  }
  p.applyReviewedTrips(changes);
  final token = p.undoToken;
  await p.flushDraft();
  if (context.mounted)
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          p.draftError ?? 'Updated ${changes.length} trips in drafts.',
        ),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            if (!context.mounted || p.draftScope != scope) return;
            if (!p.undoIfCurrent(token))
              messenger.showSnackBar(
                const SnackBar(
                  content: Text(
                    'Draft changed. Use edit history to restore it.',
                  ),
                ),
              );
          },
        ),
      ),
    );
}

Future<String?> duplicateOptions(
  BuildContext context,
  TripsProvider p,
  String id,
) async {
  final scope = p.draftScope;
  final selected = TripBatch.optionalGroups.keys.toSet();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) => AlertDialog(
        title: const Text('Duplicate as draft'),
        content: SizedBox(
          width: 450,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Basic details and standard fares are copied. The new trip starts inactive without dates or special prices.',
                ),
                for (final label in TripBatch.optionalGroups.keys)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(label),
                    value: selected.contains(label),
                    onChanged: (v) => update(() {
                      if (v == true) {
                        selected.add(label);
                      } else {
                        selected.remove(label);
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
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Create draft'),
          ),
        ],
      ),
    ),
  );
  return ok == true && context.mounted && scope == p.draftScope
      ? p.duplicateTrip(id, groups: selected)
      : null;
}
