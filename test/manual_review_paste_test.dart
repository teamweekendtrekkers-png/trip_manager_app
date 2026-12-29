import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/models/homepage_config.dart';
import 'package:trip_manager_app/widgets/homepage_sections_editor.dart';

void main() {
  testWidgets('manual review paste survives save and reopen', (t) async {
    t.view.physicalSize = const Size(900, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final d = HomepageConfig.initial().toJson();
    final s = d['sections'];
    final item = s['reviews']['items'][0];
    item['name'] = '';
    var changes = 0;
    var clip = 'QA sample review';
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async =>
          call.method == 'Clipboard.getData' ? {'text': clip} : null,
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomepageSectionsEditor(
              sections: s,
              onlySections: {'reviews'},
              onChanged: () {
                changes++;
              },
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final key = "section-reviews-${item['id']}";
    await t.enterText(find.byKey(ValueKey('$key-name')), 'QA Sample');
    final beforePaste = changes;
    final menu = find.descendant(
      of: find.byKey(ValueKey('$key-text')),
      matching: find.byTooltip('Paste, copy or open'),
    );
    await t.ensureVisible(menu);
    await t.tap(menu);
    await t.pumpAndSettle();
    await t.tap(find.text('Paste').last);
    await t.pumpAndSettle();
    expect(changes, greaterThan(beforePaste));
    expect(item['text'], 'QA sample review');
    clip = 'Read the review https://maps.app.goo.gl/AbCdEf12345';
    final maps = find.descendant(
      of: find.byKey(ValueKey('$key-googleMapsUrl')),
      matching: find.byTooltip('Paste, copy or open'),
    );
    await t.ensureVisible(maps);
    await t.tap(maps);
    await t.pumpAndSettle();
    await t.tap(find.text('Paste Maps link').last);
    await t.pumpAndSettle();
    expect(
      HomepageConfig.parse(
        jsonEncode(d),
      ).toJson()['sections']['reviews']['items'][0]['googleMapsUrl'],
      'https://maps.app.goo.gl/AbCdEf12345',
    );
    expect(
      HomepageConfig.parse(
        jsonEncode(d),
      ).toJson()['sections']['reviews']['items'][0]['text'],
      'QA sample review',
    );
  });
}
