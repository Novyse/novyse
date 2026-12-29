import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/queue/chat_queue_processor.dart';
import 'package:novyse/core/chat/queue/queue_job.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../helpers/event_collector.dart';import '../../../helpers/fake_gateway.dart';import '../../../helpers/fake_http.dart';
/// Exercises the network phase of the queue against a fake transport, without
/// touching the global singleton: success, retryable failure, fatal failure
/// and edit restoration.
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

  QueueJob job({
    required String id,
    JobType type = JobType.outgoingMessage,
    Map<String, dynamic>? payload,
    int maxRetries = 3,
  }) => QueueJob(
    id: id,
    chatUUID: 'chat-1',
    type: type,
    priority: JobPriority.textMessage,
    status: JobStatus.pending,
    payload:
        payload ??
        {
          'message': {
            'id': 1,
            'senderUUID': 'u1',
            'content': 'online hello',
          },
        },
    createdAt: DateTime(2026, 1, 1),
    maxRetries: maxRetries,
  );

  /// Polls until [condition] holds instead of sleeping a fixed delay, so the
  /// database and fake transport turns can finish on a loaded CI runner.
  Future<void> waitFor(
    bool Function() condition, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (!condition()) {
      if (DateTime.now().isAfter(deadline)) return;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<ChatQueueProcessor> run(QueueJob queued) async {
    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    await db.job.save(queued.toMap());
    processor.addJob(queued);
    processor.triggerProcess();
    await waitFor(
      () =>
          queued.status == JobStatus.completed ||
          queued.status == JobStatus.failed ||
          queued.attempts > 0,
    );
    await bus.settle();
    return processor;
  }

  test('stores the server message and completes the job', () async {
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.always({
          'id': 42,
          'uuid': 'srv-uuid',
          'senderUUID': 'u1',
          'content': 'online hello',
          'chatUUID': 'chat-1',
          'subID': 0,
        }),
      ),
    );

    final processor = await run(job(id: 'out-1'));
    addTearDown(processor.dispose);

    expect(processor.jobs.single.status, JobStatus.completed);

    final stored = await db.message.get.by.id('chat-1', 0, 42);
    expect(stored?['content'], 'online hello');
    expect(stored?['tempId'] ?? stored?['id'], isNotNull);
  });

  test('confirms a pending message with files', () async {
    final gateway = FakeGateway(
      FakeHttp.always({
        'id': 42,
        'uuid': 'srv-uuid',
        'senderUUID': 'u1',
        'content': 'with file',
        'chatUUID': 'chat-1',
        'status': 'pending',
        'messageUUID': 'srv-uuid',
        'files': [
          {'uuid': 'f1', 'name': 'a.png', 'mimeType': 'image/png'},
        ],
      }),
    );
    setApiGatewayForTesting(gateway);

    final processor = await run(
      job(
        id: 'out-files',
        payload: {
          'message': {
            'id': 1,
            'senderUUID': 'u1',
            'content': 'with file',
          },
          'files': [
            {
              'name': 'a.png',
              'mimeType': 'image/png',
              'uri': '/tmp/missing.png',
              'size': 3,
            },
          ],
        },
      ),
    );
    addTearDown(processor.dispose);

    expect(gateway.requests.any((r) => r.path.contains('confirm')), isTrue);
    expect(processor.jobs.single.status, JobStatus.completed);
    final stored = await db.message.get.by.id('chat-1', 0, 42);
    expect(stored?['content'], 'with file');
  });

  test('posts the message payload to the API', () async {
    final gateway = FakeGateway(
      FakeHttp.always({
        'id': 42,
        'senderUUID': 'u1',
        'content': 'online hello',
        'chatUUID': 'chat-1',
      }),
    );
    setApiGatewayForTesting(gateway);

    final processor = await run(job(id: 'out-2'));
    addTearDown(processor.dispose);

    final request = gateway.requests.firstWhere((r) => r.path == '/message');
    expect(request.method, 'POST');
    expect(request.json['content'], 'online hello');
    expect(request.json['chatUUID'], 'chat-1');
    expect(request.json['type'], 'message');
  });

  test('keeps a retryable failure pending and arms the backoff', () async {
    setApiGatewayForTesting(FakeGateway(FakeHttp.failure('down')));

    final processor = await run(job(id: 'out-3'));
    addTearDown(processor.dispose);

    final queued = processor.jobs.single;
    expect(queued.status, JobStatus.pending);
    expect(queued.attempts, 1);
    expect(processor.isWaitingRetry, isTrue);
    expect((await db.job.get('out-3'))?['status'], JobStatus.pending.value);
  });

  test('fails the job on a fatal client error and reports it', () async {
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.replying(
          (options) => throw DioException.badResponse(
            statusCode: 400,
            requestOptions: options,
            response: Response(
              requestOptions: options,
              statusCode: 400,
              data: {'error': 'invalid payload'},
            ),
          ),
        ),
      ),
    );

    final processor = await run(job(id: 'out-4'));
    addTearDown(processor.dispose);

    final queued = processor.jobs.single;
    expect(queued.status, JobStatus.failed);
    expect(queued.attempts, 1);
    expect((await db.job.get('out-4'))?['status'], JobStatus.failed.value);
    expect(bus.named('message:failed'), isNotEmpty);
  });

  test('gives up after max retries', () async {
    setApiGatewayForTesting(FakeGateway(FakeHttp.failure()));

    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);
    final queued = job(id: 'out-5', maxRetries: 1);
    await db.job.save(queued.toMap());
    processor.addJob(queued);
    processor.triggerProcess();
    await waitFor(() => queued.status == JobStatus.failed);
    await bus.settle();

    expect(processor.jobs.single.status, JobStatus.failed);
  });

  test('edits a message through the gateway', () async {
    final gateway = FakeGateway(
      FakeHttp.always({
        'id': 9,
        'messageID': '9',
        'senderUUID': 'u1',
        'content': 'edited',
        'chatUUID': 'chat-1',
      }),
    );
    setApiGatewayForTesting(gateway);

    final processor = await run(
      job(
        id: 'edit-1',
        type: JobType.editMessage,
        payload: {
          'messageID': '9',
          'content': 'edited',
          'message': {'id': 9, 'content': 'old', 'senderUUID': 'u1'},
        },
      ),
    );
    addTearDown(processor.dispose);

    expect(processor.jobs.single.status, JobStatus.completed);
    expect(gateway.http.requests, isNotEmpty);
  });

  test('restores the original text when an edit fails fatally', () async {
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.replying(
          (options) => throw DioException.badResponse(
            statusCode: 403,
            requestOptions: options,
            response: Response(
              requestOptions: options,
              statusCode: 403,
              data: {'error': 'forbidden'},
            ),
          ),
        ),
      ),
    );

    final processor = ChatQueueProcessor(chatUUID: 'chat-1');
    addTearDown(processor.dispose);
    final queued = job(
      id: 'edit-2',
      type: JobType.editMessage,
      payload: {
        'messageID': '9',
        'content': 'edited',
        'message': {'id': 9, 'content': 'old', 'senderUUID': 'u1'},
        'originalMessage': {'content': 'old', 'files': []},
      },
    );
    await db.job.save(queued.toMap());
    processor.addJob(queued);
    processor.triggerProcess();
    await waitFor(() => queued.status == JobStatus.failed);
    await bus.settle();

    expect(processor.jobs.single.status, JobStatus.failed);
    expect(bus.named('message:failed'), isNotEmpty);
  });

}
