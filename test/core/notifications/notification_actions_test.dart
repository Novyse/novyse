import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/notifications/notification_actions.dart';

/// The notification handlers must never throw: a bad payload from the OS is
/// dropped, not propagated into the notification callback.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('marking an empty notification as read does nothing', () async {
    await NotificationActions.handleMarkAsRead(
      chatUUID: '',
      subID: 0,
      messageId: 'm1',
    );
    await NotificationActions.handleMarkAsRead(
      chatUUID: 'chat-1',
      subID: 0,
      messageId: '',
    );
  });

  test('marking as read without a database is swallowed', () async {
    await NotificationActions.handleMarkAsRead(
      chatUUID: 'chat-1',
      subID: 0,
      messageId: 'm1',
    );
  });

  test('a quick reply with no text is dropped', () async {
    await NotificationActions.handleReply(
      chatUUID: 'chat-1',
      subID: 0,
      text: '   ',
    );
  });

  test('a quick reply without a chat is dropped', () async {
    await NotificationActions.handleReply(
      chatUUID: '',
      subID: 0,
      text: 'hello',
    );
  });

  test('a quick reply without a local user is dropped', () async {
    await NotificationActions.handleReply(
      chatUUID: 'chat-1',
      subID: 0,
      text: 'hello',
    );
  });

  test('the action ids are the ones the platforms send', () {
    expect(NotificationActionIds.reply, 'reply');
    expect(NotificationActionIds.markAsRead, 'mark_read');
    expect(NotificationActionIds.commsMute, 'comms_mute');
    expect(NotificationActionIds.commsUnmute, 'comms_unmute');
    expect(NotificationActionIds.commsToggleMic, 'comms_toggle_mic');
    expect(NotificationActionIds.commsCameraOn, 'comms_camera_on');
    expect(NotificationActionIds.commsCameraOff, 'comms_camera_off');
    expect(NotificationActionIds.commsToggleVideo, 'comms_toggle_video');
    expect(NotificationActionIds.commsLeave, 'comms_leave');
  });
}
