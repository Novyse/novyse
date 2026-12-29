import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novyse/core/chat/queue/chat_queue_processor.dart';
import 'package:novyse/core/chat/queue/queue_job.dart';
import 'package:novyse/core/events/global_event_emitter.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/app/network_store.dart';
import 'package:novyse/core/stores/status/status_message_type.dart';
import 'package:novyse/core/stores/status/status_store.dart';

/// Central manager orchestrating per-chat queues, app startup recovery, and network state.
class QueueManager {
  QueueManager._();
  static final QueueManager instance = QueueManager._();

  final Map<String, ChatQueueProcessor> _processors = {};
  bool _initialized = false;
  bool _isConnected = true;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  Ref? _ref;

  // Circuit breaker state
  bool _isGlobalPaused = false;
  int _serverErrorCount = 0;
  DateTime? _windowStart;
  Timer? _cooldownTimer;

  int serverErrorThreshold = 3;
  Duration serverErrorWindow = const Duration(seconds: 60);
  Duration serverErrorCooldown = const Duration(seconds: 30);

  bool get isConnected => _isConnected;
  bool get isInitialized => _initialized;
  bool get isGlobalPaused => _isGlobalPaused;
  int get serverErrorCount => _serverErrorCount;
  Ref? get ref => _ref;

  /// Attaches Riverpod [Ref] for accessing global providers such as [statusProvider].
  void attachRef(Ref ref) {
    _ref = ref;
  }

  /// Displays a global status error notification via [statusProvider].
  void showStatusError(
    String message, {
    String? title,
    VoidCallback? onRetry,
    Duration timeout = const Duration(seconds: 6),
  }) {
    if (_ref != null) {
      try {
        _ref!
            .read(statusProvider.notifier)
            .setApiError(
              message,
              title: title,
              onRetry: onRetry,
              timeout: timeout,
            );
      } catch (e) {
        AppLog.warn(LogEvents.chatQueue, message: 'status error display failed', err: e);
      }
    }
  }

  /// Records a server error (HTTP 5xx). If errors exceed [serverErrorThreshold]
  /// within [serverErrorWindow], trips the circuit breaker and halts all active queues across the app.
  void recordServerError(int? statusCode) {
    if (statusCode == null || statusCode < 500) return;

    final now = DateTime.now();
    if (_windowStart == null || now.difference(_windowStart!) > serverErrorWindow) {
      _windowStart = now;
      _serverErrorCount = 0;
    }

    _serverErrorCount++;
    AppLog.warn(LogEvents.chatQueue, message: 'server error recorded', data: <String, Object?>{'status': statusCode, 'count': _serverErrorCount});

    if (_serverErrorCount >= serverErrorThreshold && !_isGlobalPaused) {
      pauseAll();
    }
  }

  /// Records a successful message/file operation, resetting the consecutive server error counter.
  void recordSuccess() {
    _serverErrorCount = 0;
    _windowStart = null;
  }

  /// Halts all active queues across the entire application due to critical server errors.
  void pauseAll() {
    if (_isGlobalPaused) return;
    _isGlobalPaused = true;
    AppLog.error(LogEvents.chatQueue, message: 'queues halted: critical server errors');

    for (final processor in _processors.values) {
      processor.pauseProcessing();
    }

    if (_ref != null) {
      try {
        _ref!.read(statusProvider.notifier).showStatus(
          StatusItem(
            id: 'server_degraded',
            source: StatusSource.apiGateway,
            type: StatusMessageType.danger,
            title: 'Server Error',
            content: const [
              'Multiple server errors detected. Message sending paused.',
            ],
            actionLabel: 'Retry',
            onAction: resumeAll,
            closable: true,
            timeout: serverErrorCooldown,
          ),
        );
      } catch (e) {
        AppLog.warn(LogEvents.chatQueue, message: 'server error display failed', err: e);
      }
    }

    // Auto-resume after cooldown period
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer(serverErrorCooldown, () {
      AppLog.info(LogEvents.chatQueue, message: 'cooldown elapsed, auto-resume');
      resumeAll();
    });
  }

  /// Resumes all paused chat queues and clears degraded server status.
  void resumeAll() {
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
    _serverErrorCount = 0;
    _windowStart = null;
    _isGlobalPaused = false;

    if (_ref != null) {
      try {
        _ref!.read(statusProvider.notifier).dismissStatus('server_degraded');
      } catch (_) {}
    }

    AppLog.info(LogEvents.chatQueue, message: 'queues resumed');
    _triggerAllProcessors();
  }

  /// Initializes the QueueManager, recovering unfinished jobs from SQLite.
  Future<void> initialize({Ref? ref, bool listenToConnectivity = true}) async {
    if (_initialized) return;
    if (!AppDatabase.instance.isOpen) {
      AppLog.warn(LogEvents.chatQueue, message: 'init skipped: database closed');
      return;
    }
    _initialized = true;
    if (ref != null) {
      _ref = ref;
    }

    // 1. Reset interrupted processing jobs back to pending
    await AppDatabase.instance.job.resetProcessingToPending();

    // 2. Load pending and paused jobs from SQLite
    final pendingJobRows = await AppDatabase.instance.job.getPendingJobs();
    for (final row in pendingJobRows) {
      final job = QueueJob.fromMap(row);
      final processor = _getOrCreateProcessor(job.chatUUID);
      processor.addJob(job);
    }

    // 3. Monitor network connectivity via network store or connectivity_plus
    if (listenToConnectivity) {
      if (ref != null) {
        ref.listen<NetworkState>(networkProvider, (previous, next) {
          setConnected(next.isConnected && next.isSynced);
        }, fireImmediately: true);
      } else {
        unawaited(_checkInitialConnectivity());
        _connectivitySubscription = Connectivity().onConnectivityChanged.listen(
          (results) {
            final connected = results.any((r) => r != ConnectivityResult.none);
            setConnected(connected);
          },
        );
      }
    }

    // 4. Listen for inbound messages/edits with files to trigger downloads
    GlobalEventEmitter.instance.on('message:new', _handleNewInboundMessage);
    GlobalEventEmitter.instance.on(
      'message:update',
      _handleInboundMessageUpdate,
    );

    // 5. Trigger all chat processors
    _triggerAllProcessors();
    AppLog.info(LogEvents.chatQueue, message: 'initialized', data: <String, Object?>{'count': pendingJobRows.length});
  }

  /// Sets connectivity state and notifies all per-chat processors.
  void setConnected(bool connected) {
    if (_isConnected != connected) {
      _isConnected = connected;
      AppLog.debug(LogEvents.chatQueue, message: 'connection changed', data: <String, Object?>{'state': _isConnected ? 'online' : 'offline'});
      for (final processor in _processors.values) {
        processor.isConnected = _isConnected;
        if (_isConnected) {
          processor.triggerProcess();
        }
      }
    }
  }

  /// Adds an outgoing message job to the chat's queue and persists it.
  Future<QueueJob> addOutgoingMessageJob({
    required String id,
    required String chatUUID,
    int subID = 0,
    required Map<String, dynamic> message,
    int priority = JobPriority.textMessage,
    List<Map<String, dynamic>>? files,
  }) async {
    // If the message contains files, adjust priority if not explicitly urgent
    final hasFiles =
        (files != null && files.isNotEmpty) ||
        (message['files'] is List && (message['files'] as List).isNotEmpty);
    final effectivePriority = hasFiles && priority == JobPriority.textMessage
        ? JobPriority.fileUpload
        : priority;

    final job = QueueJob(
      id: id,
      chatUUID: chatUUID,
      subID: subID,
      type: JobType.outgoingMessage,
      priority: effectivePriority,
      status: JobStatus.pending,
      payload: {'message': message, 'files': ?files},
    );

    // Persist in DB
    await AppDatabase.instance.job.save(job.toMap());

    // Optimistically save message to DB and broadcast to UI immediately
    message['chatUUID'] = chatUUID;
    message['subID'] = subID;
    message['status'] = 'PENDING_SEND';
    await GlobalEventEmitter.instance.message.add(message);

    // Dispatch to per-chat queue
    final processor = _getOrCreateProcessor(chatUUID);
    processor.addJob(job);
    processor.triggerProcess();

    return job;
  }

  /// Adds an edit message job to the chat's queue and persists it.
  Future<QueueJob> addEditMessageJob({
    required String id,
    required String chatUUID,
    int subID = 0,
    required String messageID,
    required String newContent,
    List<Map<String, dynamic>>? files,
    required bool filesChanged,
    Map<String, dynamic>? originalMessage,
    int priority = JobPriority.textMessage,
  }) async {
    final hasNewFiles = files?.any((f) => f['uuid'] == null) ?? false;
    final effectivePriority = hasNewFiles && priority == JobPriority.textMessage
        ? JobPriority.fileUpload
        : priority;

    final job = QueueJob(
      id: id,
      chatUUID: chatUUID,
      subID: subID,
      type: JobType.editMessage,
      priority: effectivePriority,
      status: JobStatus.pending,
      payload: {
        'messageID': messageID,
        'content': newContent,
        'files': ?files,
        'filesChanged': filesChanged,
        'originalMessage': ?originalMessage,
      },
    );

    // Persist in DB
    await AppDatabase.instance.job.save(job.toMap());

    // Optimistically update message in DB and UI immediately
    await GlobalEventEmitter.instance.message.update(
      chatUUID,
      subID,
      messageID,
      'edit',
      null,
      {'content': newContent, 'files': files ?? []},
    );

    // Dispatch to per-chat queue
    final processor = _getOrCreateProcessor(chatUUID);
    processor.addJob(job);
    processor.triggerProcess();

    return job;
  }

  /// Adds a file upload job to the chat's queue.
  Future<QueueJob> addFileUploadJob({
    required String id,
    required String chatUUID,
    required String fileUUID,
    required String uploadURL,
    Uint8List? bytes,
    String? uri,
    String? mimeType,
    int priority = JobPriority.fileUpload,
  }) async {
    final job = QueueJob(
      id: id,
      chatUUID: chatUUID,
      type: JobType.fileUpload,
      priority: priority,
      payload: {
        'fileUUID': fileUUID,
        'uploadURL': uploadURL,
        'bytes': bytes,
        'uri': uri,
        'mimeType': mimeType,
      },
    );

    await AppDatabase.instance.job.save(job.toMap());

    final processor = _getOrCreateProcessor(chatUUID);
    processor.addJob(job);
    processor.triggerProcess();

    return job;
  }

  /// Adds an inbound file download job to the chat's queue.
  Future<QueueJob> addInboundDownloadJob({
    required String id,
    required String chatUUID,
    required String fileUUID,
    String? downloadURL,
    String? name,
    int priority = JobPriority.background,
  }) async {
    final job = QueueJob(
      id: id,
      chatUUID: chatUUID,
      type: JobType.fileDownload,
      priority: priority,
      payload: {
        'fileUUID': fileUUID,
        'downloadURL': ?downloadURL,
        'name': ?name,
      },
    );

    await AppDatabase.instance.job.save(job.toMap());

    final processor = _getOrCreateProcessor(chatUUID);
    processor.addJob(job);
    processor.triggerProcess();

    return job;
  }

  /// Pauses a specific job across any chat queue.
  bool pauseJob(String jobId, String chatUUID) {
    final processor = _processors[chatUUID];
    return processor?.pauseJob(jobId) ?? false;
  }

  /// Resumes a paused job with optional content modification.
  bool resumeAndModifyJob(String jobId, String chatUUID, [String? newContent]) {
    final processor = _processors[chatUUID];
    return processor?.resumeAndModifyJob(jobId, newContent) ?? false;
  }

  /// Cancels a job from the queue and SQLite.
  Future<void> cancelJob(String jobId, String chatUUID) async {
    final processor = _processors[chatUUID];
    processor?.removeJob(jobId);
    await AppDatabase.instance.job.delete(jobId);
  }

  /// Cancels an ongoing file transfer by UUID.
  Future<void> cancelFileTransfer(String fileUUID) async {
    for (final processor in _processors.values) {
      await processor.cancelFileTransfer(fileUUID);
    }
  }

  /// Gets the queue processor for a specific chat.
  ChatQueueProcessor? getProcessor(String chatUUID) {
    return _processors[chatUUID];
  }

  ChatQueueProcessor _getOrCreateProcessor(String chatUUID) {
    return _processors.putIfAbsent(chatUUID, () {
      final p = ChatQueueProcessor(chatUUID: chatUUID);
      p.isConnected = _isConnected;
      return p;
    });
  }

  void _triggerAllProcessors() {
    for (final processor in _processors.values) {
      processor.triggerProcess();
    }
  }

  Future<void> _checkInitialConnectivity() async {
    try {
      final results = await Connectivity().checkConnectivity();
      _isConnected = results.any((r) => r != ConnectivityResult.none);
    } catch (e) {
      AppLog.warn(LogEvents.chatQueue, message: 'connectivity check failed, assuming online', err: e);
      _isConnected = true;
    }
  }

  void _handleNewInboundMessage(dynamic data) {
    if (data is! Map) return;
    final files = data['files'];
    final chatUUID = (data['chatUUID'] ?? data['chat_uuid']) as String?;
    if (files is List && files.isNotEmpty && chatUUID != null) {
      enqueueInboundFileDownloads(chatUUID, files);
    }
  }

  void _handleInboundMessageUpdate(dynamic data) {
    if (data is! Map) return;
    if (data['action'] != 'edit') return;
    final files = data['files'];
    final chatUUID = (data['chatUUID'] ?? data['chat_uuid']) as String?;
    if (files is List && files.isNotEmpty && chatUUID != null) {
      // Skip files already on disk so text-only edits don't re-download.
      enqueueInboundFileDownloads(chatUUID, files, onlyMissing: true);
    }
  }

  /// Enqueues inbound file downloads for [chatUUID].
  ///
  /// When [onlyMissing] is true, skips files that already have a local ref.
  Future<void> enqueueInboundFileDownloads(
    String chatUUID,
    List files, {
    bool onlyMissing = false,
  }) async {
    for (final file in files) {
      if (file is! Map || file['uuid'] == null) continue;
      final uuid = file['uuid'] as String;
      if (uuid.isEmpty) continue;
      if (onlyMissing) {
        final existingRef = await AppDatabase.instance.file.get.ref(uuid);
        if (existingRef != null && existingRef.isNotEmpty) continue;
      }
      await addInboundDownloadJob(
        id: 'dl_$uuid',
        chatUUID: chatUUID,
        fileUUID: uuid,
        downloadURL: file['downloadURL'] as String?,
        name: file['name'] as String?,
      );
    }
  }

  /// Clears in-memory processors without unregistering connectivity listeners.
  void clear() {
    for (final processor in _processors.values) {
      processor.dispose();
    }
    _processors.clear();
  }

  /// Disposes background listeners and processors.
  void dispose() {
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
    GlobalEventEmitter.instance.off('message:new', _handleNewInboundMessage);
    GlobalEventEmitter.instance.off(
      'message:update',
      _handleInboundMessageUpdate,
    );
    for (final processor in _processors.values) {
      processor.dispose();
    }
    _processors.clear();
    _initialized = false;
    _isGlobalPaused = false;
    _serverErrorCount = 0;
    _windowStart = null;
  }
}

/// Riverpod provider for accessing [QueueManager], automatically kept in sync with [networkProvider].
final queueManagerProvider = Provider<QueueManager>((ref) {
  final manager = QueueManager.instance;
  manager.attachRef(ref);

  // Keep QueueManager connectivity state in sync with networkProvider
  ref.listen<NetworkState>(networkProvider, (previous, next) {
    manager.setConnected(next.isConnected && next.isSynced);
  }, fireImmediately: true);

  return manager;
});
