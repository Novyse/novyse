import 'dart:async';
import 'dart:io' as io;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mime/mime.dart' show defaultMagicNumbersMaxLength;
import 'package:novyse/core/chat/queue/queue_manager.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/storage/file/file_type.dart';
import 'package:novyse/core/storage/file/file_validators.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/chat/bottom_bar/actions/files_bar.dart';
import 'package:super_clipboard/super_clipboard.dart';

class ChatPasteHelper {
  static const _clipboardImageFormats = <(FileFormat, String, String)>[
    (Formats.png, 'image/png', 'png'),
    (Formats.jpeg, 'image/jpeg', 'jpg'),
    (Formats.gif, 'image/gif', 'gif'),
    (Formats.webp, 'image/webp', 'webp'),
  ];

  /// Reads an explicit clipboard image format (png/jpeg/gif/webp) when present.
  /// Prefer this over [Formats.fileUri] so Ctrl+V screenshots are not treated
  /// as generic files.
  static Future<Map<String, dynamic>?> _extractClipboardImage(
    DataReader item,
  ) async {
    for (final (format, fallbackMime, ext) in _clipboardImageFormats) {
      if (!item.canProvide(format)) continue;

      final completer = Completer<Map<String, dynamic>?>();
      final progress = item.getFile(
        format,
        (file) async {
          try {
            final bytes = await file.readAll();
            if (bytes.isEmpty) {
              if (!completer.isCompleted) completer.complete(null);
              return;
            }
            var name =
                file.fileName ?? await item.getSuggestedName() ?? 'image.$ext';
            final mimeType = getMimeTypeByName(name, headerBytes: bytes);
            final resolved = mimeType.startsWith('image/')
                ? mimeType
                : fallbackMime;
            if (!name.contains('.')) {
              final fromMime = extensionFromMime(resolved);
              name = 'image.${fromMime.isNotEmpty ? fromMime : ext}';
            }
            completer.complete({
              'name': name,
              'bytes': bytes,
              'size': bytes.length,
              'mimeType': resolved,
              'type': 'IMAGE',
              'uri': name,
              'path': null,
            });
          } catch (e) {
            AppLog.warn(LogEvents.filePick, message: 'clipboard image read failed', err: e);
            if (!completer.isCompleted) completer.complete(null);
          }
        },
        onError: (_) {
          if (!completer.isCompleted) completer.complete(null);
        },
      );

      if (progress == null) continue;
      final result = await completer.future;
      if (result != null) return result;
    }
    return null;
  }

  /// MIME from [name], sniffing local file headers only when the extension
  /// lookup would otherwise be generic.
  static Future<String> _mimeForPath(String name, String path) async {
    var mimeType = getMimeTypeByName(name);
    if (mimeType != defaultMimeType || kIsWeb) return mimeType;
    try {
      final raf = await io.File(path).open();
      try {
        final header = await raf.read(defaultMagicNumbersMaxLength);
        if (header.isNotEmpty) {
          mimeType = getMimeTypeByName(name, headerBytes: header);
        }
      } finally {
        await raf.close();
      }
    } catch (e) {
      AppLog.debug(LogEvents.filePick, message: 'mime sniff failed', err: e);
    }
    return mimeType;
  }

  /// Extracts file or image information from a single [DataReader] item
  /// (used for both super_clipboard and super_drag_and_drop).
  static Future<Map<String, dynamic>?> extractMediaFromDataReader(
    DataReader item,
  ) async {
    // 1. Explicit clipboard image formats (Ctrl+V screenshot / copy image)
    final clipboardImage = await _extractClipboardImage(item);
    if (clipboardImage != null) return clipboardImage;

    // 2. Local filesystem path (Desktop & Mobile)
    if (item.canProvide(Formats.fileUri)) {
      final completer = Completer<Uri?>();
      item.getValue<Uri>(
        Formats.fileUri,
        (uri) => completer.complete(uri),
        onError: (_) => completer.complete(null),
      );
      final uri = await completer.future;
      if (uri != null) {
        String path;
        try {
          path = uri.toFilePath();
        } catch (_) {
          path = uri.path;
        }
        int size = 0;
        if (!kIsWeb) {
          try {
            final f = io.File(path);
            if (await f.exists()) size = await f.length();
          } catch (e) {
            AppLog.warn(LogEvents.fileResolve, message: 'size probe failed', err: e);
          }
        }
        final name = path.split(RegExp(r'[\\/]')).last;
        final mimeType = await _mimeForPath(name, path);
        return {
          'name': name,
          'path': path,
          'uri': path,
          'size': size,
          'mimeType': mimeType,
          if (mimeType.startsWith('image/')) 'type': 'IMAGE',
        };
      }
    }

    // 3. If it's plain text without an explicit file name, ignore it
    final isText =
        item.canProvide(Formats.plainText) || item.canProvide(Formats.htmlText);

    // 4. Stream/bytes for in-memory files (Web, VirtualFiles, generic files)
    final fileCompleter = Completer<Map<String, dynamic>?>();
    final progress = item.getFile(
      null,
      (file) async {
        try {
          final suggestedName = await item.getSuggestedName();
          final fileName = file.fileName ?? suggestedName;

          // Plain text clipboard data has no file name; do not treat it as a file
          if (isText && fileName == null) {
            if (!fileCompleter.isCompleted) fileCompleter.complete(null);
            return;
          }

          final bytes = await file.readAll();
          var name =
              file.fileName ??
              await item.getSuggestedName() ??
              'file_${DateTime.now().millisecondsSinceEpoch}';
          final mimeType = getMimeTypeByName(name, headerBytes: bytes);
          final isImage = mimeType.startsWith('image/');
          if (isImage && !name.contains('.')) {
            final fromMime = extensionFromMime(mimeType);
            if (fromMime.isNotEmpty) name = 'image.$fromMime';
          }
          fileCompleter.complete({
            'name': name,
            'bytes': bytes,
            'size': bytes.length,
            'mimeType': mimeType,
            'type': isImage ? 'IMAGE' : 'FILE',
            'uri': name,
            'path': null,
          });
        } catch (e) {
          AppLog.warn(LogEvents.filePick, message: 'clipboard file read failed', err: e);
          if (!fileCompleter.isCompleted) fileCompleter.complete(null);
        }
      },
      onError: (_) {
        if (!fileCompleter.isCompleted) fileCompleter.complete(null);
      },
    );

    if (progress != null) {
      return await fileCompleter.future;
    }

    return null;
  }

  /// Extracts files and images from a [ClipboardReader].
  static Future<List<Map<String, dynamic>>> extractMediaFromReader(
    ClipboardReader reader,
  ) async {
    final results = <Map<String, dynamic>>[];
    for (final item in reader.items) {
      final media = await extractMediaFromDataReader(item);
      if (media != null) {
        results.add(media);
      }
    }
    return results;
  }

  /// Extracts plain text from a [ClipboardReader].
  /// Returns the first plain text content found, or null if no text is present.
  /// Falls back to HTML text when plain text is absent (common when copying
  /// rich content from web pages).
  static Future<String?> extractTextFromReader(ClipboardReader reader) async {
    for (final item in reader.items) {
      if (item.canProvide(Formats.plainText)) {
        final completer = Completer<String?>();
        item.getValue<String>(
          Formats.plainText,
          (text) => completer.complete(text),
          onError: (_) => completer.complete(null),
        );
        final text = await completer.future;
        if (text != null && text.isNotEmpty) {
          return text;
        }
      }
    }
    // Fallback: HTML copy (e.g. from web pages) without plain text entry.
    for (final item in reader.items) {
      if (item.canProvide(Formats.htmlText)) {
        final completer = Completer<String?>();
        item.getValue<String>(
          Formats.htmlText,
          (text) => completer.complete(text),
          onError: (_) => completer.complete(null),
        );
        final text = await completer.future;
        if (text != null && text.isNotEmpty) {
          return text;
        }
      }
    }
    return null;
  }

  /// Inserts [text] into the currently focused editable text field.
  ///
  /// Used on web when the `ClipboardReadEvent` listener already called
  /// `getClipboardReader()` (which does `event.preventDefault()`), blocking
  /// the browser's default text insertion, but the clipboard only contained
  /// text and no media. We locate the focused [EditableTextState] and
  /// insert the text at the current cursor position.
  static void pasteTextIntoFocusedField(String text) {
    try {
      final focusNode = FocusManager.instance.primaryFocus;
      if (focusNode == null) return;

      // Walk up the focus-node's context to find an EditableTextState.
      final context = focusNode.context;
      if (context == null) return;

      EditableTextState? editableTextState;
      context.visitAncestorElements((element) {
        final widget = element.widget;
        if (widget is EditableText) {
          editableTextState =
              (element as StatefulElement).state as EditableTextState;
          return false; // stop
        }
        return true;
      });

      if (editableTextState != null) {
        final controller = editableTextState!.widget.controller;
        final selection = controller.selection;
        final currentText = controller.text;

        if (selection.isValid &&
            selection.start >= 0 &&
            selection.end <= currentText.length) {
          final start = selection.start;
          final end = selection.end;
          final newText = currentText.replaceRange(start, end, text);
          controller.value = TextEditingValue(
            text: newText,
            selection: TextSelection.collapsed(offset: start + text.length),
          );
        } else {
          final newText = '$currentText$text';
          controller.value = TextEditingValue(
            text: newText,
            selection: TextSelection.collapsed(offset: newText.length),
          );
        }
      }
    } catch (e) {
      AppLog.warn(LogEvents.uiAction, message: 'paste text failed', err: e);
    }
  }

  /// Pastes images or files from the clipboard into the draft.
  static Future<bool> pasteFromClipboard(dynamic ref, String chatUUID) async {
    try {
      final clipboard = SystemClipboard.instance;
      if (clipboard == null) return false;

      final reader = await clipboard.read();
      final media = await extractMediaFromReader(reader);
      if (media.isNotEmpty) {
        appendFiles(ref, chatUUID, media);
        return true;
      }
    } catch (e) {
      AppLog.warn(LogEvents.uiAction, message: 'paste from clipboard failed', err: e);
    }

    return false;
  }

  /// Attempts to parse [text] as one or more local file paths or `file://` URIs.
  /// If all lines are valid existing files on the local filesystem (non-web),
  /// attaches them to the draft and returns `true`.
  static Future<bool> tryAttachFromPathOrUri(
    dynamic ref,
    String chatUUID,
    String text,
  ) async {
    if (kIsWeb || text.trim().isEmpty) return false;

    final lines = text
        .split(RegExp(r'[\r\n]+'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return false;

    final validFiles = <Map<String, dynamic>>[];

    for (final line in lines) {
      String cleanPath = line;
      // Strip wrapping quotes if present
      if ((cleanPath.startsWith('"') && cleanPath.endsWith('"')) ||
          (cleanPath.startsWith("'") && cleanPath.endsWith("'"))) {
        cleanPath = cleanPath.substring(1, cleanPath.length - 1).trim();
      }

      if (cleanPath.startsWith('file://')) {
        try {
          cleanPath = Uri.parse(cleanPath).toFilePath();
        } catch (_) {
          cleanPath = cleanPath.replaceFirst('file://', '');
        }
      }

      try {
        final f = io.File(cleanPath);
        if (await f.exists()) {
          // Verify it's a file, not a directory
          final stat = await f.stat();
          if (stat.type == io.FileSystemEntityType.file) {
            final size = stat.size;
            final name = cleanPath.split(RegExp(r'[\\/]')).last;
            validFiles.add({
              'name': name,
              'path': cleanPath,
              'uri': cleanPath,
              'size': size,
              'mimeType': await _mimeForPath(name, cleanPath),
            });
          }
        }
      } catch (e) {
        AppLog.debug(LogEvents.fileResolve, message: 'dropped text line unreadable', err: e);
      }
    }

    if (validFiles.isNotEmpty && validFiles.length == lines.length) {
      appendFiles(ref, chatUUID, validFiles);
      return true;
    }

    return false;
  }

  /// Adds files dropped via Drag & Drop (desktop_drop).
  static Future<void> addDroppedFiles(
    dynamic ref,
    String chatUUID,
    List<dynamic> rawFiles,
  ) async {
    if (rawFiles.isEmpty) return;

    final newFiles = <Map<String, dynamic>>[];
    for (final file in rawFiles) {
      try {
        String name = 'file';
        try {
          name = (file.name ?? 'file').toString();
        } catch (_) {}

        int size = 0;
        try {
          size = await file.length();
        } catch (_) {}

        String? path;
        try {
          path = file.path as String?;
        } catch (_) {}

        if (!kIsWeb && path != null && size == 0) {
          try {
            final f = io.File(path);
            if (await f.exists()) size = await f.length();
          } catch (_) {}
        }

        Uint8List? bytes;
        if (kIsWeb || size == 0) {
          try {
            bytes = await file.readAsBytes();
            size = bytes?.length ?? size;
          } catch (_) {}
        }

        final String mimeType;
        if (bytes != null && bytes.isNotEmpty) {
          mimeType = getMimeTypeByName(name, headerBytes: bytes);
        } else if (path != null) {
          mimeType = await _mimeForPath(name, path);
        } else {
          mimeType = getMimeTypeByName(name);
        }

        newFiles.add({
          'name': name,
          'path': path,
          'uri': path ?? name,
          'size': size,
          'bytes': bytes,
          'mimeType': mimeType,
        });
      } catch (e) {
        AppLog.debug(LogEvents.fileResolve, message: 'dropped file unreadable', err: e);
      }
    }

    if (newFiles.isNotEmpty) {
      appendFiles(ref, chatUUID, newFiles);
    }
  }

  /// Handles rich content inserted via keyboard (e.g. Gboard GIF/stickers)
  /// and sends it directly into the chat (matching GIF / sticker format and naming).
  static Future<void> handleKeyboardInserted(
    dynamic ref,
    String chatUUID,
    dynamic data, {
    int subID = 0,
  }) async {
    try {
      final bytes = data.data as Uint8List?;
      final mimeType = ((data.mimeType as String?) ?? 'image/png')
          .toLowerCase();
      final uri = data.uri as String?;

      final isGif =
          mimeType.contains('gif') ||
          (uri != null && uri.toLowerCase().endsWith('.gif'));
      final ext = isGif ? 'gif' : (mimeType.split('/').last.split('+').first);
      final prefix = isGif ? 'gif' : 'sticker';
      final fileName =
          '${prefix}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final fileType = isGif ? 'GIF' : 'STICKER';
      final resolvedMime = isGif ? 'image/gif' : mimeType;

      Map<String, dynamic>? filePayload;

      if (bytes != null && bytes.isNotEmpty) {
        filePayload = {
          'name': fileName,
          'path': uri,
          'uri': uri ?? fileName,
          'bytes': bytes,
          'size': bytes.length,
          'mimeType': resolvedMime,
          'type': fileType,
        };
      } else if (uri != null && uri.isNotEmpty) {
        filePayload = {
          'name': fileName,
          'path': uri,
          'uri': uri,
          'size': 1,
          'mimeType': resolvedMime,
          'type': fileType,
        };
      }

      if (filePayload == null) return;

      // Send directly via queue
      final localUserUUID = _readLocalUserUUID(ref);
      final tempId = DateTime.now().millisecondsSinceEpoch;
      final now = DateTime.now().toUtc().toIso8601String();
      final queueManager = _readQueueManager(ref);

      await queueManager.addOutgoingMessageJob(
        id: tempId.toString(),
        chatUUID: chatUUID,
        subID: subID,
        message: {
          'id': tempId,
          'chatUUID': chatUUID,
          'subID': subID,
          'senderUUID': localUserUUID,
          'userUUID': localUserUUID,
          'content': '',
          'type': 'message',
          'createdAt': now,
          'status': 'PENDING_SEND',
          'files': [filePayload],
        },
        files: [filePayload],
      );
    } catch (e) {
      AppLog.warn(LogEvents.uiAction, message: 'keyboard insert failed', err: e);
    }
  }

  static String _readLocalUserUUID(dynamic ref) {
    if (ref is WidgetRef) return ref.read(userStoreProvider).localUserUUID;
    if (ref is Ref) return ref.read(userStoreProvider).localUserUUID;
    if (ref is ProviderContainer) {
      return ref.read(userStoreProvider).localUserUUID;
    }
    return (ref as dynamic).read(userStoreProvider).localUserUUID as String;
  }

  static QueueManager _readQueueManager(dynamic ref) {
    if (ref is WidgetRef) return ref.read(queueManagerProvider);
    if (ref is Ref) return ref.read(queueManagerProvider);
    if (ref is ProviderContainer) return ref.read(queueManagerProvider);
    return (ref as dynamic).read(queueManagerProvider) as QueueManager;
  }

  /// Appends files to the draft and updates validation.
  static void appendFiles(
    dynamic ref,
    String chatUUID,
    List<Map<String, dynamic>> addedFiles,
  ) {
    ChatDraftNotifier draftNotifier;
    List<dynamic> currentFiles;

    if (ref is WidgetRef) {
      draftNotifier = ref.read(chatDraftProvider(chatUUID).notifier);
      currentFiles = List<dynamic>.from(
        ref.read(chatDraftProvider(chatUUID)).files,
      );
    } else if (ref is Ref) {
      draftNotifier = ref.read(chatDraftProvider(chatUUID).notifier);
      currentFiles = List<dynamic>.from(
        ref.read(chatDraftProvider(chatUUID)).files,
      );
    } else if (ref is ProviderContainer) {
      draftNotifier = ref.read(chatDraftProvider(chatUUID).notifier);
      currentFiles = List<dynamic>.from(
        ref.read(chatDraftProvider(chatUUID)).files,
      );
    } else {
      draftNotifier = (ref as dynamic).read(
        chatDraftProvider(chatUUID).notifier,
      ) as ChatDraftNotifier;
      currentFiles = List<dynamic>.from(
        (ref as dynamic).read(chatDraftProvider(chatUUID)).files as Iterable,
      );
    }

    final updatedFiles = [...currentFiles, ...addedFiles];
    draftNotifier.setFiles(updatedFiles);

    final validation = validateFiles(
      updatedFiles,
      maxFiles: FilesBar.maxFiles,
      maxSingleSize: FilesBar.maxSingleSize,
      maxTotalSize: FilesBar.maxTotalSize,
    );

    draftNotifier.setInvalidFiles(
      validation.invalidFilesData.map((d) => d.toMap()).toList(),
    );
  }
}
