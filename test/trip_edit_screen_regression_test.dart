import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:trip_manager_app/models/app_settings.dart';
import 'package:trip_manager_app/providers/settings_provider.dart';
import 'package:trip_manager_app/providers/trips_provider.dart';
import 'package:trip_manager_app/screens/trip_edit_screen.dart';
import 'package:trip_manager_app/services/trip_date_utils.dart';

void main() {
  Map<String, dynamic> tripWithDates(List<String> dates) => <String, dynamic>{
    'id': 'misty-hills',
    'title': 'Misty Hills Trek',
    'name': 'Misty Hills Trek',
    'location': 'Western Ghats',
    'destination': 'Western Ghats',
    'about': 'A quiet weekend trek.',
    'description': 'A quiet weekend trek.',
    'date': dates.isEmpty ? '' : dates.first,
    'price': '₹999',
    'image': '',
    'featured': false,
    'isActive': true,
    'availableDates': dates,
    'highlights': <String>['Sunrise views'],
    'itinerary': <Map<String, dynamic>>[],
    'inclusions': <String>[],
    'exclusions': <String>[],
    'thingsToCarry': <String>[],
    'galleryImages': <String>[],
    'boardingLocations': <Map<String, dynamic>>[],
  };

  Widget buildSubject(TripsProvider provider, Map<String, dynamic> trip) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<TripsProvider>.value(value: provider),
        ChangeNotifierProvider<SettingsProvider>(
          create: (_) => SettingsProvider(store: _MemorySettingsStore()),
        ),
      ],
      child: MaterialApp(home: TripEditScreen(trip: trip, index: 0)),
    );
  }

  Finder appBarSaveButton() => find.descendant(
    of: find.byType(AppBar),
    matching: find.byIcon(Icons.save),
  );

  testWidgets('reorders each trip list and saves the chosen draft order', (
    tester,
  ) async {
    final trip = tripWithDates(['Jan 1-2, 2099'])
      ..['inclusions'] = ['Meals', 'Travel', 'Meals']
      ..['exclusions'] = ['Tickets', 'Insurance']
      ..['thingsToCarry'] = ['Torch', 'Water'];
    final provider = TripsProvider(AppSettings())..addTrip(trip);
    await tester.pumpWidget(buildSubject(provider, trip));
    for (final section in ['Inclusions', 'Exclusions', 'Things to Carry']) {
      final reorder = find.byTooltip('Reorder $section');
      await tester.scrollUntilVisible(
        reorder,
        250,
        maxScrolls: 40,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(reorder);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Move item 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move down'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply order'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('editor-save-draft')));
    await tester.pumpAndSettle();
    final saved = provider.trips.single;
    expect(saved['inclusions'], ['Travel', 'Meals', 'Meals']);
    expect(saved['exclusions'], ['Insurance', 'Tickets']);
    expect(saved['thingsToCarry'], ['Water', 'Torch']);
  });

  testWidgets('reorder pickup points preserves same-name stops in the draft', (tester) async {
    final stops = [
      for (final time in ['8 PM', '9 PM'])
        {'name': 'Majestic', 'time': time, 'landmark': 'Gate $time', 'map': 'map-$time'},
    ];
    final trip = tripWithDates(['Jan 1-2, 2099'])..['boardingLocations'] = stops;
    final provider = TripsProvider(AppSettings())..addTrip(trip);
    await tester.pumpWidget(buildSubject(provider, trip));
    final button = find.text('Reorder pickup points');
    await tester.scrollUntilVisible(button, 250, maxScrolls: 50,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Move item 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move down'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply order'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('editor-save-draft')));
    await tester.pumpAndSettle();
    expect(provider.trips.single['boardingLocations'], stops.reversed.toList());
  });

  testWidgets('reuse pickup points saves only the target trip draft', (tester) async {
    tester.view.physicalSize = const Size(1080, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final destination = tripWithDates(['Jan 1-2, 2099']);
    final pickup = <String, dynamic>{'name': 'Hebbal', 'landmark': 'Esteem Mall', 'time': '9:15 PM', 'mapLink': 'https://maps.app.goo.gl/example'};
    final source = {...tripWithDates(['Jan 3-4, 2099']), 'id': 'north-trip', 'title': 'North trip', 'boardingLocations': [pickup]};
    final provider = TripsProvider(AppSettings())..addTrip(destination)..addTrip(source);
    provider.markChangesSaved();
    final unchangedSource = jsonEncode(provider.trips.last);
    await tester.pumpWidget(buildSubject(provider, destination));
    await tester.tap(find.byKey(const Key('editor-section-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pickup points').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('reuse-pickup-points')), 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const Key('reuse-pickup-points')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pickup-library-search')), 'North trip');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.ancestor(of: find.text('Hebbal'), matching: find.byType(CheckboxListTile)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hebbal'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pickup-library-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('editor-save-draft')));
    await tester.pumpAndSettle();
    final copied = provider.trips.first['boardingLocations'] as List;
    expect(copied, hasLength(5));
    expect(copied.last, pickup);
    expect(provider.trips.last['boardingLocations'], [pickup]);
    expect(provider.changes.keys, contains(destination['id']));
    expect(jsonEncode(provider.trips.last), unchangedSource);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'discount saves the selling fare and reopens both editor amounts',
    (tester) async {
      final trip = tripWithDates(['Jan 1-2, 2099']);
      final provider = TripsProvider(AppSettings())..addTrip(trip);
      await tester.pumpWidget(buildSubject(provider, trip));
      await tester.tap(find.byKey(const Key('editor-section-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dates & price').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('trip-price')), '6599');
      await tester.enterText(
        find.byKey(const Key('trip-discount-price')),
        '5999',
      );
      await tester.tap(find.byKey(const Key('editor-save-draft')));
      await tester.pumpAndSettle();
      expect(provider.trips.single['price'], '₹5,999');
      expect(provider.trips.single['originalPrice'], 6599);
      expect(provider.trips.single['priceNumeric'], 5999);
      final saved = Map<String, dynamic>.from(provider.trips.single);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(buildSubject(provider, saved));
      await tester.tap(find.byKey(const Key('editor-section-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dates & price').last);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('trip-price')))
            .controller!
            .text,
        '₹6,599',
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('trip-discount-price')))
            .controller!
            .text,
        '5999',
      );
    },
  );

  testWidgets(
    'switching sections retains draft fields and saving validates the complete trip',
    (tester) async {
      final source = tripWithDates(['Jan 1-2, 2099']);
      final provider = TripsProvider(AppSettings())..addTrip(source);
      provider.markChangesSaved();
      await tester.pumpWidget(buildSubject(provider, source));
      await tester.enterText(
        find.byKey(const ValueKey('trip-name')),
        'Updated weekend',
      );
      await tester.tap(find.byKey(const Key('editor-section-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dates & price').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('trip-name')), findsNothing);
      expect(find.byKey(const Key('trip-price')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('trip-price')), '4999');
      await tester.tap(find.byKey(const Key('editor-save-draft')));
      await tester.pumpAndSettle();
      expect(provider.trips.single['title'], 'Updated weekend');
      expect(provider.trips.single['price'], '₹4999');
      expect(provider.trips.single['highlights'], source['highlights']);
      expect(provider.hasUnsavedChanges, true);
    },
  );

  testWidgets('keeps an invalid legacy date visible and blocks saving', (
    tester,
  ) async {
    final trip = tripWithDates(<String>['weekend after monsoon']);
    final provider = TripsProvider(AppSettings())..addTrip(trip);
    provider.markChangesSaved();

    await tester.pumpWidget(buildSubject(provider, trip));

    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('date-range-0')),
        matching: find.text('weekend after monsoon'),
      ),
      findsOneWidget,
    );
    expect(find.text('Invalid — edit or remove before saving'), findsOneWidget);

    await tester.tap(appBarSaveButton());
    await tester.pump();

    expect(
      find.text('Fix or remove 1 invalid date range(s) before saving.'),
      findsOneWidget,
    );
    expect(find.text('Edit Trip'), findsOneWidget);
    expect(provider.hasUnsavedChanges, isFalse);
    expect(provider.trips.single['availableDates'], <String>[
      'weekend after monsoon',
    ]);
  });

  testWidgets('shows semantic duplicate ranges and blocks saving', (
    tester,
  ) async {
    final trip = tripWithDates(<String>[
      'Aug 14-16, 2026',
      'Aug 14 – 16, 2026',
    ]);
    final provider = TripsProvider(AppSettings())..addTrip(trip);
    provider.markChangesSaved();

    await tester.pumpWidget(buildSubject(provider, trip));
    expect(
      find.text('Duplicate — edit or remove before saving'),
      findsNWidgets(2),
    );

    await tester.tap(appBarSaveButton());
    await tester.pump();
    expect(
      find.text('Remove 1 duplicate date range(s) before saving.'),
      findsOneWidget,
    );
    expect(provider.hasUnsavedChanges, isFalse);
  });

  testWidgets(
    'shows the website empty-date preview without a validation error',
    (tester) async {
      final trip = tripWithDates(const <String>[]);
      final provider = TripsProvider(AppSettings())..addTrip(trip);
      provider.markChangesSaved();

      await tester.pumpWidget(buildSubject(provider, trip));

      expect(find.byKey(const Key('dates-empty-state')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('dates-empty-state')),
          matching: find.textContaining('New dates coming soon'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Invalid —'), findsNothing);
    },
  );

  testWidgets('calendar adds, edits, and removes a canonical range', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final trip = tripWithDates(const <String>[]);
    final provider = TripsProvider(AppSettings())..addTrip(trip);
    provider.markChangesSaved();

    await tester.pumpWidget(buildSubject(provider, trip));
    await tester.scrollUntilVisible(
      find.byKey(const Key('add-date-range')),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('add-date-range')));
    await tester.pumpAndSettle();

    expect(find.text('Add trip dates'), findsOneWidget);
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, 14);
    final end = DateTime(now.year, now.month, 16);
    final editedEnd = DateTime(now.year, now.month, 17);
    final labels = MaterialLocalizations.of(
      tester.element(find.byType(DateRangePickerDialog)),
    );
    Finder day(DateTime date) => find
        .bySemanticsLabel(RegExp(RegExp.escape(labels.formatFullDate(date))))
        .first;
    String rangeLabel(DateTime end) =>
        TripDateUtils.formatCanonical(TripDateUtils.fromDates(start, end));
    await tester.tap(day(start));
    await tester.pump();
    await tester.tap(day(end));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text(rangeLabel(end)), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('edit-date-0')));
    await tester.pumpAndSettle();
    expect(find.text('Edit trip dates'), findsOneWidget);
    await tester.tap(day(start));
    await tester.pump();
    await tester.tap(day(editedEnd));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text(rangeLabel(editedEnd)), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('remove-date-0')));
    await tester.pump();
    expect(find.byKey(const Key('dates-empty-state')), findsOneWidget);
  });

  testWidgets('calendar can edit valid ranges outside the default window', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final trip = tripWithDates(<String>[
      'Dec 31-Jan 1, 2019-2020',
      'Jan 1-2, 2099',
    ]);
    final provider = TripsProvider(AppSettings())..addTrip(trip);
    provider.markChangesSaved();

    await tester.pumpWidget(buildSubject(provider, trip));
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey<String>('edit-date-0')),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const ValueKey<String>('edit-date-0')));
    await tester.pumpAndSettle();
    expect(find.text('Edit trip dates'), findsOneWidget);
    expect(find.text('December 2019'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('edit-date-1')));
    await tester.pumpAndSettle();
    expect(find.text('Edit trip dates'), findsOneWidget);
    expect(find.text('January 2099'), findsOneWidget);
  });

  testWidgets('visibility switches update immediately and persist on save', (
    tester,
  ) async {
    final trip = tripWithDates(<String>['Aug 14-16, 2026']);
    final provider = TripsProvider(AppSettings())..addTrip(trip);
    provider.markChangesSaved();

    await tester.pumpWidget(buildSubject(provider, trip));
    await tester.scrollUntilVisible(
      find.text('Active Trip'),
      400,
      scrollable: find.byType(Scrollable).first,
    );

    await tester.tap(find.text('Active Trip'));
    await tester.pump();
    expect(
      find.text('Trip is greyed out and hidden from bookings'),
      findsOneWidget,
    );

    await tester.tap(appBarSaveButton());
    await tester.pumpAndSettle();

    expect(provider.trips.single['isActive'], isFalse);
    expect(provider.hasUnsavedChanges, isTrue);
  });

  testWidgets('opens every difficulty label used by the live website', (
    tester,
  ) async {
    for (final difficulty in const <String>[
      'Challenging',
      'Easy-Moderate',
      'Moderate-Hard',
      'Website Future Label',
    ]) {
      final trip = tripWithDates(const <String>[])..['difficulty'] = difficulty;
      final provider = TripsProvider(AppSettings())..addTrip(trip);

      await tester.pumpWidget(buildSubject(provider, trip));
      await tester.pump();

      expect(tester.takeException(), isNull, reason: difficulty);
      expect(
        find.descendant(
          of: find.byType(DropdownButtonFormField<String>),
          matching: find.text(difficulty),
        ),
        findsOneWidget,
        reason: difficulty,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}

final class _MemorySettingsStore implements SettingsStore {
  @override
  Future<void> clear() async {}

  @override
  Future<void> init() async {}

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}
