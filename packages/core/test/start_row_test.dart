import 'dart:async';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'fakes.dart';

final _home = Uri.parse('http://server');
final _day = DateTime.utc(2026, 12, 26, 20);

class _Page implements StartPage {
  /// What stands there, by its address. Null once this app has nothing there and is not asked for anything.
  List<StartTitle>? titles;
  final pictures = <String>{};
  final calls = <String>[];
  Future<void> Function()? onRenew;

  @override
  Future<List<String>> findMissing(List<String> names) async => [...names.where((name) => !pictures.contains(name))];

  @override
  Future<void> keepPicture(String name, Uint8List bytes) async {
    calls.add('picture');
    pictures.add(name);
  }

  @override
  Future<void> show(List<StartTitle> titles) async {
    calls.add('show');
    this.titles = titles;
  }

  @override
  Future<void> clear() async {
    calls.add('clear');
    titles = null;
    pictures.clear();
  }

  @override
  void answer(Future<void> Function() onRenew) => this.onRenew = onRenew;
}

WatchedItem _film(String id, {String type = 'Movie', int minutes = 30, String? location}) => (
  item: BaseItemDto({
    'Id': id,
    'Type': type,
    'Name': 'Film $id',
    'LocationType': ?location,
    'RunTimeTicks': const Duration(minutes: 90).inTicks,
    'ImageTags': {'Thumb': 'tag$id'},
    'UserData': {'PlaybackPositionTicks': Duration(minutes: minutes).inTicks},
  }),
  date: _day,
);

class _Context {
  _Context({List<Account> people = const [_amy], String? last, this.isAskingWho = false}) {
    accounts = AccountStore(store, isAskingWho: () => isAskingWho);
    for (final person in people) {
      unawaited(accounts.signIn(person, address: _home, proof: Proof.password));
      if (person.pin != null) {
        unawaited(accounts.update(person, (known) => known.copyWith(pin: () => person.pin)));
      }
    }
    unawaited(accounts.activate(accounts.find(last ?? people.lastOrNull?.id)));
  }

  final store = MemoryStore();
  final page = _Page();
  final logger = MemoryLogger();
  final unwanted = <String>{};
  bool isAskingWho;
  late final AccountStore accounts;

  /// What a server says about each person.
  Future<List<WatchedItem>> Function(Account account) find = (account) async => [_film('of-${account.userId}')];
  Future<Uint8List> Function(Artwork picture) load = (_) async => Uint8List(1);
  late final sut = StartRow(
    page: page,
    accounts: accounts,
    isWanted: (account) => !unwanted.contains(account.userId),
    find: (account) => find(account),
    loadPicture: (_, picture) => load(picture),
    logger: logger,
  );

  List<String>? get shown => page.titles?.map((title) => title.address.itemId).toList();
}

const _amy = Account(serverId: 's1', serverName: 'Home', userId: 'amy', userName: 'Amy', token: 't1');
const _ben = Account(serverId: 's1', serverName: 'Home', userId: 'ben', userName: 'Ben', token: 't2');
final _locked = _ben.copyWith(pin: () => '1234');

void main() {
  group('StartRow', () {
    for (final (what, ctx, shown) in [
      ('the one person here', _Context(), ['of-amy']),
      ('whoever used the TV last', _Context(people: [_amy, _ben], last: _amy.id), ['of-amy']),
      ('nobody when nobody is signed in', _Context(people: []), null),
      ('nobody when the last one has a PIN', _Context(people: [_amy, _locked]), null),
      ('nobody when the only one has a PIN', _Context(people: [_locked]), null),
      ('nobody when the app asks who is watching', _Context(people: [_amy, _ben], isAskingWho: true), null),
      ('the only one, whom nobody asks who they are', _Context(isAskingWho: true), ['of-amy']),
      ('nobody when they do not want it', _Context()..unwanted.add('amy'), null),
    ]) {
      test('has titles of $what', () async {
        await ctx.sut.renew();

        expect(ctx.shown, shown);
        expect(ctx.logger.errors, isEmpty);
      });
    }

    group('goes at once, without a word from a server,', () {
      for (final (moment, change) in <(String, Future<void> Function(_Context))>[
        ('when somebody else is there', (ctx) => ctx.accounts.activate(_ben)),
        ('when they get a PIN', (ctx) => ctx.accounts.update(_amy, (known) => known.copyWith(pin: () => '1234'))),
        ('when they sign out', (ctx) => ctx.accounts.remove(_amy)),
        ('when the server has signed them out', (ctx) => ctx.accounts.expire('t1')),
        (
          'when the app asks who is watching from now on',
          (ctx) async {
            ctx.isAskingWho = true;
            ctx.sut.check();
          },
        ),
        (
          'when they no longer want it',
          (ctx) async {
            ctx.unwanted.add('amy');
            ctx.sut.check();
          },
        ),
      ]) {
        test(moment, () async {
          final ctx = _Context(people: [_amy, _ben], last: _amy.id);
          await ctx.sut.renew();
          expect(ctx.shown, ['of-amy']);
          ctx.find = (_) => fail('Nobody asks');

          await change(ctx);
          await pumpEventQueue();

          expect(ctx.shown, isNull);
          expect(ctx.page.calls.where((call) => call == 'clear'), hasLength(1));
        });

        test('$moment, with a picture that was still on its way', () async {
          final held = Completer<Uint8List>();
          final ctx = _Context(people: [_amy, _ben], last: _amy.id)..load = (_) => held.future;
          final renewed = ctx.sut.renew();
          await pumpEventQueue();

          await change(ctx);
          held.complete(Uint8List(1));
          await renewed;

          expect(ctx.page.pictures, isEmpty);
          expect(ctx.shown, isNull);
        });
      }
    });

    test('stays when something else changes about them', () async {
      final ctx = _Context(people: [_amy, _ben], last: _amy.id);
      await ctx.sut.renew();

      await ctx.accounts.update(_amy, (known) => known.copyWith(userName: 'Amelia'));
      ctx.sut.check();
      await pumpEventQueue();

      expect(ctx.shown, ['of-amy']);
      expect(ctx.page.calls, isNot(contains('clear')));
    });

    for (final (moment, isLate) in [('the server answers', false), ('a picture is there', true)]) {
      test('never has titles of somebody who has left before $moment', () async {
        final held = Completer<void>();
        final ctx = _Context(people: [_amy, _ben], last: _amy.id);
        ctx.find = (account) async {
          await (isLate ? null : held.future);
          return [_film('of-${account.userId}')];
        };
        ctx.load = (_) async {
          await (isLate ? held.future : null);
          return Uint8List(1);
        };

        final renewed = ctx.sut.renew();
        await pumpEventQueue();
        await ctx.accounts.activate(_ben);
        held.complete();
        await renewed;

        expect(ctx.page.calls, isNot(contains('show')));
        expect(ctx.shown, isNull);
      });
    }

    test('takes away what an ended program has left, although nobody is there', () async {
      final ctx = _Context(people: [_locked]);
      ctx.page.titles = const [];

      await ctx.sut.renew();

      expect(ctx.shown, isNull);
    });

    test('has films and episodes only, and the first ten of them', () async {
      final ctx = _Context();
      ctx.find = (_) async => [
        _film('own', type: 'Video'),
        _film('clip', type: 'MusicVideo'),
        _film('missing', type: 'Episode', location: 'Virtual'),
        for (var i = 0; i < 12; i++) _film('$i', type: i.isEven ? 'Movie' : 'Episode'),
      ];

      await ctx.sut.renew();

      expect(ctx.shown, [for (var i = 0; i < 10; i++) '$i']);
    });

    test('stays as it was when the server does not answer', () async {
      final ctx = _Context();
      await ctx.sut.renew();
      ctx.find = (_) async => throw const ServerUnreachable('gone');

      await ctx.sut.renew();

      expect(ctx.shown, ['of-amy']);
      expect(ctx.logger.errors.single, startsWith('Could not change the start page'));
    });

    test('is empty but still asked for when there is nothing to go on with', () async {
      final ctx = _Context();
      ctx.find = (_) async => [];

      await ctx.sut.renew();

      expect(ctx.shown, isEmpty);
    });

    test('loads each picture once, and does without one that is not to be had', () async {
      final ctx = _Context();
      final asked = <String>[];
      ctx.find = (_) async => [_film('1'), _film('2')];
      ctx.load = (picture) async {
        asked.add(picture.itemId);
        return picture.itemId == '2' ? throw const ServerUnreachable('gone') : Uint8List(1);
      };

      await ctx.sut.renew();
      await ctx.sut.renew();

      expect(ctx.shown, ['1', '2']);
      expect(asked, ['1', '2', '2']);
      expect(ctx.logger.errors, isEmpty);
    });

    test('hears of nobody any more once it is closed', () async {
      final ctx = _Context(people: [_amy, _ben], last: _amy.id);
      await ctx.sut.renew();

      ctx.sut.close();
      await ctx.accounts.activate(_ben);

      expect(ctx.shown, ['of-amy']);
    });
  });

  group('StartTitle', () {
    test('goes on with an episode under the name of its series, with a picture that gives nothing away', () {
      final title = StartTitle.of((
        item: BaseItemDto({
          'Id': 'e1',
          'Type': 'Episode',
          'Name': 'The One',
          'SeriesName': 'Some Series',
          'SeriesId': 'a',
          'ParentIndexNumber': 2,
          'IndexNumber': 3,
          'RunTimeTicks': const Duration(minutes: 45).inTicks,
          'ImageTags': const {'Primary': 'still'},
          'ParentThumbItemId': 'a',
          'ParentThumbImageTag': 'thu:mb',
          'UserData': {'PlaybackPositionTicks': const Duration(minutes: 12).inTicks},
        }),
        date: _day,
      ), serverId: 's1');

      expect('${title.address}', 'everyfin://title/s1/e1?play=1');
      expect((title.name, title.episodeName, title.isEpisode), ('Some Series', 'The One', true));
      expect((title.season, title.episode), (2, 3));
      expect((title.position, title.length), (const Duration(minutes: 12), const Duration(minutes: 45)));
      expect(title.pictureName, 'a-Thumb-thumb');
    });

    test('begins an episode that comes next at its start', () {
      final title = StartTitle.of(_film('e2', type: 'Episode', minutes: 0), serverId: 's1');

      expect(title.position, Duration.zero);
    });

    test('has a film under its own name, and no picture where there is none', () {
      final title = StartTitle.of((
        item: BaseItemDto(const {'Id': 'f1', 'Type': 'Movie', 'Name': 'Some Film'}),
        date: _day,
      ), serverId: 's1');

      expect((title.name, title.episodeName, title.isEpisode, title.pictureName), ('Some Film', null, false, null));
    });
  });
}
