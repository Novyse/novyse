import 'dart:collection';

import 'package:livekit_client/livekit_client.dart';

/// A [Room] with no engine behind it.
///
/// `livekit_client`'s `Room` is a plain class with a public event emitter, so a
/// subclass can stand in for a joined room on the VM: the comms controller sees
/// a room, [emit] delivers the events a real one would, and nothing touches the
/// network or the native WebRTC layer.
///
/// The controller creates its own `Room` when joining, so a fake room seeded
/// into `CommsState.room` covers everything that acts *on* a connected room
/// (leave, teardown, device re-routing, screen-share bookkeeping).
class FakeRoom extends Room {
  FakeRoom({super.roomOptions});

  /// Urls passed to [connect], in order.
  final List<String> connects = <String>[];

  /// Tokens passed to [connect], in order.
  final List<String> tokens = <String>[];

  /// When set, [connect] throws it instead of succeeding.
  Object? connectError;

  /// The participant this room reports as local, by default none.
  LocalParticipant? local;

  /// Remote participants, empty unless [remote] is set.
  Map<String, RemoteParticipant> remote = <String, RemoteParticipant>{};

  /// How many times [disconnect] ran.
  int disconnectCalls = 0;

  /// How many times [dispose] ran.
  int disposeCalls = 0;

  /// When false, [dispose] reports a failure the way a dead engine would.
  bool disposeResult = true;

  /// Rooms created with this flag update their state like a real room.
  bool notifyOnEmit = true;

  @override
  Future<void> connect(
    String url,
    String token, {
    ConnectOptions? connectOptions,
    @Deprecated('deprecated, please use roomOptions on the Room constructor')
    RoomOptions? roomOptions,
    FastConnectOptions? fastConnectOptions,
  }) async {
    connects.add(url);
    tokens.add(token);
    final error = connectError;
    if (error != null) throw error;
  }

  @override
  LocalParticipant? get localParticipant => local;

  @override
  UnmodifiableMapView<String, RemoteParticipant> get remoteParticipants =>
      UnmodifiableMapView<String, RemoteParticipant>(remote);

  @override
  Future<bool> disconnect() async {
    disconnectCalls++;
    return true;
  }

  @override
  Future<bool> dispose() async {
    disposeCalls++;
    // The engine of a fake room still owns its listeners: let it release them.
    Object? failure;
    try {
      await super.dispose();
    } catch (error) {
      failure = error;
    }
    return disposeResult && failure == null;
  }

  /// Delivers [event] to every listener of this room.
  ///
  /// The comms controller subscribes its own listeners on join, so the events
  /// that a live room emits can be replayed here in any order. `Room` exposes
  /// its event emitter only for its own internals, which is exactly what a
  /// stand-in for a live room has to drive from outside.
  void emit(RoomEvent event) =>
      // ignore: invalid_use_of_internal_member
      events.emit(event);
}
