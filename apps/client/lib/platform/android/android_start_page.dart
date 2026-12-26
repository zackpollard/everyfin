import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/services.dart';

/// The row "Watch next" of Android TV and Google TV, reached through `StartPage.kt`.
class AndroidStartPage implements StartPage {
  const AndroidStartPage();

  static const _channel = MethodChannel('client/start_page');

  @override
  Future<List<String>> findMissing(List<String> names) async =>
      (await _channel.invokeListMethod<String>('findMissing', names))!;

  @override
  Future<void> keepPicture(String name, Uint8List bytes) =>
      _channel.invokeMethod('keepPicture', {'name': name, 'bytes': bytes});

  @override
  Future<void> show(List<StartTitle> titles) => _channel.invokeMethod('show', [
    for (final title in titles)
      {
        'id': title.address.itemId,
        'address': '${title.address}',
        'name': title.name,
        'isEpisode': title.isEpisode,
        'watchedAt': title.watchedAt.millisecondsSinceEpoch,
        'position': title.position.inMilliseconds,
        'length': title.length?.inMilliseconds,
        'episodeName': title.episodeName,
        'season': title.season,
        'episode': title.episode,
        'picture': title.pictureName,
      },
  ]);

  @override
  Future<void> clear() => _channel.invokeMethod('clear');

  @override
  void answer(Future<void> Function() onRenew) {
    _channel.setMethodCallHandler((_) => onRenew());
    unawaited(_channel.invokeMethod<void>('begin'));
  }
}
