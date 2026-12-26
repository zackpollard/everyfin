import 'dart:convert';
import 'dart:io';

import 'package:client/platform/tizen/tizen_links.dart';
import 'package:client/platform/webos/webos_links.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _address = 'everyfin://title/s1/m1?play=1';

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late List<String> opened;
  setUp(() => opened = []);

  group('on a TV of Samsung', () {
    const channel = MethodChannel('client/links');

    /// The program around the app, which was opened with [first].
    Future<void> begin({String? first}) async {
      messenger.setMockMethodCallHandler(channel, (_) async => first);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await TizenLinks().begin(opened.add);
    }

    Future<void> say(String wish) =>
        messenger.handlePlatformMessage(channel.name, channel.codec.encodeMethodCall(MethodCall('open', wish)), (_) {});

    test('opens what the app was started with, and what others want later', () async {
      await begin(first: jsonEncode({'values': _address}));
      await say(jsonEncode({'values': 'everyfin://title/s1/m2'}));

      expect(opened, [_address, 'everyfin://title/s1/m2']);
    });

    for (final wish in [_address, '{', '[]', '{}', '{"values": 5}']) {
      test('leaves alone what is no address in the usual place: $wish', () async {
        await begin(first: wish);

        expect(opened, isEmpty);
      });
    }
  });

  group('on a TV of LG', () {
    const engine = MethodChannel('webos/system');
    late MockStreamHandlerEventSink starts;

    /// The app was started with these [words].
    Future<void> begin(List<String> words) async {
      messenger.setMockMethodCallHandler(engine, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(engine, null));
      messenger.setMockStreamHandler(
        const EventChannel('webos/system/events/sendLaunchParamslinks'),
        MockStreamHandler.inline(onListen: (_, events) => starts = events..success('{}')),
      );
      final folder = Directory.systemTemp.createTempSync('links');
      addTearDown(() => folder.deleteSync(recursive: true));
      final arguments = File('${folder.path}/cmdline')..writeAsStringSync(words.map((word) => '$word\x00').join());
      await WebosLinks(arguments: arguments).begin(opened.add);
    }

    for (final (name, wish) in [
      ('as they are', {'contentTarget': _address}),
      ('as a text', jsonEncode({'contentTarget': _address})),
    ]) {
      test('opens what is in the parameters, $name', () async {
        await begin([
          '/media/app/everyfin',
          jsonEncode({'event': 'launch', 'parameters': wish}),
        ]);

        expect(opened, [_address]);
      });
    }

    test('opens what the app is started with while it runs', () async {
      await begin(['/media/app/everyfin']);
      await pumpEventQueue();
      starts.success(jsonEncode({'contentTarget': _address}));
      await pumpEventQueue();

      expect(opened, [_address]);
    });

    for (final words in [
      <String>[],
      ['{'],
      ['{"appDesc": {}}'],
      ['{"parameters": {}}'],
      ['{"parameters": ""}'],
      ['{"parameters": {"contentTarget": {}}}'],
    ]) {
      test('opens nothing without an address: $words', () async {
        await begin(['/media/app/everyfin', ...words]);

        expect(opened, isEmpty);
      });
    }
  });
}
