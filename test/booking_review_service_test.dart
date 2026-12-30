import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trip_manager_app/models/app_settings.dart';
import 'package:trip_manager_app/services/github_service.dart';
import 'package:trip_manager_app/services/booking_review_service.dart';

class BookingConfig extends GitHubService {
  BookingConfig() : super(settings: AppSettings());
  @override
  Future<GitHubFileResult> fetchFile(String path) async => GitHubFileResult(
    success: true, sha: 'config', content: jsonEncode({
      'endpoint': '${BookingReviewService.origin}/functions/v1/booking-request',
      'anonKey': 'header.${base64Url.encode(utf8.encode(jsonEncode({'role':'anon','ref':'vdxunrhcahgkwtzvjjdj'})))}.signature',
    }),
  );
}
class MemoryJourney implements JourneySessionStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> save(String? token) async { value = token; }
}

void main() {
  test('Journey restores after restart, retries expired access once and forgets on logout', () async {
    final store = MemoryJourney();
    var issued = 0;
    BookingReviewService open() => BookingReviewService(BookingConfig(), store: store,
      client: MockClient((request) async {
        if (request.url.path.endsWith('/logout')) return http.Response('', 204);
        if (request.url.path.endsWith('/token')) {
          if (issued > 0) {
            expect(jsonDecode(request.body), {'refresh_token': 'r$issued'});
          }
          issued++;
          return http.Response(jsonEncode({
            'access_token': 'a$issued', 'refresh_token': 'r$issued',
            'user': {'app_metadata': {'trip_manager_admin': true}},
          }), 200);
        }
        if (issued == 2) return http.Response('{}', 401);
        expect(request.headers['Authorization'], 'Bearer a3');
        return http.Response('[]', 200);
      }));
    final first = open();
    expect(await first.restore(), isFalse);
    await first.signIn('admin@example.com', 'example');
    first.dispose();
    expect(store.value, 'r1');
    final second = open();
    expect(await second.restore(), isTrue);
    await second.load();
    expect(store.value, 'r3');
    await second.signOut();
    expect(await second.restore(), isFalse);
    expect(second.signedIn, isFalse);
    second.dispose();
  });

  test('Temporary failure preserves refresh token and rejection clears it', () async {
    final store = MemoryJourney()..value = 'saved';
    var status = 503;
    final service = BookingReviewService(BookingConfig(), store: store,
      client: MockClient((_) async => http.Response('{}', status)));
    await expectLater(service.restore(), throwsStateError);
    expect(store.value, 'saved');
    status = 400;
    expect(await service.restore(), isFalse);
    expect(store.value, isNull);
    service.dispose();
  });

  test('analytics requires admin login and sends only aggregate filters', () async {
    final service=BookingReviewService(BookingConfig(),client:MockClient((request) async {
      if(request.url.path=='/auth/v1/token') return http.Response(jsonEncode({'access_token':'session','user':{'app_metadata':{'trip_manager_admin':true}}}),200);
      expect(request.url.path,'/rest/v1/rpc/twt_journey_report');
      expect(jsonDecode(request.body),{'p_start':'2026-10-01','p_end':'2026-10-21','p_trip':'theyyam','p_device':'mobile'});
      expect(request.headers['Authorization'],'Bearer session');
      return http.Response('{"sessions":12,"funnel":[]}',200);
    }));
    await expectLater(service.analytics(start:'2026-10-01',end:'2026-10-21'),throwsStateError);
    await service.signIn('admin@example.com','password');
    final result=await service.analytics(start:'2026-10-01',end:'2026-10-21',trip:'theyyam',device:'mobile');
    expect(result['sessions'],12);service.dispose();
  });
  test('GitHub access and a non-admin Supabase account cannot read bookings', () async {
    var calls = 0;
    final service = BookingReviewService(BookingConfig(), client: MockClient((request) async {
      calls++;
      expect(request.url.path, '/auth/v1/token');
      return http.Response(jsonEncode({'access_token':'session','user':{'app_metadata':{}}}), 200);
    }));
    await expectLater(service.load(), throwsStateError);
    expect(calls, 0);
    await expectLater(service.signIn('admin@example.com', 'password'), throwsStateError);
    expect(service.signedIn, false);
    await expectLater(service.load(), throwsStateError);
    expect(calls, 1);
    service.dispose();
  });
  test('admin session sends a leased manual review and expires on access denial', () async {
    var deny = false;
    var receiptChecked = false;
    final service = BookingReviewService(BookingConfig(), client: MockClient((request) async {
      if (request.url.path == '/auth/v1/token') return http.Response(jsonEncode({'access_token':'session','user':{'app_metadata':{'trip_manager_admin':true}}}), 200);
      expect(request.headers['Authorization'], 'Bearer session');
      if (deny) return http.Response('{}', 403);
      final body = jsonDecode(request.body);
      if (request.url.path.endsWith('twt_list_bookings')) {
        expect(body['p_search'], 'UPI123456'); expect(body['p_offset'], 50);
        return http.Response('[{"id":"demo","payment_reviewed_at":"2026-10-16T00:00:00Z"}]', 200);
      }
      if (request.url.path == '/rest/v1/rpc/twt_verify_receipt') {
        expect(body['p_amount'], 2500);
        expect(body['p_expected_at'], '2026-10-16T00:00:00Z');
        receiptChecked = true;
        return http.Response('{"saved":true}', 200);
      }
      expect(request.url.path, '/rest/v1/rpc/twt_confirm_review');
      expect(body['p_status'], 'verified');
      expect(body['p_expected_at'], '2026-10-16T00:00:00Z');
      expect(body['p_note'], 'Credit checked');
      return http.Response('{"saved":true}', 200);
    }));
    await service.signIn('admin@example.com','password');
    final rows = await service.load(search: 'UPI123456', offset: 50);
    await service.review(rows.single,'verified','Credit checked');
    await service.review(rows.single,'verified','Credit checked', received: 2500);
    expect(receiptChecked, true);
    deny = true;
    await expectLater(service.load(), throwsStateError);
    expect(service.signedIn, false);
    service.dispose();
  });
}
