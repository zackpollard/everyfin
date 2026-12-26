import 'package:flutter/services.dart';

import '../platform.dart';

/// Shown by `Keyboard.swift`.
class TvosKeyboard implements SystemKeyboard {
  const TvosKeyboard();

  static const _channel = MethodChannel('client/keyboard');

  @override
  Future<String?> type({
    required String title,
    String detail = '',
    String initial = '',
    bool isSecret = false,
    bool isAddress = false,
  }) => _channel.invokeMethod<String>('type', {
    'title': title,
    'detail': detail,
    'text': initial,
    'isSecret': isSecret,
    'isAddress': isAddress,
  });
}
