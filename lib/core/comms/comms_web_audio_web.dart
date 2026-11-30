import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'comms_web_audio.dart' show webAudioElementId;

bool setElementVolume(String cid, double volume) {
  try {
    final el = web.document.getElementById(webAudioElementId(cid));
    if (el == null || !el.instanceOfString('HTMLAudioElement')) {
      return false;
    }
    (el as web.HTMLAudioElement).volume = volume;
    return true;
  } catch (_) {}
  return false;
}
