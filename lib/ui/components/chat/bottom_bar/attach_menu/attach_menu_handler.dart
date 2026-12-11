import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/storage/file/file_handler.dart';
import 'package:novyse/core/storage/file/file_type.dart';
import 'package:novyse/ui/components/chat/paste/chat_paste_helper.dart';

/// Handles the enabled entries of the attach menu.
class AttachMenuHandler {
  AttachMenuHandler._();

  /// Picks media (images and videos) and appends them to the chat draft.
  static Future<void> pickMedia(ProviderContainer ref, String chatUUID) async {
    try {
      final assets = await FileHandler.pickMedia();
      if (assets.isEmpty) return;
      ChatPasteHelper.appendFiles(
        ref,
        chatUUID,
        assets.map(_assetToDraftFile).toList(),
      );
    } catch (e) {
      AppLog.warn(LogEvents.filePick, message: 'attach media pick failed', data: <String, Object?>{'action': 'pickMedia'}, err: e);
    }
  }

  /// Picks generic files (no type filter) and appends them to the chat draft.
  static Future<void> pickFile(ProviderContainer ref, String chatUUID) async {
    try {
      final assets = await FileHandler.pickFile();
      if (assets.isEmpty) return;
      ChatPasteHelper.appendFiles(
        ref,
        chatUUID,
        assets.map(_assetToDraftFile).toList(),
      );
    } catch (e) {
      AppLog.warn(LogEvents.filePick, message: 'attach file pick failed', data: <String, Object?>{'action': 'pickFile'}, err: e);
    }
  }

  /// Converts a picked asset to the draft file map shape used by
  static Map<String, dynamic> _assetToDraftFile(PickedFileAsset asset) {
    final mimeType = getMimeTypeByName(asset.name, headerBytes: asset.bytes);
    return {
      'name': asset.name,
      'path': asset.path,
      'uri': asset.path,
      'bytes': asset.bytes,
      'size': asset.size,
      'mimeType': mimeType,
    };
  }
}
