import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/logging/log_console.dart';
import 'package:novyse/core/logging/log_level.dart';
import 'package:novyse/core/logging/log_record.dart';

void main() {
  test('formats one readable line without build or session noise', () {
    final line = LogConsole.format(
      LogRecord(
        seq: 1,
        timestamp: DateTime.utc(2026, 12, 11, 15, 25, 7, 249),
        level: LogLevel.info,
        event: 'http.response',
        message: 'POST /user/update 200',
        data: <String, Object?>{
          'http': <String, Object?>{
            'method': 'POST',
            'status': 200,
            'durationMs': 206,
            'retryable': false,
          },
          'request': <String, Object?>{'type': 'object', 'len': 3},
        },
        app: <String, Object?>{'version': '1.2.3'},
        session: <String, Object?>{'appSessionId': 'deadbeef'},
      ),
    );

    expect(line, contains('INFO'));
    expect(line, contains('http.response'));
    expect(line, contains('POST /user/update 200'));
    expect(line, contains('status=200'));
    expect(line, contains('durationMs=206'));
    expect(line, contains('request={2}'));
    expect(line, isNot(contains('1.2.3')));
    expect(line, isNot(contains('deadbeef')));
  });

  test('appends the error type and message', () {
    final line = LogConsole.format(
      LogRecord(
        seq: 2,
        timestamp: DateTime.utc(2026, 12, 11, 15, 25, 8),
        level: LogLevel.error,
        event: 'http.error',
        message: 'GET /me failed',
        err: <String, Object?>{
          'type': 'DioException',
          'msg': 'connection timeout',
        },
      ),
    );

    expect(line, contains('ERROR'));
    expect(line, contains('error=DioException: connection timeout'));
  });
}
