import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/trip_pricing.dart';
import '../services/booking_review_filter.dart';
import 'booking_review_screen.dart';
import 'checkin_screen.dart';
import 'package:provider/provider.dart';
import '../providers/trips_provider.dart';
import '../services/trip_date_utils.dart';
import '../services/departure_status.dart';
import '../widgets/departure_tools.dart';
import '../widgets/departure_calendar.dart';
import '../widgets/batch_editor.dart';
import 'manager_tools_screen.dart' show bulkDates;

class DepartureManagementScreen extends StatefulWidget {
  const DepartureManagementScreen({super.key, this.tripId});
  final String? tripId;
  @override
  State<DepartureManagementScreen> createState() =>
      _DepartureManagementScreenState();
}

class _DepartureManagementScreenState extends State<DepartureManagementScreen> {
  String _query = '';
  Future<void> _duplicate(
    BuildContext context,
    TripsProvider provider,
    String id,
    String label,
  ) async {
    final scope = provider.draftScope;
    final range = TripDateUtils.parse(label);
    if (range == null) return;
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2199, 12, 31),
      initialDateRange: DateTimeRange(
        start: DateTime(range.start.year, range.start.month, range.start.day),
        end: DateTime(range.end.year, range.end.month, range.end.day),
      ),
      helpText: 'Choose dates for the new departure',
    );
    if (selected == null || !context.mounted) return;
    if (scope != provider.draftScope || provider.isLoading) return;
    final current = provider.getTripById(id);
    if (current == null) return;
    final date = TripDateUtils.fromDates(selected.start, selected.end);
    if ((current['availableDates'] as List? ?? []).any(
      (label) => TripDateUtils.parse(label.toString())?.key == date.key,
    )) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That departure already exists.')),
      );
      return;
    }
    provider.applyBulkDates({id}, TripDateUtils.formatCanonical(date));
    await provider.flushDraft();
  }

  Future<void> _openDeparture(
    Map<String, dynamic> trip,
    Map<String, dynamic>? published,
    String label,
  ) async {
    final range = TripDateUtils.parse(label);
    if (range == null) return;
    final special = (trip['departurePricing'] as Map?)?[range.key] as Map?;
    final draftFare =
        TripPricing.amount(special?['price']) ?? TripPricing.selling(trip);
    final publishedSpecial =
        (published?['departurePricing'] as Map?)?[range.key] as Map?;
    final publishedFare =
        TripPricing.amount(publishedSpecial?['price']) ??
        (published == null ? null : TripPricing.selling(published));
    final stops = (trip['boardingLocations'] as List? ?? [])
        .whereType<Map>()
        .map((stop) => stop['name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toList();
    final publishedDates = (published?['availableDates'] as List? ?? []).map(
      (value) => value.toString(),
    );
    final liveDate = publishedDates
        .where((value) => TripDateUtils.parse(value)?.key == range.key)
        .firstOrNull;
    final slug = (published?['publicSlug'] ?? published?['id'])?.toString();
    final link = slug == null || liveDate == null
        ? null
        : Uri(
            scheme: 'https',
            host: 'www.teamweekendtrekkers.com',
            pathSegments: ['trips', slug, ''],
            queryParameters: {'date': liveDate},
            fragment: 'bookingCard',
          );
    final status = departureStatus(trip, range.key).replaceAll('-', ' ');
    final previousStatus = published != null && liveDate != null
        ? departureStatus(published, range.key).replaceAll('-', ' ')
        : null;
    String fare(num? price) =>
        price == null ? 'Fare unavailable' : TripPricing.money(price);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(label),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                (trip['title'] ?? trip['id']).toString(),
                style: Theme.of(dialogContext).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              const Text('Availability & price'),
              Text('Draft: ${fare(draftFare)} per person · $status'),
              if (previousStatus != null)
                Text(
                  'Published: ${fare(publishedFare)} per person · $previousStatus',
                )
              else
                const Text('This departure is still a draft.'),
              if (special?['note'] != null) Text(special!['note'].toString()),
              const SizedBox(height: 8),
              Text(
                stops.isEmpty
                    ? 'No trip-specific pickup points'
                    : 'Pickup points: ${stops.join(', ')}',
              ),
              if (link != null) ...[
                const SizedBox(height: 8),
                SelectableText(link.toString()),
                TextButton.icon(
                  icon: const Icon(Icons.copy_outlined),
                  label: const Text('Copy departure link'),
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: link.toString()),
                    );
                    if (dialogContext.mounted)
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(content: Text('Departure link copied')),
                      );
                  },
                ),
              ],
              if (liveDate != null) const Text('Pickup & check-in'),
              if (liveDate != null)
                TextButton.icon(
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Manage pickup lists'),
                  onPressed: () => openPickupOrganizer(dialogContext, {
                    'trek': (published?['title'] ?? trip['title']).toString(),
                    'date': range.key.split('/').first,
                  }),
                ),
              if (liveDate != null)
                TextButton.icon(
                  icon: const Icon(Icons.groups_outlined),
                  label: const Text('Open pickup list'),
                  onPressed: () => Navigator.of(dialogContext).push(
                    MaterialPageRoute<void>(
                      builder: (_) => BookingReviewScreen(
                        tripId: trip['id'].toString(),
                        departure: range.key.split('/').first,
                        pickupManifest: true,
                      ),
                    ),
                  ),
                ),
              if (liveDate != null)
                TextButton.icon(
                  icon: const Icon(Icons.content_copy),
                  label: const Text('Copy pickup message for WhatsApp'),
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(
                        text:
                            'Please confirm your pickup for ${trip['title']} ($label). '
                            'Open https://www.teamweekendtrekkers.com/my-booking.html#pickupHeading '
                            'and use your private booking link and booking phone number.',
                      ),
                    );
                    if (dialogContext.mounted) {
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(content: Text('Pickup message copied')),
                      );
                    }
                  },
                ),
              if (liveDate != null) ...[
                const SizedBox(height: 8),
                const Text('Captain access'),
                TextButton.icon(
                  icon: const Icon(Icons.key_outlined),
                  label: const Text('Manage captain access for this date'),
                  onPressed: () => openPickupOrganizer(dialogContext, {
                    'trek': (published?['title'] ?? trip['title']).toString(),
                    'date': range.key.split('/').first,
                    'view': 'access',
                  }),
                ),
                const SizedBox(height: 8),
                const Text('Bookings'),
              ],
              if (liveDate != null)
                TextButton.icon(
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('Review bookings for this date'),
                  onPressed: () => Navigator.of(dialogContext).push(
                    MaterialPageRoute<void>(
                      builder: (_) => BookingReviewScreen(
                        tripId: trip['id'].toString(),
                        departure: range.key.split('/').first,
                        initialFilter: BookingReviewFilter.all,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _editSelectedDepartures(
    TripsProvider provider,
    Map<String, dynamic> trip,
  ) async {
    final scope = provider.draftScope;
    final id = trip['id'].toString();
    final labels = <String, String>{};
    for (final label in (trip['availableDates'] as List? ?? []).whereType<String>()) {
      final range = TripDateUtils.parse(label);
      if (range != null && TripDateUtils.bookingCutoff(range, trip).isAfter(DateTime.now())) {
        labels.putIfAbsent(range.key, () => label);
      }
    }
    if (labels.isEmpty) return;
    final selected = <String>{};
    var operation = 'price';
    var enteredPrice = '';
    var note = '';
    const actions = {
      'price': 'Set a fare',
      'standard': 'Use standard fare',
      'closed': 'Close booking',
      'available': 'Reopen booking',
    };
    int? amount() => int.tryParse(enteredPrice.trim());
    final reviewing = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Edit multiple departures'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: operation,
                    decoration: const InputDecoration(labelText: 'Change to apply'),
                    items: [
                      for (final action in actions.entries)
                        DropdownMenuItem(value: action.key, child: Text(action.value)),
                    ],
                    onChanged: (value) => setDialogState(() => operation = value!),
                  ),
                  if (operation == 'price') ...[
                    TextFormField(
                      initialValue: enteredPrice,
                      decoration: const InputDecoration(labelText: 'Price per traveller (₹)'),
                      keyboardType: TextInputType.number,
                      onChanged: (value) => setDialogState(() => enteredPrice = value),
                    ),
                    TextFormField(
                      initialValue: note,
                      maxLength: 120,
                      decoration: const InputDecoration(labelText: 'Optional note'),
                      onChanged: (value) => note = value,
                    ),
                  ],
                  for (final date in labels.entries)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(date.value),
                      value: selected.contains(date.key),
                      onChanged: (checked) => setDialogState(() {
                        if (checked == true) {
                          selected.add(date.key);
                        } else {
                          selected.remove(date.key);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: selected.isEmpty ||
                      (operation == 'price' && !((amount() ?? 0) > 0 && amount()! <= 1000000000))
                  ? null
                  : () => Navigator.pop(dialogContext, true),
              child: Text('Preview ${selected.length} dates'),
            ),
          ],
        ),
      ),
    );
    if (reviewing != true || !mounted) return;
    final description = operation == 'price'
        ? '${TripPricing.money(amount()!)} per traveller${note.trim().isEmpty ? '' : ' · ${note.trim()}'}'
        : actions[operation]!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Review departure changes'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(description),
              const SizedBox(height: 8),
              for (final key in selected) Text(labels[key]!),
              const SizedBox(height: 8),
              const Text('These changes stay in your draft until you publish.'),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Save to draft')),
        ],
      ),
    );
    if (confirmed != true || !mounted || provider.isLoading || provider.draftScope != scope) return;
    final index = provider.getTripIndexById(id);
    if (index == null) return;
    var updated = Map<String, dynamic>.from(provider.trips[index]);
    final current = {
      for (final label in (updated['availableDates'] as List? ?? []))
        TripDateUtils.parse(label.toString())?.key,
    };
    if (!current.containsAll(selected)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Departure dates changed. Select the dates again.')),
      );
      return;
    }
    if (operation == 'price' || operation == 'standard') {
      final prices = Map<String, dynamic>.from(updated['departurePricing'] as Map? ?? {});
      for (final key in selected) {
        if (operation == 'price') {
          prices[key] = {'price': amount()!, 'note': note.trim()};
        } else {
          prices.remove(key);
        }
      }
      if (prices.isEmpty) {
        updated.remove('departurePricing');
      } else {
        updated['departurePricing'] = prices;
      }
    } else {
      for (final key in selected) {
        updated = setDepartureStatus(updated, key, operation);
      }
    }
    provider.updateTrip(index, updated);
    await provider.flushDraft();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(provider.draftError ?? 'Saved ${selected.length} departure changes to draft.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TripsProvider>();
    final published = {for (final trip in provider.baseTrips) trip['id']: trip};
    return Scaffold(
      appBar: AppBar(title: const Text('Manage departures')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                'Confirm a departure only when it will run. Marking sold out closes new bookings. Changes stay in your draft until you publish.',
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: provider.isLoading
                    ? null
                    : () => bulkDates(context, provider),
                icon: const Icon(Icons.edit_calendar),
                label: const Text('Bulk date edit'),
              ),
              ExpansionTile(
                initiallyExpanded: true,
                title: const Text('Departure calendar'),
                subtitle: const Text('Tap a date for fares or a trip to edit departures'),
                children: [
                  DepartureCalendar(
                    trips: provider.trips,
                    onFares:(day)=>editBatch(context,provider,day:day),
                    onOpen:(id){
                      final trip=provider.getTripById(id);
                      if(trip!=null)_editSelectedDepartures(provider,trip);
                    },
                    enabled: !provider.isLoading,
                    onStatus: (id, key, status) async {
                      final index = provider.getTripIndexById(id);
                      if (index == null || provider.isLoading) return;
                      provider.updateTrip(
                        index,
                        setDepartureStatus(provider.trips[index], key, status),
                      );
                      await provider.flushDraft();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                decoration: const InputDecoration(
                  labelText: 'Find a trip to manage',
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Trip name or destination',
                ),
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
              ),
              if (provider.isLoading) const LinearProgressIndicator(),
              if (provider.trips.isEmpty)
                const ListTile(
                  title: Text('Load trips before managing departures.'),
                ),
              if (provider.trips.isNotEmpty &&
                  !provider.trips.any(
                    (trip) => '${trip['title']} ${trip['location']}'
                        .toLowerCase()
                        .contains(_query),
                  ))
                const ListTile(
                  title: Text(
                    'No matching trips. Try another name or destination.',
                  ),
                ),
              for (final trip in provider.trips.where(
                (trip) =>
                    (widget.tripId == null || widget.tripId == trip['id']) &&
                    '${trip['title']} ${trip['location']}'
                        .toLowerCase()
                        .contains(_query),
              ))
                Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        title: Text(
                          trip['title']?.toString() ?? trip['id'].toString(),
                        ),
                        subtitle: Text(
                          trip['isActive'] == false
                              ? 'Inactive trip'
                              : '${TripDateUtils.getUpcomingDateRanges(trip).length} bookable departures',
                        ),
                      ),
                      if ((trip['availableDates'] as List? ?? []).isNotEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: provider.isLoading
                                ? null
                                : () => _editSelectedDepartures(provider, trip),
                            icon: const Icon(Icons.playlist_add_check),
                            label: const Text('Edit multiple departures'),
                          ),
                        ),
                      for (final label
                          in (trip['availableDates'] as List? ?? [])
                              .whereType<String>())
                        ListTile(
                          title: Text(label),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _openDeparture(
                            trip,
                            published[trip['id']],
                            label,
                          ),
                        ),
                      if ((trip['availableDates'] as List? ?? []).isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'New dates coming soon. Add dates from Trips or Bulk date edit.',
                          ),
                        )
                      else
                        AbsorbPointer(
                          absorbing: provider.isLoading,
                          child: DepartureTools(
                            dates: List<String>.from(trip['availableDates']),
                            closedKeys: List<String>.from(
                              trip['closedDepartures'] as List? ?? [],
                            ),
                            confirmedKeys: List<String>.from(
                              trip['confirmedDepartures'] as List? ?? [],
                            ),
                            soldOutKeys: List<String>.from(
                              trip['soldOutDepartures'] as List? ?? [],
                            ),
                            onStatus: (key, status) async {
                              final index = provider.getTripIndexById(
                                trip['id'].toString(),
                              );
                              if (index == null || provider.isLoading) return;
                              provider.updateTrip(
                                index,
                                setDepartureStatus(
                                  provider.trips[index],
                                  key,
                                  status,
                                ),
                              );
                              await provider.flushDraft();
                            },
                            onToggle: (key) async {
                              final id = trip['id'].toString(),
                                  index = provider.trips.indexWhere(
                                    (t) => t['id'] == id,
                                  );
                              if (index < 0 || provider.isLoading) return;
                              final draft = Map<String, dynamic>.from(
                                provider.trips[index],
                              );
                              final closed = List<String>.from(
                                draft['closedDepartures'] as List? ?? [],
                              );
                              if (!closed.remove(key)) {
                                closed.add(key);
                              } else {
                                draft['soldOutDepartures'] = List<String>.from(
                                  draft['soldOutDepartures'] as List? ?? [],
                                )..remove(key);
                              }
                              draft['closedDepartures'] = closed;
                              provider.updateTrip(index, draft);
                              await provider.flushDraft();
                            },
                            onDuplicate: (index) => _duplicate(
                              context,
                              provider,
                              trip['id'].toString(),
                              trip['availableDates'][index].toString(),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
