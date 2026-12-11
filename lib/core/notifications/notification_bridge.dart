import 'dart:async';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:flutter/foundation.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';

class NotificationBridge {
  NotificationBridge._();

  static const String portName = 'novyse_notif_bridge';
  static const String viaNotificationKey = 'viaNotification';

  static StreamSubscription? _subscription;
  static ReceivePort? _port;

  static void registerReceiver(
    Future<void> Function(Map<String, dynamic> message) onMessage,
  ) {
    if (kIsWeb) return;
    try {
      if (_subscription != null) return;
      _port ??= ReceivePort();
      IsolateNameServer.removePortNameMapping(portName);
      IsolateNameServer.registerPortWithName(_port!.sendPort, portName);
      _subscription = _port!.listen((data) async {
        try {
          if (data is Map) {
            await onMessage(Map<String, dynamic>.from(data));
          }
        } catch (e) {
          AppLog.warn(
            LogEvents.notifBridge,
            message: 'receiver failed',
            data: <String, Object?>{'action': 'receive'},
            err: e,
          );
        }
      });
    } catch (e) {
      AppLog.warn(
        LogEvents.notifBridge,
        message: 'register failed',
        data: <String, Object?>{'action': 'register'},
        err: e,
      );
    }
  }

  static void unregister() {
    if (kIsWeb) return;
    try {
      _subscription?.cancel();
    } catch (e) {
      AppLog.warn(
        LogEvents.notifBridge,
        message: 'cancel failed',
        data: <String, Object?>{'action': 'cancel'},
        err: e,
      );
    }
    _subscription = null;
    try {
      IsolateNameServer.removePortNameMapping(portName);
    } catch (e) {
      AppLog.warn(
        LogEvents.notifBridge,
        message: 'remove port failed',
        data: <String, Object?>{'action': 'removePort'},
        err: e,
      );
    }
    try {
      _port?.close();
    } catch (e) {
      AppLog.warn(
        LogEvents.notifBridge,
        message: 'port close failed',
        data: <String, Object?>{'action': 'closePort'},
        err: e,
      );
    }
    _port = null;
  }

  static bool forwardMessage(Map<String, dynamic> message) {
    try {
      if (kIsWeb) return false;
      final port = IsolateNameServer.lookupPortByName(portName);
      if (port == null) return false;
      port.send(Map<String, dynamic>.from(message));
      return true;
    } catch (e) {
      AppLog.warn(
        LogEvents.notifBridge,
        message: 'forward failed',
        data: <String, Object?>{'action': 'forward'},
        err: e,
      );
      return false;
    }
  }
}
