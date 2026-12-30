import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'github_service.dart';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class JourneySessionStore {
  static const _storage = FlutterSecureStorage();
  const JourneySessionStore([this._key='twt_journey_admin_refresh_v1']);
  final String _key;
  Future<String?> read() => _storage.read(key: _key);
  Future<void> save(String? value) => value == null
      ? _storage.delete(key: _key)
      : _storage.write(key: _key, value: value);
}

/// One owner for the rotating refresh token across booking admin screens.
class BookingReviewService {
  Future<Map<String,dynamic>> confirmationEmail(String action, String? id) async =>
      Map<String,dynamic>.from(await _rpc('twt_confirmation_email', {'p_action':action,'p_id':id}) as Map);
  Future<bool> moveBooking(Map<String,dynamic> booking,String folder) async =>
      await _rpc('twt_move_booking', {
        'p_id':booking['id'], 'p_revision':booking['queue_revision'],
        'p_folder':folder,'p_reviewed_at':booking['payment_reviewed_at'],
      }) as bool;

  static BookingReviewService? _shared;
  static BookingReviewService shared(GitHubService github) =>
      _shared ??= BookingReviewService(github, store: const JourneySessionStore());
  final session = ValueNotifier(false);
  Future<Map<String,dynamic>> convertLead(Map<String,dynamic> lead,num amount,
      String method,String reference,String note) async =>
      await _rpc('twt_convert_lead', {
        'p_id':lead['lead_id'],'p_revision':lead['revision'],
        'p_amount':amount,'p_method':method,'p_reference':reference,'p_note':note,
      }) as Map<String,dynamic>;

  Future<bool> moveLead(Map<String,dynamic> lead,String folder) async =>
      await _rpc('twt_move_lead', {
        'p_id': lead['lead_id'], 'p_revision':lead['revision'], 'p_folder':folder,
      }) as bool;

  Future<List<Map<String, dynamic>>> checkoutLeads({String folder='Active'}) async {
    final rows = <Map<String, dynamic>>[];
    while (true) {
      final page = await _rpc('twt_leads_in_folder', {
        'p_folder':folder,
        if (rows.isNotEmpty) 'p_before': rows.last['created_at'],
        if (rows.isNotEmpty) 'p_cursor': rows.last['lead_id'],
      }) as List;
      rows.addAll(page.cast<Map<String, dynamic>>());
      if (page.length < 100) return rows;
    }
  }

  Future<int> followUp(Map<String, dynamic> lead, String status, String note) async =>
      await _rpc('twt_follow_up_lead', {
        'p_id': lead['lead_id'],
        'p_revision': lead['revision'],
        'p_status': status,
        'p_note': note,
      }) as int;

  BookingReviewService(this.github, {http.Client? client, this.store})
    : _client = client ?? http.Client();
  final GitHubService github;
  final JourneySessionStore? store;
  Future<bool>? _refreshing;
  int _generation = 0;

  Future<bool> restore() => _refreshing ??= _restore().whenComplete(() {
    _refreshing = null;
  });

  Future<bool> _restore() async {
    final generation = _generation;
    final refresh = await store?.read();
    if (refresh == null || refresh.isEmpty) return false;
    if (_anon == null) await _configure();
    final response = await _client.post(
      Uri.parse('$origin/auth/v1/token?grant_type=refresh_token'),
      headers: {'apikey': _anon!, 'Content-Type': 'application/json'},
      body: jsonEncode({'refresh_token': refresh}),
    ).timeout(const Duration(seconds: 20));
    if (generation != _generation) return false;
    if ([400, 401, 403].contains(response.statusCode)) {
      await _forget();
      return false;
    }
    if (response.statusCode != 200) {
      throw StateError('Unable to reconnect. Please try again.');
    }
    await _accept(response);
    return signedIn;
  }

  Future<void> _forget() async {
    _generation++;
    _token = null;
    session.value=false;
    await store?.save(null);
  }
  final http.Client _client;
  static const origin = 'https://vdxunrhcahgkwtzvjjdj.supabase.co';
  String? _anon, _token;
  bool get signedIn => _token != null;

  Future<void> _configure() async {
    final file = await github.fetchFile('js/booking-config.json');
    if (!file.success)
      throw StateError('Could not load booking service settings.');
    final config = jsonDecode(file.content) as Map;
    if (config['endpoint'] != '$origin/functions/v1/booking-request' ||
        config['anonKey'] is! String) {
      throw StateError('The booking service is not configured.');
    }
    _anon = config['anonKey'] as String;
    // Accept only the project's public anon JWT, never an admin/service key.
    final parts = _anon!.split('.');
    Map claims;
    try {
      claims =
          jsonDecode(
                utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
              )
              as Map;
    } catch (_) {
      throw StateError('A public booking service key is required.');
    }
    if (claims['role'] != 'anon' || claims['ref'] != 'vdxunrhcahgkwtzvjjdj') {
      throw StateError('A public booking service key is required.');
    }
  }

  Future<void> signIn(String email, String password) async {
    final generation=++_generation;
    await _configure();
    final response = await _client
        .post(
          Uri.parse('$origin/auth/v1/token?grant_type=password'),
          headers: {'apikey': _anon!, 'Content-Type': 'application/json'},
          body: jsonEncode({'email': email.trim(), 'password': password}),
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200)
      throw StateError('Sign-in failed. Check your administrator account.');
    if(generation==_generation) await _accept(response);
  }

  Future<void> _accept(http.Response response) async {
    final result = jsonDecode(response.body) as Map;
    if ((result['user'] as Map?)?['app_metadata']?['trip_manager_admin'] !=
            true ||
        result['access_token'] is! String ||
        (store != null && result['refresh_token'] is! String)) {
      await _forget();
      throw StateError(
        'This account has not been granted booking administrator access.',
      );
    }
    final generation = _generation;
    await store?.save(result['refresh_token'] as String?);
    if (generation == _generation) {
      _token = result['access_token'] as String;
      session.value=true;
    }
  }

  Future<Object?> _rpc(String name, Map<String, dynamic> body, {bool retry = true}) async {
    final token = _token;
    final generation = _generation;
    if (!signedIn) throw StateError('Sign in to review bookings.');
    final response = await _client
        .post(
          Uri.parse('$origin/rest/v1/rpc/$name'),
          headers: {
            'apikey': _anon!,
            'Authorization': 'Bearer $_token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    if (generation != _generation) throw StateError('Session ended.');
    if (response.statusCode == 401 && retry && store != null &&
        (token != _token || await restore())) {
      return _rpc(name, body, retry: false);
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      if (token == _token) await _forget();
      throw StateError(
        'Your session expired or access was denied. Sign in again.',
      );
    }
    if (name == 'twt_booking_queue' &&
        response.statusCode == 404 &&
        response.body.contains('PGRST202')) {
      throw UnsupportedError('Booking queue is not installed.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = response.body.contains('review_conflict')
          ? 'Another administrator changed this review. Refresh before trying again.'
          : name == 'twt_journey_report'
          ? 'Analytics is unavailable. Check the analytics database setup or try again.'
          : 'Booking review is unavailable. Check the database migration and try again.';
      throw StateError(error);
    }
    return jsonDecode(response.body);
  }

  Future<List<Map<String, dynamic>>> load({
    String search = '',
    int offset = 0,
  }) async {
    final result = await _rpc('twt_list_bookings', {
      'p_search': search.trim(),
      'p_offset': offset,
    });
    return (result as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  Future<List<Map<String, dynamic>>> pickupManifest(
    String trip,
    String date,
  ) async {
    final rows =
        await _rpc('twt_pickup_manifest', {'p_trip': trip, 'p_departure': date})
            as List;
    return rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  Future<({List<Map<String, dynamic>> rows, int? total})> queue({
    required String filter,
    required String search,
    required int offset,
    String tripId = '',
    String departure = '',
  }) async {
    if (_token != null) {
      try {
        final result =
            await _rpc('twt_booking_queue', {
                  'p_search': search.trim(),
                  'p_offset': offset,
                  'p_filter': filter,
                  'p_trip': tripId,
                  'p_departure': departure,
                })
                as Map;
        return (
          rows: (result['rows'] as List)
              .map((row) => Map<String, dynamic>.from(row as Map))
              .toList(),
          total: (result['total'] as num).toInt(),
        );
      } on UnsupportedError {
        // The existing queue remains available while older databases migrate.
      }
    }
    if (tripId.isNotEmpty || departure.isNotEmpty) {
      throw StateError(
        'The departure booking queue requires the updated database.',
      );
    }
    return (rows: await load(search: search, offset: offset), total: null);
  }

  Future<Map<String, dynamic>> analytics({
    required String start,
    required String end,
    String trip = '',
    String device = '',
  }) async {
    final result = await _rpc('twt_journey_report', {
      'p_start': start,
      'p_end': end,
      'p_trip': trip,
      'p_device': device,
    });
    if (result is! Map)
      throw StateError('Analytics returned an invalid report.');
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>> businessReport({
    required String start,
    required String end,
    String trip = '',
    String device = '',
  }) async {
    final result = await _rpc('twt_business_report', {
      'p_start': start,
      'p_end': end,
      'p_trip': trip,
      'p_device': device,
    });
    if (result is! Map)
      throw StateError('Analytics returned an invalid report.');
    return Map<String, dynamic>.from(result);
  }

  Future<void> review(
    Map<String, dynamic> booking,
    String status,
    String note, {num? received}) async {
    if (!['verified', 'rejected', 'pending'].contains(status))
      throw ArgumentError('Invalid review status');
    if (status == 'verified' && received != null) {
      await _rpc('twt_verify_receipt', {
        'p_id': booking['id'],
        'p_amount': received,
        'p_note': note.trim(),
        'p_expected_at': booking['payment_reviewed_at'],
      });
      return;
    }
    await _rpc(status=='verified'?'twt_confirm_review':'twt_review_booking', {
      'p_id': booking['id'],
      'p_status': status,
      'p_note': note.trim(),
      'p_expected_at': booking['payment_reviewed_at'],
    });
  }

  Future<void> signOut() async {
    final token = _token;
    await _forget();
    if (token != null) {
      try {
        await _client
            .post(
              Uri.parse('$origin/auth/v1/logout?scope=local'),
              headers: {'apikey': _anon!, 'Authorization': 'Bearer $token'},
            )
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        /* Local credentials are cleared even if offline. */
      }
    }
  }

  void dispose() {
    _generation++;
    _token = null;
    _client.close();
  }
}
