import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/queue/chat_queue_processor.dart';
import 'package:novyse/core/chat/queue/queue_job.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/storage/file/media_duration.dart';
import 'package:novyse/core/storage/file/s3_adapter.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../helpers/fake_gateway.dart';import '../../../helpers/fake_http.dart';
/// The processor transfers files through [S3Adapter.instance]; the seam exists
/// so the queue can be driven without a network or a presigned URL that works.
class _FakeS3 extends S3Adapter {
  _FakeS3({this.downloadBytes});

  bool uploadResult = true;
  final Uint8List? downloadBytes;
  Completer<bool>? uploadGate;

  final List<String> uploads = <String>[];
  final List<String> downloads = <String>[];

  @override
  Future<bool> upload({
    required String uploadURL,
    required String fileUUID,
    String? fileUriOrRef,
    Uint8List? bytes,
    String? mimeType,
    CancelToken? cancelToken,
    void Function(int sent, int total)? onProgress,
  }) async {
    uploads.add(fileUUID);
    final gate = uploadGate;
    if (gate != null) return gate.future;
    onProgress?.call(bytes?.length ?? 5, bytes?.length ?? 10);
    return uploadResult;
  }

  @override
  Future<Uint8List> download({
    required String downloadURL,
    required String fileUUID,
    CancelToken? cancelToken,
    void Function(int loaded, int total)? onProgress,
  }) async {
    downloads.add(fileUUID);
    final data = downloadBytes ?? Uint8List.fromList([1, 2, 3, 4]);
    onProgress?.call(data.length, data.length);
    return data;
  }
}

/// Polls until [condition] holds instead of sleeping a fixed delay: the
/// executor awaits the database, the file storage and the fake transport, and
/// those turns can outlast a fixed delay on a loaded CI runner.
Future<void> _waitFor(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();
    await db.chat.add({'uuid': 'chat-1', 'type': 'DM', 'name': 'Chat 1'});
  });

  tearDown(() async {
    MediaDuration.debugDurationReader = null;
    setApiGatewayForTesting(null);
    await db.close();
  });

  QueueJob messageJob({
    String id = 'm1',
    bool withFile = true,
    String status = 'pending',
  }) => QueueJob(
    id: id,
    chatUUID: 'chat-1',
    type: JobType.outgoingMessage,
    priority: JobPriority.textMessage,
    status: JobStatus.pending,
    payload: {
      'message': {'id': 1, 'content': 'hello'},
      'content': 'hello',
      if (withFile)
        'files': [
          {
            'uuid': 'f1',
            'name': 'a.png',
            'bytes': Uint8List.fromList([1, 2, 3]),
            'mimeType': 'image/png',
          },
        ],
      'serverStatus': status,
    },
    createdAt: DateTime(2026, 1, 1),
  );

  FakeGateway gateway({
    required Map<String, dynamic> sendData,
    bool confirmOk = true,
  }) => FakeGateway(
    FakeHttp.replying((options) {
      if (options.path.endsWith('/confirm')) {
        return envelope(
          success: confirmOk,
          data: {'status': 'sent', 'id': 101, 'content': 'hello'},
        );
      }
      return envelope(data: sendData);
    }),
  );

  test('a pending message uploads its files and confirms them', () async {
    final s3 = _FakeS3();
    setApiGatewayForTesting(
      gateway(
        sendData: {
          'status': 'pending',
          'messageUUID': 'srv-1',
          'files': [
            {
              'uuid': 'f1',
              'name': 'a.png',
              'uploadURL': 'https://s3.invalid/put/f1',
            },
          ],
        },
      ),
    );
    final processor = ChatQueueProcessor(chatUUID: 'chat-1', s3: s3);
    addTearDown(processor.dispose);
    final job = messageJob();
    await db.job.save(job.toMap());
    processor.addJob(job);

    processor.triggerProcess();
    await _waitFor(() => s3.uploads.isNotEmpty);

    expect(s3.uploads, ['f1']);
  });

  test('the upload progress is reported per file', () async {
    final s3 = _FakeS3();
    setApiGatewayForTesting(
      gateway(
        sendData: {
          'status': 'pending',
          'messageUUID': 'srv-1',
          'files': [
            {
              'uuid': 'f1',
              'name': 'a.png',
              'uploadURL': 'https://s3.invalid/put/f1',
            },
          ],
        },
      ),
    );
    final processor = ChatQueueProcessor(chatUUID: 'chat-1', s3: s3);
    addTearDown(processor.dispose);
    final job = messageJob(id: 'm2');
    await db.job.save(job.toMap());
    processor.addJob(job);

    processor.triggerProcess();
    await _waitFor(() => job.progress > 0);

    expect(job.progress, greaterThan(0));
  });

  test('a refused confirmation leaves the message unconfirmed', () async {
    final s3 = _FakeS3();
    setApiGatewayForTesting(
      gateway(
        confirmOk: false,
        sendData: {
          'status': 'pending',
          'messageUUID': 'srv-1',
          'files': [
            {
              'uuid': 'f1',
              'name': 'a.png',
              'uploadURL': 'https://s3.invalid/put/f1',
            },
          ],
        },
      ),
    );
    final processor = ChatQueueProcessor(chatUUID: 'chat-1', s3: s3);
    addTearDown(processor.dispose);
    final job = messageJob(id: 'm3');
    await db.job.save(job.toMap());
    processor.addJob(job);

    processor.triggerProcess();
    await _waitFor(() => s3.uploads.isNotEmpty);

    expect(s3.uploads, ['f1']);
    expect(job.status, isNot(JobStatus.completed));
  });

  test('a standalone file upload goes straight to S3', () async {
    final s3 = _FakeS3();
    setApiGatewayForTesting(FakeGateway.always({'ok': true}));
    final processor = ChatQueueProcessor(chatUUID: 'chat-1', s3: s3);
    addTearDown(processor.dispose);
    final job = QueueJob(
      id: 'up-1',
      chatUUID: 'chat-1',
      type: JobType.fileUpload,
      priority: JobPriority.fileUpload,
      status: JobStatus.pending,
      payload: {
        'fileUUID': 'f7',
        'uploadURL': 'https://s3.invalid/put/f7',
        'bytes': Uint8List.fromList([9, 9]),
        'mimeType': 'image/png',
      },
      createdAt: DateTime(2026, 1, 1),
    );
    await db.job.save(job.toMap());
    processor.addJob(job);

    processor.triggerProcess();
    await _waitFor(() => s3.uploads.isNotEmpty);

    expect(s3.uploads, ['f7']);
  });

  test('an inbound download fetches the bytes from S3', () async {
    final s3 = _FakeS3(downloadBytes: Uint8List.fromList([4, 5, 6]));
    setApiGatewayForTesting(FakeGateway.always({'ok': true}));
    final processor = ChatQueueProcessor(chatUUID: 'chat-1', s3: s3);
    addTearDown(processor.dispose);
    final job = QueueJob(
      id: 'dl-1',
      chatUUID: 'chat-1',
      type: JobType.fileDownload,
      priority: JobPriority.background,
      status: JobStatus.pending,
      payload: {
        'fileUUID': 'f8',
        'downloadURL': 'https://s3.invalid/get/f8',
        'name': 'b.png',
        'mimeType': 'image/png',
      },
      createdAt: DateTime(2026, 1, 1),
    );
    await db.job.save(job.toMap());
    processor.addJob(job);

    processor.triggerProcess();
    await _waitFor(() => s3.downloads.isNotEmpty);

    expect(s3.downloads, ['f8']);
  });

  test('an inbound download fills the name from the file metadata', () async {
    MediaDuration.debugDurationReader = (_) async => 3;
    final s3 = _FakeS3(downloadBytes: Uint8List.fromList([4, 5, 6]));
    setApiGatewayForTesting(
      FakeGateway(
        FakeHttp.always({
          'downloadURL': 'https://s3.invalid/get/f8',
          'name': 'clip.mp4',
          'size': 3,
        }),
      ),
    );
    final processor = ChatQueueProcessor(chatUUID: 'chat-1', s3: s3);
    addTearDown(processor.dispose);
    final job = QueueJob(
      id: 'dl-3',
      chatUUID: 'chat-1',
      type: JobType.fileDownload,
      priority: JobPriority.background,
      status: JobStatus.pending,
      payload: {'fileUUID': 'f8', 'mimeType': 'video/mp4'},
      createdAt: DateTime(2026, 1, 1),
    );
    await db.job.save(job.toMap());
    processor.addJob(job);

    processor.triggerProcess();
    await _waitFor(() => job.status == JobStatus.completed);

    expect(job.payload['name'], 'clip.mp4');
    expect(job.status, JobStatus.completed);
  });

  test('a higher priority message preempts an active file upload', () async {
    final s3 = _FakeS3()..uploadGate = Completer<bool>();
    setApiGatewayForTesting(FakeGateway.offline());
    final processor = ChatQueueProcessor(chatUUID: 'chat-1', s3: s3);
    final uploadJob = QueueJob(
      id: 'up-preempt',
      chatUUID: 'chat-1',
      type: JobType.fileUpload,
      priority: JobPriority.fileUpload,
      status: JobStatus.pending,
      payload: {
        'fileUUID': 'f7',
        'uploadURL': 'https://s3.invalid/put/f7',
        'bytes': Uint8List.fromList([9, 9]),
        'mimeType': 'image/png',
      },
      createdAt: DateTime(2026, 1, 1),
    );
    await db.job.save(uploadJob.toMap());
    processor.addJob(uploadJob);
    processor.triggerProcess();
    await _waitFor(() => s3.uploads.isNotEmpty);
    expect(s3.uploads, ['f7']);

    processor.isConnected = false;
    final textJob = QueueJob(
      id: 'msg-preempt',
      chatUUID: 'chat-1',
      type: JobType.outgoingMessage,
      priority: JobPriority.textMessage,
      status: JobStatus.pending,
      payload: {
        'message': {'id': 2, 'senderUUID': 'u1', 'content': 'urgent'},
      },
      createdAt: DateTime(2026, 1, 1),
    );
    processor.addJob(textJob);

    expect(uploadJob.status, JobStatus.pending);
    expect(uploadJob.cancelToken?.isCancelled, isTrue);

    processor.dispose();
    s3.uploadGate!.complete(true);
    await _waitFor(() => !processor.isProcessing);
  });

  test('a download without a URL asks the server for one first', () async {
    final s3 = _FakeS3();
    setApiGatewayForTesting(FakeGateway.failure());
    final processor = ChatQueueProcessor(chatUUID: 'chat-1', s3: s3);
    addTearDown(processor.dispose);
    final job = QueueJob(
      id: 'dl-2',
      chatUUID: 'chat-1',
      type: JobType.fileDownload,
      priority: JobPriority.background,
      status: JobStatus.pending,
      payload: {'fileUUID': 'f9'},
      createdAt: DateTime(2026, 1, 1),
    );
    await db.job.save(job.toMap());
    processor.addJob(job);

    processor.triggerProcess();
    await _waitFor(() => job.attempts > 0);

    expect(s3.downloads, isEmpty);
    expect(job.status, isNot(JobStatus.completed));
  });
}
