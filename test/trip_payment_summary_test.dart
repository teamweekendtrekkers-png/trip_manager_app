import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/services/commerce_settings_service.dart';
import 'package:trip_manager_app/widgets/local_draft.dart';
import 'package:trip_manager_app/widgets/trip_payment_summary.dart';

void main() {
  final base = CommerceSettingsService.defaults();
  Map<String, dynamic> withRoutes(Map<String, String> routes) {
    final config = copyDocument(base);
    config['payment']['accountRoutes'] = routes;
    return config;
  }

  final backup = withRoutes({'srisailam': 'backup'});
  Map record(Map draft) => {
    'data': {'base': base, 'draft': draft},
  };

  test('local assignment overrides just one trip until published', () {
    final remote = copyDocument(base)..['showCoupons'] = false;
    final summary = TripPaymentSummary.fromSettings(remote, record(backup));
    expect(summary.label('srisailam'), 'Draft \u00b7 Backup account');
    expect(summary.label('other'), 'Primary account \u00b7 default');
    expect(
      TripPaymentSummary.fromSettings(backup, null).label('srisailam'),
      'Backup account',
    );
    expect(
      TripPaymentSummary.fromSettings(
        backup,
        record(backup),
      ).label('srisailam'),
      'Backup account',
    );
    expect(
      TripPaymentSummary.fromSettings(base, null).label('srisailam'),
      contains('Primary'),
    );
  });

  test('draft default change respects explicit trip overrides', () {
    final draft = copyDocument(backup);
    draft['payment']['activeProfileId'] = 'backup';
    final summary = TripPaymentSummary.fromSettings(backup, {
      'data': {'base': backup, 'draft': draft},
    });
    expect(
      summary.label('other'),
      'Draft \u00b7 Backup account \u00b7 default',
    );
    expect(summary.label('srisailam'), 'Backup account');
  });

  test('departure override is distinguished from the whole trip', () {
    final draft = withRoutes({'trip|2026-12-18/2026-12-20': 'backup'});
    final summary = TripPaymentSummary.fromSettings(base, record(draft));
    expect(
      summary.label('trip'),
      'Draft \u00b7 Primary account \u00b7 default \u00b7 1 date override',
    );
  });

  test('conflicting assignments flag review and retain published account', () {
    final summary = TripPaymentSummary.fromSettings(
      withRoutes({'srisailam': 'primary'}),
      record(backup),
    );
    expect(summary.label('srisailam'), contains('Review draft'));
    expect(summary.label('srisailam'), contains('Primary account'));
  });
}
