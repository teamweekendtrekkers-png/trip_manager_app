import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:trip_manager_app/widgets/whatsapp_messages.dart';

void main() {
  testWidgets('message search filters the library and clears', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: WhatsAppLibrary(trips: [])));
    await tester.enterText(find.byType(TextField), 'pickup delay');
    await tester.pumpAndSettle();
    expect(find.text('Pickup delay'), findsOneWidget);
    expect(find.text('Booking steps'), findsNothing);
    await tester.tap(find.byTooltip('Clear message search'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome enquiry'), findsOneWidget);
  });
  test('trip messages use the chosen itinerary and group drafts omit personal fields', () {
    final fields = MessageButton.trip({'publicSlug': 'sample', 'title': 'Hill walk'}).fields;
    final draft = fillMessage(messages['Booking steps']!, fields);
    expect(draft, contains('Hill walk'));
    expect(draft, contains('/trips/sample/'));
    expect(draft, isNot(contains('{')));
    for (final key in departureMessages) {
      expect(messages[key], isNotNull);
      expect(messages[key], isNot(contains('{balance}')));
      expect(messages[key], isNot(contains('{name}')));
    }
  });
  test('phones and values are normalized without recursive replacement', () {
    expect(chatPhone('099 999 99999'), '919999999999');
    expect(chatPhone('+44 7400 123456'), '447400123456');
    expect(chatPhone('not a phone'), isNull);
    expect(
      fillMessage('{name} {trip}', {'name': '{trip}', 'trip': 'A&B'}),
      '{trip} A&B',
    );
  });
  test('confirmation requires verified payment and confirmed booking', () {
    final row = {
      'booking_status': 'confirmed',
      'payment_review_status': 'pending',
    };
    expect(
      MessageButton.booking(row, {'amount': 100}).options,
      isNot(contains('Payment received')),
    );
    row['payment_review_status'] = 'verified';
    expect(
      MessageButton.booking(row, {'amount': 100}).options,
      containsAll(['Payment received', 'Booking confirmation']),
    );
    row['booking_status'] = 'cancelled';
    expect(
      MessageButton.booking(row, null).options,
      isNot(contains('Booking confirmation')),
    );
  });
  test('keep balances and traveller information out of group drafts', () {
    final group = MessageButton.departure(
      'a&b',
      'Trip',
      'Friday',
      counts: '5 people',
    );
    expect(group.fields['link'], endsWith('trip=a%26b'));
    expect(group.options, contains('Captain handover'));
    expect(group.fields.containsKey('balance'), isFalse);
    final party = MessageButton.departure(
      'a',
      'Trip',
      'Friday',
      party: {
        'lead_name': 'Sample',
        'captain_balance_paise': 12345,
        'captain_room': 'private',
      },
      stop: {
        'name': 'Stop',
        'pickup_time': '8 pm',
        'map_url': 'https://maps.app.goo.gl/demo',
      },
    );
    expect(party.fields['balance'], '₹123.45');
    expect(party.fields['map'], contains('https://'));
    expect(party.fields.values, isNot(contains('private')));
    expect(party.options, isNot(contains('Captain handover')));
    expect(
      MessageButton.trip({'publicSlug': 'demo'}).fields['itinerary'],
      endsWith('/trips/demo/'),
    );
  });
  testWidgets(
    'edit and disable a template, preview a populated draft without sending',
    (tester) async {
      await Hive.openBox<String>('whatsapp_templates_v1', bytes: Uint8List(0));
      addTearDown(Hive.close);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageButton(
              options: ['Thank you'],
              fields: {'trip': 'Sample'},
            ),
          ),
        ),
      );
      await tester.tap(find.text('WhatsApp'));
      await tester.pumpAndSettle();
      expect(find.textContaining('on Sample!'), findsOneWidget);
      await tester.tap(find.text('Thank you'));
      await tester.pumpAndSettle();
      expect(find.text('Choose chat'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Manage templates'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Booking confirmation'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Confirmed for {trip}');
      await tester.tap(find.text('Save template'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      final box = Hive.box<String>('whatsapp_templates_v1');
      expect(box.get('Booking confirmation'), 'Confirmed for {trip}');
      expect(box.get('off:Booking confirmation'), 'yes');
    },
  );
}
