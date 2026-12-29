import '../widgets/business_report.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../widgets/manager_page_layout.dart';
import '../services/github_service.dart';
import '../services/trip_date_utils.dart';
import '../services/booking_review_filter.dart';
import 'booking_review_screen.dart';
import 'departure_management_screen.dart';
import '../services/booking_review_service.dart';

String? historicalAvailabilityNote(DateTime firstDay, int affectedSessions) {
  // The trip initialization fix shipped partway through 18 December (IST).
  if (affectedSessions <= 0 ||
      DateTime(firstDay.year, firstDay.month, firstDay.day)
          .isAfter(DateTime(2026, 12, 18))) return null;
  return 'Through 18 Dec 2026, some visits were counted before dates finished '
      'loading. The number of visits with no bookable dates may be too high.';
}

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key, this.service, this.catalogue = const []});
  final BookingReviewService? service;
  final List<Map<String, dynamic>> catalogue;
  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

enum _ReportView { overview, trips, departures, releases, traffic, demand, daily, checkout, insights, team }

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  void _sessionChanged(){
    if(!mounted)return;
    setState((){if(!service.signedIn){report=null;password.clear();}});
    if(service.signedIn && !busy && !restoring) load();
  }
  late final BookingReviewService service;
  bool restoring = false;
  bool retryRestore = false;

  Future<void> resumeSession() async {
    if (!mounted) return;
    setState(() {
      restoring = true;
      error = null;
    });
    try {
      final ready = await service.restore();
      if (!mounted) return;
      setState(() {
        restoring = false;
        retryRestore = false;
      });
      if (ready) await load();
    } catch (_) {
      if (mounted) setState(() {
        restoring = false;
        retryRestore = true;
        error = 'Could not restore your session. Check your connection and retry.';
      });
    }
  }
  final email = TextEditingController(), password = TextEditingController();
  bool busy = false;
  bool filtersOpen = true;
  String? error;
  Map<String, dynamic>? report;
  int days = 30;
  bool hourlySubmissions = false;
  bool comparePreviousStep = false;
  static const stages = [
    ('views','dates','View → Date'),
    ('dates','checkouts','Date → Checkout'),
    ('checkouts','payment','Checkout → UPI'),
    ('payment','submissions','UPI → Submission'),
    ('views','submissions','View → Submission'),
  ];
  int stage = 0;
  bool byRate = false;
  bool largeSamples = false;
  bool bookableOnly = false;
  int? hourlyWeekday;
  _ReportView view = _ReportView.overview;
  DateTimeRange get period =>
      custom ??
      DateTimeRange(
        start: DateTime(today.year, today.month, today.day - days + 1),
        end: today,
      );
  String trip = '', device = '';
  String tripLabel(String id) {
    if (id == 'retired-day-trip-2026') return 'Archived day trip (2026)';
    for (final entry in widget.catalogue) {
      if (entry['id'] != id) continue;
      final title = (entry['title'] ?? entry['name'] ?? '').toString().trim();
      if (title.isNotEmpty) return title;
    }
    return id.replaceAll('-', ' ');
  }
  DateTimeRange? custom;
  DateTime get today {
    final ist = DateTime.now().toUtc().add(
      const Duration(hours: 5, minutes: 30),
    );
    return DateTime(ist.year, ist.month, ist.day);
  }

  String date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  @override
  void initState() {
    super.initState();
    service =
        widget.service ??
        BookingReviewService.shared(
          GitHubService(settings: context.read<SettingsProvider>().settings),
        );
    service.session.addListener(_sessionChanged);
    if (service.signedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) => load());
    } else if (service.store != null) {
      restoring = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => resumeSession());
    }
  }

  @override
  void dispose() {
    service.session.removeListener(_sessionChanged);
    email.dispose();
    password.dispose();
    if (widget.service != null) service.dispose();
    super.dispose();
  }

  DateTime? lastRefreshed;

  Future<void> load({bool keepReport = false}) async {
    if (!mounted || busy) return;
    setState(() {
      busy = true;
      error = null;
      if (!keepReport) report = null;
    });
    try {
      final range = period;
      final value = await service.analytics(
        start: date(range.start),
        end: date(range.end),
        trip: trip,
        device: device,
      );
      if (mounted)
        setState(() {
          report = value;
          lastRefreshed = DateTime.now();
        });
    } catch (e) {
      if (mounted)
        setState(() {
          error = e.toString();
          if (!service.signedIn) report = null;
        });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> signIn() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      retryRestore = false;
      await service.signIn(email.text, password.text);
      password.clear();
      if (mounted) {
        setState(() => busy = false);
        await load();
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<Map<String, dynamic>> rows(String key) => ((report?[key] as List?) ?? [])
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();
  int number(Object? v) => v is num ? v.toInt() : 0;
  String percent(int a, int b) =>
      b == 0 ? '—' : '${(100 * a / b).toStringAsFixed(1)}%';
  Widget section(String title, List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );
  Widget metric(String label, String value) => SizedBox(
    width: 175,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w700,
            )),
            Text(label),
          ],
        ),
      ),
    ),
  );
  String checkoutIssueLabel(Object? code) => switch (code) {
    'qr_failed' => 'QR image did not load',
    'pickup_missing' => 'Pickup point needed',
    'invalid_traveller_details' => 'Traveller details incomplete or invalid',
    'date_unavailable' => 'Departure no longer available',
    'booking_submit_failed' => 'Booking submission failed',
    'payment_unavailable' => 'Payment options unavailable',
    _ => 'Checkout could not continue',
  };

  String deviceLabel(Object? value) => switch (value) {
      'android' => 'Android',
      'ios' => 'iPhone / iPad',
      'windows' => 'Windows',
      'macos' => 'macOS',
      'chrome' => 'Chrome',
      'safari' => 'Safari',
      'edge' => 'Edge',
      'firefox' => 'Firefox',
      'under360' => 'Under 360 px',
      '960plus' => '960 px and up',
      'other' => 'Other',
      'unknown' || null => 'Unknown',
      _ => '$value px',
    };

  Widget deviceBreakdown() {
    final devices = rows('device_breakdown');
    final intent = report?['booking_intent'];
    final bookable = devices.fold(0, (total, row) => total + number(row['bookable_views']));
    final chosen = devices.fold(0, (total, row) => total + number(row['bookable_dates']));
    final opened = devices.fold(0, (total, row) => total + number(row['bookable_checkouts']));
    final unavailable = devices.fold(0, (total, row) => total + number(row['unavailable_views']));
    return section('Device and screen width', [
      const Text('Uses the width of the website at the trip view. Earlier visits may appear as Unknown.'),
      if (bookable + unavailable > 0) ...[
        const SizedBox(height: 8),
        Text('Trips with dates: $bookable viewed · $chosen chose a date · $opened opened checkout'),
        Text('Trips without dates: $unavailable viewed'),
      ],
      if (intent is Map && intent.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          "Sessions: ${number(intent['dates_opened'])} opened dates · "
          "${number(intent['checkout_clicked'])} tapped Continue · "
          "${number(intent['whatsapp_clicked'])} opened WhatsApp",
        ),
      ],
      for (final row in devices)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            "${deviceLabel(row['platform'])} · ${deviceLabel(row['width_band'])} · ${deviceLabel(row['browser'])}",
          ),
          subtitle: Text(
            "${number(row['journeys'])} viewed · ${number(row['dates'])} chose a date · "
            "${number(row['checkouts'])} opened checkout · ${number(row['payment'])} reached UPI",
          ),
        ),
      if (devices.isEmpty) const Text('No trip journeys in this period.'),
    ]);
  }

  DateTime? _releaseDay;
  ({String trip, String device, DateTimeRange before, DateTimeRange after,
    Map<String, dynamic> earlier, Map<String, dynamic> later})? _releaseResult;
  bool _comparingRelease = false;
  String? _releaseError;

  Future<void> _compareRelease() async {
    final day = await showDatePicker(
      context: context,
      initialDate: _releaseDay ?? DateTime(today.year, today.month, today.day - 2),
      firstDate: DateTime(today.year, today.month, today.day - 76),
      lastDate: DateTime(today.year, today.month, today.day - 2),
      helpText: 'Select the website release date (IST)',
    );
    if (!mounted || day == null || _comparingRelease) return;
    DateTime shift(int offset) => DateTime(day.year, day.month, day.day + offset);
    final daysAfter = DateTime.utc(today.year, today.month, today.day)
        .difference(DateTime.utc(day.year, day.month, day.day)).inDays - 1;
    final count = daysAfter.clamp(1, 7).toInt();
    final before = DateTimeRange(start: shift(-13), end: shift(-14 + count));
    final after = DateTimeRange(start: shift(1), end: shift(count));
    final selectedTrip = trip;
    final selectedDevice = device;
    setState(() {
      _comparingRelease = true;
      _releaseDay = day;
      _releaseError = null;
      _releaseResult = null;
    });
    try {
      Future<Map<String, dynamic>> fetch(DateTimeRange window) => service.analytics(
        start: date(window.start),
        end: date(window.end),
        trip: selectedTrip,
        device: selectedDevice,
      );
      final earlier = await fetch(before);
      final later = await fetch(after);
      if (mounted) {
        setState(() => _releaseResult = (
          trip: selectedTrip, device: selectedDevice, before: before, after: after,
          earlier: earlier, later: later,
        ));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _releaseError = 'Could not compare these periods. Try again.');
      }
    } finally {
      if (mounted) setState(() => _comparingRelease = false);
    }
  }

  Widget releaseComparison() {
    final result = _releaseResult;
    final matchesFilters = result != null && result.trip == trip && result.device == device;
    int step(Map<String, dynamic> data, int index) {
      final funnel = data['funnel'];
      if (funnel is! List || index >= funnel.length) return 0;
      final row = funnel[index];
      return row is Map ? number(row['count']) : 0;
    }

    return section('Before and after a website release', [
      const Text(
        'Choose a release date. The report compares up to seven completed days after the release with matching weekdays before it, using the current Trip and Device filters.',
      ),
      OutlinedButton.icon(
        onPressed: busy || _comparingRelease ? null : _compareRelease,
        icon: const Icon(Icons.event_outlined),
        label: Text(_releaseDay == null ? 'Choose release date' : 'Release: ${date(_releaseDay!)}'),
      ),
      if (_comparingRelease) const LinearProgressIndicator(),
      if (_releaseError != null) Text(_releaseError!),
      if (result != null && !matchesFilters)
        const Text('Trip or Device changed. Select the release date again to recalculate.'),
      if (result != null && matchesFilters) ...[
        Text('Before: ${date(result.before.start)} to ${date(result.before.end)} · IST'),
        Text('After: ${date(result.after.start)} to ${date(result.after.end)} · IST'),
        for (final (index, label) in const [(0, 'Trip views'), (1, 'Chosen dates'), (2, 'Opened checkout'), (3, 'Reached UPI')])
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(label),
            subtitle: Text(
              "${step(result.earlier, index)} before · ${step(result.later, index)} after",
            ),
          ),
        Text(
          'View to checkout: ${percent(step(result.earlier, 2), step(result.earlier, 0))} before · '
          '${percent(step(result.later, 2), step(result.later, 0))} after',
        ),
        const Text('Changes to tracking or traffic can also affect these numbers.'),
      ],
    ]);
  }

  bool _sortDeparturesByDemand = false;

  Widget departureBreakdown() {
    final departures = rows('departure_opportunities').toList();

    if (_sortDeparturesByDemand) {
      departures.sort((a, b) => number(b['selected']).compareTo(number(a['selected'])));
    }

    return section('Compare departures', [
      const Text(
        'Shows up to 10 departures and device combinations with the most drop-offs in this period.',
      ),
      if (departures.isNotEmpty)
        FilterChip(
          label: const Text('Sort by date selections'),
          selected: _sortDeparturesByDemand,
          onSelected: (value) => setState(() => _sortDeparturesByDemand = value),
        ),
      for (final row in departures)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            "${tripLabel(row['trip_id'].toString())} · ${row['day']}",
          ),
          subtitle: Text(
            "${row['device']} · ${row['selected']} selected · ${row['checkout']} opened checkout · "
            "${row['dropped']} stopped before checkout"
            "${number(row['selected']) < 20 ? ' · Small sample' : ''}",
          ),
          trailing: Text(percent(number(row['checkout']), number(row['selected']))),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => DepartureManagementScreen(tripId: row['trip_id'].toString()),
            ),
          ),
        ),
      if (departures.isEmpty)
        const Text('No tracked departure selections match these filters.'),
    ]);
  }

  Widget tripBreakdown() {
    final catalogue = {
      for (final entry in widget.catalogue) entry['id']?.toString(): entry,
    };
    final (start, end, _) = stages[stage];
    int base(Map row) => number(row[start]);
    int lost(Map row) => base(row) - number(row[end]);
    bool usable(Map row) => row[start] is num && row[end] is num &&
        base(row) > 0 && number(row[end]) >= 0 && lost(row) >= 0;
    double score(Map row) => !usable(row) ? -1 :
        byRate ? lost(row) / base(row) : lost(row).toDouble();
    final trips = rows('trips').where((row) {
      if (largeSamples && (!usable(row) || base(row) < 20)) return false;
      if (!bookableOnly) return true;
      final entry = catalogue[row['trip_id']?.toString()];
      return entry != null && entry['isActive'] != false &&
          TripDateUtils.getUpcomingDateRanges(entry).isNotEmpty;
    }).toList()
      ..sort((a, b) {
        final byDrop = score(b).compareTo(score(a));
        return byDrop == 0 ? base(b).compareTo(base(a)) : byDrop;
      });

    return section('Booking funnel by trip', [
      const Text('Compare drop-offs'),
      Wrap(spacing: 6, children: [
        for (var i = 0; i < stages.length; i++)
          ChoiceChip(label: Text(stages[i].$3), selected: stage == i,
            onSelected: (_) => setState(() => stage = i)),
      ]),
      Wrap(spacing: 6, children: [
        FilterChip(label: const Text('Rank by %'), selected: byRate,
          onSelected: (v) => setState(() => byRate = v)),
        FilterChip(label: const Text('20+ at start'), selected: largeSamples,
          onSelected: (v) => setState(() => largeSamples = v)),
        if (catalogue.isNotEmpty)
        FilterChip(
          key: const Key('analytics-bookable-now'),
          label: const Text('Bookable now'),
          selected: bookableOnly,
          onSelected: (value) => setState(() => bookableOnly = value),
        ),
      ]),
      if (bookableOnly)
        const Text('Uses the loaded website schedule. Past counts include all views in your selected period.'),
      Text('Highest drop-off ${byRate ? "percentage" : "count"} first · ${trips.length} trips'),
      const Text('Small samples have fewer than 20 journeys at the start of this step.'),
      if (trips.any(usable))
        Builder(builder: (_) {
          final eligible = trips.where(usable);
          final total = eligible.fold<int>(0, (n, row) => n + base(row));
          final stopped = eligible.fold<int>(0, (n, row) => n + lost(row));
          return Padding(padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('${total - stopped} of $total continued (${percent(total - stopped, total)}) · $stopped stopped',
              style: Theme.of(context).textTheme.titleSmall));
        }),
      for (final row in trips)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tripLabel(row['trip_id'].toString())),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (usable(row)) ...[
              Text('${lost(row)} of ${base(row)} stopped (${percent(lost(row), base(row))})${base(row) < 20 ? " · Small sample" : ""}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
              Padding(padding: const EdgeInsets.symmetric(vertical: 5),
                child: LinearProgressIndicator(value: lost(row) / base(row),
                  color: Theme.of(context).colorScheme.error)),
            ] else Text(row[start] == 0 ? 'No journeys at this step' : 'Step data unavailable'),
            Text([
            "${number(row['views'])} viewed",
            if (row['dates'] != null)
              "${number(row['dates'])} chose a date",
            "${number(row['checkouts'])} opened checkout",
            if (row['payment'] != null)
              "${number(row['payment'])} reached UPI",
            "${number(row['submissions'])} submitted payment details",
          ].join(' · ')),
          ]),
          trailing: const Icon(Icons.chevron_right),
          onTap: busy ? null : () {
            setState(() {
              trip = row['trip_id'].toString();
              view = _ReportView.overview;
            });
            load();
          },
        ),
      if (trips.isEmpty) const Text('No trips match these filters.'),
    ]);
  }

  void applyQuickFilter({DateTime? day, int? periodDays, String? deviceFilter}) {
    setState(() {
      if (day != null) custom = DateTimeRange(start: day, end: day);
      if (periodDays != null) {
        days = periodDays;
        custom = null;
      }
      if (deviceFilter != null) device = deviceFilter;
    });
    load();
  }

  Widget checkoutActions() {
    final actions = report?['booking_intent'] as Map? ?? const {};
    return section('Checkout activity', [
      const Text('Sessions per action. Leaving payment can include opening a UPI app.'),
      const SizedBox(height: 8),
      for (final (key, label) in const [
        ('form_started', 'Started traveller details'),
        ('pickup_selected', 'Selected pickup'),
        ('companion_started', 'Started companion details'),
        ('companion_complete', 'Completed companion details'),
        ('contact_error', 'Contact validation error'),
        ('age_error', 'Age validation error'),
        ('pickup_error', 'Missing pickup'),
        ('companion_error', 'Companion validation error'),
        ('coupon_failed', 'Coupon rejected'),
        ('form_under_1m', 'Completed form in under 1 minute'),
        ('form_1_3m', 'Completed form in 1–3 minutes'),
        ('form_over_3m', 'Completed form in 3 minutes or more'),
        ('upi_opened', 'Tapped Open UPI app'),
        ('payment_return', 'Returned to payment'),
        ('payment_left', 'Left payment before submission'),
      ])
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          trailing: Text('${number(actions[key])}'),
        ),
    ]);
  }

  Widget tripPageActions() {
    final actions = report?['booking_intent'] as Map? ?? const {};
    final conversions=report?['layout_conversion'] as Map? ?? const {};
    final home=report?['home_conversion'] as Map? ?? const {};
    return section('Trip page actions', [
      if(home.isNotEmpty) ...[
        const Text('Homepage · sessions reaching checkout and submission after a visit'),
        for(final key in ['home_classic','home_explorer'])
          if(home[key] is Map) ListTile(contentPadding:EdgeInsets.zero,
           title:Text(key=='home_classic'?'Classic homepage':'Explorer homepage'),
           subtitle:Text("${number(home[key]['views'])} visits · ${number(home[key]['checkout'])} checkouts · ${number(home[key]['submitted'])} submissions")),
      ],
      if(conversions.isNotEmpty) ...[
        const Text('Same session and trip · booking requests or payment submissions after viewing'),
        for(final (key,label) in const [('layout_classic','Classic'),('layout_cinematic','Cinematic'),('film_play','After video started')])
          if(conversions[key] is Map)
            Builder(builder:(_){
              final seen=number(conversions[key]['views']);
              final booked=number(conversions[key]['submitted']);
              return ListTile(contentPadding: EdgeInsets.zero,title:Text(label),
                subtitle:Text('$seen journeys · ${number(conversions[key]['checkout'])} checkouts · $booked submissions'),
                trailing:Text(seen==0?'—':'${(100*booked/seen).toStringAsFixed(1)}%'));
            }),
      ],
      const Text('Tracked sessions per action for the selected trip, period and device.'),
      const SizedBox(height: 8),
      for (final (key, label) in const [
        ('layout_classic','Classic views'),
        ('layout_cinematic','Cinematic views'),
        ('home_banner','Banner interaction'),
        ('home_stories','Story clicks'),
        ('home_trips','Upcoming trip clicks'),
        ('home_two','2-day trip clicks'),
        ('home_three','3-day trip clicks'),
        ('home_long','Long weekend clicks'),
        ('home_special','Promotion clicks'),
        ('home_categories','Category clicks'),
        ('home_videos','Video link clicks'),
        ('home_batches','Departure clicks'),
        ('home_search','Search interactions'),
        ('home_half','Scrolled halfway'),
        ('home_end','Reached 90%'),
        ('home_card','All trip card clicks'),
        ('film_play','Video started (includes autoplay)'),
        ('film_pause','Video paused'),
        ('film_25','Reached 25%'),
        ('film_50','Reached 50%'),
        ('film_75','Reached 75%'),
        ('film_complete','Video finished'),
        ('film_fullscreen','Opened fullscreen'),
        ('brochure_opened', 'Opened brochure'),
        ('brochure_download_clicked', 'Clicked Download PDF'),
        ('brochure_share_clicked', 'Tapped Share PDF'),
        ('brochure_share_handoff', 'Share handed off to the device'),
        ('itinerary_opened', 'Tapped Itinerary'),
        ('pickup_opened', 'Tapped Pickup points'),
        ('inclusions_opened', 'Tapped Inclusions & exclusions'),
        ('dates_opened', 'Opened dates'),
        ('checkout_clicked', 'Tapped Continue to checkout'),
        ('whatsapp_clicked', 'Tapped WhatsApp'),
      ])
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          trailing: Text('${number(actions[key])}'),
        ),
      const Text('A share handoff does not identify the recipient or confirm delivery.'),
    ]);
  }

  Widget biggestDrop(List<Map<String, dynamic>> funnel) {
    var gap = 0;
    var next = 0;
    for (var i = 1; i < funnel.length; i++) {
      final difference =
          number(funnel[i - 1]['count']) - number(funnel[i]['count']);
      if (difference > gap) {
        gap = difference;
        next = i;
      }
    }
    if (gap == 0) return const SizedBox.shrink();
    final previous = number(funnel[next - 1]['count']);
    final suggestion = switch (funnel[next]['label']?.toString()) {
      'Selected a date' => 'Review the upcoming dates and availability on the trip page.',
      'Opened checkout' => 'Check that the booking button and total price are easy to find.',
      'Reached UPI payment' => 'Review traveller details and pickup selection for unnecessary steps.',
      'Submitted payment details' => 'Check that the UPI QR and payment submission instructions are easy to use.',
      _ => null,
    };
    final (destination, action) = switch (funnel[next]['label']?.toString()) {
      'Selected a date' => (_ReportView.departures, 'Compare departures'),
      'Opened checkout' ||
      'Reached UPI payment' ||
      'Submitted payment details' => (_ReportView.checkout, 'Open checkout analysis'),
      _ => (_ReportView.trips, 'Compare trips'),
    };
    final target = const ['Selected a date', 'Opened checkout',
      'Reached UPI payment', 'Submitted payment details'].indexOf(funnel[next]['label'].toString());
    return section('Largest drop-off', [
      Text('${funnel[next - 1]['label']} → ${funnel[next]['label']}'),
      Text(
        '$gap of $previous journeys did not reach the next step (${percent(gap, previous)}).',
      ),
      if (suggestion != null) Text(suggestion),
      if (target >= 0 && rows('trips').any((r) => r[stages[target].$1] is num && r[stages[target].$2] is num))
        TextButton.icon(icon: const Icon(Icons.sort), label: const Text('Show affected trips'),
          onPressed: () => setState(() {
            view = _ReportView.trips;
            stage = target;
            byRate = largeSamples = bookableOnly = false;
          })),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton(
          onPressed: () => setState(() => view = destination),
          child: Text(action),
        ),
      ),
    ]);
  }

  Widget paymentOutcomes(Map review) => section('Payment and booking outcomes', [
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        metric('Payment reports submitted', '${number(review['submitted'])}'),
        if (review['confirmed'] != null)
          metric('Bookings confirmed', '${number(review['confirmed'])}'),
        metric('Payments awaiting review', '${number(review['pending'])}'),
      ],
    ),
    const Text(
      'These totals follow payment reports created in the selected period. Booking confirmation is recorded separately from payment verification.',
    ),
  ]);

  Widget activityByHour() {
    final hourly = rows('hourly');
    if (hourly.isEmpty)
      return section('Activity by hour (IST)', [
        const Text('No tracked activity in this period.'),
      ]);
    final metric = hourlySubmissions ? 'submissions' : 'sessions';
    final counts = {
      for (final row in hourly)
        (number(row['weekday']), number(row['hour'])): number(row[metric]),
    };
    MapEntry<(int, int), int>? busiest;
    for (final entry in counts.entries) {
      if (entry.value > (busiest?.value ?? 0)) busiest = entry;
    }
    final peak = counts.values.fold(
      1,
      (int maximum, count) => count > maximum ? count : maximum,
    );
    final colors = Theme.of(context).colorScheme;
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    Widget cell(int day, int hour) {
      final count = counts[(day, hour)] ?? 0;
      final intensity = count / peak;
      return Semantics(
        label:
            '${weekdays[day - 1]} ${hour.toString().padLeft(2, '0')}:00, $count $metric',
        excludeSemantics: true,
        child: Container(
          margin: const EdgeInsets.all(2),
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Color.lerp(
              colors.surfaceContainer,
              colors.primary,
              intensity,
            ),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            '$count',
            style: TextStyle(
              fontSize: 12,
              color: intensity > .65 ? colors.onPrimary : colors.onSurface,
            ),
          ),
        ),
      );
    }

    final singleDay = period.start == period.end;
    final day = singleDay ? period.start.weekday : hourlyWeekday;
    return section('Activity by hour (IST)', [
      if (busiest != null)
        Text(
          'Busiest hour: ${weekdays[busiest.key.$1 - 1]} ${hourLabel(busiest.key.$2)} · ${busiest.value} $metric',
        ),
      if (!singleDay)
        DropdownButton<int>(
          value: day ?? 0,
          items: [
            const DropdownMenuItem(value: 0, child: Text('All weekdays')),
            for (var i = 0; i < weekdays.length; i++)
              DropdownMenuItem(value: i + 1, child: Text(weekdays[i])),
          ],
          onChanged: (value) => setState(() => hourlyWeekday = value),
        ),
      if (day == null || day == 0)
        const Text(
          'Scroll sideways to see all 24 hours. A session can appear in multiple hours.',
        ),
      Wrap(
        spacing: 8,
        children: [
          for (final (value, label) in const [
            (false, 'Sessions'),
            (true, 'Submissions'),
          ])
            ChoiceChip(
              label: Text(label),
              selected: value == hourlySubmissions,
              onSelected: (_) => setState(() => hourlySubmissions = value),
            ),
        ],
      ),
      if (day != null && day != 0)
        for (var hour = 0; hour < 24; hour++)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(hourLabel(hour)),
            trailing: Text('${counts[(day, hour)] ?? 0} $metric'),
          )
      else
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const FixedColumnWidth(39),
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              TableRow(
                children: [
                  const SizedBox.shrink(),
                  for (var hour = 0; hour < 24; hour++)
                    Center(child: Text(hour.toString().padLeft(2, '0'))),
                ],
              ),
              for (var day = 1; day <= 7; day++)
                TableRow(
                  children: [
                    Text(weekdays[day - 1]),
                    for (var hour = 0; hour < 24; hour++) cell(day, hour),
                  ],
                ),
            ],
          ),
        ),
    ]);
  }

  String hourLabel(int hour) => '${hour.toString().padLeft(2, '0')}:00';

  Future<void> showSingleDay(int offset) async {
    final end = today;
    final day = DateTime(end.year, end.month, end.day - offset);
    setState(() {
      custom = DateTimeRange(start: day, end: day);
      hourlyWeekday = null;
    });
    await load();
  }

  Widget comparePeriods(Map current, Map previous) {
    String change(String key) {
      final before = number(previous[key]), after = number(current[key]);
      final change = after - before;
      return '$after vs $before (${change > 0 ? '+' : ''}$change)';
    }

    final currentSessions = number(current['sessions']);
    final previousSessions = number(previous['sessions']);
    final currentSubmissions = number(current['submissions']);
    final previousSubmissions = number(previous['submissions']);
    final canCompareRates = currentSessions > 0 && previousSessions > 0;
    final rateChange = canCompareRates
        ? 100 * (currentSubmissions / currentSessions -
            previousSubmissions / previousSessions)
        : null;

    return section('Same-weekday comparison', [
      Text('Comparison dates: ${previous['start']} – ${previous['end']} · IST'),
      const Text(
        'Active sessions include any tracked activity. Website visits count the initial visit event.',
      ),
      Text('Active sessions: ${change('sessions')}'),
      Text('Payment detail submissions: ${change('submissions')}'),
      if (rateChange != null)
        Text(
          'Submissions per 100 active sessions: '
          '${(100 * currentSubmissions / currentSessions).toStringAsFixed(1)} now, '
          '${(100 * previousSubmissions / previousSessions).toStringAsFixed(1)} previously '
          '(${rateChange > 0 ? '+' : ''}${rateChange.toStringAsFixed(1)})',
        )
      else
        const Text(
          'The submission rate comparison needs activity in both periods.',
        ),
    ]);
  }

  Widget dailyActivity(MaterialLocalizations dates) {
    final activity = rows('daily')
      ..sort((a, b) => b['day'].toString().compareTo(a['day'].toString()));
    final peak = activity.fold(0, (int max, row) {
      final sessions = number(row['sessions']);
      return sessions > max ? sessions : max;
    });
    return section('Daily activity', [
      const Text(
        'Sessions and payment detail submissions by date in IST. Dates without tracked activity are omitted.',
      ),
      if (activity.isEmpty) const Text('No activity in this period.'),
      for (final row in activity)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(switch (DateTime.tryParse(row['day'].toString())) {
                final day? => dates.formatMediumDate(day),
                null => row['day'].toString(),
              }),
              Text(
                '${row['sessions']} sessions · ${row['submissions']} submissions',
              ),
              const SizedBox(height: 5),
              LinearProgressIndicator(
                value: peak == 0 ? 0 : number(row['sessions']) / peak,
                minHeight: 6,
                borderRadius: BorderRadius.circular(3),
                semanticsLabel: 'Sessions relative to the busiest day',
              ),
            ],
          ),
        ),
    ]);
  }

  Future<void> chooseRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: today.subtract(const Duration(days: 89)),
      lastDate: today,
      initialDateRange: period,
    );
    if (range != null && mounted) {
      setState(() => custom = range);
      await load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final funnel = rows('funnel');
    final comparison = report?['comparison'], activity = report?['activity'];
    final demand = report?['demand'], review = report?['review'];
    final first = funnel.isEmpty ? 0 : number(funnel.first['count']);
    final last = funnel.isEmpty ? 0 : number(funnel.last['count']);
    final range = period;
    final dateLabels = MaterialLocalizations.of(context);
    final options = <String>{
      trip,
      ...((report?['trip_options'] as List?) ?? []).whereType<String>(),
    }..remove('');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer journey'),
        actions: [
          if (service.signedIn)
            IconButton(
              tooltip: 'Refresh analytics',
              onPressed: busy ? null : () => load(keepReport: true),
              icon: const Icon(Icons.refresh),
            ),
          if (service.signedIn || retryRestore)
            TextButton(
              onPressed: busy
                  ? null
                  : () async {
                      setState(() {
                        busy = true;
                        report = null;
                        error = null;
                        email.clear();
                        password.clear();
                      });
                      try {
                        await service.signOut();
                        retryRestore = false;
                      } catch (_) {
                        retryRestore = true;
                        if (mounted) setState(() => error = 'Could not clear the saved session. Please retry sign out.');
                      } finally {
                        if (mounted) setState(() => busy = false);
                      }
                    },
              child: const Text('Sign out'),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1050),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (busy || restoring) const LinearProgressIndicator(),
              if (error != null)
                section(
                  report == null
                      ? 'Could not load analytics'
                      : 'Could not refresh analytics',
                  [
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : service.signedIn
                          ? () => load(keepReport: true)
                          : retryRestore ? resumeSession : signIn,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              if (report != null && lastRefreshed != null)
                Text(
                  'Updated ${TimeOfDay.fromDateTime(lastRefreshed!).format(context)} (local time)',
                ),
              if (restoring)
                const Text('Restoring Customer Journey…')
              else if (!service.signedIn) ...[
                const Text(
                  'Sign in with your booking administrator account. Bookings and Customer Journey share this session on this device. Signing out ends both. Your password is not saved.',
                ),
                TextField(
                  controller: email,
                  enabled: !busy,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Administrator email',
                  ),
                ),
                TextField(
                  controller: password,
                  enabled: !busy,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Password'),
                  onSubmitted: (_) {
                    if (!busy) signIn();
                  },
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy ? null : signIn,
                  child: const Text('Sign in to analytics'),
                ),
              ] else ...[
                if (report != null) ...[
                  ManagerCardGrid(
                    minWidth: 132,
                    children: [
                      metric('Website visits', '${number(report!['sessions'])}'),
                      metric('Trip journeys', '$first'),
                      metric('Journey → submission', percent(last, first)),
                      metric(
                        'Direct checkout entries',
                        '${number(report!['direct_checkout'])}',
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                ],
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.tune),
                  title: const Text('Report filters'),
                  subtitle: filtersOpen ? null : Text(
                    '${dateLabels.formatShortDate(range.start)} – ${dateLabels.formatShortDate(range.end)} · IST\n'
                    '${trip.isEmpty ? "All trips" : tripLabel(trip)} · ${device.isEmpty ? "All devices" : device}'),
                  trailing: Icon(filtersOpen ? Icons.expand_less : Icons.expand_more),
                  onTap: () => setState(() => filtersOpen = !filtersOpen),
                ),
                if (filtersOpen) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    ActionChip(
                      label: const Text('Today'),
                      onPressed: busy ? null : () => applyQuickFilter(day: today),
                    ),
                    ActionChip(
                      label: const Text('Yesterday'),
                      onPressed: busy ? null : () => applyQuickFilter(
                        day: DateTime(today.year, today.month, today.day - 1),
                      ),
                    ),
                    ActionChip(
                      label: const Text('7 days'),
                      onPressed: busy ? null : () => applyQuickFilter(periodDays: 7),
                    ),
                    ActionChip(
                      label: const Text('Last 30 days'),
                      onPressed: busy ? null : () => applyQuickFilter(periodDays: 30),
                    ),
                    FilterChip(
                      label: const Text('Mobile only'),
                      selected: device == 'mobile',
                      onSelected: busy ? null : (value) =>
                          applyQuickFilter(deviceFilter: value ? 'mobile' : ''),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    final columns = width >= 820 ? 4 : width >= 340 ? 2 : 1;
                    final controlWidth = (width - (columns - 1) * 12) / columns;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: controlWidth,
                          child: DropdownButtonFormField<int>(
                            key: ValueKey('period-$days-${custom != null}'),
                            isExpanded: true,
                            initialValue: custom == null ? days : null,
                            hint: const Text('Custom range'),
                            decoration: const InputDecoration(labelText: 'Period'),
                            items: [
                              for (final n in [7, 30, 90])
                                DropdownMenuItem(
                                  value: n,
                                  child: Text('Last $n days'),
                                ),
                            ],
                            onChanged: busy
                                ? null
                                : (v) {
                                    setState(() {
                                      days = v!;
                                      custom = null;
                                    });
                                    load();
                                  },
                          ),
                        ),
                        SizedBox(
                          width: controlWidth,
                          child: OutlinedButton.icon(
                            onPressed: busy ? null : chooseRange,
                            icon: const Icon(Icons.date_range),
                            label: Text(
                              custom == null
                                  ? 'Custom dates'
                                  : '${date(custom!.start)} – ${date(custom!.end)}',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: controlWidth,
                          child: DropdownButtonFormField<String>(
                            key: ValueKey('trip-$trip-${options.length}'),
                            initialValue: trip,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Trip'),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('All trips'),
                              ),
                              for (final id in options)
                                DropdownMenuItem(
                                  value: id,
                                  child: Text(
                                    tripLabel(id),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: busy
                                ? null
                                : (v) {
                                    setState(() => trip = v!);
                                    load();
                                  },
                          ),
                        ),
                        SizedBox(
                          width: controlWidth,
                          child: DropdownButtonFormField<String>(
                            key: ValueKey('device-$device'),
                            isExpanded: true,
                            initialValue: device,
                            decoration: const InputDecoration(labelText: 'Device'),
                            items: [
                              for (final v in ['', 'mobile', 'tablet', 'desktop'])
                                DropdownMenuItem(
                                  value: v,
                                  child: Text(v.isEmpty ? 'All devices' : v),
                                ),
                            ],
                            onChanged: busy
                                ? null
                                : (v) {
                                    setState(() => device = v!);
                                    load();
                                  },
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                Text(
                  '${dateLabels.formatShortDate(range.start)} – ${dateLabels.formatShortDate(range.end)} · IST',
                ),
                ],
                if (trip.isNotEmpty ||
                    device.isNotEmpty ||
                    custom != null ||
                    days != 30 || bookableOnly || byRate || largeSamples || stage != 0)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: busy
                          ? null
                          : () {
                              setState(() {
                                trip = '';
                                device = '';
                                stage = 0;
                                byRate = largeSamples = bookableOnly = false;
                                custom = null;
                                days = 30;
                              });
                              load();
                            },
                      icon: const Icon(Icons.filter_alt_off_outlined),
                      label: const Text('Reset filters'),
                    ),
                  ),
                if (report != null) ...[
                  const SizedBox(height: 16),
                  Text('Reports', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (item, label) in const [
                        (_ReportView.overview, 'Overview'),
                        (_ReportView.trips, 'By trip'),
                        (_ReportView.departures, 'Departures'),
                        (_ReportView.releases, 'Compare a release'),
                        (_ReportView.traffic, 'Traffic'),
                        (_ReportView.daily, 'By date'),
                        (_ReportView.demand, 'Demand'),
                        (_ReportView.checkout, 'Checkout'),
                        (_ReportView.insights, 'Revenue & journeys'),
                        (_ReportView.team, 'Team follow-up'),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: item == view,
                          onSelected: (_) => setState(() => view = item),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (view == _ReportView.overview) ...[
                    if (first == 0 && !busy)
                      section('No tracked trip journeys yet', [
                        const Text(
                          'This is an empty report, not a booking error. New data appears when a visitor views a trip with browser analytics allowed. Try a wider period or clear the filters.',
                        ),
                      ]),
                    if (comparison is Map && activity is Map)
                      comparePeriods(activity, comparison),
                    if (first >= 20) biggestDrop(funnel),
                    if (review is Map) paymentOutcomes(review),
                    if (first > 0 && first < 20)
                      const Text(
                        'Fewer than 20 journeys. Interpret drop-offs with care.',
                      ),
                    if (first > 0)
                      section('Where visitors leave', [
                        const Text(
                          'Ordered funnel: the same session and trip must reach each step in sequence within this period. One session can explore multiple trips. Direct checkout links are counted separately.',
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Compare with the previous step'),
                          subtitle: Text(
                            comparePreviousStep
                                ? 'Percentage of the previous step'
                                : 'Percentage of all trip journeys',
                          ),
                          value: comparePreviousStep,
                          onChanged: (value) =>
                              setState(() => comparePreviousStep = value),
                        ),
                        for (var i = 0; i < funnel.length; i++)
                          Builder(builder: (context) {
                            final count = number(funnel[i]['count']);
                            final baseline = comparePreviousStep && i > 0
                                ? number(funnel[i - 1]['count'])
                                : first;
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${i + 1}. ${funnel[i]['label']}',
                                        ),
                                      ),
                                      Text(
                                        '$count · ${percent(count, baseline)}',
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  LinearProgressIndicator(
                                    value: (baseline == 0 ? 0.0 : count / baseline)
                                        .clamp(0.0, 1.0)
                                        .toDouble(),
                                    minHeight: 10,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  if (i < funnel.length - 1)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        '${number(funnel[i]['count']) - number(funnel[i + 1]['count'])} have not reached the next step (${percent(number(funnel[i]['count']) - number(funnel[i + 1]['count']), number(funnel[i]['count']))})',
                                      ),
                                    ),
                                ],
                              ),
                            );
                          }),
                        const Text(
                          'Recent sessions may still be in progress. Leaving this funnel does not prove why someone stopped.',
                        ),
                      ]),
                  ],
                  if (view == _ReportView.overview) tripPageActions(),
                  if (view == _ReportView.overview) checkoutActions(),
                  if (view == _ReportView.releases) releaseComparison(),
                  if (view == _ReportView.departures) departureBreakdown(),
                  if (view == _ReportView.trips) tripBreakdown(),
                  if (view == _ReportView.traffic) ...[
                    if (report!.containsKey('device_breakdown')) deviceBreakdown(),
                    section('Traffic sources', [
                      const Text(
                        'First source within the tracked session. Unknown campaigns are grouped; campaign names and full URLs are not stored.',
                      ),
                      for (final row in rows('sources'))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(row['source'].toString()),
                          trailing: Text(percent(number(row['submissions']), number(row['sessions']))),
                          subtitle: Text(
                            '${row['sessions']} sessions · ${row['submissions']} submitted payment details',
                          ),
                        ),
                    ]),
                    section('Mobile, tablet and desktop', [
                      const Text(
                        'This comparison includes all devices; the device filter applies to the funnel and other sections.',
                      ),
                      for (final row in rows('devices'))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(row['device'].toString()),
                          trailing: Text(percent(number(row['submissions']), number(row['sessions']))),
                          subtitle: Text(
                            '${row['sessions']} sessions · ${row['submissions']} submissions',
                          ),
                        ),
                    ]),
                  ],
                  if (view == _ReportView.demand) ...[
                    if (demand is Map)
                      section('Unmet trip demand', [
                        if (demand['no_results'] != null)
                          Text(
                            "${demand['no_results']} sessions found no matching trips.",
                          ),
                        Text(
                          "${demand['no_departure']} sessions viewed trips with no bookable dates.",
                        ),
                        if (historicalAvailabilityNote(period.start, number(demand['no_departure'])) case final String note)
                          Text(note),
                        for (final row in rows('searched_dates'))
                          Text(
                            "${row['day']} · ${row['sessions']} sessions looked for this departure",
                          ),
                      ]),
                    if (demand is! Map)
                      const Text(
                        'No demand data is available for this report.',
                      ),
                  ],
                  if (view == _ReportView.daily) ...[
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: busy ? null : () => showSingleDay(0),
                          child: const Text('Today (IST)'),
                        ),
                        OutlinedButton(
                          onPressed: busy ? null : () => showSingleDay(1),
                          child: const Text('Yesterday (IST)'),
                        ),
                      ],
                    ),
                    if (report!.containsKey('hourly')) activityByHour(),
                    dailyActivity(dateLabels),
                  ],
                  if (view == _ReportView.checkout) ...[
                    section('Checkout issues', [
                      for (final row in rows('errors'))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(checkoutIssueLabel(row['code'])),
                          trailing: Text('${row['sessions']} sessions'),
                        ),
                      if (rows('errors').isEmpty)
                        const Text(
                          'No tracked checkout errors in this period.',
                        ),
                    ]),
                    if (rows('checkout_error_breakdown').isNotEmpty)
                      section('Checkout errors by screen width', [
                        const Text('Each row counts affected sessions. A session can appear in more than one row.'),
                        for (final row in rows('checkout_error_breakdown'))
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(checkoutIssueLabel(row['code'])),
                            subtitle: Text(
                              "${deviceLabel(row['platform'])} · ${deviceLabel(row['width_band'])}",
                            ),
                            trailing: Text("${number(row['sessions'])} sessions"),
                          ),
                      ]),
                    section('Payment engagement', [
                      Text(
                        '${number((report!['engagement'] as Map?)?['upi_copied'])} sessions clicked Copy UPI ID · ${number((report!['engagement'] as Map?)?['qr_downloaded'])} clicked Download QR',
                      ),
                      Text(
                        '${number(report!['requests'])} sessions submitted an availability request.',
                      ),
                      const Text(
                        'These actions do not prove payment. Only an accepted payment report enters the submission step.',
                      ),
                    ]),
                  ],
                  if (view == _ReportView.insights) BusinessReport(service,date(period.start),date(period.end),trip,device,tripLabel:tripLabel,key:ValueKey((period.start,period.end,trip,device,lastRefreshed))),
                  if (view == _ReportView.team) ...[
                    if (review is Map) paymentOutcomes(review),
                    section('Team payment review', [
                      if (review is Map && review['overdue'] != null)
                        Text(
                          "${review['overdue']} payment reports waiting over 24 hours · ${review['confirmed']} confirmed among these reports",
                        ),
                      if (review is Map)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => BookingReviewScreen(
                                  service: service,
                                  borrowSession: true,
                                  initialFilter: BookingReviewFilter.pending,
                                ),
                              ),
                            ),
                            child: const Text('Open pending payment reviews'),
                          ),
                        ),
                      if (report!['review'] == null)
                        const Text(
                          'Select All devices to view team review totals. Customer bookings do not store analytics device or session identifiers.',
                        )
                      else ...[
                        const Text(
                          'Actual payment reports created in this date range, including visitors who opted out. Status reflects the latest review. These are separate totals, not an anonymous funnel step.',
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${(report!['review'] as Map)['submitted']} submitted · ${(report!['review'] as Map)['pending']} pending · ${(report!['review'] as Map)['verified']} verified · ${(report!['review'] as Map)['rejected']} rejected',
                        ),
                        if ((report!['review']
                                as Map)['average_confirmation_hours'] !=
                            null)
                          Text(
                            'Average time to seat confirmation: ${(report!['review'] as Map)['average_confirmation_hours']} hours',
                          ),
                        Text(
                          'Average time to latest review: ${(report!['review'] as Map)['average_review_hours'] ?? '—'} hours. Payment verification does not confirm seat availability.',
                        ),
                      ],
                    ]),
                  ],
                  ExpansionTile(
                    title: const Text('How tracking works'),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    children: [
                      Text(
                        'Anonymous totals include sessions where analytics was allowed. Browser blockers can reduce counts. Sessions last up to 24 hours. Tracking began ${report!['launched_at']?.toString().split('T').first ?? 'on an unknown date'}.',
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
