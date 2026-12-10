import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase db;
  late QueueJobRepository repo;

  setUp(() async {
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();
    repo = QueueJobRepository(db.message.db);
  });

  tearDown(() async {
    await db.close();
  });

  Map<String, dynamic> job(
    String id, {
    String chat = 'chat-1',
    String type = 'MESSAGE',
    String status = 'PENDING',
    Object? payload = const {'text': 'hello'},
  }) => {
    'id': id,
    'chat_uuid': chat,
    'job_type': type,
    'status': status,
    'payload': payload,
  };

  test('the repository guard throws without a database', () async {
    final guarded = QueueJobRepository();

    expect(() => guarded.db, throwsStateError);
    expect(await guarded.save({'id': 'job-1'}), isFalse);
    expect(await guarded.updateStatus('job-1', 'DONE'), isFalse);
    expect(await guarded.updatePayload('job-1', const {}), isFalse);
    expect(await guarded.get('job-1'), isNull);
    expect(await guarded.getPendingJobs(), isEmpty);
    expect(await guarded.getByChat('chat-1'), isEmpty);
    expect(await guarded.delete('job-1'), isFalse);
    expect(await guarded.resetProcessingToPending(), isFalse);
    expect(await guarded.clearCompleted(), 0);
  });

  group('save and get', () {
    test('round-trips a map payload', () async {
      expect(await repo.save(job('job-1')), isTrue);

      final stored = await repo.get('job-1');
      expect(stored, isNotNull);
      expect(stored!['chat_uuid'], 'chat-1');
      expect(stored['job_type'], 'MESSAGE');
      expect(stored['payload'], {'text': 'hello'});
    });

    test('fills the defaults', () async {
      await repo.save(job('job-2'));

      final stored = await repo.get('job-2');
      expect(stored!['priority'], 10);
      expect(stored['max_retries'], 5);
      expect(stored['attempts'], 0);
      expect(stored['progress'], 0.0);
      expect(stored['sub_id'], 0);
      expect(stored['status'], 'PENDING');
    });

    test('accepts the camelCase aliases', () async {
      await repo.save({
        'id': 'job-3',
        'chatUUID': 'chat-9',
        'subID': 4,
        'jobType': 'EDIT',
        'maxRetries': 2,
        'errorMessage': 'boom',
      });

      final stored = await repo.get('job-3');
      expect(stored!['chat_uuid'], 'chat-9');
      expect(stored['sub_id'], 4);
      expect(stored['job_type'], 'EDIT');
      expect(stored['max_retries'], 2);
      expect(stored['error_message'], 'boom');
    });

    test('keeps a string payload and decodes it', () async {
      await repo.save(job('job-4', payload: '{"b":2}'));
      await repo.save(job('job-5', payload: 'not json'));

      expect((await repo.get('job-4'))!['payload'], {'b': 2});
      expect((await repo.get('job-5'))!['payload'], <String, dynamic>{});
    });

    test('returns null for a missing job', () async {
      expect(await repo.get('missing'), isNull);
    });

    test('fails when a required column is missing', () async {
      expect(await repo.save({'id': 'job-6'}), isFalse);
    });
  });

  test('updates status, progress, error and attempts', () async {
    await repo.save(job('job-7'));

    expect(
      await repo.updateStatus(
        'job-7',
        'PAUSED',
        progress: 0.75,
        errorMessage: 'retry later',
        attempts: 3,
      ),
      isTrue,
    );

    final stored = await repo.get('job-7');
    expect(stored!['status'], 'PAUSED');
    expect(stored['progress'], 0.75);
    expect(stored['error_message'], 'retry later');
    expect(stored['attempts'], 3);
  });

  test('updates the payload', () async {
    await repo.save(job('job-8', payload: {'text': 'old'}));

    expect(await repo.updatePayload('job-8', {'text': 'new'}), isTrue);

    expect((await repo.get('job-8'))!['payload'], {'text': 'new'});
  });

  test('loads the pending, processing and paused jobs', () async {
    await repo.save(job('p', chat: 'chat-1'));
    await repo.save(job('r', chat: 'chat-2', status: 'PROCESSING'));
    await repo.save(job('h', chat: 'chat-1', status: 'PAUSED'));
    await repo.save(job('c', chat: 'chat-1', status: 'COMPLETED'));

    final all = await repo.getPendingJobs();
    final scoped = await repo.getPendingJobs(chatUUID: 'chat-1');

    expect(all.map((j) => j['id']).toSet(), {'p', 'r', 'h'});
    expect(scoped.map((j) => j['id']).toSet(), {'p', 'h'});
  });

  test('loads every job of one chat', () async {
    await repo.save(job('a'));
    await repo.save(job('b'));
    await repo.save(job('c', chat: 'chat-2'));

    final jobs = await repo.getByChat('chat-1');

    expect(jobs.map((j) => j['id']).toSet(), {'a', 'b'});
  });

  test('deletes a job', () async {
    await repo.save(job('job-9'));

    expect(await repo.delete('job-9'), isTrue);
    expect(await repo.get('job-9'), isNull);
  });

  test('resets processing jobs to pending', () async {
    await repo.save(job('x', status: 'PROCESSING'));
    await repo.save(job('y', status: 'COMPLETED'));

    expect(await repo.resetProcessingToPending(), isTrue);

    expect((await repo.get('x'))!['status'], 'PENDING');
    expect((await repo.get('y'))!['status'], 'COMPLETED');
  });

  test('clears the completed jobs', () async {
    await repo.save(job('x', status: 'COMPLETED'));
    await repo.save(job('y'));

    expect(await repo.clearCompleted(), 1);
    expect(await repo.get('x'), isNull);
    expect(await repo.get('y'), isNotNull);
  });
}
