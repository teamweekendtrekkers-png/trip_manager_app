import 'golden_platform.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:trip_manager_app/models/app_settings.dart';
import 'package:trip_manager_app/models/homepage_config.dart';
import 'package:trip_manager_app/providers/settings_provider.dart';
import 'package:trip_manager_app/screens/homepage_settings_screen.dart';
import 'package:trip_manager_app/services/github_service.dart';
import 'package:trip_manager_app/services/homepage_settings_service.dart';
import 'package:trip_manager_app/services/trip_date_utils.dart';

final reference = DateTime.utc(2026, 8, 13, 12);
List<Map<String, dynamic>> trips() => [
  {
    'id': 'a',
    'title': 'Alpha',
    'price': '₹999',
    'location': 'Hill',
    'duration': '2 days',
    'difficulty': 'Easy',
    'availableDates': [
      'Aug 14-16, 2026',
      'Aug 21-23, 2026',
      'Aug 28-30, 2026',
      'Sep 4-6, 2026',
    ],
  },
  {
    'id': 'b',
    'title': 'Beta',
    'price': '₹1,999',
    'availableDates': ['Aug 14-16, 2026'],
  },
  {
    'id': 'inactive',
    'title': 'Inactive',
    'isActive': false,
    'availableDates': ['Aug 14-16, 2026'],
  },
];
HomepageConfig config([void Function(Map<String, dynamic>)? edit]) {
  final data = HomepageConfig.initial().toJson();
  edit?.call(data);
  return HomepageConfig.parse(jsonEncode(data));
}

GitHubFileResult file(HomepageConfig value, [String sha = 'base']) =>
    GitHubFileResult(content: value.encode(), sha: sha, success: true);

class MemoryGitHub extends GitHubService {
  MemoryGitHub(this.snapshots)
    : super(settings: AppSettings(githubToken: 'test'));
  final List<GitHubFileResult> snapshots;
  final calls = <Map<String, String>>[];
  final imageCalls = <Map<String, String>>[];
  final expected = <Map<String, String?>>[];
  final results = <GitHubCommitResult>[];
  @override
  Future<GitHubFileResult> fetchFile(String filePath) async {
    if (filePath != HomepageSettingsService.path) {
      throw StateError('Unexpected homepage read: $filePath');
    }
    return snapshots.removeAt(0);
  }

  @override
  Future<GitHubCommitResult> commitFilesAndImagesAtomically({
    required Map<String, String> files,
    required Map<String, String> imageContents,
    required Map<String, String?> expectedBlobShas,
    required String commitMessage,
  }) {
    imageCalls.add(imageContents);
    return commitFilesAtomically(files: files, expectedBlobShas: expectedBlobShas, commitMessage: commitMessage);
  }

  @override
  Future<GitHubCommitResult> commitFilesAtomically({
    required Map<String, String> files,
    required Map<String, String?> expectedBlobShas,
    required String commitMessage,
  }) async {
    calls.add(files);
    expected.add(expectedBlobShas);
    return results.isEmpty
        ? GitHubCommitResult(
            success: true,
            commitSha: 'homepage-commit',
            fileBlobShas: {HomepageSettingsService.path: 'saved'},
          )
        : results.removeAt(0);
  }
}

void main() {
  test('publishes only referenced staged covers with homepage settings', () async {
    const cover = 'images/trips/new-cover.png';
    const unused = 'images/trips/replaced-cover.png';
    final github = MemoryGitHub([file(config()), file(config())]);
    final service = HomepageSettingsService(github);
    await service.load();
    final draft = config((data) {
      data['storyHighlights']['items'] = [
        {'name': 'Weekend', 'image': cover, 'url': 'https://www.instagram.com/stories/highlights/123/'},
      ];
    });
    final result = await service.save(draft, stagedImages: {cover: 'Y29uZmln', unused: 'dW51c2Vk'});
    expect(result.success, isTrue);
    expect(github.imageCalls.single, {cover: 'Y29uZmln'});
    expect(github.expected.single, {HomepageSettingsService.path: 'base', cover: null});
    expect(HomepageSettingsService.storyImages(HomepageConfig.parse(github.calls.single[HomepageSettingsService.path]!)), {cover});
  });
  test('Instagram highlights round trip when hidden and preserve their order', () {
    final initial = HomepageConfig.initial();
    expect(jsonDecode(initial.encode()).containsKey('storyHighlights'), false);
    final draft = initial.toJson();
    draft['storyHighlights'] = {
      'enabled': false,
      'items': [
        {'name': 'Treks', 'image': 'images/logo.jpg', 'url': 'https://www.instagram.com/stories/highlights/123/'},
        {'name': 'Beaches', 'image': 'images/logo.jpg', 'url': 'https://www.instagram.com/stories/highlights/456/'},
      ],
    };
    final saved = HomepageConfig.parse(jsonEncode(draft));
    expect(HomepageConfig.parse(saved.encode()).toJson()['storyHighlights'], draft['storyHighlights']);
    draft['storyHighlights']['items'][0]['url'] = 'https://other.example/stories/highlights/123/';
    expect(() => HomepageConfig.parse(jsonEncode(draft)), throwsFormatException);
  });

  test(
    'defaults reproduce automatic three-group behavior without mutating data',
    () {
      final original = trips(), before = jsonEncode(trips());
      final expected = TripDateUtils.buildUpcomingBatches(
        original,
        referenceDate: reference,
      );
      final actual = config().buildBatches(original, referenceDate: reference);
      expect(
        actual.map((batch) => batch.key),
        expected.map((batch) => batch.key),
      );
      expect(
        actual
            .map((batch) => batch.trips.map((trip) => trip.id).toList())
            .toList(),
        expected
            .map((batch) => batch.trips.map((trip) => trip.id).toList())
            .toList(),
      );
      expect(jsonEncode(original), before);
      final copy = config().toJson();
      (copy['hero'] as Map)['title'] = 'Changed';
      expect(
        config().toJson()['hero']['title'],
        'Explore. Travel. Experience.',
      );
    },
  );
  test(
    'trip and departure selection use exact IDs and normalized date ranges',
    () {
      final selected = config((data) {
        data['upcomingBatches']['tripSelection'] = 'selected';
        data['upcomingBatches']['tripIds'] = ['a', 'inactive', 'removed'];
        data['upcomingBatches']['departureSelection'] = 'selected';
        data['upcomingBatches']['departures'] = [
          {'tripId': 'a', 'date': 'Aug 21–23.2026'},
          {'tripId': 'b', 'date': 'Aug 14-16, 2026'},
        ];
      });
      final batches = selected.buildBatches(trips(), referenceDate: reference);
      expect(batches.single.key, '2026-08-21/2026-08-23');
      expect(batches.single.trips.single.id, 'a');
    },
  );
  test(
    'empty selection means none, not automatic; visibility and count work',
    () {
      expect(
        config(
          (data) => data['upcomingBatches']['tripSelection'] = 'selected',
        ).buildBatches(trips(), referenceDate: reference),
        isEmpty,
      );
      expect(
        config(
          (data) => data['upcomingBatches']['departureSelection'] = 'selected',
        ).buildBatches(trips(), referenceDate: reference),
        isEmpty,
      );
      expect(
        config(
          (data) => data['upcomingBatches']['enabled'] = false,
        ).buildBatches(trips(), referenceDate: reference),
        isEmpty,
      );
      expect(
        config(
          (data) => data['upcomingBatches']['maxBatches'] = 12,
        ).buildBatches(trips(), referenceDate: reference),
        hasLength(4),
      );
    },
  );
  test(
    'selections expire 24 hours after India departure time and removed dates stay absent',
    () {
      final selected = config((data) {
        data['upcomingBatches']['departureSelection'] = 'selected';
        data['upcomingBatches']['departures'] = [
          {'tripId': 'a', 'date': 'Aug 14-16, 2026'},
        ];
      });
      expect(
        selected.buildBatches(
          trips(),
          referenceDate: DateTime.utc(2026, 8, 15, 16, 29, 59),
        ),
        hasLength(1),
      );
      expect(
        selected.buildBatches(
          trips(),
          referenceDate: DateTime.utc(2026, 8, 15, 16, 30),
        ),
        isEmpty,
      );
      expect(
        selected.buildBatches([
          {'id': 'a', 'availableDates': <String>[]},
        ], referenceDate: reference),
        isEmpty,
      );
    },
  );
  test(
    'rejects unsupported schema, malformed selections and wrong field types',
    () {
      for (final edit in <void Function(Map<String, dynamic>)>[
        (data) => data['version'] = 2,
        (data) => data['unknown'] = true,
        (data) => data['hero']['custom'] = 1,
        (data) => data['hero'] = [],
        (data) => data['hero']['title'] = '',
        (data) => data['hero']['title'] = 3,
        (data) => data['upcomingBatches']['maxBatches'] = 0,
        (data) => data['upcomingBatches']['maxBatches'] = 13,
        (data) => data['upcomingBatches']['enabled'] = 'true',
        (data) => data['upcomingBatches']['tripIds'] = [1],
        (data) => data['upcomingBatches']['departureSelection'] = 'invalid',
        (data) => data['upcomingBatches']['departures'] = [
          {'tripId': 'a', 'date': 'bad'},
        ],
        (data) => data['upcomingBatches']['fields']['price'] = 1,
      ]) {
        expect(() => config(edit), throwsFormatException);
      }
    },
  );
  test('image validation rejects script URLs, traversal and CSS injection', () {
    for (final path in [
      'images/bg.jpg',
      'images/trips/homepage_123.webp',
      'https://example.com/photo.jpg?width=200',
    ]) {
      expect(HomepageConfig.safeImage(path), isTrue, reason: path);
    }
    for (final path in [
      'javascript:alert(1)',
      'data:image/svg+xml,a',
      '//example.com/x',
      'http://example.com/x',
      'images/../secret',
      'images/a.jpg")',
      'https://user:pass@example.com/x',
      'images/a\nb.jpg',
    ]) {
      expect(HomepageConfig.safeImage(path), isFalse, reason: path);
    }
  });
  test(
    'deduplicates equivalent selected ranges without changing trip dates',
    () {
      final selected = config(
        (data) => data['upcomingBatches']['departures'] = [
          {'tripId': 'a', 'date': 'Aug 14–16.2026'},
          {'tripId': 'a', 'date': 'Aug 14-16, 2026'},
        ],
      );
      expect(selected.toJson()['upcomingBatches']['departures'], [
        {'tripId': 'a', 'date': 'Aug 14-16, 2026'},
      ]);
    },
  );
  test('three-way merge preserves non-overlapping nested edits', () {
    final local = config((data) {
      data['hero']['title'] = 'Local';
      data['upcomingBatches']['fields']['price'] = false;
    });
    final remote = config((data) {
      data['hero']['backgroundImage'] = 'images/remote.jpg';
      data['upcomingBatches']['fields']['location'] = true;
    });
    final merged = HomepageSettingsService.merge(
      config(),
      local,
      remote,
    ).toJson();
    expect(merged['hero']['title'], 'Local');
    expect(merged['hero']['backgroundImage'], 'images/remote.jpg');
    expect(merged['upcomingBatches']['fields']['price'], isFalse);
    expect(merged['upcomingBatches']['fields']['location'], isTrue);
  });
  test('same-field conflicts are listed and never silently overwritten', () {
    final ours = config((data) => data['hero']['title'] = 'Ours');
    final theirs = config((data) => data['hero']['title'] = 'Theirs');
    expect(
      () => HomepageSettingsService.merge(config(), ours, theirs),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'field',
          contains('hero.title'),
        ),
      ),
    );
    expect(
      HomepageSettingsService.merge(
        config(),
        ours,
        ours,
      ).toJson()['hero']['title'],
      'Ours',
    );
  });
  test(
    'publication touches only homepage JSON and uses latest expected blob SHA',
    () async {
      final github = MemoryGitHub([
        file(config()),
        file(
          config((data) => data['hero']['description'] = 'Remote'),
          'latest',
        ),
      ]);
      final service = HomepageSettingsService(github);
      await service.load();
      final result = await service.save(
        config((data) => data['hero']['title'] = 'Local'),
      );
      expect(result.success, isTrue);
      expect(result.commitSha, 'homepage-commit');
      expect(github.calls.single.keys, [HomepageSettingsService.path]);
      expect(github.expected.single, {HomepageSettingsService.path: 'latest'});
      final saved = HomepageConfig.parse(
        github.calls.single.values.single,
      ).toJson();
      expect(saved['hero']['title'], 'Local');
      expect(saved['hero']['description'], 'Remote');
    },
  );
  test(
    'true remote conflict creates no commit and keeps loaded baseline',
    () async {
      final github = MemoryGitHub([
        file(config()),
        file(config((data) => data['hero']['title'] = 'Remote')),
      ]);
      final service = HomepageSettingsService(github);
      await service.load();
      final result = await service.save(
        config((data) => data['hero']['title'] = 'Local'),
      );
      expect(result.hasConflict, isTrue);
      expect(github.calls, isEmpty);
      expect(service.currentSha, 'base');
    },
  );
  test(
    'branch race retries with fresh source and preserves concurrent fields',
    () async {
      final github = MemoryGitHub([
        file(config()),
        file(config()),
        file(
          config((data) => data['upcomingBatches']['maxBatches'] = 6),
          'raced',
        ),
      ]);
      github.results.add(GitHubCommitResult(success: false, hasConflict: true));
      final service = HomepageSettingsService(github);
      await service.load();
      final result = await service.save(
        config((data) => data['hero']['title'] = 'Local'),
      );
      expect(result.success, isTrue);
      expect(github.calls, hasLength(2));
      expect(github.expected.last.values.single, 'raced');
      expect(
        HomepageConfig.parse(
          github.calls.last.values.single,
        ).toJson()['upcomingBatches']['maxBatches'],
        6,
      );
    },
  );
  test(
    'repeated branch races stop without overwriting, and API failure retains baseline',
    () async {
      final github = MemoryGitHub(List.generate(4, (_) => file(config())));
      github.results.addAll(
        List.generate(
          3,
          (_) => GitHubCommitResult(success: false, hasConflict: true),
        ),
      );
      final service = HomepageSettingsService(github);
      await service.load();
      expect(
        (await service.save(
          config((data) => data['hero']['title'] = 'Local'),
        )).hasConflict,
        isTrue,
      );
      expect(github.calls, hasLength(3));
      expect(service.currentSha, 'base');
    },
  );
  test(
    'only explicit 404 permits config creation; permission/API errors block',
    () async {
      final missing = GitHubFileResult(
        content: '',
        sha: '',
        success: false,
        statusCode: 404,
      );
      final github = MemoryGitHub([missing, missing]);
      final service = HomepageSettingsService(github);
      await service.load();
      expect((await service.save(config())).success, isTrue);
      expect(github.expected.single, {HomepageSettingsService.path: null});
      for (final status in [401, 403, 500, null]) {
        final denied = MemoryGitHub([
          GitHubFileResult(
            content: '',
            sha: '',
            success: false,
            statusCode: status,
            error: 'Denied',
          ),
        ]);
        await expectLater(
          HomepageSettingsService(denied).load(),
          throwsStateError,
        );
        expect(denied.calls, isEmpty);
      }
    },
  );
  test(
    'unsupported remote fields block publication; unchanged data is a no-op',
    () async {
      final github = MemoryGitHub([
        file(config()),
        GitHubFileResult(
          content: '{"version":1,"newField":true}',
          sha: 'remote',
          success: true,
        ),
      ]);
      final service = HomepageSettingsService(github);
      await service.load();
      expect(
        (await service.save(
          config((data) => data['hero']['title'] = 'Edit'),
        )).success,
        isFalse,
      );
      expect(github.calls, isEmpty);
      final same = MemoryGitHub([file(config()), file(config())]);
      final sameService = HomepageSettingsService(same);
      await sameService.load();
      expect((await sameService.save(config())).success, isTrue);
      expect(same.calls, isEmpty);
    },
  );

  Future<MemoryGitHub> openEditor(
    WidgetTester tester, {
    HomepageConfig? initial,
    HomepageConfig? remote,
    bool dark = false,
    Future<String?> Function()? uploader,
    GitHubFileResult? initialFile,
  }) async {
    if (!Platform.isAndroid) {
      tester.view.physicalSize = const Size(411, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }
    final settings = SettingsProvider(store: MemoryStore());
    await settings.init();
    await settings.saveSettings(AppSettings(githubToken: 'test'));
    final github = MemoryGitHub([
      initialFile ?? file(initial ?? config()),
      file(remote ?? initial ?? config()),
    ]);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: settings,
        child: MaterialApp(
          theme: ThemeData.light(),
          darkTheme: ThemeData.dark(),
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          home: HomepageSettingsScreen(
            service: HomepageSettingsService(github),
            trips: trips(),
            referenceDate: reference,
            imageUploader: uploader,
            imagePreviewBuilder: (_) => const SizedBox(
              height: 160,
              child: Text('Background preview fixture'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (initialFile == null) {
      expect(
        find.text('Hero / Background'),
        findsOneWidget,
        reason: tester.allWidgets
            .whereType<Text>()
            .map((widget) => widget.data)
            .join('\n'),
      );
    }
    return github;
  }

  Future<void> showKey(WidgetTester tester, String key) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final finder = find.byKey(ValueKey(key));
    final scroll = tester.state<ScrollableState>(find.descendant(of: find.byKey(const Key('homepage-editor-scroll')), matching: find.byType(Scrollable)).first).position;
    if (finder.evaluate().isEmpty) {
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      for (var i = 0; finder.evaluate().isEmpty && i < 300; i++) {
        scroll.jumpTo((scroll.pixels + 180).clamp(0, scroll.maxScrollExtent));
        await tester.pumpAndSettle();
      }
    }
    expect(finder, findsOneWidget, reason: 'Missing $key');
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    if (key.startsWith('homepage-group-')) {
      tester.state<ScrollableState>(find.descendant(of: find.byKey(const Key('homepage-editor-scroll')), matching: find.byType(Scrollable)).first).position.jumpTo(0);
      await tester.pumpAndSettle();
    }
    if (key.startsWith('homepage-group-') && find.byKey(const Key('homepage-section-picker')).evaluate().isNotEmpty) {
      final picker = find.byKey(const Key('homepage-section-picker'));
      await tester.ensureVisible(picker);
      await tester.tap(picker);
      await tester.pumpAndSettle();
      final group = key.substring('homepage-group-'.length);
      final option = find.text(group == 'All' ? 'All sections' : group);
      if (option.evaluate().isEmpty) {
        await tester.scrollUntilVisible(option, group == 'All' ? -120 : 120,
          scrollable: find.byType(Scrollable).last);
      }
      await tester.tap(option.last);
      await tester.pumpAndSettle();
      return;
    }
    await showKey(tester, key);
    final finder = find.byKey(ValueKey(key));
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> publish(WidgetTester tester) async {
    await tapKey(tester, 'homepage-publish');
    await tester.tap(find.widgetWithText(FilledButton, 'Publish'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'phone editor changes background/copy and publishes only homepage settings',
    (tester) async {
      final github = await openEditor(tester);
      await showKey(tester, 'homepage-hero-backgroundImage');
      await showKey(tester, 'homepage-hero-backgroundImage');
      await tester.enterText(
        find.byKey(const ValueKey('homepage-hero-backgroundImage')),
        'images/new.jpg',
      );
      await showKey(tester, 'homepage-hero-title');
      await showKey(tester, 'homepage-hero-title');
      await tester.enterText(
        find.byKey(const ValueKey('homepage-hero-title')),
        'New adventures',
      );
      await publish(tester);
      final saved = HomepageConfig.parse(
        github.calls.single.values.single,
      ).toJson();
      expect(saved['hero']['backgroundImage'], 'images/new.jpg');
      expect(saved['hero']['title'], 'New adventures');
      expect(github.calls.single.keys, [HomepageSettingsService.path]);
      expect(find.text('Homepage settings published.'), findsOneWidget);
    },
  );
  testWidgets('Trip order publishes homepage default and preserves custom order', (tester) async {
    final github = await openEditor(tester);
    await tapKey(tester, 'homepage-group-Trip order');
    await tapKey(tester, 'explore-default-next');
    await tester.tap(find.text('Recommended').last);
    await tester.pumpAndSettle();
    await publish(tester);
    final saved = HomepageConfig.parse(github.calls.single.values.single).toJson();
    expect(saved['exploreDefaultSort'], 'manager');
    expect(saved['tripDisplayOrder'], config().toJson()['tripDisplayOrder']);
  });
  testWidgets('Appearance publishes animation setting without unrelated hero edits', (tester) async {
    final github = await openEditor(tester);
    await showKey(tester, 'homepage-hero-title');
    await tester.enterText(find.byKey(const ValueKey('homepage-hero-title')), 'Keep as draft');
    tester.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
    await tester.pumpAndSettle();
    await tapKey(tester, 'homepage-group-Appearance');
    await showKey(tester, 'website-animations-enabled');
    await tester.tap(find.byKey(const Key('website-animations-enabled')));
    await tester.pumpAndSettle();
    await publish(tester);
    final saved = HomepageConfig.parse(github.calls.single.values.single).toJson();
    expect(saved['presentation']['animationsEnabled'], false);
    expect(saved['hero']['title'], config().toJson()['hero']['title']);
    expect(tester.takeException(), isNull);
  });
  testWidgets('publishing Hero retains unfinished Upcoming Batches edits', (
    tester,
  ) async {
    final github = await openEditor(tester);
    await showKey(tester, 'homepage-hero-title');
    await tester.enterText(
      find.byKey(const ValueKey('homepage-hero-title')),
      'New hero',
    );
    await showKey(tester, 'homepage-upcomingBatches-subtitle');
    await tester.enterText(
      find.byKey(const ValueKey('homepage-upcomingBatches-subtitle')),
      'Unfinished departures copy',
    );
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await tester.pumpAndSettle();
    await tapKey(tester, 'homepage-group-Hero');
    await publish(tester);
    final saved = HomepageConfig.parse(
      github.calls.single.values.single,
    ).toJson();
    expect(saved['hero']['title'], 'New hero');
    expect(
      saved['upcomingBatches']['subtitle'],
      config().toJson()['upcomingBatches']['subtitle'],
    );
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await tester.pumpAndSettle();
    await tapKey(tester, 'homepage-group-Upcoming Batches');
    await showKey(tester, 'homepage-upcomingBatches-subtitle');
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey('homepage-upcomingBatches-subtitle')),
          )
          .controller!
          .text,
      'Unfinished departures copy',
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'phone controls select only chosen trips and dates for compact departures',
    (tester) async {
      final github = await openEditor(tester);
      await tapKey(tester, 'homepage-trip-selection');
      await tester.tap(find.text('Only selected trips').last);
      await tester.pumpAndSettle();
      await showKey(tester, 'selection-trip-a');
      await tester.tap(find.byKey(const ValueKey('selection-trip-a')));
      await tester.pumpAndSettle();
      await tapKey(tester, 'homepage-trip-a');
      await tapKey(tester, 'homepage-date-selection');
      await tester.tap(find.text('Only selected departure dates').last);
      await tester.pumpAndSettle();
      await tapKey(tester, 'homepage-departure-a|2026-08-21/2026-08-23');
      final preview = find.byKey(const Key('homepage-selection-preview'));
      await showKey(tester, 'homepage-selection-preview');
      expect(
        find.descendant(of: preview, matching: find.text('Alpha')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: preview, matching: find.text('Beta')),
        findsNothing,
      );
      expect(
        find.descendant(of: preview, matching: find.text('₹999')),
        findsNothing,
      );
      expect(
        find.descendant(of: preview, matching: find.text('Hill')),
        findsNothing,
      );
      await publish(tester);
      expect(
        HomepageConfig.parse(
          github.calls.single.values.single,
        ).buildBatches(trips(), referenceDate: reference).single.key,
        '2026-08-21/2026-08-23',
      );
    },
  );
  testWidgets(
    'upload updates draft only; cancel publication performs no commit',
    (tester) async {
      final github = await openEditor(
        tester,
        uploader: () async => 'images/trips/homepage_123.jpg',
      );
      await tapKey(tester, 'homepage-upload');
      await showKey(tester, 'homepage-hero-backgroundImage');
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('homepage-hero-backgroundImage')),
            )
            .controller!
            .text,
        'images/trips/homepage_123.jpg',
      );
      expect(github.calls, isEmpty);
      await tapKey(tester, 'homepage-publish');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(github.calls, isEmpty);
    },
  );

  testWidgets(
    'curated review selection and Maps link publish only homepage JSON',
    (tester) async {
      final github = await openEditor(tester);
      await tapKey(tester, 'homepage-section-reviews');
      await showKey(tester, 'section-reviews-googleMapsUrl');
      await showKey(tester, 'section-reviews-googleMapsUrl');
      await tester.enterText(
        find.byKey(const ValueKey('section-reviews-googleMapsUrl')),
        'https://maps.app.goo.gl/newBusiness',
      );
      await showKey(tester, 'homepage-review-selection-summary');
      await showKey(tester, 'homepage-section-reviews');
      final details = find.byKey(
        const PageStorageKey('details-section-reviews-review-1'),
      );
      await tester.ensureVisible(details);
      await tester.pumpAndSettle();
      await tester.tap(details);
      await tester.pumpAndSettle();
      await tapKey(tester, 'section-reviews-review-1-visible');
      await publish(tester);
      expect(github.calls.single.keys, [HomepageSettingsService.path]);
      final saved = HomepageConfig.parse(
        github.calls.single.values.single,
      ).toJson()['sections'];
      expect(
        saved['reviews']['googleMapsUrl'],
        'https://maps.app.goo.gl/newBusiness',
      );
      expect(saved['reviews']['items'][0]['visible'], false);
      expect(find.text('Homepage settings published.'), findsOneWidget);
    },
  );

  testWidgets(
    'unsafe review link blocks confirmation and retains draft without writes',
    (tester) async {
      final github = await openEditor(tester);
      await tapKey(tester, 'homepage-section-reviews');
      await showKey(tester, 'section-reviews-googleMapsUrl');
      await showKey(tester, 'section-reviews-googleMapsUrl');
      await tester.enterText(
        find.byKey(const ValueKey('section-reviews-googleMapsUrl')),
        'https://evil.test/maps',
      );
      await tapKey(tester, 'homepage-publish');
      expect(find.text('Publish homepage?'), findsNothing);
      expect(github.calls, isEmpty);
      await showKey(tester, 'homepage-error');
      expect(find.textContaining('valid HTTPS Google Maps'), findsOneWidget);
    },
  );

  testWidgets(
    'confirmed reload resets review field state even when remote JSON is unchanged',
    (tester) async {
      final github = await openEditor(tester);
      await tapKey(tester, 'homepage-section-reviews');
      await showKey(tester, 'section-reviews-rating');
      await showKey(tester, 'section-reviews-rating');
      await tester.enterText(
        find.byKey(const ValueKey('section-reviews-rating')),
        '4.9',
      );
      await tester.tap(find.byTooltip('Reload homepage'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Reload'));
      await tester.pumpAndSettle();
      await tapKey(tester, 'homepage-section-reviews');
      await showKey(tester, 'section-reviews-rating');
      final field = find.descendant(
        of: find.byKey(const ValueKey('section-reviews-rating')),
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(field).controller.text, '4.8');
      expect(github.calls, isEmpty);
    },
  );
  testWidgets('conflicting edits retain draft with no commit', (tester) async {
    final github = await openEditor(
      tester,
      remote: config((data) => data['hero']['title'] = 'Remote'),
    );
    await showKey(tester, 'homepage-hero-title');
    await tester.enterText(
      find.byKey(const ValueKey('homepage-hero-title')),
      'Local',
    );
    await publish(tester);
    await showKey(tester, 'homepage-error');
    expect(find.textContaining('Homepage conflicts:'), findsOneWidget);
    expect(github.calls, isEmpty);
    await showKey(tester, 'homepage-hero-title');
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('homepage-hero-title')))
          .controller!
          .text,
      'Local',
    );
  });
  testWidgets('invalid image URL is blocked before any publish confirmation', (
    tester,
  ) async {
    final github = await openEditor(tester);
    await showKey(tester, 'homepage-hero-backgroundImage');
    await tester.enterText(
      find.byKey(const ValueKey('homepage-hero-backgroundImage')),
      'javascript:alert(1)',
    );
    await tapKey(tester, 'homepage-publish');
    await showKey(tester, 'homepage-error');
    expect(find.textContaining('valid HTTPS image URL'), findsOneWidget);
    expect(github.calls, isEmpty);
    expect(github.snapshots, hasLength(1));
  });
  testWidgets(
    'changed repository settings disable publication without losing draft',
    (tester) async {
      final github = await openEditor(tester);
      final element = tester.element(find.byType(HomepageSettingsScreen));
      final provider = element.read<SettingsProvider>();
      await provider.saveSettings(
        provider.settings.copyWith(branch: 'different'),
      );
      await tester.pumpAndSettle();
      final button = tester.widget<FilledButton>(find.byKey(const Key('homepage-publish')));
      expect(button.onPressed, isNull);
      expect(github.calls, isEmpty);
    },
  );
  testWidgets('reload requires confirmation before discarding homepage draft', (
    tester,
  ) async {
    final github = await openEditor(
      tester,
      remote: config((data) => data['hero']['title'] = 'Remote'),
    );
    await showKey(tester, 'homepage-hero-title');
    await tester.enterText(
      find.byKey(const ValueKey('homepage-hero-title')),
      'Local',
    );
    // Flush the input edit's UI updates before opening a dialog.
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Reload homepage'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(github.snapshots, hasLength(1));
    await tester.tap(find.byTooltip('Reload homepage'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Reload'));
    await tester.pumpAndSettle();
    expect(
      github.snapshots,
      isEmpty,
      reason: 'Confirmed reload fetched the remote fixture',
    );
    await showKey(tester, 'homepage-hero-title');
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('homepage-hero-title')))
          .controller!
          .text,
      'Remote',
    );
    expect(github.calls, isEmpty);
  });
  testWidgets('load failure shows retry and never permits publication', (
    tester,
  ) async {
    final github = await openEditor(
      tester,
      initialFile: GitHubFileResult(
        content: '',
        sha: '',
        success: false,
        statusCode: 403,
        error: 'Permission denied',
      ),
    );
    expect(find.text('Retry'), findsOneWidget);
    expect(find.byKey(const Key('homepage-publish')), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Hero / Background'), findsOneWidget);
    expect(github.calls, isEmpty);
  });
  testWidgets(
    'dark editor previews empty manual selections and hidden section',
    (tester) async {
      await openEditor(tester, dark: true);
      await tapKey(tester, 'homepage-trip-selection');
      await tester.tap(find.text('Only selected trips').last);
      await tester.pumpAndSettle();
      final preview = find.byKey(const Key('homepage-preview'));
      await showKey(tester, 'homepage-preview');
      expect(
        find.descendant(
          of: preview,
          matching: find.text('New dates coming soon'),
        ),
        findsOneWidget,
      );
      await tapKey(tester, 'homepage-enabled');
      await showKey(tester, 'homepage-preview');
      expect(
        find.descendant(
          of: preview,
          matching: find.text('Upcoming Batches is hidden.'),
        ),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'new homepage sections edit, publish and reload through the full screen without changing existing content',
    (tester) async {
      final initial = config((data) {
        data['hero']['backgroundImage'] = 'images/custom-hero.jpg';
        data['sections']['whyUs']['title'] = 'Preserve archived reasons';
      });
      final github = await openEditor(tester, initial: initial);
      for (final name in ['howItWorks', 'whyChooseUs']) {
        await tapKey(tester, 'homepage-section-$name');
        await showKey(tester, 'section-$name-title');
        await tester.enterText(
          find.byKey(ValueKey('section-$name-title')),
          'Custom $name',
        );
        await tester.pumpAndSettle();
      }
      await publish(tester);
      final saved = HomepageConfig.parse(github.calls.single.values.single);
      for (final name in ['howItWorks', 'whyChooseUs']) {
        expect(saved.toJson()['sections'][name]['title'], 'Custom $name');
      }
      for (final name in ['hero', 'upcomingBatches']) {
        expect(saved.toJson()[name], initial.toJson()[name]);
      }
      for (final name in ['stats', 'whyUs', 'reviews', 'cta']) {
        expect(
          saved.toJson()['sections'][name],
          initial.toJson()['sections'][name],
        );
      }
      github.snapshots.add(file(saved, 'saved'));
      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pumpAndSettle();
      expect(github.snapshots, isEmpty);
      for (final name in ['howItWorks', 'whyChooseUs']) {
        await tapKey(tester, 'homepage-section-$name');
        await showKey(tester, 'section-$name-title');
        expect(
          tester
              .widget<TextFormField>(
                find.byKey(ValueKey('section-$name-title')),
              )
              .initialValue,
          'Custom $name',
        );
      }
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'footer edits publish and reload through the homepage screen without altering payment settings',
    (tester) async {
      final initial = config();
      final github = await openEditor(tester, initial: initial);
      await tapKey(tester, 'website-footer-editor');
      await tapKey(tester, 'footer-showUpi');
      await showKey(tester, 'footer-brandName');
      await showKey(tester, 'footer-brandName');
      await tester.enterText(
        find.byKey(const ValueKey('footer-brandName')),
        'Weekend Crew',
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'footer-add-link');
      final provider = Provider.of<SettingsProvider>(
        tester.element(find.byType(HomepageSettingsScreen)),
        listen: false,
      );
      final settingsBefore = jsonEncode(provider.settings.toJson());
      await publish(tester);
      expect(github.calls.single.keys, [HomepageSettingsService.path]);
      final saved = HomepageConfig.parse(github.calls.single.values.single);
      expect(saved.toJson()['footer']['showUpi'], false);
      expect(saved.toJson()['footer']['brandName'], 'Weekend Crew');
      expect(saved.toJson()['footer']['informationLinks'], hasLength(1));
      for (final name in ['hero', 'sections', 'upcomingBatches']) {
        expect(saved.toJson()[name], initial.toJson()[name]);
      }
      expect(jsonEncode(provider.settings.toJson()), settingsBefore);
      github.snapshots.add(file(saved, 'saved'));
      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pumpAndSettle();
      await tapKey(tester, 'website-footer-editor');
      await showKey(tester, 'footer-showUpi');
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const ValueKey('footer-showUpi')),
            )
            .value,
        false,
      );
      await showKey(tester, 'footer-brandName');
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const ValueKey('footer-brandName')),
            )
            .initialValue,
        'Weekend Crew',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('gallery timing publishes separately and keeps unfinished hero edits', (tester) async {
    final github = await openEditor(tester);
    await showKey(tester, 'homepage-hero-title');
    await tester.enterText(find.byKey(const ValueKey('homepage-hero-title')), 'Unfinished headline');
    await tester.tap(find.byTooltip('Find a website field'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Search fields'), 'slideshow');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trip photo slideshow and timing'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'gallery-auto-slide');
    await tapKey(tester, 'gallery-interval-3');
    await tester.tap(find.text('7 seconds').last);
    await tester.pumpAndSettle();
    await publish(tester);
    final saved = HomepageConfig.parse(github.calls.single.values.single).toJson();
    expect(saved['tripGallery'], {'autoSlide': false, 'intervalSeconds': 7});
    expect(saved['hero']['title'], config().toJson()['hero']['title']);
    expect(saved['upcomingBatches'], config().toJson()['upcomingBatches']);
    expect(github.calls.single.keys, [HomepageSettingsService.path]);
    await tapKey(tester, 'homepage-group-All');
    await showKey(tester, 'homepage-hero-title');
    expect(tester.widget<TextField>(find.byKey(const ValueKey('homepage-hero-title'))).controller!.text, 'Unfinished headline');
    expect(tester.takeException(), isNull);
  });
  testWidgets('publishes date colours without publishing draft card colours', (tester) async {
    final github = await openEditor(tester);
    await tapKey(tester, 'homepage-group-Appearance');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Card colours'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'part-colour-cardPrice-default');
    await tester.tap(find.text('Purple').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Date colours'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'part-colour-dateFirst-default');
    await tester.tap(find.text('Blue').last);
    await tester.pumpAndSettle();
    await publish(tester);
    final saved = HomepageConfig.parse(github.calls.single.values.single).toJson();
    final colours = saved['presentation']['partColours'];
    expect(colours['dateFirst'], 'blue');
    expect(colours['cardPrice'], 'default');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Card colours'));
    await tester.pumpAndSettle();
    await showKey(tester, 'part-colour-cardPrice-purple');
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone section picker opens Story highlights in one step', (tester) async {
    await openEditor(tester);
    await tapKey(tester, 'homepage-group-Story highlights');
    expect(find.text('Show story highlights'), findsOneWidget);
    expect(find.text('Add story'), findsOneWidget);
  });

  testWidgets('publishes a separate recommended order for one trip list', (tester) async {
    final github = await openEditor(tester);
    await tapKey(tester, 'homepage-group-Destinations');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Trip order'));
    await tester.pumpAndSettle();
    final weekend = find.text('This Week');
    await tester.drag(find.byKey(const Key('homepage-editor-scroll')), const Offset(0, -230));
    await tester.pumpAndSettle();
    await tester.ensureVisible(weekend);
    await tester.pumpAndSettle();
    await tester.tap(weekend);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Move Beta up'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply order'));
    await tester.pumpAndSettle();
    await publish(tester);
    final saved = HomepageConfig.parse(github.calls.single.values.single).toJson();
    expect(saved['tripDisplayOrder'], {
      'explore': [],
      'weekend': ['b', 'a', 'inactive'],
      'all': [],
    });
  });

  testWidgets('festival section publishes only campaign edits', (tester) async {
    final github = await openEditor(tester);
    await tapKey(tester, 'homepage-group-Festival campaign');
    await tester.ensureVisible(find.byKey(const ValueKey('festival-title')));
    await tester.enterText(find.byKey(const ValueKey('festival-title')), 'Celebrate together');
    await publish(tester);
    final saved=HomepageConfig.parse(github.calls.single.values.single).toJson();
    expect(saved['festival']['title'],'Celebrate together');
    expect(saved['festival']['enabled'],false);
    expect(saved['hero'],config().toJson()['hero']);
  });
  if (!Platform.isAndroid) {
    for (final dark in [false, true]) {
      testWidgets('homepage editor golden ${dark ? 'dark' : 'light'}', (
        tester,
      ) async {
        await openEditor(tester, dark: dark);
        await expectLater(
          find.byType(Scaffold),
          platformGolden(
            'goldens/homepage_editor_${dark ? 'dark' : 'light'}.png',
          ),
        );
      });
    }
  }
}

class MemoryStore implements SettingsStore {
  String? value;
  @override
  Future<void> init() async {}
  @override
  Future<String?> read(String key) async => value;
  @override
  Future<void> write(String key, String value) async {
    this.value = value;
  }

  @override
  Future<void> clear() async {
    value = null;
  }
}
