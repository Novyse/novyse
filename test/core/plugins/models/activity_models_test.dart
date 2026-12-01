import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/plugins/models/activity_event.dart';
import 'package:novyse/core/plugins/models/activity_instance.dart';
import 'package:novyse/core/plugins/models/plugin_entry.dart';

ActivityInstance _instance({List<ActivityEvent> events = const []}) =>
    ActivityInstance(
      instanceId: 'inst-1',
      slug: 'paint',
      version: '1.0.0',
      startedBy: 'user-1_session-1',
      startedAt: 1000,
      seq: events.isEmpty ? 0 : events.last.seq,
      truncated: false,
      bundle: const PluginBundle(
        downloadUrl: '',
        entryUrl: '',
        sha256: '',
        sizeBytes: 0,
        capabilities: [],
        channels: [],
        manifestUrl: '',
      ),
      events: events,
    );

ActivityEvent _event(int seq) => ActivityEvent(
  seq: seq,
  sender: 'user-1_session-1',
  ts: 1000 + seq,
  type: 'STATE',
);

void main() {
  group('ActivityEvent', () {
    test('parses a full payload', () {
      final event = ActivityEvent.fromJson({
        'seq': 4,
        'sender': 'user_session',
        'ts': 1735689600000,
        'type': 'DRAW',
        'data': {'x': 1},
      });

      expect(event.seq, 4);
      expect(event.sender, 'user_session');
      expect(event.ts, 1735689600000);
      expect(event.type, 'DRAW');
      expect(event.data, {'x': 1});
    });

    test('defaults missing fields', () {
      final event = ActivityEvent.fromJson(const {});

      expect(event.seq, 0);
      expect(event.ts, 0);
      expect(event.sender, '');
      expect(event.type, '');
      expect(event.data, isNull);
    });

    test('omits a null data payload when serialized', () {
      expect(_event(1).toJson().containsKey('data'), isFalse);
      expect(
        const ActivityEvent(
          seq: 1,
          sender: 's',
          ts: 2,
          type: 'STATE',
          data: {'a': 1},
        ).toJson()['data'],
        {'a': 1},
      );
    });
  });

  group('ActivityInstance', () {
    test('parses a snapshot with its event log', () {
      final instance = ActivityInstance.fromJson({
        'instanceId': 'inst-9',
        'slug': 'paint',
        'version': '2.0.0',
        'startedBy': 'u1_s1',
        'startedAt': 500,
        'seq': 3,
        'truncated': true,
        'events': [
          {'seq': 1, 'sender': 'u1_s1', 'ts': 501, 'type': 'STATE'},
          {'seq': 3, 'sender': 'u1_s1', 'ts': 503, 'type': 'STATE'},
        ],
      });

      expect(instance.instanceId, 'inst-9');
      expect(instance.slug, 'paint');
      expect(instance.version, '2.0.0');
      expect(instance.startedBy, 'u1_s1');
      expect(instance.startedAt, 500);
      expect(instance.seq, 3);
      expect(instance.truncated, isTrue);
      expect(instance.events.map((e) => e.seq), [1, 3]);
      expect(instance.bundle.entryUrl, '');
    });

    test('ignores malformed event entries and a non-map bundle', () {
      final instance = ActivityInstance.fromJson({
        'events': ['nope', 42, {'seq': 2}],
        'bundle': 'invalid',
      });

      expect(instance.events, hasLength(1));
      expect(instance.events.single.seq, 2);
      expect(instance.truncated, isFalse);
      expect(instance.bundle.downloadUrl, '');
    });

    test('defaults every missing field', () {
      final instance = ActivityInstance.fromJson(const {});

      expect(instance.instanceId, '');
      expect(instance.slug, '');
      expect(instance.version, '');
      expect(instance.startedAt, 0);
      expect(instance.seq, 0);
      expect(instance.events, isEmpty);
    });

    test('copyWith replaces only the supplied log fields', () {
      final original = _instance(events: [_event(1)]);
      final copy = original.copyWith(truncated: true);

      expect(copy.instanceId, original.instanceId);
      expect(copy.slug, original.slug);
      expect(copy.truncated, isTrue);
      expect(copy.events, original.events);
    });

    test('appends a new event and advances the sequence', () {
      final instance = _instance(events: [_event(1)]);
      final next = instance.withEvent(_event(2));

      expect(next.events.map((e) => e.seq), [1, 2]);
      expect(next.seq, 2);
    });

    test('ignores an event already in the log', () {
      final instance = _instance(events: [_event(1)]);
      final next = instance.withEvent(_event(1));

      expect(identical(next, instance), isTrue);
      expect(next.events, hasLength(1));
    });

    test('appends into an empty log', () {
      final next = _instance().withEvent(_event(5));

      expect(next.events.single.seq, 5);
      expect(next.seq, 5);
    });
  });
}
