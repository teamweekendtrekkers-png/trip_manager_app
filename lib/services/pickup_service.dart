import 'dart:convert';
import 'booking_review_service.dart' show JourneySessionStore;

import 'package:http/http.dart' as http;

typedef PickupDeparture = ({String slug, String title, String date, bool open});

class PickupService {
  Future<List<Map<String,dynamic>>> termsOptions() => _rows('pickup_departures', {
    'select':'slug,title,departure_date,ack_enabled,ack_version,ack_points,open',
    'order':'departure_date.desc,slug.asc',
  }, private:true);

  Future<void> saveTerms(String slug, bool enabled, List<String> points) =>
    _writeCheckIn(slug,null,{'ack_enabled':enabled,'ack_points':points},departureEdit:true);

  Future<List<Map<String,dynamic>>> receipts(String slug) async {
    final result = <Map<String,dynamic>>[];
    while (true) {
      final page = await _rows('pickup_acknowledgements',{
        'departure':'eq.$slug','select':'version,name,phone,points,accepted_at,id',
        'order':'accepted_at,id','offset':result.length.toString(),'limit':'200',
      },private:true);
      result.addAll(page);
      if(page.length<200) return result;
    }
  }
  PickupService({http.Client? client,this.store}) : _client = client ?? http.Client();

  static final organizer = PickupService(store: const JourneySessionStore('twt_pickup_organizer_refresh_v1'));
  final JourneySessionStore? store;
  int _generation=0;
  Future<bool>? _refresh;
  Future<bool> restore()=>_refresh??=_resume().whenComplete((){_refresh=null;});
  Future<bool> _resume() async{
    final generation=_generation;
    final refresh=_refreshToken??await store?.read();
    if(generation!=_generation||refresh==null||refresh.isEmpty)return false;
    await _exchange('refresh_token',{'refresh_token':refresh});
    return signedIn;
  }
  Future<void> _clear() async{
    _generation++;
    _accessToken=_refreshToken=null;
    _expires=null;
    await store?.save(null);
  }
  static const _project = 'rllukahyjluwcsttpcdl.supabase.co';
  final http.Client _client;
  String? _key;
  String? _accessToken;
  String? _refreshToken;
  DateTime? _expires;

  bool get signedIn => _accessToken != null;

  Future<String> _publicKey() async {
    if (_key != null) return _key!;
    final response = await _client
        .get(Uri.https('www.teamweekendtrekkers.com', '/pickup/config.json'))
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) throw StateError('Pickup is unavailable.');
    final settings = jsonDecode(response.body) as Map;
    final key = settings['key'];
    if (settings['url'] != 'https://$_project' ||
        key is! String ||
        !key.startsWith('sb_publishable_')) {
      throw StateError('Pickup is unavailable.');
    }
    return _key = key;
  }

  Future<void> _exchange(String grant, Map<String, String> credentials) async {
    final generation=_generation;
    final response = await _client
        .post(
          Uri.https(_project, '/auth/v1/token', {'grant_type': grant}),
          headers: {
            'apikey': await _publicKey(),
            'Content-Type': 'application/json',
          },
          body: jsonEncode(credentials),
        )
        .timeout(const Duration(seconds: 15));
    if(generation!=_generation)throw StateError('Session ended.');
    if (response.statusCode >= 500 || response.statusCode == 429 || response.statusCode==408) {
      throw StateError('Pickup sign-in is temporarily unavailable.');
    }
    final data = jsonDecode(response.body) as Map;
    if (response.statusCode != 200 ||
        (data['user'] as Map?)?['app_metadata']?['pickup_captain'] != true ||
        data['access_token'] is! String ||
        data['refresh_token'] is! String ||
        data['expires_in'] is! num) {
      await _clear();
      throw StateError('Sign in with your Pickup organizer account.');
    }
    await store?.save(data['refresh_token'] as String);
    if(generation!=_generation)throw StateError('Session ended.');
    _accessToken = data['access_token'] as String;
    _refreshToken = data['refresh_token'] as String;
    _expires = DateTime.now().add(
      Duration(seconds: (data['expires_in'] as num).toInt()),
    );
  }

  Future<void> signIn(String email, String password) =>
      _exchange('password', {'email': email.trim(), 'password': password});

  Future<void> signOut() async {
    final token = _accessToken;
    await _clear();
    if (token != null && _key != null) {
      try {
        await _client
            .post(
              Uri.https(_project, '/auth/v1/logout', {'scope': 'local'}),
              headers: {'apikey': _key!, 'Authorization': 'Bearer $token'},
            )
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        // Local session has already been cleared.
      }
    }
  }

  Future<List<Map<String, dynamic>>> _rows(
    String table,
    Map<String, String> filters, {
    bool private = false,
  }) async {
    if (private && !signedIn) {
      throw StateError('Sign in to see traveller details.');
    }
    if (signedIn &&
        _expires!.isBefore(DateTime.now().add(const Duration(seconds: 45)))) {
      if(!await restore())throw StateError('Session ended.');
    }
    final response = await _client
        .get(
          Uri.https(_project, '/rest/v1/$table', filters),
          headers: {
            'apikey': await _publicKey(),
            if (_accessToken != null) 'Authorization': 'Bearer $_accessToken',
          },
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode == 401 || response.statusCode == 403) {
      await _clear();
      throw StateError('Pickup access expired. Sign in again.');
    }
    // Older Pickup projects may not have the captain boarding migration yet.
    if (response.statusCode == 400 &&
        table == 'pickup_checkins' &&
        filters['select']?.endsWith(',boarded_count') == true &&
        response.body.contains('42703') && response.body.contains('boarded_count')) {
      return _rows(table, {
        ...filters,
        'select': filters['select']!.replaceFirst(',boarded_count', ''),
      }, private: private);
    }
    if (response.statusCode != 200 && response.statusCode != 206) {
      throw StateError('Could not load the pickup list.');
    }
    return (jsonDecode(utf8.decode(response.bodyBytes)) as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  Future<Map<String, dynamic>?> captainAccess(String slug, {
    String? username, String? password, bool generate = false, bool reveal = false,
  }) async {
    if (!signedIn) throw StateError('Sign in with your Pickup organizer account.');
    if (_expires!.isBefore(DateTime.now().add(const Duration(seconds: 45)))) {
      if(!await restore())throw StateError('Session ended.');
    }
    final action = generate ? 'generate_list_access'
        : username != null ? 'set_list_access' : 'get_saved_list_access';
    final response = await _client.post(
      Uri.https(_project, '/rest/v1/rpc/pickup_$action'),
      headers: {
        'apikey': await _publicKey(),
        'Authorization': 'Bearer $_accessToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'p_departure': slug,
        if (username != null) ...{'p_username': username, 'p_password': password},
        if (reveal) 'p_reveal': true,
      }),
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode == 401 || response.statusCode == 403) {
      await _clear();
      throw StateError('Sign in again with your Pickup organizer account.');
    }
    if (response.statusCode == 409) {
      throw StateError('That username is taken. Choose another username.');
    }
    if (response.statusCode != 200) {
      throw StateError('Could not confirm captain access. Refresh before trying again.');
    }
    if (response.body.trim().isEmpty || response.body.trim() == 'null') return null;
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  final _itineraries = <String, String>{};
  String itinerary(String slug) => _itineraries[slug] ?? '';
  Future<void> setItinerary(String slug, String url) async {
    await _writeCheckIn(slug, null, {'itinerary_url': url.isEmpty ? null : url}, departureEdit: true);
    _itineraries[slug] = url;
  }

  final _idUploads=<String,bool>{};
  bool idUploads(String slug)=>_idUploads[slug]??false;
  Future<void> setIdUploads(String slug,bool enabled)async{
    await _writeCheckIn(slug,null,{'allow_id_upload':enabled},departureEdit:true);
    _idUploads[slug]=enabled;
  }
  Future<List<PickupDeparture>> departures() async {
    final rows = await _rows('pickup_departures', {
      'select': 'slug,title,departure_date,open,allow_id_upload,itinerary_url',
      'order': 'departure_date.desc,slug.asc',
    });
    _itineraries.clear();
    for (final row in rows) {
      _itineraries[row['slug'] as String] = row['itinerary_url'] as String? ?? '';
    }
    _idUploads.clear();
    for(final row in rows){_idUploads[row['slug'] as String]=row['allow_id_upload']==true;}
    return [
      for (final row in rows)
        (
          slug: row['slug'] as String,
          title: row['title'] as String,
          date: row['departure_date'] as String,
          open: row['open'] as bool,
        ),
    ];
  }

  Future<List<Map<String, dynamic>>> stops(String slug) =>
      _rows('pickup_stops', {
        'select': 'id,name,pickup_time,landmark,map_url',
        'departure': 'eq.$slug',
        'order': 'position,id',
      }, private: true);

  Future<List<Map<String, dynamic>>> checkIns(String slug) async {
    final rows = <Map<String, dynamic>>[];
    const pageSize = 200;
    for (var offset = 0; ; offset += pageSize) {
      final page = await _rows('pickup_checkins', {
        'select':
            'code,lead_name,phone,party_size,stop,passenger_names,traveller_genders,reported_paid_paise,reported_balance_paise,balance_method,captain_balance_paise,captain_room,captain_request,boarded_count',
        'departure': 'eq.$slug',
        'updated_at': 'not.is.null',
        'order': 'code',
        'limit': '$pageSize',
        'offset': '$offset',
      }, private: true);
      rows.addAll(page.map((row) => <String, dynamic>{
        ...row,
        'balance_override': row['captain_balance_paise'],
        'captain_balance_paise': row['captain_balance_paise'] ?? row['reported_balance_paise'],
      }));
      if (page.length < pageSize) return rows;
    }
  }

  Future<List<Map<String, dynamic>>> history() async {
    final result = <Map<String, dynamic>>[];
    while (true) {
      final page = await _rows('pickup_checkins', {
        'select':
            'departure,lead_name,phone,party_size,passenger_names,updated_at,pickup_departures(title,departure_date,open),pickup_stops(name),traveller_genders,boarded_count',
        'updated_at': 'not.is.null',
        'order': 'updated_at.desc,code',
        'limit': '200',
        'offset': '${result.length}',
      }, private: true);
      result.addAll(page);
      if (page.isEmpty) return result;
    }
  }

  Future<void> updateDeparture(String slug, {String? title, bool? open}) async {
    if (title != null && (title.trim().isEmpty || title.trim().length > 100)) {
      throw StateError('Enter a trip name of 1–100 characters.');
    }
    await _writeCheckIn(slug, null, {
      if (title != null) 'title': title.trim(),
      if (open != null) 'open': open,
    }, departureEdit: true);
  }

  Future<void> saveCheckIn(
    String slug, {
    String? code,
    required String name,
    required String phone,
    required int people,
    required String stop,
    required List<String> passengers,
  }) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final phoneKey = digits.length == 12 && digits.startsWith('91')
        ? digits.substring(2)
        : digits;
    final values = <String, dynamic>{
      'lead_name': name,
      'phone': phone,
      'shared_phone_key': phoneKey,
      'party_size': people,
      'stop': stop,
      'passenger_names': passengers,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (code == null) {
      values['departure'] = slug;
      values['booking_reference'] =
          'organizer:$phoneKey:${DateTime.now().microsecondsSinceEpoch}';
    }
    return _writeCheckIn(slug, code, values);
  }

  Future<void> saveCaptainDetails(
    String slug,
    String code, {
    required int? balancePaise,
    required String room,
    required String request,
  }) => _writeCheckIn(slug, code, {
    'captain_balance_paise': balancePaise,
    'captain_room': room.isEmpty ? null : room,
    'captain_request': request.isEmpty ? null : request,
  });

  Future<void> removeCheckIn(String slug, String code) =>
      _writeCheckIn(slug, code, {'updated_at': null, 'shared_phone_key': null});

  Future<void> _writeCheckIn(
    String slug,
    String? code,
    Map<String, dynamic> values, {
    bool departureEdit = false,
  }) async {
    if (!signedIn) throw StateError('Sign in to manage check-ins.');
    if (_expires!.isBefore(DateTime.now().add(const Duration(seconds: 45)))) {
      if(!await restore())throw StateError('Session ended.');
    }
    final request = http.Request(
      code == null && !departureEdit ? 'POST' : 'PATCH',
      departureEdit
          ? Uri.https(_project, '/rest/v1/pickup_departures', {
              'slug': 'eq.$slug',
              'select': 'slug',
            })
          : Uri.https(_project, '/rest/v1/pickup_checkins', {
              if (code != null) ...{
                'code': 'eq.$code',
                'departure': 'eq.$slug',
                'updated_at': 'not.is.null',
              },
              'select': 'code',
            }),
    );
    request.headers.addAll({
      'apikey': await _publicKey(),
      'Authorization': 'Bearer $_accessToken',
      'Content-Type': 'application/json',
      'Prefer': 'return=representation',
    });
    request.body = jsonEncode(values);
    final response = await http.Response.fromStream(
      await _client.send(request).timeout(const Duration(seconds: 12)),
    );
    if (response.statusCode == 409) {
      throw StateError(
        'That phone number is already checked in for this departure.',
      );
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      await _clear();
      throw StateError('Pickup access expired. Sign in again.');
    }
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw StateError('Could not save the roster change. Try again.');
    }
    if ((jsonDecode(response.body) as List).isEmpty) {
      throw StateError(
        'This check-in has changed. Refresh the list and try again.',
      );
    }
  }
}
