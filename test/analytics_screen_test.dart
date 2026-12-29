import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/screens/analytics_screen.dart';
import 'package:trip_manager_app/services/booking_review_service.dart';
import 'booking_review_service_test.dart' show BookingConfig;

class FakeAnalytics extends BookingReviewService {
  FakeAnalytics() : super(BookingConfig());
  bool fail = false;
  bool detailed = false;
  String selectedTrip = '', selectedDevice = '', selectedStart = '', selectedEnd = '';
  @override bool get signedIn => true;
  @override Future<Map<String, dynamic>> analytics({required String start, required String end, String trip = '', String device = ''}) async {
    selectedTrip = trip; selectedDevice = device; selectedStart = start; selectedEnd = end;
    if (fail) throw StateError('Analytics unavailable');
    return {
      'sessions': 100, 'launched_at': '2026-10-21T00:00:00Z', 'direct_checkout': 8,
      'trip_options': ['kannur-theyyam', 'coorg'],
      'funnel': [
        {'label':'Viewed a trip','count':80}, {'label':'Selected a date','count':60},
        {'label':'Opened checkout','count':40}, {'label':'Reached UPI payment','count':30},
        {'label':'Submitted payment details','count':12},
      ],
      'trips':detailed ? [
        {'trip_id':'coorg','views':40,'dates':20,'checkouts':17,'payment':10,'submissions':4},
        {'trip_id':'kannur-theyyam','views':10,'dates':1,'checkouts':0,'payment':0,'submissions':0},
      ] : [{'trip_id':'kannur-theyyam','views':50,'checkouts':30,'submissions':10}],
      'departure_opportunities': [
        {'trip_id': 'kannur-theyyam', 'day': '2026-12-25', 'device': 'mobile',
         'selected': 10, 'checkout': 4, 'dropped': 6},
      ],
      'sources':[{'source':'instagram','sessions':60,'submissions':8}],
      'devices':[{'device':'mobile','sessions':75,'submissions':10}],
      'hourly': [{'weekday': 3, 'hour': 14, 'sessions': 20, 'submissions': 3}],
      'activity': {'sessions': 100, 'submissions': 12},
      'comparison': {'start': '2026-10-07', 'end': '2026-10-14', 'sessions': 90, 'submissions': 8},
      'demand': {'no_results': 6, 'no_departure': 4},
      'searched_dates': [{'day': '2026-11-20', 'sessions': 3}],
      'daily':[{'day':'2026-10-21','sessions':20,'submissions':3}],
      'errors':[], 'engagement':{'upi_copied':20,'qr_downloaded':5}, 'requests':2,
      'review':{'submitted':20,'pending':3,'verified':15,'rejected':2,'average_review_hours':2.1},
    };
  }
}

void main() {
  test('availability caveat covers the rollout day and only nonzero reports', () {
    expect(historicalAvailabilityNote(DateTime(2026, 12, 18), 1), isNotNull);
    expect(historicalAvailabilityNote(DateTime(2026, 12, 19), 1), isNull);
    expect(historicalAvailabilityNote(DateTime(2026, 12, 1), 0), isNull);
  });
  for (final width in [390.0, 1440.0]) {
    testWidgets('analytics fits $width and displays an ordered funnel', (tester) async {
      tester.view.physicalSize = Size(width, 1000); tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize); addTearDown(tester.view.resetDevicePixelRatio);
      await tester.runAsync(() async {
        final file=File(Platform.isWindows?'C:/Windows/Fonts/arial.ttf':'/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf');
        if(await file.exists())await (FontLoader('AnalyticsPreview')..addFont(file.readAsBytes().then((b)=>ByteData.sublistView(b)))).load();
      });
      final service=FakeAnalytics(); final key=GlobalKey();
      await tester.pumpWidget(MaterialApp(theme:ThemeData(fontFamily:'AnalyticsPreview'),home:RepaintBoundary(key:key,child:AnalyticsScreen(service:service))));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Where visitors leave'), 180, scrollable: find.byType(Scrollable).first); await tester.pumpAndSettle();
      expect(find.text('Where visitors leave'),findsOneWidget);
      expect(find.textContaining('20 have not reached the next step'),findsWidgets);
      expect(tester.takeException(),isNull);
      await tester.runAsync(() async {
        final boundary=key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image=await boundary.toImage(pixelRatio:1);
        final bytes=await image.toByteData(format:ui.ImageByteFormat.png);
        Directory('build/reviews').createSync(recursive:true);
        File('build/reviews/analytics-${width.toInt()}.png').writeAsBytesSync(bytes!.buffer.asUint8List()); image.dispose();
      });
      tester.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);await tester.pumpAndSettle();await tester.ensureVisible(find.text('All devices'));await tester.tap(find.text('All devices'));await tester.pumpAndSettle();
      await tester.tap(find.text('mobile').last);await tester.pumpAndSettle();expect(service.selectedDevice,'mobile');
      expect(tester.takeException(),isNull);
    });
  }
  testWidgets('date-wise report uses the selected filters and can reset them', (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = FakeAnalytics();
    await tester.pumpWidget(MaterialApp(home: AnalyticsScreen(service: service)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Largest drop-off'), 160);
    expect(find.text('Largest drop-off'), findsOneWidget);
    expect(find.text('Same-weekday comparison'), findsOneWidget);
    tester.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.tap(find.text('All devices'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('mobile').last);
    await tester.pumpAndSettle();
    expect(service.selectedDevice, 'mobile');
    await tester.ensureVisible(find.text('By date'));
    await tester.tap(find.text('By date'));
    await tester.pumpAndSettle();
    expect(find.text('Activity by hour (IST)'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Submissions'));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Submissions')).selected, isTrue);
    expect(find.text('Daily activity'), findsOneWidget);
    expect(find.text('20 sessions · 3 submissions'), findsOneWidget);
    expect(find.text('Where visitors leave'), findsNothing);
    tester.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Reset filters'));
    await tester.tap(find.text('Reset filters'));
    await tester.pumpAndSettle();
    expect(service.selectedDevice, isEmpty);
    await tester.ensureVisible(find.text('Yesterday (IST)'));
    await tester.tap(find.text('Yesterday (IST)'));
    await tester.pumpAndSettle();
    expect(service.selectedStart, service.selectedEnd);
    expect(find.text('Activity by hour (IST)'), findsOneWidget);
  });

  testWidgets('failure clears stale report and offers retry', (tester) async {
    final service=FakeAnalytics()..fail=true;
    await tester.pumpWidget(MaterialApp(home:AnalyticsScreen(service:service)));await tester.pumpAndSettle();
    expect(find.text('Could not load analytics'),findsOneWidget);
    expect(find.text('Where visitors leave'),findsNothing);
    service.fail=false;await tester.tap(find.text('Try again'));await tester.pumpAndSettle();
    expect(find.text('Could not load analytics'),findsNothing);
  });

  testWidgets('quick filters combine mobile with one day and show trips', (tester) async {
    tester.view.physicalSize = const Size(850, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = FakeAnalytics();
    await tester.pumpWidget(MaterialApp(home: AnalyticsScreen(service: service)));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'Mobile only'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'Yesterday'));
    await tester.pumpAndSettle();
    expect(service.selectedDevice, 'mobile');
    expect(service.selectedStart, service.selectedEnd);
    await tester.tap(find.text('Report filters'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ActionChip, 'Yesterday'), findsNothing);
    expect(service.selectedDevice, 'mobile');
    await tester.tap(find.widgetWithText(ChoiceChip, 'By trip'));
    await tester.pumpAndSettle();
    expect(find.text('Booking funnel by trip'), findsOneWidget);
    expect(find.textContaining('30 opened checkout'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Departures'));
    await tester.pumpAndSettle();
    expect(find.text('Compare departures'), findsOneWidget);
    expect(find.textContaining('10 selected · 4 opened checkout'), findsOneWidget);
  });

  testWidgets('drill down, rank by rate and exclude small samples', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: AnalyticsScreen(service: FakeAnalytics()..detailed = true)));
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      final item = find.text(label);
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      await tester.tap(item);
      await tester.pumpAndSettle();
    }
    await tester.scrollUntilVisible(find.text('Show affected trips'), 180, scrollable: find.byType(Scrollable).first);
    await tap('Show affected trips');
    expect(find.textContaining('21 of 50 continued'), findsOneWidget);
    final big = find.textContaining('20 of 40 stopped');
    final small = find.textContaining('9 of 10 stopped');
    expect(tester.getTopLeft(big).dy, lessThan(tester.getTopLeft(small).dy));
    await tap('Rank by %');
    expect(tester.getTopLeft(small).dy, lessThan(tester.getTopLeft(big).dy));
    await tap('20+ at start');
    expect(small, findsNothing);
    await tap('Date → Checkout');
    expect(find.textContaining('3 of 20 stopped'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
