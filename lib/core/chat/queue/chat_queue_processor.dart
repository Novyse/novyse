import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:novyse/core/chat/queue/queue_job.dart';
import 'package:novyse/core/chat/queue/queue_manager.dart';
import 'package:novyse/core/chat/queue/queue_media.dart';
import 'package:novyse/core/events/global_event_emitter.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/notifications/notification_bridge.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/services/media_metadata_service.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/storage/file/file.dart';

/// Processor for handling queued message and file jobs sequentially for a single chat.
class ChatQueueProcessor {
  final String chatUUID;
  final List<QueueJob> _jobs = [];
  bool _isProcessing = false;
  QueueJob? _currentJob;
  Timer? _retryTimer;

  /// Global network connection state provider reference.
  bool isConnected = true;
  bool _disposed = false;

  final S3Adapter s3;

  ChatQueueProcessor({required this.chatUUID, S3Adapter? s3})
    : s3 = s3 ?? S3Adapter.instance;

  bool get isDisposed => _disposed;
  bool get isWaitingRetry => _retryTimer?.isActive ?? false;
  List<QueueJob> get jobs => List.unmodifiable(_jobs);
  QueueJob? get currentJob => _currentJob;
  bool get isProcessing => _isProcessing;

  /// Disposes this processor and cancels any active jobs and retry timers.
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    _currentJob?.cancelToken?.cancel('Processor disposed');
    _currentJob = null;
    _jobs.clear();
  }

  /// Pauses active processing and cancels pending retry timers when the queue is paused globally.
  void pauseProcessing() {
    _retryTimer?.cancel();
    _retryTimer = null;
    if (_currentJob != null) {
      _currentJob?.cancelToken?.cancel('Queue paused globally');
      _currentJob?.status = JobStatus.pending;
      _currentJob = null;
    }
    _isProcessing = false;
  }

  /// Adds a job to the chat's queue, sorting by priority and creation time.
  void addJob(QueueJob job) {
    if (_disposed) return;
    _jobs.removeWhere((j) => j.id == job.id);
    _jobs.add(job);
    _sortJobs();
    _checkPreemption(job);
  }

  /// Removes a job from the queue.
  void removeJob(String jobId) {
    if (_currentJob?.id == jobId) {
      _currentJob?.cancelToken?.cancel('Job removed');
      _currentJob = null;
    }
    _jobs.removeWhere((j) => j.id == jobId);
  }

  /// Pauses a specific job.
  bool pauseJob(String jobId) {
    final job = _findJob(jobId);
    if (job != null) {
      job.status = JobStatus.paused;
      if (_currentJob?.id == jobId) {
        _currentJob?.cancelToken?.cancel('Job paused');
        _currentJob = null;
      }
      AppDatabase.instance.job.updateStatus(jobId, JobStatus.paused.value);
      return true;
    }
    return false;
  }

  /// Resumes a paused job and optionally modifies its text content.
  bool resumeAndModifyJob(String jobId, [String? newContent]) {
    final job = _findJob(jobId);
    if (job != null) {
      if (newContent != null) {
        job.payload['content'] = newContent;
        if (job.payload['message'] is Map) {
          (job.payload['message'] as Map)['content'] = newContent;
        }
        AppDatabase.instance.job.updatePayload(jobId, job.payload);
      }
      job.status = JobStatus.pending;
      AppDatabase.instance.job.updateStatus(jobId, JobStatus.pending.value);
      triggerProcess();
      return true;
    }
    return false;
  }

  /// Cancels an ongoing file transfer and updates or cancels the job.
  Future<void> cancelFileTransfer(String fileUUID) async {
    S3Adapter.cancel(fileUUID);

    for (final job in _jobs) {
      final message = job.payload['message'] is Map
          ? Map<String, dynamic>.from(job.payload['message'] as Map)
          : null;
      final files = (job.payload['files'] ?? message?['files']) as List?;

      if (files != null && files.isNotEmpty) {
        final remainingFiles = files.where((f) {
          if (f is Map) return f['uuid'] != fileUUID;
          return true;
        }).toList();

        final content =
            (job.payload['content'] ?? message?['content'] ?? '') as String;
        if (remainingFiles.isEmpty && content.trim().isEmpty) {
          removeJob(job.id);
          await AppDatabase.instance.job.delete(job.id);
          GlobalEventEmitter.instance.emit('message:failed', {
            'tempId': job.id,
            'error': 'File transfer cancelled',
          });
          return;
        }

        job.payload['files'] = remainingFiles;
        if (message != null) {
          message['files'] = remainingFiles;
          job.payload['message'] = message;
        }
        await AppDatabase.instance.job.updatePayload(job.id, job.payload);

        GlobalEventEmitter.instance.emit('message:update', {
          'chatUUID': chatUUID,
          'messageID': job.id,
          'action': 'edit',
          'data': {'files': remainingFiles},
        });
      }
    }
  }

  /// Triggers processing loop if not already running and queues are not globally paused.
  void triggerProcess() {
    if (_disposed || QueueManager.instance.isGlobalPaused) return;
    _retryTimer?.cancel();
    _retryTimer = null;
    if (!_isProcessing) {
      _processNext();
    }
  }

  void _scheduleRetry(Duration delay) {
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      _retryTimer = null;
      if (!_disposed && isConnected && !QueueManager.instance.isGlobalPaused) {
        _processNext();
      }
    });
  }

  QueueJob? _findJob(String jobId) {
    for (final j in _jobs) {
      if (j.id == jobId) return j;
    }
    return null;
  }

  void _sortJobs() {
    _jobs.sort((a, b) {
      final priorityComparison = b.priority.compareTo(a.priority);
      if (priorityComparison != 0) return priorityComparison;
      return a.createdAt.compareTo(b.createdAt);
    });
  }

  /// If a high-priority text message arrives while a lower-priority file job is uploading,
  /// preemptively pause the file upload to let the text message pass through immediately.
  void _checkPreemption(QueueJob newJob) {
    if (_currentJob != null &&
        _currentJob!.type == JobType.fileUpload &&
        newJob.priority > _currentJob!.priority &&
        newJob.status == JobStatus.pending) {
      AppLog.info(LogEvents.chatQueue, message: 'job preempted', data: <String, Object?>{'action': 'preempt'});
      _currentJob?.cancelToken?.cancel('Preempted by higher priority job');
      _currentJob?.status = JobStatus.pending;
      _currentJob = null;
      _isProcessing = false;
      _sortJobs();
      triggerProcess();
    }
  }

  Future<void> _processNext() async {
    if (_disposed || _isProcessing || QueueManager.instance.isGlobalPaused) {
      return;
    }

    final pendingJobs = _jobs
        .where((j) => j.status == JobStatus.pending)
        .toList();
    if (pendingJobs.isEmpty) {
      _isProcessing = false;
      _currentJob = null;
      return;
    }

    _isProcessing = true;
    final job = pendingJobs.first;
    _currentJob = job;

    try {
      if (_disposed) return;
      await _executeJob(job);
      QueueManager.instance.recordSuccess();
    } catch (e, stack) {
      if (_disposed || !AppDatabase.instance.isOpen) {
        return;
      }
      if (e is DioException && CancelToken.isCancel(e)) {
        return;
      }
      AppLog.error(LogEvents.chatQueue, message: 'job failed', err: e, stack: stack);
      job.attempts += 1;
      job.errorMessage = e.toString();

      final String formattedErrorMessage;
      if (e is DioException &&
          e.response?.data is Map &&
          (e.response!.data as Map)['error'] != null) {
        formattedErrorMessage = (e.response!.data as Map)['error'].toString();
      } else if (e is DioException &&
          e.message != null &&
          e.message!.isNotEmpty) {
        formattedErrorMessage = e.message!;
      } else {
        formattedErrorMessage = e.toString();
      }

      final statusCode = e is DioException ? e.response?.statusCode : null;
      if (statusCode != null && statusCode >= 500) {
        QueueManager.instance.recordServerError(statusCode);
      }

      final isFatalClientError =
          statusCode != null &&
          statusCode >= 400 &&
          statusCode < 500 &&
          statusCode != 408 &&
          statusCode != 429;

      if (job.attempts >= job.maxRetries || isFatalClientError) {
        job.status = JobStatus.failed;
        if (AppDatabase.instance.isOpen) {
          await AppDatabase.instance.job.updateStatus(
            job.id,
            JobStatus.failed.value,
            errorMessage: job.errorMessage,
            attempts: job.attempts,
          );
        }
        await GlobalEventEmitter.instance.message.failed(
          job.id,
          job.errorMessage,
        );

        if (job.type == JobType.editMessage) {
          final original = job.payload['originalMessage'];
          if (original is Map) {
            await GlobalEventEmitter.instance.message.update(
              job.chatUUID,
              job.subID,
              job.payload['messageID'].toString(),
              'edit',
              null,
              {
                'content': original['content'],
                'files': original['files'] ?? [],
              },
            );
          }
        }

        QueueManager.instance.showStatusError(
          formattedErrorMessage,
          onRetry: () {
            job.status = JobStatus.pending;
            job.attempts = 0;
            triggerProcess();
          },
        );
      } else {
        job.status = JobStatus.pending;
        if (AppDatabase.instance.isOpen) {
          await AppDatabase.instance.job.updateStatus(
            job.id,
            JobStatus.pending.value,
            errorMessage: job.errorMessage,
            attempts: job.attempts,
          );
        }

        // Exponential backoff with jitter (2^attempts * 1000ms + random jitter up to 500ms, max 30s)
        final jitter = Random().nextInt(500);
        final exponentialDelayMs =
            (pow(2, job.attempts) * 1000).toInt() + jitter;
        final backoffDelay = Duration(
          milliseconds: min(exponentialDelayMs, 30000),
        );
        _scheduleRetry(backoffDelay);
      }
    } finally {
      _isProcessing = false;
      _currentJob = null;
      // Only continue to next job if online, not paused globally, no retry timer pending, and pending jobs exist
      if (!_disposed &&
          isConnected &&
          !QueueManager.instance.isGlobalPaused &&
          _retryTimer == null &&
          _jobs.any((j) => j.status == JobStatus.pending)) {
        unawaited(Future.microtask(_processNext));
      }
    }
  }

  Future<void> _executeJob(QueueJob job) async {
    if (_disposed || !AppDatabase.instance.isOpen) return;
    job.status = JobStatus.processing;
    job.cancelToken = CancelToken();
    if (AppDatabase.instance.isOpen) {
      await AppDatabase.instance.job.updateStatus(
        job.id,
        JobStatus.processing.value,
      );
    }

    if (_disposed) return;

    switch (job.type) {
      case JobType.outgoingMessage:
        await _executeOutgoingMessage(job);
        break;
      case JobType.editMessage:
        await _executeEditMessage(job);
        break;
      case JobType.fileUpload:
        await _executeFileUpload(job);
        break;
      case JobType.fileDownload:
      case JobType.inboundMessage:
        await _executeInboundDownload(job);
        break;
    }
  }

  /// Outgoing message execution (Local optimistic phase -> S3 File Upload -> API Gateway Dispatch).
  Future<void> _executeOutgoingMessage(QueueJob job) async {
    final message = job.payload['message'] is Map
        ? Map<String, dynamic>.from(job.payload['message'] as Map)
        : Map<String, dynamic>.from(job.payload);

    final rawFiles = (message['files'] ?? job.payload['files']) as List?;
    final files = normalizeQueueFiles(rawFiles);

    // === PHASE 1: LOCAL (Runs even when OFFLINE) ===
    // 1. Process local media metadata (waveforms, durations) and store local copies
    await enrichLocalMediaMetadata(files);

    // 2. Persist local message in DB in pending/sending status and emit global event
    if (_disposed || !AppDatabase.instance.isOpen) return;
    message['files'] = files;
    message['chatUUID'] = chatUUID;
    message['subID'] = job.subID;
    message['status'] = 'PENDING_SEND';
    await GlobalEventEmitter.instance.message.add(message);

    // === PHASE 2: NETWORK (Requires Internet) ===
    if (_disposed) return;
    if (!isConnected) {
      AppLog.debug(LogEvents.chatQueue, message: 'job paused: offline', data: <String, Object?>{'action': 'send'});
      job.status = JobStatus.pending;
      if (AppDatabase.instance.isOpen) {
        await AppDatabase.instance.job.updateStatus(
          job.id,
          JobStatus.pending.value,
        );
      }
      return;
    }

    // 3. Dispatch to API Gateway
    final subID = job.subID;
    final content = message['content'] as String?;
    final type = (message['type'] ?? 'message') as String;
    final replyTos = message['replyTos'] as List<dynamic>?;

    // Clean files for server schema (exclude local-only fields: type, duration, path, uri, bytes, ref, uuid, waveform)
    final cleanFiles = files.map((file) {
      final clean = <String, dynamic>{
        'name': file['name'] ?? 'file',
        'size': file['size'] ?? 0,
      };
      if (file['mimeType'] != null && (file['mimeType'] as String).isNotEmpty) {
        clean['mimeType'] = file['mimeType'];
      }
      return clean;
    }).toList();

    AppLog.info(
      LogEvents.uiAction,
      message: 'chat.send.start',
      data: <String, Object?>{
        'action': 'chat.send',
        'chatRef': chatUUID,
        'subID': subID,
        'count': files.length,
      },
    );

    try {
      final sendResult = await apiGateway.message.send(
        chatUUID,
        subID: subID,
        content: content,
        type: type,
        files: cleanFiles.isNotEmpty ? cleanFiles : null,
        replyTos: replyTos,
      );

      if (_disposed) return;

      if (!sendResult.success || sendResult.message == null) {
        throw Exception('Failed to send message: API request unsuccessful');
      }

      final serverMessage = Map<String, dynamic>.from(sendResult.message!);
      serverMessage['chatUUID'] ??= chatUUID;
      serverMessage['subID'] ??= subID;
      final serverStatus = serverMessage['status'] as String? ?? 'sent';

      if (serverStatus == 'pending') {
        // Upload S3 files using presigned URLs returned by server
        final serverFiles = serverMessage['files'] as List?;
        if (serverFiles != null && serverFiles.isNotEmpty) {
          for (var i = 0; i < serverFiles.length; i++) {
            if (_disposed) return;
            final sFile = serverFiles[i];
            if (sFile is Map) {
              final uploadURL = sFile['uploadURL'] as String?;
              final fileUUID = sFile['uuid'] as String?;
              final localFile = files.firstWhere(
                (f) => f['uuid'] == fileUUID || f['name'] == sFile['name'],
                orElse: () => (i < files.length
                    ? files[i]
                    : Map<String, dynamic>.from(sFile)),
              );
              final uri = (localFile['uri'] ?? localFile['path']) as String?;
              final bytes = localFile['bytes'] as Uint8List?;

              if (uploadURL != null &&
                  fileUUID != null &&
                  (uri != null || bytes != null)) {
                final fileBytes =
                    bytes ??
                    (uri != null
                        ? await FileStorage.instance.getBytes(uri)
                        : null);
                await s3.upload(
                  fileUUID: fileUUID,
                  uploadURL: uploadURL,
                  bytes: fileBytes,
                  mimeType: localFile['mimeType'] as String? ?? defaultMimeType,
                  cancelToken: job.cancelToken,
                  onProgress: (sent, total) {
                    final overallFileProgress = total > 0 ? sent / total : 0.0;
                    final overallJobProgress =
                        (i + overallFileProgress) / serverFiles.length;
                    job.progress = overallJobProgress;
                    GlobalEventEmitter.instance.emit('message:progress', {
                      'uuid': fileUUID,
                      'loaded': sent,
                      'total': total,
                      'jobProgress': overallJobProgress,
                    });
                  },
                );
              }
            }
          }
        }

        if (_disposed) return;

        // Confirm message after upload
        final messageUUID =
            (serverMessage['messageUUID'] ?? serverMessage['uuid']) as String?;
        if (messageUUID != null) {
          final confirmResult = await apiGateway.message.confirm(messageUUID);
          if (!confirmResult.success) {
            throw Exception('Message confirmation failed on server');
          }
          if (confirmResult.message != null) {
            serverMessage.addAll(confirmResult.message!);
          }
        }
      }

      if (_disposed) return;

      // Merge local file metadata (uri, path, waveform, duration, width, height, mimeType)
      if (serverMessage['files'] is List && files.isNotEmpty) {
        final serverFilesList = (serverMessage['files'] as List).map((sf) {
          if (sf is! Map) return sf;
          final sMap = Map<String, dynamic>.from(sf);
          final sUuid = sMap['uuid'] as String?;
          final sName = sMap['name'] as String?;
          final local = files.firstWhere(
            (f) =>
                (sUuid != null && f['uuid'] == sUuid) ||
                (sName != null && f['name'] == sName),
            orElse: () => <String, dynamic>{},
          );

          if (local.isNotEmpty) {
            sMap['uri'] ??= local['uri'] ?? local['path'];
            sMap['path'] ??= local['path'] ?? local['uri'];
            sMap['waveform'] ??= local['waveform'];
            sMap['duration'] ??= local['duration'];
            sMap['width'] ??= local['width'];
            sMap['height'] ??= local['height'];
            if ((sMap['name'] == null || sMap['name'].toString().isEmpty) &&
                local['name'] != null) {
              sMap['name'] = local['name'];
            }
            if ((sMap['mimeType'] == null ||
                    sMap['mimeType'] == 'application/octet-stream') &&
                local['mimeType'] != null) {
              sMap['mimeType'] = local['mimeType'];
            }
          }
          return sMap;
        }).toList();
        serverMessage['files'] = serverFilesList;
      }

      final serverCreatedAt =
          serverMessage['created_at'] ?? serverMessage['createdAt'];
      if (serverCreatedAt != null) {
        serverMessage['createdAt'] = serverCreatedAt.toString();
        serverMessage['created_at'] = serverCreatedAt.toString();
      }

      serverMessage['status'] = 'sent';
      serverMessage['tempId'] = job.id;

      // Finalize message in DB and emit success
      job.status = JobStatus.completed;
      if (AppDatabase.instance.isOpen) {
        await AppDatabase.instance.job.updateStatus(
          job.id,
          JobStatus.completed.value,
          progress: 1.0,
        );
      }
      await GlobalEventEmitter.instance.message.add(serverMessage);

      // Forward message to NotificationBridge if it originated from a notification
      if (message[NotificationBridge.viaNotificationKey] == true) {
        serverMessage[NotificationBridge.viaNotificationKey] = true;
        NotificationBridge.forwardMessage(serverMessage);
      }
    } catch (e) {
      AppLog.error(
        LogEvents.chatError,
        message: 'chat.send.failed',
        data: <String, Object?>{'action': 'chat.send', 'chatRef': chatUUID},
        err: e,
      );
      rethrow;
    }
  }

  /// Edit message execution (Local optimistic metadata -> S3 File Upload -> API Gateway Dispatch).
  Future<void> _executeEditMessage(QueueJob job) async {
    final messageID = job.payload['messageID'].toString();
    final newContent = (job.payload['content'] ?? '') as String;
    final filesChanged = job.payload['filesChanged'] == true;
    final files = normalizeQueueFiles(job.payload['files'] as List?);

    await enrichLocalMediaMetadata(files, onlyNewUploads: true);

    // (Requires Internet)
    if (_disposed) return;
    if (!isConnected) {
      AppLog.debug(LogEvents.chatQueue, message: 'job paused: offline', data: <String, Object?>{'action': 'edit'});
      job.status = JobStatus.pending;
      if (AppDatabase.instance.isOpen) {
        await AppDatabase.instance.job.updateStatus(
          job.id,
          JobStatus.pending.value,
        );
      }
      return;
    }

    // Clean files for server payload
    final cleanFiles = files.map((file) {
      final clean = <String, dynamic>{
        'name': (file['name'] ?? 'file').toString(),
        'mimeType': (file['mimeType'] ?? defaultMimeType).toString(),
        'size': file['size'] is num ? (file['size'] as num).toInt() : 0,
      };
      if (file['uuid'] != null) {
        clean['uuid'] = file['uuid'].toString();
      }
      return clean;
    }).toList();

    try {
      final res = await apiGateway.message.edit(
        chatUUID,
        job.subID,
        messageID,
        newContent,
        files: filesChanged ? cleanFiles : null,
      );

      if (_disposed) return;

      if (!res.success) {
        throw Exception('Failed to edit message: API request unsuccessful');
      }

      var finalFiles = files;
      // PATCH returns chatEventID when the edit completes immediately.
      // When new files need upload, the event is created only on edit/confirm.
      int? chatEventID = res.chatEventID;

      // Check if new files require S3 upload
      final serverFiles = res.data?['files'] as List?;
      final messageUUID = res.data?['messageUUID'] as String?;

      if (serverFiles != null && serverFiles.isNotEmpty) {
        final filesToUpload = serverFiles
            .where((sf) => sf is Map && sf['uploadURL'] != null)
            .toList();
        if (filesToUpload.isNotEmpty) {
          final localNewFiles = files.where((f) => f['uuid'] == null).toList();

          if (localNewFiles.length < filesToUpload.length) {
            throw Exception(
              'Cannot upload edited files: expected '
              '${filesToUpload.length} new local file(s), '
              'found ${localNewFiles.length}',
            );
          }

          for (var i = 0; i < filesToUpload.length; i++) {
            if (_disposed) return;
            final sFile = filesToUpload[i] as Map;
            final uploadURL = sFile['uploadURL'] as String?;
            final fileUUID = sFile['uuid'] as String?;
            final localFile = localNewFiles[i];
            final uri = (localFile['uri'] ?? localFile['path']) as String?;
            final bytes = localFile['bytes'] as Uint8List?;

            if (uploadURL == null || fileUUID == null) {
              throw Exception(
                'Edit upload missing uploadURL or fileUUID from server',
              );
            }
            if (uri == null && bytes == null) {
              throw Exception(
                'Cannot upload edited file: local bytes not found '
                '(index $i)',
              );
            }

            final fileBytes =
                bytes ??
                (uri != null ? await FileStorage.instance.getBytes(uri) : null);
            if (fileBytes == null) {
              throw Exception(
                'Cannot upload edited file: failed to read bytes '
                '(index $i)',
              );
            }

            await s3.upload(
              fileUUID: fileUUID,
              uploadURL: uploadURL,
              bytes: fileBytes,
              mimeType: localFile['mimeType'] as String? ?? defaultMimeType,
              cancelToken: job.cancelToken,
              onProgress: (sent, total) {
                final fileProg = total > 0 ? sent / total : 0.0;
                final overall = (i + fileProg) / filesToUpload.length;
                job.progress = overall;
                GlobalEventEmitter.instance.emit('file:progress', {
                  'uuid': fileUUID,
                  'loaded': sent,
                  'total': total,
                });
                GlobalEventEmitter.instance.emit('message:progress', {
                  'uuid': fileUUID,
                  'loaded': sent,
                  'total': total,
                  'jobProgress': overall,
                });
              },
            );

            localFile['uuid'] = fileUUID;
          }

          if (_disposed) return;

          // Confirm edit with server if messageUUID was provided
          if (messageUUID != null) {
            final confirmRes = await apiGateway.message.editConfirm(
              messageUUID,
            );
            if (!confirmRes.success) {
              throw Exception(
                'Confirmation of edited message failed on server',
              );
            }
            chatEventID = confirmRes.chatEventID ?? chatEventID;
            if (confirmRes.data?['files'] is List) {
              final confirmedFiles = confirmRes.data!['files'] as List;
              finalFiles = confirmedFiles
                  .map(
                    (cf) => cf is Map
                        ? Map<String, dynamic>.from(cf)
                        : <String, dynamic>{},
                  )
                  .toList();
            }
          }
        }
      }

      if (_disposed) return;

      // Merge local metadata (uri, waveform, duration, etc.)
      final mergedFiles = finalFiles.map((f) {
        final m = Map<String, dynamic>.from(f);
        final u = m['uuid'];
        final local = files.firstWhere(
          (lf) => (u != null && lf['uuid'] == u) || lf['name'] == m['name'],
          orElse: () => <String, dynamic>{},
        );
        if (local.isNotEmpty) {
          m['uri'] ??= local['uri'] ?? local['path'];
          m['waveform'] ??= local['waveform'];
          m['duration'] ??= local['duration'];
        }
        return m;
      }).toList();

      // Persist confirmed edit state in DB and notify UI
      await GlobalEventEmitter.instance.message.update(
        chatUUID,
        job.subID,
        messageID,
        'edit',
        chatEventID,
        {'content': newContent, 'files': mergedFiles},
      );

      job.status = JobStatus.completed;
      if (AppDatabase.instance.isOpen) {
        await AppDatabase.instance.job.updateStatus(
          job.id,
          JobStatus.completed.value,
          progress: 1.0,
        );
      }
    } catch (e) {
      rethrow;
    }
  }

  /// Standalone file upload execution.
  Future<void> _executeFileUpload(QueueJob job) async {
    if (!isConnected || _disposed) {
      job.status = JobStatus.pending;
      return;
    }

    final fileUUID = job.payload['fileUUID'] as String;
    final uploadURL = job.payload['uploadURL'] as String;
    final bytes = job.payload['bytes'] as Uint8List?;
    final uri = job.payload['uri'] as String?;

    final fileBytes =
        bytes ??
        (uri != null ? await FileStorage.instance.getBytes(uri) : null);
    if (fileBytes == null) throw Exception('File bytes not available');

    await s3.upload(
      fileUUID: fileUUID,
      uploadURL: uploadURL,
      bytes: fileBytes,
      mimeType: job.payload['mimeType'] as String? ?? defaultMimeType,
      cancelToken: job.cancelToken,
      onProgress: (sent, total) {
        job.progress = total > 0 ? sent / total : 0.0;
        GlobalEventEmitter.instance.emit('file:progress', {
          'uuid': fileUUID,
          'loaded': sent,
          'total': total,
        });
      },
    );

    if (_disposed) return;

    job.status = JobStatus.completed;
    if (AppDatabase.instance.isOpen) {
      await AppDatabase.instance.job.updateStatus(
        job.id,
        JobStatus.completed.value,
        progress: 1.0,
      );
    }
    _jobs.removeWhere((j) => j.id == job.id);
  }

  /// Inbound file download execution.
  Future<void> _executeInboundDownload(QueueJob job) async {
    if (!isConnected || _disposed) {
      job.status = JobStatus.pending;
      return;
    }

    final fileUUID = job.payload['fileUUID'] as String;
    String? downloadURL = job.payload['downloadURL'] as String?;

    if (downloadURL == null || downloadURL.isEmpty) {
      final meta = await apiGateway.file.retrieve(fileUUID);
      if (!meta.success ||
          meta.downloadURL == null ||
          meta.downloadURL!.isEmpty) {
        throw Exception('Failed to retrieve download URL for $fileUUID');
      }
      downloadURL = meta.downloadURL!;
      if (job.payload['name'] == null && meta.name != null) {
        job.payload['name'] = meta.name;
      }
    }

    final bytes = await s3.download(
      fileUUID: fileUUID,
      downloadURL: downloadURL,
      cancelToken: job.cancelToken,
      onProgress: (received, total) {
        job.progress = total > 0 ? received / total : 0.0;
        GlobalEventEmitter.instance.emit('file:download_progress', {
          'uuid': fileUUID,
          'loaded': received,
          'total': total,
        });
      },
    );

    if (_disposed) return;

    // Save downloaded bytes to local file storage
    final name = job.payload['name'] as String? ?? fileUUID;
    final mimeType = job.payload['mimeType'] as String? ?? defaultMimeType;
    final ext = name.split('.').last;
    final saveResult = await FileStorage.instance.save.byBytes(
      bytes,
      '$fileUUID.${ext.isNotEmpty ? ext : "dat"}',
    );
    final uri =
        await FileStorage.instance.read(saveResult.ref, mimeType) ??
        saveResult.ref;

    if (AppDatabase.instance.isOpen) {
      await AppDatabase.instance.file.update.uri(fileUUID, uri);
    }

    GlobalEventEmitter.instance.fileDownloaded(fileUUID: fileUUID, uri: uri);

    final duration = await MediaDuration.read(
      uri: uri,
      bytes: bytes,
      name: name,
      mimeType: mimeType,
    );
    final waveform = await generateVoiceWaveform(
      fileUUID: fileUUID,
      bytes: bytes,
      name: name,
      mimeType: mimeType,
      localUri: uri,
    );

    if (AppDatabase.instance.isOpen && duration != null && duration > 0) {
      await AppDatabase.instance.file.update.duration(fileUUID, duration);
    }

    if (_disposed) return;

    job.status = JobStatus.completed;
    if (AppDatabase.instance.isOpen) {
      await AppDatabase.instance.job.updateStatus(
        job.id,
        JobStatus.completed.value,
        progress: 1.0,
      );
    }
    _jobs.removeWhere((j) => j.id == job.id);

    if (duration != null || waveform != null) {
      GlobalEventEmitter.instance.fileDownloaded(
        fileUUID: fileUUID,
        uri: uri,
        waveform: waveform,
        duration: duration,
      );
    }
  }
}
