import 'dart:io';

import '../shared/computer.dart';

/// What an Apple TV says about itself.
class TvosFacts {
  TvosFacts.of(Map<String, Object?> description)
    : kind = description['kind']! as String,
      system = description['system']! as String,
      memory = description['memory']! as int,
      cache = description['cache']! as String,
      isComingBack = description['isComingBack']! as bool,
      isSimulated = description['isSimulated']! as bool;

  /// tvOS keeps the name that its owner gave it to itself.
  final String kind;

  /// Such as "tvOS 26.5".
  final String system;

  /// In bytes, for all apps together.
  final int memory;

  /// A folder that the system may empty whenever it needs the room. An app has no other one.
  final String cache;

  /// Whether the system ended the app behind the back of whoever opens it now.
  final bool isComingBack;

  /// Whether this is none that anybody could buy.
  final bool isSimulated;
}

/// What only an Apple TV is asked, by `tvos/Runner/Device.swift`.
class TvosDevice extends Computer {
  const TvosDevice(super.logger);

  Future<TvosFacts> describe() async =>
      TvosFacts.of((await Computer.channel.invokeMapMethod<String, Object?>('describe'))!);

  /// Whether tvOS keeps this app from a [neighbour] at home, because its owner has said no.
  Future<bool> isKeptFrom(InternetAddress neighbour) async =>
      (await Computer.channel.invokeMethod<bool>('isKeptFrom', neighbour.address))!;

  /// Shows the home page of the TV. The app stays as it is, until tvOS needs the room.
  Future<void> leave() => Computer.channel.invokeMethod('leave');

  /// Shows what this app may do, for its owner to change.
  Future<void> openSettings() => Computer.channel.invokeMethod('openSettings');
}
