import 'package:core/core.dart';
import 'package:flutter/services.dart';

/// The settings and sign-ins on an Apple TV, where no file of an app is safe, see `Kept.swift`. They are kept as a whole.
class KeptStore implements KeyValueStore {
  KeptStore._(this._logger, this._values);

  static const _channel = MethodChannel('client/kept');

  /// tvOS ends an app that keeps a megabyte in there, and warns it from half of that on. These are characters, and few of them
  /// take more than a byte.
  static const _most = 400 << 10;

  static Future<KeptStore> open(Logger logger) async =>
      KeptStore._(logger, (await _channel.invokeMapMethod<String, String>('recall'))!);

  final Logger _logger;
  final Map<String, String> _values;
  Future<void> _lastWrite = Future.value();

  @override
  String? read(String key) => _values[key];

  @override
  Future<void> write(String key, String? value) {
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
    return _save();
  }

  @override
  Future<void> removeAll(String prefix) {
    _values.removeWhere((key, _) => key.startsWith(prefix));
    return _save();
  }

  @override
  Future<void> flush() => _lastWrite.onError((_, _) {});

  Future<void> _save() async {
    final length = _values.entries.fold(0, (sum, entry) => sum + entry.key.length + entry.value.length);
    if (length > _most) {
      return _logger.error('The settings have become too long to keep: $length');
    }

    await (_lastWrite = _channel.invokeMethod<void>('keep', _values));
  }
}
