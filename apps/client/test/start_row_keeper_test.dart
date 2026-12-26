import 'dart:async';

import 'package:client/start_row_keeper.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';

Account _newAccount(String id, {String? pin}) =>
    Account(serverId: 's1', serverName: 'Home', userId: id, userName: id, token: 'token-$id', pin: pin);

/// A TV with these [people], of whom the last one was here before. Each has a film of their own that they are in.
Future<TestContext> _newTv(WidgetTester tester, {List<Account>? people, bool isAskingWho = true}) async {
  final ctx = TestContext(tester, {
    'GET /Users/Me': <String, Object?>{},
    'POST /Sessions/Logout': 204,
    'GET /UserItems/Resume': (ApiRequest request) => newPage([
      newFilm(
        request.uri.queryParameters['mediaTypes'] == 'Video' ? 1 : 2,
        extra: {
          'BackdropImageTags': ['t1'],
          'UserData': {
            'PlaybackPositionTicks': const Duration(minutes: 30).inTicks,
            'LastPlayedDate': '2026-12-24T20:00:00Z',
          },
        },
      ),
    ]),
  });
  ctx
    ..servePictures()
    ..platform.startPage = FakeStartPage();
  final store = AccountStore(ctx.platform.store);
  for (final account in people ?? [_newAccount('zed')]) {
    await store.signIn(account, address: Uri.parse('http://server'));
    await store.update(account, (known) => known.copyWith(pin: () => account.pin));
  }
  DevicePreferences(ctx.platform.store).isAskingWho.value = isAskingWho;
  return ctx;
}

extension on TestContext {
  FakeStartPage get page => platform.startPage!;

  List<String> get shown => [for (final title in page.titles) title.address.itemId];

  Future<void> leaveApp() async {
    hideApp(tester);
    await settle();
  }

  Future<void> comeBack() async {
    showApp(tester);
    await settle();
  }

  Future<void> end() async {
    if (tester.binding.lifecycleState == AppLifecycleState.paused) {
      await comeBack();
    }
    await finish();
  }

  /// The TV wants to know what there is by now.
  Future<void> askApp() async {
    unawaited(page.renew());
    await settle();
  }
}

void main() {
  testWidgets('whoever leaves the app finds what they are in the middle of on the start page', (tester) async {
    final ctx = await _newTv(tester);
    await ctx.start(isSignedIn: false);
    expect(ctx.shown, isEmpty);

    await ctx.leaveApp();

    final title = ctx.page.titles.single;
    expect(title.address, const TitleAddress(serverId: 's1', itemId: 'm1', isPlaying: true));
    expect((title.name, title.position), ('Film 1', const Duration(minutes: 30)));
    expect(ctx.page.pictures.keys, [title.pictureName]);
    await ctx.end();
  });

  testWidgets('out of a film that is once the server knows where it stopped', (tester) async {
    final ctx = await _newTv(tester);
    await ctx.start(isSignedIn: false);
    await ctx.play(newFilm(1));
    final stopped = ctx.server.answers['POST /Sessions/Playing/Stopped'] = Completer<Object?>();

    await ctx.leaveApp();
    expect(ctx.shown, isEmpty);

    stopped.complete(<String, Object?>{});
    await ctx.settle();
    expect(ctx.shown, ['m1']);
    await ctx.end();
  });

  final amy = _newAccount('amy');
  final zed = _newAccount('zed');
  for (final (what, people, isAskingWho, isShown) in [
    ('there is nothing of somebody with a PIN', [_newAccount('zed', pin: '1234')], false, false),
    ('there is nothing while the app asks who is watching', [amy, zed], true, false),
    ('without that question it is of whoever was here last', [amy, zed], false, true),
    ('a PIN of somebody else changes nothing', [_newAccount('amy', pin: '1234'), zed], false, true),
  ]) {
    testWidgets(what, (tester) async {
      final ctx = await _newTv(tester, people: people, isAskingWho: isAskingWho);
      await ctx.start(isSignedIn: false);
      await ctx.leaveApp();

      expect(ctx.shown, isShown ? ['m1'] : isEmpty);
      expect(ctx.server.to('/UserItems/Resume').isEmpty, !isShown);
      await ctx.end();
    });
  }

  for (final (what, change) in [
    (
      'sets a PIN',
      (TestContext ctx) => ctx.services.accounts.update(ctx.session.account, (all) => all.copyWith(pin: () => '1234')),
    ),
    ('signs out', (TestContext ctx) => ctx.session.signOut()),
    ('wants nothing there', (TestContext ctx) async => ctx.session.preferences.isOnStartPage.value = false),
  ]) {
    testWidgets('it goes at once when somebody $what', (tester) async {
      final ctx = await _newTv(tester);
      await ctx.start(isSignedIn: false);
      await ctx.leaveApp();
      await ctx.comeBack();
      expect(ctx.shown, ['m1']);

      unawaited(change(ctx));
      await ctx.settle();
      expect(ctx.shown, isEmpty);

      await ctx.leaveApp();
      expect(ctx.shown, isEmpty);
      await ctx.end();
    });
  }

  testWidgets('it goes once the app asks who is watching', (tester) async {
    final ctx = await _newTv(tester, people: [_newAccount('amy'), _newAccount('zed')], isAskingWho: false);
    await ctx.start(isSignedIn: false);
    await ctx.leaveApp();
    expect(ctx.shown, ['m1']);

    ctx.services.preferences.isAskingWho.value = true;
    await ctx.settle();

    expect(ctx.shown, isEmpty);
    await ctx.end();
  });

  testWidgets('the setting is there where the TV has such a page', (tester) async {
    final ctx = await _newTv(tester);
    await ctx.start(isSignedIn: false);
    await ctx.openSettings('Profile');
    await ctx.shoot('start page setting');

    await ctx.choose("Show on the TV's start page");

    expect(ctx.session.preferences.isOnStartPage.value, isFalse);
    await ctx.end();
  });

  testWidgets('the TV learns what was watched elsewhere, except while somebody looks at the app', (tester) async {
    final ctx = await _newTv(tester);
    await ctx.start(isSignedIn: false);
    await ctx.askApp();
    expect(ctx.shown, isEmpty);

    await ctx.leaveApp();
    ctx.server.answers['GET /UserItems/Resume'] = newPage([newFilm(3)]);
    await ctx.askApp();

    expect(ctx.shown, ['m3']);
    await ctx.end();
  });

  group('without a page of the app', () {
    testWidgets('it does only that, and opens no line to the server', (tester) async {
      final ctx = await _newTv(tester);
      keepStartPage(ctx.services);
      await ctx.askApp();

      expect(ctx.shown, ['m1']);
      expect(ctx.socket.isOpen, isFalse);
      expect(ctx.server.requests.where((request) => request.method != 'GET'), isEmpty);
    });

    testWidgets('it stays as it is while nobody gets to the server', (tester) async {
      final ctx = await _newTv(tester);
      keepStartPage(ctx.services);
      await ctx.askApp();
      ctx.server.isAway = true;
      await ctx.askApp();

      expect(ctx.shown, ['m1']);
    });

    testWidgets('it is gone before the TV ends the app when the server has signed them out', (tester) async {
      final ctx = await _newTv(tester);
      keepStartPage(ctx.services);
      await ctx.askApp();
      ctx.server.answers
        ..['GET /UserItems/Resume'] = 401
        ..['GET /Users/Me'] = 401
        ..['GET /System/Info/Public'] = {'Id': 's1', 'ServerName': 'Home', 'Version': '12.4.0'};

      List<String>? left;
      unawaited(ctx.page.renew().then((_) => left = ctx.shown));
      await ctx.settle();

      expect(left, isEmpty);
    });
  });
}
