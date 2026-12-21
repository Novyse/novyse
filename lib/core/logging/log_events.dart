/// Closed vocabulary of event names.
class LogEvents {
  const LogEvents._();

  // app
  static const String appStart = 'app.start';
  static const String appReady = 'app.ready';
  static const String appPause = 'app.pause';
  static const String appResume = 'app.resume';
  static const String appDetach = 'app.detach';
  static const String appErrorFlutter = 'app.error.flutter';
  static const String appErrorPlatform = 'app.error.platform';
  static const String appErrorZone = 'app.error.zone';

  // http
  static const String httpRequest = 'http.request';
  static const String httpResponse = 'http.response';
  static const String httpError = 'http.error';
  static const String httpRetry = 'http.retry';
  static const String httpCancel = 'http.cancel';

  // realtime
  static const String realtimeConnect = 'realtime.connect';
  static const String realtimeDisconnect = 'realtime.disconnect';
  static const String realtimePublish = 'realtime.publish';
  static const String realtimeReceive = 'realtime.receive';
  static const String realtimeChannel = 'realtime.channel';
  static const String realtimeInit = 'realtime.init';
  static const String realtimeError = 'realtime.error';
  static const String realtimeReconnect = 'realtime.reconnect';

  // db
  static const String dbOpen = 'db.open';
  static const String dbClose = 'db.close';
  static const String dbError = 'db.error';
  static const String dbSlow = 'db.slow';
  static const String dbBatch = 'db.batch';

  // auth
  static const String authSessionStart = 'auth.session.start';
  static const String authSessionEnd = 'auth.session.end';
  static const String authTokenRefresh = 'auth.token.refresh';
  static const String authLogout = 'auth.logout';
  static const String authQrPoll = 'auth.qr.poll';
  static const String authTurnstile = 'auth.turnstile';
  static const String authQrCamera = 'auth.qr.camera';

  // chat
  static const String chatOpen = 'chat.open';
  static const String chatSend = 'chat.send';
  static const String chatLoad = 'chat.load';
  static const String chatError = 'chat.error';
  static const String chatQueue = 'chat.queue';

  // file
  static const String filePick = 'file.pick';
  static const String fileUpload = 'file.upload';
  static const String fileDownload = 'file.download';
  static const String fileResolve = 'file.resolve';
  static const String fileShare = 'file.share';
  static const String fileStorage = 'file.storage';

  // notifications
  static const String notifReceive = 'notif.receive';
  static const String notifShow = 'notif.show';
  static const String notifOpen = 'notif.open';
  static const String notifError = 'notif.error';
  static const String notifToken = 'notif.token';
  static const String notifPermission = 'notif.permission';
  static const String notifInit = 'notif.init';
  static const String notifBridge = 'notif.bridge';

  // profile media
  static const String profileMedia = 'profile.media';
  static const String profileDraft = 'profile.draft';

  // plugins and app shell
  static const String pluginSandbox = 'plugin.sandbox';
  static const String pluginChannel = 'plugin.channel';
  static const String pluginActivity = 'plugin.activity';
  static const String pluginBridge = 'plugin.bridge';
  static const String pluginCache = 'plugin.cache';
  static const String pluginUi = 'plugin.ui';
  static const String appIcon = 'app.icon';
  static const String updater = 'updater.update';
  static const String desktop = 'app.desktop';
  static const String localStore = 'storage.local';

  // settings
  static const String settingsSync = 'settings.sync';

  // network and sync
  static const String netState = 'net.state';
  static const String netSyncStart = 'net.sync.start';
  static const String netSyncEnd = 'net.sync.end';
  static const String netSyncError = 'net.sync.error';

  // media and calls
  static const String mediaPlay = 'media.play';
  static const String mediaPause = 'media.pause';
  static const String mediaError = 'media.error';
  static const String commsJoin = 'comms.join';
  static const String commsLeave = 'comms.leave';
  static const String commsScreen = 'comms.screen';
  static const String commsDevices = 'comms.devices';
  static const String commsAudio = 'comms.audio';

  // ui
  static const String uiNavigate = 'ui.navigate';
  static const String uiAction = 'ui.action';
  static const String uiError = 'ui.error';

  // performance
  static const String perfStartup = 'perf.startup';
  static const String perfFrameBudget = 'perf.frame.budget';

  /// Every event declared above, for validation and tests.
  static const Set<String> all = <String>{
    appStart,
    appReady,
    appPause,
    appResume,
    appDetach,
    appErrorFlutter,
    appErrorPlatform,
    appErrorZone,
    httpRequest,
    httpResponse,
    httpError,
    httpRetry,
    httpCancel,
    realtimeConnect,
    realtimeDisconnect,
    realtimePublish,
    realtimeReceive,
    realtimeChannel,
    realtimeInit,
    realtimeError,
    realtimeReconnect,
    dbOpen,
    dbClose,
    dbError,
    dbSlow,
    dbBatch,
    authSessionStart,
    authSessionEnd,
    authTokenRefresh,
    authLogout,
    authQrPoll,
    authTurnstile,
    authQrCamera,
    chatOpen,
    chatSend,
    chatLoad,
    chatError,
    chatQueue,
    filePick,
    fileUpload,
    fileDownload,
    fileResolve,
    fileShare,
    fileStorage,
    notifReceive,
    notifShow,
    notifOpen,
    notifError,
    notifToken,
    notifPermission,
    notifInit,
    notifBridge,
    profileMedia,
    profileDraft,
    pluginSandbox,
    pluginChannel,
    pluginActivity,
    pluginBridge,
    pluginCache,
    pluginUi,
    appIcon,
    updater,
    desktop,
    localStore,
    settingsSync,
    netState,
    netSyncStart,
    netSyncEnd,
    netSyncError,
    mediaPlay,
    mediaPause,
    mediaError,
    commsJoin,
    commsLeave,
    commsScreen,
    commsDevices,
    commsAudio,
    uiNavigate,
    uiAction,
    uiError,
    perfStartup,
    perfFrameBudget,
  };
}
