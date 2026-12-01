import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/services/api/api_response.dart';

Response<dynamic> _response(Object? data) => Response<dynamic>(
  requestOptions: RequestOptions(path: '/test'),
  data: data,
);

void main() {
  group('isOk', () {
    test('is true only for an explicit success flag', () {
      expect(isOk(_response({'success': true, 'data': null})), isTrue);
      expect(isOk(_response({'success': false, 'data': null})), isFalse);
    });

    test('is false when the flag is missing or not a bool', () {
      expect(isOk(_response({'data': 1})), isFalse);
      expect(isOk(_response({'success': 'true'})), isFalse);
    });
  });

  group('responseData', () {
    test('returns the data field as-is', () {
      expect(responseData(_response({'success': true, 'data': {'a': 1}})), {
        'a': 1,
      });
      expect(
        responseData(_response({'success': true, 'data': [1, 2]})),
        [1, 2],
      );
    });

    test('returns null when the envelope carries no data', () {
      expect(responseData(_response({'success': true})), isNull);
    });
  });
}
