import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/widgets/local_draft.dart';

void main() {
  const old = 'trip_1792519339566';
  const id = 'srisailam-yaganti-belum-caves';
  const date = '|2027-01-01/2027-01-03';
  const other = '|2026-12-18/2026-12-20';
  Map doc(Map routes) => {'payment': {'accountRoutes': routes}};
  final base = {'payment': <String, dynamic>{}};
  final draft = doc({old: 'backup'});
  final live = doc({id: 'primary', '$id$date': 'primary', '$id$other': 'backup'});
  test('old payment draft needs an explicit account choice', () {
    expect(() => recoverDocument(base, draft, live), throwsA(isA<PaymentConflict>()));
    for (final local in [true, false]) {
      expect(recoverDocument(base, draft, live, choices: {id: local}),
        doc({id: local ? 'backup' : 'primary', '$id$date': 'primary', '$id$other': 'backup'}));
    }
    expect(draft, doc({old: 'backup'}));
  });
  test('merge independent date changes across renamed keys', () {
    expect(recoverDocument(doc({old: 'primary'}),
        doc({old: 'primary', '$old$date': 'backup'}),
        doc({id: 'primary', '$id$other': 'backup'})),
        doc({id: 'primary', '$id$date': 'backup', '$id$other': 'backup'}));
  });
}
