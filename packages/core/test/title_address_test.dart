import 'package:core/core.dart';
import 'package:test/test.dart';

const _server = '6f0c1d8b2a3e4f5061728394a5b6c7d8';
const _item = '0a1b2c3d4e5f60718293a4b5c6d7e8f9';

void main() {
  group('TitleAddress', () {
    for (final (text, isPlaying) in [
      ('everyfin://title/$_server/$_item', false),
      ('everyfin://title/$_server/$_item?play=1', true),
      ('everyfin://title/$_server/$_item?from=tv&play=1', true),
      ('everyfin://title/$_server/$_item?play=0', false),
      ('Everyfin://title/$_server/$_item/?play=1\n', true),
    ]) {
      test('reads $text', () {
        expect(TitleAddress.tryParse(text), TitleAddress(serverId: _server, itemId: _item, isPlaying: isPlaying));
      });
    }

    test('knows an ID that is written with dashes', () {
      final read = TitleAddress.tryParse('everyfin://title/$_server/0a1b2c3d-4e5f-6071-8293-a4b5c6d7e8f9');

      expect(read, const TitleAddress(serverId: _server, itemId: _item));
    });

    for (final text in [
      '',
      'https://everyfin.org/in',
      'https://title/$_server/$_item',
      'everyfin://title/$_server',
      'everyfin://title/$_server/$_item/more',
      'everyfin://title//$_item',
      'everyfin://other/$_server/$_item',
      'everyfin://title/$_server/..%2F..%2FUsers',
      'everyfin://title/$_server/$_item%3Fuserid=1',
      'everyfin://title/%',
    ]) {
      test('passes over "$text"', () => expect(TitleAddress.tryParse(text), isNull));
    }

    for (final isPlaying in [true, false]) {
      test('reads what it has written ${isPlaying ? 'for playing' : 'for a page'}', () {
        final address = TitleAddress(serverId: _server, itemId: _item, isPlaying: isPlaying);

        expect(TitleAddress.tryParse('$address'), address);
      });
    }
  });
}
