import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/logging/body_shape.dart';

void main() {
  test('an object reports its fields, presence and sizes', () {
    final shape = BodyShape.shape(<String, Object?>{
      'chatUUID': '6f1c2a4e-1d3b-4c5d-8e9f-0a1b2c3d4e5f',
      'content': 'hello',
      'attachments': <Object?>[1, 2],
      'replyTo': null,
      'edited': true,
    });

    expect(shape['type'], 'object');
    expect(shape['len'], 5);

    final fields = shape['fields']! as Map<String, Object?>;
    expect(fields['content'], <String, Object?>{
      'present': true,
      'type': 'string',
      'len': 5,
    });
    expect(fields['attachments'], <String, Object?>{
      'present': true,
      'type': 'array',
      'count': 2,
    });
    expect(fields['replyTo'], <String, Object?>{'present': false});
    expect(fields['edited'], <String, Object?>{
      'present': true,
      'type': 'bool',
    });
  });

  test('no value of the body is ever serialized', () {
    final shape = BodyShape.shape(<String, Object?>{
      'content': 'a private message',
      'caption': 'holiday photo',
    });

    final encoded = jsonEncode(shape);
    expect(encoded, isNot(contains('a private message')));
    expect(encoded, isNot(contains('holiday photo')));
  });

  test('the walk stops at three levels', () {
    final shape = BodyShape.shape(<String, Object?>{
      'a': <String, Object?>{
        'b': <String, Object?>{
          'c': <String, Object?>{'d': 'deep secret'},
        },
      },
    });

    final encoded = jsonEncode(shape);
    expect(encoded, isNot(contains('deep secret')));
    expect(encoded, isNot(contains('"d"')));

    final a =
        (shape['fields']! as Map<String, Object?>)['a']!
            as Map<String, Object?>;
    expect(a['type'], 'object');

    final b =
        (a['fields']! as Map<String, Object?>)['b']! as Map<String, Object?>;
    expect(b['type'], 'object');

    final c =
        (b['fields']! as Map<String, Object?>)['c']! as Map<String, Object?>;
    expect(c['type'], 'object');
    expect(c.containsKey('fields'), isFalse);
  });

  test('an object is capped at 40 fields', () {
    final body = <String, Object?>{for (var i = 0; i < 50; i++) 'field$i': i};

    final fields = BodyShape.shape(body)['fields']! as Map<String, Object?>;
    expect(fields.length, BodyShape.maxKeys);
  });

  test('a non-object top-level body reports only its type', () {
    expect(BodyShape.shape('hello'), <String, Object?>{
      'type': 'string',
      'len': 5,
    });
    expect(BodyShape.shape(null), <String, Object?>{'type': 'null'});
  });
}
