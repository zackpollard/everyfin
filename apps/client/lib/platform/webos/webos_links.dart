import 'dart:io';

import 'package:flutter/services.dart';

import '../platform.dart';
import '../shared/said_map.dart';

/// The address among the parameters that the app was started with. The TV hands a program all about its start in JSON, as one of its
/// [arguments]; when the app runs already, LG's engine passes on what somebody starts it with.
class WebosLinks implements AppLinks {
  WebosLinks({File? arguments}) : _arguments = arguments ?? File('/proc/self/cmdline');

  static const _engine = MethodChannel('webos/system');
  static const _event = 'sendLaunchParams';
  static const _listener = 'links';

  final File _arguments;

  @override
  Future<void> begin(void Function(String address) onOpen) async {
    void open(Object? parameters) {
      final wish = switch (parameters) {
        final Map<String, Object?> wish => wish,
        final String wish => readMap(wish),
        _ => const <String, Object?>{},
      };
      if (wish['contentTarget'] case final String address) {
        onOpen(address);
      }
    }

    for (final said in (await _arguments.readAsString()).split('\x00')) {
      open(readMap(said)['parameters']);
    }
    await _engine.invokeMethod<void>('connect', {'method': _event, 'instanceId': _listener});
    const EventChannel('webos/system/events/$_event$_listener').receiveBroadcastStream().listen(open);
  }
}
