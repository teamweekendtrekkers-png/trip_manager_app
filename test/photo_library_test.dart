import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/models/app_settings.dart';
import 'package:trip_manager_app/services/github_service.dart';
import 'package:trip_manager_app/providers/trips_provider.dart';
import 'package:trip_manager_app/widgets/photo_library.dart';

void main() {
  for (final width in [320.0, 1440.0]) {
    testWidgets('library filters and selection at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 880));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final settings = AppSettings();
      final p = TripsProvider(settings);
      final service = GitHubService(settings: settings);
      const files = [
        'images/trips/a.jpg',
        'images/trips/b.jpg',
        'images/trips/c.jpg',
      ];
      service.photoHashes.addAll({
        files[0]: 'same',
        files[1]: 'same',
        files[2]: 'other',
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                PhotoLibrary(
                  files: files,
                  home: const {'hero': 'images/trips/a.jpg'},
                  provider: p,
                  service: service,
                  picker: false,
                  complete: true,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('3 photos'), findsOneWidget);
      await tester.tap(find.text('Unused'));
      await tester.pumpAndSettle();
      expect(find.text('2 photos'), findsOneWidget);
      await tester.tap(find.text('Duplicates'));
      await tester.pumpAndSettle();
      expect(find.text('2 photos'), findsOneWidget);
      expect(find.text('a.jpg'), findsOneWidget);
      await tester.ensureVisible(find.byType(Checkbox).first);
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      expect(find.text('Hide locally'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
