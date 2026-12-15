import '../services/commerce_settings_service.dart';
import '../services/workspace_changes.dart';
import 'local_draft.dart';

/// Use the payment editor's three-way recovery without exposing UPI details.
class TripPaymentSummary {
  final Map published;
  final Map selected;
  final bool conflict;

  TripPaymentSummary._(this.published, this.selected, this.conflict);

  factory TripPaymentSummary.fromSettings(
    Map<String, dynamic> config,
    Map? record,
  ) {
    final payment = config['payment'] as Map;
    if (record == null) return TripPaymentSummary._(payment, payment, false);
    try {
      final data = record['data'] as Map;
      final recovered = recoverDocument(data['base'], data['draft'], config);
      final draft = CommerceSettingsService.normalize(recovered);
      return TripPaymentSummary._(payment, draft['payment'], false);
    } catch (_) {
      return TripPaymentSummary._(payment, payment, true);
    }
  }

  static Map _assignment(Map payment, String id) {
    final routes = payment['accountRoutes'] as Map? ?? {};
    final accountId = routes[id] ?? payment['activeProfileId'];
    final profile = (payment['profiles'] as List)
        .cast<Map>()
        .where((a) => a['id'] == accountId)
        .firstOrNull;
    return {
      'id': accountId,
      'label': profile?['label'] ?? 'Check account',
      'default': !routes.containsKey(id),
      'dates': {
        for (final entry in routes.entries)
          if (entry.key.toString().startsWith('$id|')) entry.key: entry.value,
      },
    };
  }

  String label(String tripId) {
    final next = _assignment(selected, tripId);
    final changed = !WorkspaceChanges.same(
      next,
      _assignment(published, tripId),
    );
    final count = (next['dates'] as Map).length;
    final parts = [
      if (conflict) 'Review draft - published' else if (changed) 'Draft',
      next['label'],
      if (next['default']) 'default',
      if (count > 0) '$count date ${count == 1 ? "override" : "overrides"}',
    ];
    return parts.join(' \u00b7 ');
  }
}
