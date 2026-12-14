import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/models/app_settings.dart';
import 'package:trip_manager_app/services/github_service.dart';

void main() {
  test('show active mode and refuse retrying a superseded version', () async {
    final dio = Dio();
    final posts = <String>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          if (o.method == 'POST') posts.add(o.path);
          h.resolve(
            Response<dynamic>(
              requestOptions: o,
              statusCode: 200,
              data: o.path.endsWith('/jobs')
                  ? {
                      'jobs': [
                        {
                          'name': 'javascript-validation',
                          'conclusion': 'skipped',
                        },
                        {'name': 'Quick Publish', 'conclusion': 'success'},
                      ],
                    }
                  : {'sha': 'current'},
            ),
          );
        },
      ),
    );
    final service = GitHubService(settings: AppSettings(), dio: dio);
    expect(await service.publicationMode(10), 'Quick Publish');
    await expectLater(service.retryPublication(10, 'old'), throwsStateError);
    expect(posts, isEmpty);
    await service.retryPublication(10, 'current');
    expect(posts.single, endsWith('/actions/runs/10/rerun-failed-jobs'));
  });
}
