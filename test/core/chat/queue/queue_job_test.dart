import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/queue/queue_job.dart';

QueueJob _job({
  JobType type = JobType.outgoingMessage,
  Map<String, dynamic> payload = const {'content': 'hello'},
}) => QueueJob(
  id: 'job-1',
  chatUUID: 'chat-1',
  subID: 2,
  type: type,
  payload: payload,
);

void main() {
  group('JobStatus', () {
    test('parses every value case-insensitively', () {
      expect(JobStatus.fromString('completed'), JobStatus.completed);
      expect(JobStatus.fromString('PROCESSING'), JobStatus.processing);
      expect(JobStatus.fromString('Paused'), JobStatus.paused);
    });

    test('defaults to pending for null and unknown values', () {
      expect(JobStatus.fromString(null), JobStatus.pending);
      expect(JobStatus.fromString('DONE'), JobStatus.pending);
    });
  });

  group('JobType', () {
    test('parses every value case-insensitively', () {
      expect(JobType.fromString('file_upload'), JobType.fileUpload);
      expect(JobType.fromString('EDIT_MESSAGE'), JobType.editMessage);
    });

    test('defaults to outgoing message for null and unknown values', () {
      expect(JobType.fromString(null), JobType.outgoingMessage);
      expect(JobType.fromString('SOMETHING'), JobType.outgoingMessage);
    });
  });

  group('QueueJob defaults and flags', () {
    test('uses the documented defaults', () {
      final job = _job();

      expect(job.status, JobStatus.pending);
      expect(job.priority, JobPriority.fileUpload);
      expect(job.maxRetries, 5);
      expect(job.progress, 0);
      expect(job.attempts, 0);
      expect(job.cancelToken, isNull);
      expect(job.createdAt, isNotNull);
      expect(job.updatedAt, isNotNull);
    });

    test('reports its status through the is* getters', () {
      final job = _job();

      expect(job.isPending, isTrue);
      expect(job.isProcessing, isFalse);

      job.status = JobStatus.processing;
      expect(job.isProcessing, isTrue);

      job.status = JobStatus.paused;
      expect(job.isPaused, isTrue);

      job.status = JobStatus.completed;
      expect(job.isCompleted, isTrue);

      job.status = JobStatus.failed;
      expect(job.isFailed, isTrue);
    });
  });

  group('sanitizePayload', () {
    test('drops binary bytes when a local uri is present', () {
      final sanitized =
          QueueJob.sanitizePayload({
                'uri': 'file:///tmp/a.png',
                'bytes': Uint8List.fromList([1, 2, 3]),
                'name': 'a.png',
              })
              as Map<String, dynamic>;

      expect(sanitized['bytes'], isNull);
      expect(sanitized['uri'], 'file:///tmp/a.png');
      expect(sanitized['name'], 'a.png');
    });

    test('drops binary bytes when a local path is present', () {
      final sanitized =
          QueueJob.sanitizePayload({
                'path': '/tmp/a.png',
                'bytes': Uint8List.fromList([1, 2, 3]),
              })
              as Map<String, dynamic>;

      expect(sanitized['bytes'], isNull);
    });

    test('turns loose binary bytes into plain integers', () {
      expect(
        QueueJob.sanitizePayload(Uint8List.fromList([1, 2])),
        [1, 2],
      );
    });

    test('walks nested maps and lists', () {
      final sanitized =
          QueueJob.sanitizePayload({
                'files': [
                  {'uri': '/tmp/a', 'bytes': Uint8List.fromList([1])},
                ],
              })
              as Map<String, dynamic>;

      final file = (sanitized['files'] as List).single as Map;
      expect(file['bytes'], isNull);
      expect(file['uri'], '/tmp/a');
    });

    test('keeps encodable scalars untouched', () {
      expect(QueueJob.sanitizePayload('text'), 'text');
      expect(QueueJob.sanitizePayload(7), 7);
      expect(QueueJob.sanitizePayload(null), isNull);
    });
  });

  group('serialization', () {
    test('round-trips through toMap and fromMap', () {
      final createdAt = DateTime.utc(2026, 2, 3, 4, 5, 6);
      final updatedAt = DateTime.utc(2026, 2, 3, 4, 6, 7);
      final job = QueueJob(
        id: 'job-9',
        chatUUID: 'chat-9',
        subID: 3,
        type: JobType.fileUpload,
        priority: JobPriority.urgent,
        status: JobStatus.failed,
        payload: {'name': 'photo.png', 'size': 12},
        progress: 0.4,
        attempts: 2,
        maxRetries: 8,
        errorMessage: 'boom',
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

      final map = job.toMap();
      final restored = QueueJob.fromMap(map);

      expect(map['job_type'], 'FILE_UPLOAD');
      expect(map['status'], 'FAILED');
      expect(map['payload'], isA<String>());

      expect(restored.id, 'job-9');
      expect(restored.chatUUID, 'chat-9');
      expect(restored.subID, 3);
      expect(restored.type, JobType.fileUpload);
      expect(restored.priority, JobPriority.urgent);
      expect(restored.status, JobStatus.failed);
      expect(restored.payload, {'name': 'photo.png', 'size': 12});
      expect(restored.progress, 0.4);
      expect(restored.attempts, 2);
      expect(restored.maxRetries, 8);
      expect(restored.errorMessage, 'boom');
      expect(restored.createdAt, createdAt);
      expect(restored.updatedAt, updatedAt);
    });

    test('fromMap accepts a map payload and camelCase keys', () {
      final job = QueueJob.fromMap({
        'id': 'job-2',
        'chatUUID': 'chat-2',
        'subID': 4,
        'job_type': 'EDIT_MESSAGE',
        'payload': {'content': 'edited'},
      });

      expect(job.chatUUID, 'chat-2');
      expect(job.subID, 4);
      expect(job.type, JobType.editMessage);
      expect(job.payload, {'content': 'edited'});
      expect(job.priority, JobPriority.fileUpload);
    });

    test('fromMap tolerates a corrupt payload and missing fields', () {
      final job = QueueJob.fromMap({'payload': '{not json'});

      expect(job.payload, isEmpty);
      expect(job.id, '');
      expect(job.chatUUID, '');
      expect(job.subID, 0);
      expect(job.status, JobStatus.pending);
      expect(job.progress, 0);
      expect(job.maxRetries, 5);
    });

    test('toMap strips bytes from the payload', () {
      final job = _job(
        payload: {
          'uri': '/tmp/voice.m4a',
          'bytes': Uint8List.fromList([9, 9]),
        },
      );

      final decoded =
          jsonDecode(job.toMap()['payload'] as String) as Map<String, dynamic>;

      expect(decoded['bytes'], isNull);
      expect(decoded['uri'], '/tmp/voice.m4a');
    });
  });

  group('copyWith', () {
    test('replaces only the supplied fields', () {
      final original = _job();
      final copy = original.copyWith(
        status: JobStatus.completed,
        progress: 1,
        errorMessage: null,
      );

      expect(copy.id, original.id);
      expect(copy.chatUUID, original.chatUUID);
      expect(copy.type, original.type);
      expect(copy.status, JobStatus.completed);
      expect(copy.progress, 1);
      expect(copy.errorMessage, isNull);
      expect(copy.attempts, original.attempts);
    });

    test('keeps the current error message when none is supplied', () {
      final job = _job().copyWith(errorMessage: 'boom');
      final copy = job.copyWith(attempts: 3);

      expect(copy.errorMessage, 'boom');
      expect(copy.attempts, 3);
    });
  });
}
