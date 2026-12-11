import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/logging/redactor.dart';

void main() {
  test('only allowlisted keys are kept', () {
    final out = Redactor.redact(<String, Object?>{
      'token': 'super-secret',
      'content': 'hello',
      'email': 'person@example.com',
      'status': 200,
    });

    expect(out, <String, Object?>{'status': 200});
    expect(jsonEncode(out), isNot(contains('super-secret')));
    expect(jsonEncode(out), isNot(contains('hello')));
    expect(jsonEncode(out), isNot(contains('person@example.com')));
  });

  test('a non-allowlisted key is dropped at any nesting level', () {
    final out = Redactor.redact(<String, Object?>{
      'http': <String, Object?>{
        'headers': <String, Object?>{
          'authorization': 'Bearer abc.def.ghi',
          'accept': 'application/json',
        },
      },
    });

    final headers = (out['http']! as Map)['headers']! as Map;
    expect(headers['accept'], 'application/json');
    expect(headers.containsKey('authorization'), isFalse);
    expect(jsonEncode(out), isNot(contains('Bearer')));
  });

  test('technical identifiers are preserved', () {
    final out = Redactor.redact(<String, Object?>{
      'chatUUID': '6f1c2a4e-1d3b-4c5d-8e9f-0a1b2c3d4e5f',
      'messageID': 'msg_01J8Z3',
      'fileUUID': 'file_9a8b',
      'chatRef': 'c_7d2a',
    });

    expect(out['chatUUID'], '6f1c2a4e-1d3b-4c5d-8e9f-0a1b2c3d4e5f');
    expect(out['messageID'], 'msg_01J8Z3');
    expect(out['fileUUID'], 'file_9a8b');
    expect(out['chatRef'], 'c_7d2a');
  });

  test('an allowlisted key whose value is not a token is dropped', () {
    final out = Redactor.redact(<String, Object?>{
      'displayName': 'Mario Rossi',
      'reason': 'Mario Rossi',
    });

    expect(out, isEmpty);
  });

  test('an array keeps the count, not the items', () {
    final out = Redactor.redact(<String, Object?>{
      'http': <String, Object?>{
        'headers': <String, Object?>{
          'accept': <Object?>['secret.pdf', 'other.pdf'],
        },
      },
    });

    final headers = (out['http']! as Map)['headers']! as Map;
    expect(headers['accept'], <String, Object?>{'count': 2});
  });

  test('a body shape passes through unchanged', () {
    final out = Redactor.redact(<String, Object?>{
      'request': <String, Object?>{
        'type': 'object',
        'len': 1,
        'fields': <String, Object?>{
          'content': <String, Object?>{
            'present': true,
            'type': 'string',
            'len': 17,
          },
        },
      },
    });

    final request = out['request']! as Map<String, Object?>;
    final fields = request['fields']! as Map<String, Object?>;
    expect(fields['content'], <String, Object?>{
      'present': true,
      'type': 'string',
      'len': 17,
    });
  });

  test('a deeper object is dropped instead of walked', () {
    final out = Redactor.redact(<String, Object?>{
      'a': <String, Object?>{
        'b': <String, Object?>{
          'c': <String, Object?>{'content': 'too deep to keep'},
        },
      },
    });

    expect(out, isEmpty);
  });

  test('scrubText removes emails, bearers and secret pairs', () {
    final text = Redactor.scrubText(
      'failed for person@example.com with Bearer abc.def password=hunter2',
    );

    expect(text, isNot(contains('person@example.com')));
    expect(text, isNot(contains('abc.def')));
    expect(text, isNot(contains('hunter2')));
    expect(text, contains('<email>'));
    expect(text, contains('<redacted>'));
  });

  test('scrubUrl drops the query and the fragment', () {
    expect(
      Redactor.scrubUrl('/chat/messages?limit=20&q=secret'),
      '/chat/messages',
    );
    expect(
      Redactor.scrubUrl('https://api.novyse.com/file?token=abc#part'),
      'https://api.novyse.com/file',
    );
  });

  test('scrubStack removes absolute filesystem paths', () {
    final stack = StackTrace.fromString(
      '#0 main (/home/user/novyse/lib/main.dart:12:3)\n'
      '#1 run (package:novyse/core/logging/log.dart:9:1)',
    );
    final scrubbed = Redactor.scrubStack(stack);

    expect(scrubbed, contains('main.dart:12:3'));
    expect(scrubbed, isNot(contains('/home/user')));
    expect(scrubbed, contains('package:novyse/core/logging/log.dart'));
  });

  test('redact never returns a value from a denied key', () {
    final out = Redactor.redact(<String, Object?>{
      'draft': 'text I have not sent',
      'sdp': 'v=0\r\no=- 123 2 IN IP4 127.0.0.1',
      'phone': '+39 333 1234567',
      'otp': '483920',
    });

    final encoded = jsonEncode(out);
    expect(encoded, isNot(contains('text I have not sent')));
    expect(encoded, isNot(contains('127.0.0.1')));
    expect(encoded, isNot(contains('1234567')));
    expect(encoded, isNot(contains('483920')));
  });
}
