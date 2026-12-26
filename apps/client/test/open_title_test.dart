import 'dart:async';

import 'package:client/constants.dart';
import 'package:client/screens/details_screen.dart';
import 'package:client/screens/home_shell.dart';
import 'package:client/screens/people_screen.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guests.dart' show phoneSize;
import 'harness.dart';

String _address(String item, {bool isPlaying = true, String server = 's1'}) =>
    '${TitleAddress(serverId: server, itemId: item, isPlaying: isPlaying)}';

Account _newAccount(String id, String name, {String? pin, String server = 's1'}) =>
    Account(serverId: server, serverName: 'Home $server', userId: id, userName: name, token: 'token-$id', pin: pin);

/// With [first] the app was opened by that address. Of several [people] the last one was here before.
Future<TestContext> _start(
  WidgetTester tester, {
  String? first,
  List<Account>? people,
  bool isAskingWho = false,
  Size? phone,
}) async {
  final ctx = TestContext(tester, {
    'GET /Items/m1': newFilm(
      1,
      extra: {
        'UserData': {'PlaybackPositionTicks': const Duration(minutes: 30).inTicks},
      },
    ),
  });
  ctx.platform.links = FakeLinks()..first = first;
  final use = phone == null ? DeviceUse.shared : DeviceUse.carried;
  final store = AccountStore(ctx.platform.store, use: use);
  for (final account in people ?? [_newAccount('u1', 'Zed')]) {
    await store.signIn(account, address: Uri.parse('http://${account.serverId}'));
    await store.update(
      account,
      (known) => known.copyWith(pin: () => account.pin, isPinAlwaysAsked: account.pin != null),
    );
  }
  DevicePreferences(ctx.platform.store, use: use).isAskingWho.value = isAskingWho;
  await ctx.start(isSignedIn: false, phone: phone);
  return ctx;
}

extension on TestContext {
  Future<void> open(String address) async {
    platform.links.open!(address);
    await settle();
  }

  Future<void> enterPin() async {
    for (final digit in ['1', '2', '3', '4']) {
      await fingers.tap(tester.getCenter(find.text(digit)));
    }
    await settle();
  }

  Iterable<Uri?> get played => platform.player.sessions.map((session) => session.uri);
}

Finder get _page => find.byType(DetailsScreen);

void main() {
  testWidgets('a title that another app opens plays at once from where it was left', (tester) async {
    final ctx = await _start(tester, first: _address('m1'));

    expect(ctx.played, hasLength(1));
    expect(ctx.platform.player.sessions.single.log, contains('seek 1800'));
    expect(ctx.services.titleWish.value, isNull);

    // Back leads to the start page, as from any other title.
    await ctx.back();
    await ctx.back();
    expect(find.byType(HomeShell).hitTestable(), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('without that wish its page opens', (tester) async {
    final ctx = await _start(tester);
    await ctx.open(_address('m1', isPlaying: false));

    expect(_page, findsOneWidget);
    expect(ctx.played, isEmpty);
    await ctx.finish();
  });

  testWidgets('a page takes the place of what plays, and a title the place of another', (tester) async {
    final ctx = await _start(tester, first: _address('m1'));

    await ctx.open(_address('m2'));
    expect(ctx.played, hasLength(2));
    expect(ctx.session.player.state.value.item?.id, 'm2');

    await ctx.open(_address('m3', isPlaying: false));
    expect(ctx.session.player.hasVideo, isFalse);
    expect(_page.hitTestable(), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('the page of what plays takes its place as well', (tester) async {
    final ctx = await _start(tester, first: _address('m1'));

    await ctx.open(_address('m1', isPlaying: false));

    expect(ctx.session.player.hasVideo, isFalse);
    expect(_page.hitTestable(), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('what is open already only goes on', (tester) async {
    final ctx = await _start(tester, first: _address('m1'));
    await ctx.session.player.pause();

    await ctx.open(_address('m1'));

    expect(ctx.played, hasLength(1));
    expect(ctx.platform.player.sessions.single.log.last, 'play');
    await ctx.finish();
  });

  group('of two that are opened at once only the last one counts, whichever is answered first:', () {
    Future<TestContext> openBoth(WidgetTester tester, {required String slow, required String quick}) async {
      final ctx = await _start(tester);
      final late = Completer<Object?>();
      ctx.server.answers['GET /Items/m2'] = late;
      await ctx.open(slow);
      await ctx.open(quick);
      late.complete(newFilm(2));
      await ctx.settle();
      return ctx;
    }

    for (final isPlaying in [true, false]) {
      final before = isPlaying ? 'one to play' : 'a page';
      testWidgets('$before, then one to play', (tester) async {
        final ctx = await openBoth(
          tester,
          slow: _address('m2', isPlaying: isPlaying),
          quick: _address('m1'),
        );

        expect(ctx.session.player.state.value.item?.id, 'm1');
        expect(ctx.played, hasLength(1));
        await ctx.finish();
      });

      testWidgets('$before, then a page', (tester) async {
        final ctx = await openBoth(
          tester,
          slow: _address('m2', isPlaying: isPlaying),
          quick: _address('m1', isPlaying: false),
        );

        expect(tester.widget<DetailsScreen>(_page.hitTestable()).itemId, 'm1');
        expect(ctx.played, isEmpty);
        await ctx.finish();
      });
    }

    testWidgets('a series whose next episode is still looked for, then a page', (tester) async {
      final ctx = await _start(tester);
      final late = Completer<Object?>();
      ctx.server.answers
        ..['GET /Items/a'] = <String, Object?>{'Id': 'a', 'Type': 'Series', 'Name': 'Some Series'}
        ..['GET /Shows/NextUp'] = late;
      await ctx.open(_address('a'));
      await ctx.open(_address('m1', isPlaying: false));
      late.complete(
        newPage([
          newFilm(2, extra: {'Type': 'Episode', 'SeriesId': 'a'}),
        ]),
      );
      await ctx.settle();

      expect(_page.hitTestable(), findsOneWidget);
      expect(ctx.played, isEmpty);
      await ctx.finish();
    });

    testWidgets('a page that waits for the end of a film, then another film', (tester) async {
      final ctx = await _start(tester, first: _address('m1'));
      final ending = ctx.platform.player.sessions.single.holdClose = Completer<void>();
      await ctx.open(_address('m3', isPlaying: false));
      await ctx.open(_address('m2'));
      ending.complete();
      await ctx.settle();

      expect(ctx.session.player.state.value.item?.id, 'm2');
      expect(_page, findsNothing);
      await ctx.finish();
    });
  });

  testWidgets('it says so when the title is gone, or not for this person', (tester) async {
    final ctx = await _start(tester, first: _address('gone'));

    expect(find.text('This title is no longer there'), findsOneWidget);
    expect(ctx.played, isEmpty);
    await ctx.finish();
  });

  for (final (what, people) in [
    ('is on that server', [_newAccount('u1', 'Zed')]),
    ('is signed in at all', const <Account>[]),
  ]) {
    testWidgets('it says so when nobody here $what', (tester) async {
      final ctx = await _start(
        tester,
        first: _address('m1', server: 's9'),
        people: people,
      );

      expect(find.text('Nobody here is on that server'), findsOneWidget);
      expect(find.textContaining('s9'), findsNothing);
      expect(ctx.played, isEmpty);
      await ctx.finish();
    });
  }

  group('with several people', () {
    final amy = _newAccount('u2', 'Amy', pin: '1234');
    final zed = _newAccount('u1', 'Zed');

    for (final (device, screen) in [('a TV', null), ('a phone', phoneSize)]) {
      testWidgets('on $device someone with a PIN is asked for it first', (tester) async {
        final ctx = await _start(tester, first: _address('m1'), people: [zed, amy], phone: screen);
        await (screen == null ? ctx.press([select]) : null);
        expect(find.text('PIN for Amy'), findsOneWidget);
        expect(ctx.played, isEmpty);
        expect(ctx.server.to('/Items/m1'), isEmpty);

        await ctx.enterPin();

        expect(ctx.services.accounts.active.value?.userName, 'Amy');
        expect(ctx.played, hasLength(1));
        await ctx.finish();
      });
    }

    testWidgets('someone who was away for long enters their PIN again first', (tester) async {
      final ctx = await _start(tester, people: [zed, amy]);
      await ctx.press([select]);
      await ctx.enterPin();
      expect(find.byType(HomeShell), findsOneWidget);

      hideApp(tester);
      await tester.pump(const Duration(hours: 9));
      ctx.platform.links.open!(_address('m1'));
      await tester.pump();
      showApp(tester);
      await ctx.settle();
      expect(find.byType(PeopleScreen), findsOneWidget);
      expect(ctx.played, isEmpty);

      await ctx.press([select]);
      await ctx.enterPin();
      expect(ctx.played, hasLength(1));
      await ctx.finish();
    });

    testWidgets('so does someone whose app stood there in sight with nobody touching it', (tester) async {
      final ctx = await _start(tester, people: [zed, amy]);
      await ctx.press([select]);
      await ctx.enterPin();
      await ctx.settle(visitLimit + const Duration(minutes: 1));

      await ctx.open(_address('m1'));
      expect(find.byType(PeopleScreen).hitTestable(), findsOneWidget);
      expect(ctx.played, isEmpty);

      await ctx.press([select]);
      await ctx.enterPin();
      expect(ctx.services.accounts.active.value?.userName, 'Amy');
      expect(ctx.played, hasLength(1));
      await ctx.finish();
    });

    testWidgets('it waits until somebody has said that they are watching', (tester) async {
      final ctx = await _start(tester, first: _address('m1'), people: [amy, zed], isAskingWho: true);
      expect(find.byType(PeopleScreen), findsOneWidget);
      expect(ctx.played, isEmpty);

      await ctx.press([select]);

      expect(ctx.services.accounts.active.value?.userName, 'Zed');
      expect(ctx.played, hasLength(1));
      await ctx.finish();
    });

    testWidgets('it waits no longer than whoever wanted it would', (tester) async {
      final ctx = await _start(tester, first: _address('m1'), people: [amy, zed], isAskingWho: true);
      await ctx.settle(titleWishLimit + const Duration(minutes: 1));

      // The first one ends the screensaver.
      await ctx.press([select, select]);

      expect(find.byType(HomeShell), findsOneWidget);
      expect(ctx.played, isEmpty);
      await ctx.finish();
    });

    testWidgets('it asks for someone on the server of the title, with their PIN', (tester) async {
      final bea = _newAccount('u3', 'Bea', server: 's2', pin: '1234');
      final ctx = await _start(
        tester,
        first: _address('m1', server: 's2'),
        people: [bea, zed],
      );
      expect(find.text('This title is on Home s2'), findsOneWidget);

      await ctx.press([select]);
      expect(find.text('PIN for Bea'), findsOneWidget);
      expect(ctx.played, isEmpty);

      await ctx.enterPin();

      expect(ctx.services.accounts.active.value?.userName, 'Bea');
      expect(ctx.played.map((uri) => uri?.host), ['s2']);
      await ctx.finish();
    });

    testWidgets('whoever stays keeps what they had', (tester) async {
      final bea = _newAccount('u3', 'Bea', server: 's2');
      final ctx = await _start(
        tester,
        first: _address('m1', server: 's2'),
        people: [bea, zed],
      );

      await tester.binding.handlePopRoute();
      await ctx.settle();

      expect(ctx.services.accounts.active.value?.userName, 'Zed');
      expect(ctx.services.titleWish.value, isNull);
      expect(ctx.played, isEmpty);
      await ctx.finish();
    });
  });
}
