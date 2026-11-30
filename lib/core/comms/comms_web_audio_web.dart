import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'comms_web_audio.dart' show webAudioElementId;

/// Container LiveKit appends its audio elements to.
const String _containerId = 'livekit_audio_container';

bool setElementVolume(String cid, double volume) {
  try {
    final element = _audioElementFor(cid);
    if (element == null) return false;

    element.volume = volume;
    return true;
  } catch (_) {}
  return false;
}

/// The audio element LiveKit created for a track.
///
/// The id is `livekit_audio_<cid>`, but the track id can change between the
/// attach and the moment the menu is opened (a re-subscribe builds a new
/// element). Exact id first, then a suffix match, then the only element of the
/// container: a single element cannot be the wrong one.
web.HTMLAudioElement? _audioElementFor(String cid) {
  final exact = web.document.getElementById(webAudioElementId(cid));
  if (exact != null && exact.instanceOfString('HTMLAudioElement')) {
    return exact as web.HTMLAudioElement;
  }

  final container = web.document.getElementById(_containerId);
  final scope = container ?? web.document.body;
  if (scope == null) return null;

  final nodes = scope.querySelectorAll('audio');
  web.HTMLAudioElement? single;
  var count = 0;

  for (var index = 0; index < nodes.length; index++) {
    final node = nodes.item(index);
    if (node == null || !node.instanceOfString('HTMLAudioElement')) continue;

    final audio = node as web.HTMLAudioElement;
    count++;
    single = audio;

    if (audio.id.endsWith(cid)) return audio;
  }

  return count == 1 ? single : null;
}
