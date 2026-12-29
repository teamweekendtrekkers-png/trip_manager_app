import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/models/homepage_config.dart';
import 'package:trip_manager_app/widgets/festival_campaign_editor.dart';

void main() {
  test('next campaign starts at campaign end without replacing it', () {
    final data = HomepageConfig.initial().toJson();
    final current = data['festival'] as Map;
    current['nextBanner'] = {
      ...VarkalaCampaignPreset.campaign,
      'id': 'auto-trip-coast',
    };
    final saved = HomepageConfig.parse(jsonEncode(data)).toJson()['festival'];
    expect(saved['id'], current['id']);
    expect(saved['nextBanner']['startsAt'], current['endsAt']);
  });
  test('automatic banner skips sold out dates and stays off', () {
    final trip = <String, dynamic>{
      'id': 'coast',
      'title': 'Coast',
      'image': 'images/coast.jpg',
      'departureTime': '20:00',
      'availableDates': ['Jan 1-3, 2027', 'Jan 8-10, 2027'],
      'soldOutDepartures': ['2027-01-01/2027-01-03'],
    };
    final draft = tripBanner(trip, DateTime.utc(2026, 12, 20))!;
    expect(draft['enabled'], false);
    expect(draft['countdownAt'], '2027-01-08T14:30:00.000Z');
    final data = HomepageConfig.initial().toJson()..['festival'] = draft;
    expect(HomepageConfig.parse(jsonEncode(data)).toJson()['festival'], draft);
    expect(tripBanner(trip, DateTime.utc(2027, 1, 9)), isNull);
  });
  test(
    'preview follows trip renames while custom festival headlines stay intact',
    () {
      final campaign = {
        ...VarkalaCampaignPreset.campaign,
        'buttonUrl': 'trips/original/',
      };
      final trip = <String, dynamic>{'id': 'original', 'title': 'Old title'};
      expect(festivalHeadline(campaign, [trip]), 'Old title');
      trip['title'] = 'Kerala in January';
      expect(festivalHeadline(campaign, [trip]), 'Kerala in January');
      campaign['id'] = 'other';
      expect(festivalHeadline(campaign, [trip]), 'Kerala in January');
      campaign['title'] = 'New Year';
      expect(festivalHeadline(campaign, [trip]), 'New Year');
    },
  );
  testWidgets('Varkala requires confirmation and loads as a disabled draft', (
    tester,
  ) async {
    final data = HomepageConfig.initial().toJson();
    final original = data['festival'];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VarkalaCampaignPreset(
            onLoad: (next) => data['festival'] = next,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Load Varkala'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(data['festival'], same(original));
    await tester.tap(find.text('Load Varkala'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Load draft'));
    await tester.pumpAndSettle();
    final draft = HomepageConfig.parse(jsonEncode(data)).toJson()['festival'];
    expect(draft, VarkalaCampaignPreset.campaign);
    expect(draft['enabled'], false);
    expect(draft['id'], 'varkala-january-2027');
    expect(draft['buttonUrl'], 'trips/varkala-kochi-christmas/');
    expect(draft['countdownAt'], '2027-01-13T20:50:00+05:30');
    expect(draft['endsAt'], draft['countdownAt']);
  });
  test('campaign round trips without enabling itself', () {
    final data = HomepageConfig.initial().toJson();
    expect(data['festival']['enabled'], false);
    expect(
      HomepageConfig.parse(jsonEncode(data)).toJson()['festival'],
      data['festival'],
    );
  });
  test('campaign rejects invalid dates and library traversal', () {
    for (final change in [
      {'image': 'images/../secret'},
      {'endsAt': 'bad'},
      {'delaySeconds': 61},
      {'buttonUrl': 'https://elsewhere.test'},
    ]) {
      final data = HomepageConfig.initial().toJson();
      (data['festival'] as Map).addAll(change);
      expect(
        () => HomepageConfig.parse(jsonEncode(data)),
        throwsFormatException,
      );
    }
  });
  testWidgets(
    'campaign controls toggle locally and choose existing library picture on phone',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var value = Map<String, dynamic>.from(
        HomepageConfig.initial().toJson()['festival'] as Map,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, update) => FestivalCampaignEditor(
                  value: value,
                  onChanged: (next) => update(() => value = next),
                  choosePhoto: () async => 'images/trips/library-photo.jpg',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(Switch).first);
      await tester.pump();
      expect(value['enabled'], true);
      await tester.ensureVisible(find.text('Choose existing library picture'));
      await tester.tap(find.text('Choose existing library picture'));
      await tester.pump();
      expect(value['image'], 'images/trips/library-photo.jpg');
      expect(tester.takeException(), isNull);
    },
  );
}
