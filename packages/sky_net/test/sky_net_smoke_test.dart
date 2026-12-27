import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';

void main() {
  test(
    'the sky_net barrel resolves from the workspace',
    () => expect(SkyNetPackage.name, 'sky_net'),
  );

  test('the barrel gives isTransientOutage and retryAfterOfResponse', () {
    final options = RequestOptions(path: '/x');
    expect(
      isTransientOutage(
        DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      ),
      isTrue,
    );
    expect(
      retryAfterOfResponse(
        Response<dynamic>(
          requestOptions: options,
          statusCode: 429,
          headers: Headers.fromMap({
            'retry-after': ['3'],
          }),
        ),
      ),
      const Duration(seconds: 3),
    );
  });
}
