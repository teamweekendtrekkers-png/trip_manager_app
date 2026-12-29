import 'dart:io';
import 'package:flutter/material.dart';
import 'package:excel/excel.dart'
    show Excel, TextCellValue, IntCellValue, DoubleCellValue;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../services/booking_review_service.dart';

Excel buildJourneyWorkbook(
  String range,
  String trip,
  String device,
  Map<String, List<Map>> groups,
) {
  final book = Excel.createExcel();
  book.rename(book.getDefaultSheet()!, 'Summary');
  book['Summary'].appendRow([
    TextCellValue(range),
    TextCellValue(trip),
    TextCellValue(
      device.isEmpty ? 'All devices' : 'Journey device only · $device',
    ),
    TextCellValue(
      'Bookings include all devices. Verified INR is booking value.',
    ),
  ]);
  for (final entry in groups.entries) {
    if (entry.value.isEmpty) continue;
    final keys = {for (final row in entry.value) ...row.keys};
    final sheet = book[entry.key];
    sheet.appendRow(keys.map((k) => TextCellValue(k.toString())).toList());
    for (final r in entry.value) {
      sheet.appendRow(
        keys.map((k) {
          final v = r[k];
          if (v == null) return null;
          return v is int
              ? IntCellValue(v)
              : v is double
              ? DoubleCellValue(v)
              : TextCellValue(v.toString());
        }).toList(),
      );
    }
  }
  return book;
}

List<Map> compareTripActivity(List<Map> traffic, List<Map> values) {
  final views = {for (final r in traffic) r['label']: r};
  final bookings = {for (final r in values) r['label']: r};
  final rows = <Map>[
    for (final id in {...views.keys, ...bookings.keys})
      {
        'label': id,
        'journeys': views[id]?['journeys'] ?? 0,
        'submissions': views[id]?['submissions'] ?? 0,
        'bookings': bookings[id]?['bookings'] ?? 0,
        'verified_inr': bookings[id]?['verified_inr'] ?? 0,
      },
  ];
  rows.sort((a, b) => (b['journeys'] as int).compareTo(a['journeys']));
  return rows;
}

class BusinessReport extends StatefulWidget {
  const BusinessReport(
    this.service,
    this.start,
    this.end,
    this.trip,
    this.device, {
    this.tripLabel,
    super.key,
  });
  final BookingReviewService service;
  final String start, end, trip, device;
  final String Function(String)? tripLabel;
  @override
  State<BusinessReport> createState() => _BusinessReportState();
}

class _BusinessReportState extends State<BusinessReport> {
  String period = 'Selected';
  late Future<Map<String, dynamic>> data = load();
  late String range;
  Future<Map<String, dynamic>> load() {
    final now = DateTime.now().toUtc().add(
      const Duration(hours: 5, minutes: 30),
    );
    final today = DateTime.utc(now.year, now.month, now.day);
    final week = today.subtract(Duration(days: today.weekday - 1));
    final month = DateTime.utc(now.year, now.month);
    String iso(DateTime d) => d.toIso8601String().substring(0, 10);
    final (start, end) = switch (period) {
      'Last week' => (
        iso(week.subtract(const Duration(days: 7))),
        iso(week.subtract(const Duration(days: 1))),
      ),
      'Last month' => (
        iso(DateTime.utc(now.year, now.month - 1)),
        iso(month.subtract(const Duration(days: 1))),
      ),
      _ => (widget.start, widget.end),
    };
    range = '$start to $end';
    return widget.service.businessReport(
      start: start,
      end: end,
      trip: widget.trip,
      device: widget.device,
    );
  }

  Future<void> export(Map<String, List<Map>> groups) async {
    try {
      final book = buildJourneyWorkbook(
        range,
        widget.tripLabel?.call(widget.trip) ?? widget.trip,
        widget.device,
        groups,
      );
      final dir = Platform.isWindows
          ? await getDownloadsDirectory()
          : await getTemporaryDirectory();
      if (dir == null) throw StateError('Downloads unavailable');
      final file = File(
        '${dir.path}/journey-${DateTime.now().millisecondsSinceEpoch}.xlsx',
      );
      await file.writeAsBytes(book.encode()!);
      if (!Platform.isWindows) {
        await Share.shareXFiles([XFile(file.path)]);
      } else if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Saved to Downloads')));
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not export this report.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 8,
        children: [
          for (final p in ['Selected', 'Last week', 'Last month'])
            ChoiceChip(
              label: Text(p),
              selected: p == period,
              onSelected: (_) => setState(() {
                period = p;
                data = load();
              }),
            ),
        ],
      ),
      FutureBuilder<Map<String, dynamic>>(
        future: data,
        builder: (context, snap) {
          if (snap.hasError)
            return TextButton(
              onPressed: () => setState(() => data = load()),
              child: const Text('Report unavailable · Retry'),
            );
          if (snap.connectionState != ConnectionState.done)
            return const LinearProgressIndicator();
          final d = snap.data!;
          final groups = <String, List<Map>>{};
          for (final key in ['bookings', 'conversion', 'timelines']) {
            for (final row in (d[key] as List).cast<Map>()) {
              groups
                  .putIfAbsent(row['kind'] ?? 'Anonymous timelines', () => [])
                  .add(row);
            }
          }
          if (widget.device.isEmpty) {
            final ranked = compareTripActivity(
              groups['Trip conversion'] ?? [],
              groups['Trip value'] ?? [],
            );
            if (ranked.isNotEmpty) {
              groups['Views vs bookings'] = ranked;
              groups['Trip value']?.sort(
                (a, b) => (b['bookings'] as int).compareTo(a['bookings']),
              );
            }
          }
          // Join by stable IDs first. Only change labels in the display/export copy.
          final label = widget.tripLabel;
          if (label != null) {
            for (final key in [
              'Trip conversion',
              'Trip value',
              'Views vs bookings',
              'Anonymous timelines',
            ]) {
              final rows = groups[key];
              if (rows == null) continue;
              final field = key == 'Anonymous timelines' ? 'trip' : 'label';
              groups[key] = [
                for (final row in rows)
                  {...row, if (row[field] is String) field: label(row[field])},
              ];
            }
          }
          final scheduled = (d['scheduled'] as List? ?? []).cast<Map>();
          if (scheduled.isNotEmpty)
            groups['Latest complete periods'] = scheduled;
          final current = d['current'] as int, previous = d['previous'] as int;
          final watch =
              groups['Trip conversion']?.where(
                (r) => r['journeys'] >= 10 && r['submissions'] == 0,
              ) ??
              [];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$range IST · $current sessions · $previous in the prior equal period',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (groups.containsKey('Views vs bookings'))
                ListTile(
                  title: const Text('Most viewed / most booked'),
                  subtitle: Text(
                    "By views · ${groups['Views vs bookings']!.first['label']} (${groups['Views vs bookings']!.first['journeys']})" +
                        (groups.containsKey('Trip value')
                            ? "\nBy bookings · ${groups['Trip value']!.first['label']} (${groups['Trip value']!.first['bookings']})"
                            : '\nNo bookings in this period'),
                  ),
                ),
              if (scheduled.isNotEmpty)
                Card(
                  child: ExpansionTile(
                    initiallyExpanded: true,
                    title: const Text(
                      'Automatic reports · all trips and devices',
                    ),
                    children: [
                      for (final s in scheduled)
                        ListTile(
                          leading: Icon(
                            s['previous_sessions'] >= 20 &&
                                    s['sessions'] <= s['previous_sessions'] * .7
                                ? Icons.warning_amber
                                : Icons.event_available,
                          ),
                          title: Text(
                            "Last ${s['period_type']} · ${s['first_date']} to ${s['last_date']}",
                          ),
                          subtitle: Text(
                            "${s['sessions']} sessions (previous ${s['previous_sessions']}) · ${s['bookings']} bookings · ₹${s['verified_inr']} verified" +
                                (s['previous_sessions'] >= 20 &&
                                        s['sessions'] <=
                                            s['previous_sessions'] * .7
                                    ? ' · Traffic down 30% or more'
                                    : ''),
                          ),
                        ),
                    ],
                  ),
                ),
              if (previous >= 20 && current <= previous * .7)
                const ListTile(
                  leading: Icon(Icons.warning_amber),
                  title: Text(
                    'Traffic down at least 30%. Check for partial days before acting.',
                  ),
                ),
              for (final r in watch)
                Text(
                  "${r['label']} · ${r['journeys']} views without a submission",
                ),
              const Text(
                'Bookings include all devices and exclude cancellations and rejections. Verified INR is verified booking value. Conversion counts viewed journeys with a later submission, including booking requests.',
              ),
              const Text(
                'Load time uses 2.5 s and 5 s thresholds. Returning means a prior day on this browser. Timelines show up to 40 recent journeys with elapsed seconds.',
              ),
              if (groups.isEmpty) const Text('No activity for these filters.'),
              if (groups.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => export(groups),
                  icon: const Icon(Icons.download),
                  label: const Text('Export Excel'),
                ),
              for (final g in groups.entries.where(
                (g) => g.key != 'Latest complete periods',
              ))
                Card(
                  child: ExpansionTile(
                    title: Text(g.key),
                    children: [
                      for (final r in g.value)
                        ListTile(
                          title: Text(
                            r['label'] ?? "${r['trip']} · ${r['device']}",
                          ),
                          subtitle: Text(
                            g.key == 'Views vs bookings'
                                ? "${r['journeys']} journeys · ${r['submissions']} submissions · ${r['bookings']} bookings · ₹${r['verified_inr']} verified"
                                : r['steps'] ??
                                      (r.containsKey('bookings')
                                          ? "${r['bookings']} bookings · ${r['travellers']} travellers · ₹${r['verified_inr']} verified"
                                          : "${r['journeys']} journeys · ${r['submissions']} submissions · ${r['conversion_pct']}%"),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}
