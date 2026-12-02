import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/dio_factory.dart';
import 'api/modules/chat_module.dart';
import 'api/modules/check_module.dart';
import 'api/modules/comms_module.dart';
import 'api/modules/file_module.dart';
import 'api/modules/gather_module.dart';
import 'api/modules/message_module.dart';
import 'api/modules/notification_module.dart';
import 'api/modules/plugins_module.dart';
import 'api/modules/search_module.dart';
import 'api/modules/system_module.dart';
import 'api/modules/user_module.dart';

export 'api/dio_factory.dart' show createDefaultDio;

Gateway _apiGateway = Gateway.instance;

/// Global singleton instance of [Gateway].
Gateway get apiGateway => _apiGateway;

/// Replaces the global gateway, so services with no injection point can run
/// against a fake transport. Pass `null` to restore the singleton.
@visibleForTesting
void setApiGatewayForTesting(Gateway? gateway) {
  _apiGateway = gateway ?? Gateway.instance;
}

/// Riverpod provider for accessing the [Gateway].
final apiGatewayProvider = Provider<Gateway>((ref) => Gateway.instance);

class Gateway {
  Gateway._() : this._withDio(createDefaultDio());
  static final Gateway instance = Gateway._();
  factory Gateway() => instance;

  Gateway._withDio(Dio dio)
    : check = CheckModule(dio),
      user = UserModule(dio),
      search = SearchModule(dio),
      gather = GatherModule(dio),
      chat = ChatModule(dio),
      message = MessageModule(dio),
      file = FileModule(dio),
      comms = CommsModule(dio),
      plugins = PluginsModule(dio),
      notification = NotificationModule(dio),
      system = SystemModule(dio);

  final CheckModule check;
  final UserModule user;
  final SearchModule search;
  final GatherModule gather;
  final ChatModule chat;
  final MessageModule message;
  final FileModule file;
  final CommsModule comms;
  final PluginsModule plugins;
  final NotificationModule notification;
  final SystemModule system;
}
