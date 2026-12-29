import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/queue/chat_queue_processor.dart';
import 'package:novyse/core/chat/queue/queue_job.dart';
import 'package:novyse/core/chat/queue/queue_manager.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../helpers/event_collector.dart';import '../../../helpers/fake_gateway.dart';import '../../../helpers/fake_http.dart';
/// Covers the local side of the queue: pause, resume, cancel, dispose and the
/// offline short circuits that never reach the network.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late EventCollector bus;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();
    await db.chat.add({'uuid': 'chat-1', 'type': 'DM', 'name': 'Chat 1'});
    bus = EventCollector.start(
      namedEvents: const ['message:failed', 'message:update', 'message:new'],
    );
  });

  tearDown(() async {
    setApiGatewayForTesting(null);
    await bus.stop();
    await db.close();
  });

  QueueJob textJob(String id, {Map<String, dynamic>? payload}) => QueueJob(
    id: id,
    chatUUID: 'chat-1',
    type: JobType.outgoingMessage,
    priority: JobPriority.textMessage,
    status: JobStatus.pending,
    payload: payload ?? {'message': {'id': 1, 'content': 'hello'}},
    createdAt: DateTime(2026, 1, 1),
  );

  QueueJob fileJob(String id, {List<Map<String, dynamic>>? files}) => QueueJob(
    id: id,
    chatUUID: 'chat-1',
    type: JobType.fileUpload,
    priority: JobPriority.fileUpload,
    status: JobStatus.pending,
    payload: {
      'fileUUID': 'f1',
      'uploadURL': 'https://example.invalid/put/f1',
      'bytes': Uint8List.fromList([1, 2, 3]),
      'files': ?files,
      'content': '',
    },
    createdAt: DateTime(2026, 1, 1),
  );

  test('pauseJob parks the job in the database', () async {
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);
    final job = textJob('p1');
    await db.job.save(job.toMap());
    processor.addJob(job);

    expect(processor.pauseJob('p1'), isTrue);
    expect(job.status, JobStatus.paused);
    expect((await db.job.get('p1'))?['status'], JobStatus.paused.value);
  });

  test('pauseJob ignores an unknown id', () {
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);

    expect(processor.pauseJob('nope'), isFalse);
  });

  test('resumeAndModifyJob rewrites the content and requeues', () async {
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);
    final job = textJob(
      'r1',
      payload: {
        'content': 'old',
        'message': {'id': 1, 'content': 'old'},
      },
    );
    job.status = JobStatus.paused;
    await db.job.save(job.toMap());
    processor.addJob(job);
    // Offline: the requeued job must stay pending instead of being sent.
    processor.isConnected = false;

    expect(processor.resumeAndModifyJob('r1', 'new text'), isTrue);
    await bus.settle();
    expect(job.payload['content'], 'new text');
    expect((job.payload['message'] as Map)['content'], 'new text');
    expect(job.status, JobStatus.pending);
  });

  test('resumeAndModifyJob without content only requeues', () async {
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);
    final job = textJob('r2', payload: {'message': {'content': 'keep'}});
    job.status = JobStatus.paused;
    await db.job.save(job.toMap());
    processor.addJob(job);
    processor.isConnected = false;

    expect(processor.resumeAndModifyJob('r2'), isTrue);
    await bus.settle();
    expect(job.status, JobStatus.pending);
    expect(processor.resumeAndModifyJob('missing'), isFalse);
  });

  test('adding the same job twice replaces it', () {
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);

    processor.addJob(textJob('dup'));
    processor.addJob(textJob('dup'));

    expect(processor.jobs.length, 1);
  });

  test('jobs are sorted by priority and then by age', () {
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);

    final older = textJob('older');
    final newer = QueueJob(
      id: 'newer',
      chatUUID: 'chat-1',
      type: JobType.outgoingMessage,
      priority: JobPriority.textMessage,
      payload: {'message': {'content': 'x'}},
      createdAt: DateTime(2026, 1, 2),
    );
    final urgent = QueueJob(
      id: 'urgent',
      chatUUID: 'chat-1',
      type: JobType.fileUpload,
      priority: JobPriority.textMessage + 10,
      payload: {'fileUUID': 'f1', 'uploadURL': 'https://example.invalid/f1'},
      createdAt: DateTime(2026, 1, 3),
    );
    processor.addJob(newer);
    processor.addJob(older);
    processor.addJob(urgent);

    expect(processor.jobs.map((j) => j.id), ['urgent', 'older', 'newer']);
  });

  test('removeJob drops a queued job and its cancel token', () async {
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);
    processor.addJob(textJob('gone'));

    processor.removeJob('gone');

    expect(processor.jobs, isEmpty);
    expect(processor.currentJob, isNull);
  });

  test('dispose empties the queue and blocks later work', () async {
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    processor.addJob(textJob('d1'));

    processor.dispose();

    expect(processor.isDisposed, isTrue);
    expect(processor.jobs, isEmpty);
    processor.addJob(textJob('d2'));
    expect(processor.jobs, isEmpty);
    expect(processor.isProcessing, isFalse);
  });

  test('pauseProcessing disarms the retry timer', () async {
    setApiGatewayForTesting(FakeGateway(FakeHttp.failure('down')));
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);
    final job = textJob('retry-1');
    await db.job.save(job.toMap());
    processor.addJob(job);
    processor.triggerProcess();
    for (var i = 0; i < 5 && !processor.isWaitingRetry; i++) {
      await bus.settle();
    }

    expect(processor.isWaitingRetry, isTrue);

    processor.pauseProcessing();

    expect(processor.isWaitingRetry, isFalse);
    expect(processor.isProcessing, isFalse);
  });

  test('a 5xx failure is recorded as a server error and retried', () async {
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.replying(
          (options) => throw DioException.badResponse(
            statusCode: 503,
            requestOptions: options,
            response: Response(
              requestOptions: options,
              statusCode: 503,
              data: {'error': 'unavailable'},
            ),
          ),
        ),
      ),
    );
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);
    final job = textJob('srv-1');
    await db.job.save(job.toMap());
    processor.addJob(job);
    processor.triggerProcess();
    await bus.settle();

    // Still retryable, so the attempt is counted and the backoff armed.
    expect(job.status, JobStatus.pending);
    expect(job.attempts, 1);
    expect(processor.isWaitingRetry, isTrue);
  });

  test('a 429 stays retryable instead of failing', () async {
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.replying(
          (options) => throw DioException.badResponse(
            statusCode: 429,
            requestOptions: options,
            response: Response(
              requestOptions: options,
              statusCode: 429,
              data: {'error': 'slow down'},
            ),
          ),
        ),
      ),
    );
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);
    final job = textJob('rate-1');
    await db.job.save(job.toMap());
    processor.addJob(job);
    processor.triggerProcess();
    await bus.settle();

    expect(job.status, JobStatus.pending);
  });

  test('an offline message is stored locally and left pending', () async {
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);
    processor.isConnected = false;
    final job = textJob(
      'off-1',
      payload: {
        'message': {'id': 7, 'content': 'written offline', 'senderUUID': 'u1'},
      },
    );
    await db.job.save(job.toMap());
    processor.addJob(job);
    processor.triggerProcess();
    await bus.settle();

    expect(job.status, JobStatus.pending);
    expect((await db.job.get('off-1'))?['status'], JobStatus.pending.value);
    final stored = await db.message.get.by.id('chat-1', 0, 7);
    expect(stored?['content'], 'written offline');
  });

  test('an offline edit is left pending', () async {
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);
    processor.isConnected = false;
    final job = QueueJob(
      id: 'off-edit',
      chatUUID: 'chat-1',
      type: JobType.editMessage,
      priority: JobPriority.textMessage,
      payload: {
        'messageID': '7',
        'content': 'edited offline',
        'message': {'id': 7, 'content': 'old'},
      },
      createdAt: DateTime(2026, 1, 1),
    );
    await db.job.save(job.toMap());
    processor.addJob(job);
    processor.triggerProcess();
    await bus.settle();

    expect(job.status, JobStatus.pending);
  });

  test('an offline upload and download are left pending', () async {
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);
    processor.isConnected = false;

    final upload = fileJob('off-up');
    final download = QueueJob(
      id: 'off-dl',
      chatUUID: 'chat-1',
      type: JobType.fileDownload,
      priority: JobPriority.background,
      payload: {'fileUUID': 'f2', 'downloadURL': 'https://example.invalid/f2'},
      createdAt: DateTime(2026, 1, 1),
    );
    await db.job.save(upload.toMap());
    await db.job.save(download.toMap());
    processor.addJob(upload);
    processor.addJob(download);
    processor.triggerProcess();
    await bus.settle();

    expect(upload.status, JobStatus.pending);
    expect(download.status, JobStatus.pending);
  });

  test('cancelling a transfer drops the file from the payload', () async {
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);
    final job = textJob(
      'cancel-1',
      payload: {
        'content': 'keep this text',
        'files': [
          {'uuid': 'f1', 'name': 'a.png'},
          {'uuid': 'f2', 'name': 'b.png'},
        ],
        'message': {
          'content': 'keep this text',
          'files': [
            {'uuid': 'f1', 'name': 'a.png'},
            {'uuid': 'f2', 'name': 'b.png'},
          ],
        },
      },
    );
    job.status = JobStatus.paused;
    await db.job.save(job.toMap());
    processor.addJob(job);

    await processor.cancelFileTransfer('f1');
    await bus.settle();

    expect((job.payload['files'] as List).length, 1);
    expect(((job.payload['files'] as List).single as Map)['uuid'], 'f2');
    expect(bus.named('message:update'), isNotEmpty);
  });

  test('cancelling the last file of an empty message drops the job', () async {
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);
    final job = textJob(
      'cancel-2',
      payload: {
        'content': '   ',
        'files': [
          {'uuid': 'f9', 'name': 'only.png'},
        ],
      },
    );
    job.status = JobStatus.paused;
    await db.job.save(job.toMap());
    processor.addJob(job);

    await processor.cancelFileTransfer('f9');
    await bus.settle();

    expect(processor.jobs, isEmpty);
    expect(await db.job.get('cancel-2'), isNull);
    expect(bus.named('message:failed'), isNotEmpty);
  });

  test('a globally paused manager does not start the queue', () async {
    final manager = QueueManager.instance;
    addTearDown(manager.resumeAll);
    manager.pauseAll();

    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);
    final job = textJob('paused-1');
    await db.job.save(job.toMap());
    processor.addJob(job);
    processor.triggerProcess();

    expect(processor.isProcessing, isFalse);
    expect(job.status, JobStatus.pending);
  });

  test('an empty queue clears the running flag', () async {
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);

    processor.triggerProcess();
    await bus.settle();

    expect(processor.isProcessing, isFalse);
    expect(processor.currentJob, isNull);
  });
}
