import 'package:client/platform/android/android_start_page.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

void main() {
  const channel = MethodChannel('client/start_page');
  const sut = AndroidStartPage();
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late List<MethodCall> calls;
  setUp(() {
    calls = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'findMissing' ? ['two'] : null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('says all that the row shows of an episode', () async {
    final watchedAt = DateTime.utc(2026, 12, 24, 20);
    await sut.show([
      StartTitle(
        address: const TitleAddress(serverId: 's1', itemId: 'e2', isPlaying: true),
        name: 'Harbour',
        isEpisode: true,
        watchedAt: watchedAt,
        position: const Duration(minutes: 5),
        length: const Duration(minutes: 50),
        episodeName: 'The storm',
        season: 1,
        episode: 2,
        picture: const Artwork(itemId: 'series', type: ImageType.thumb, tag: 't1'),
      ),
    ]);

    expect(calls.single.method, 'show');
    expect(calls.single.arguments, [
      {
        'id': 'e2',
        'address': 'everyfin://title/s1/e2?play=1',
        'name': 'Harbour',
        'isEpisode': true,
        'watchedAt': watchedAt.millisecondsSinceEpoch,
        'position': 300000,
        'length': 3000000,
        'episodeName': 'The storm',
        'season': 1,
        'episode': 2,
        'picture': 'series-Thumb-t1',
      },
    ]);
  });

  test('asks which pictures the TV still needs', () async {
    expect(await sut.findMissing(['one', 'two']), ['two']);
  });

  test('has the TV wait until all is as it should be', () async {
    var isDone = false;
    sut.answer(() => Future<void>.delayed(Duration.zero, () => isDone = true));

    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('renew')),
      (_) => expect(isDone, isTrue),
    );

    expect(calls.map((call) => call.method), ['begin']);
    expect(isDone, isTrue);
  });
}
