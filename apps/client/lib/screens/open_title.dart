import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../components/dialog.dart';
import '../components/question.dart';
import '../components/toasts.dart';
import '../constants.dart';
import '../i18n.dart';
import '../scope.dart';
import 'attempt.dart';
import 'people_screen.dart';
import 'play_item.dart';

/// Opens the title that another app has asked for, for whoever is watching. While the app asks who that is, it waits for
/// them. Where they are on another server than the title, it asks for somebody who is on that one.
void openWishedTitle(BuildContext pages, TitleWish wish) {
  final services = ServicesScope.of(pages);
  final Services(:accounts, :clock, :titleWish) = services;
  if (clock.steadyNow().difference(wish.at) > titleWishLimit) {
    titleWish.value = null;
    return;
  }

  // Whoever wants it has pressed something as well, only not here. After a while that may be anybody.
  final session = SessionScope.maybeOf(pages);
  services.noticePress(session);
  if (session?.isOver ?? false) {
    // Other pages come now, and with them another look at this.
    return;
  }

  final serverId = wish.address.serverId;
  final people = [...accounts.all.value.where((account) => account.serverId == serverId && !account.isSignedOut)];
  if (people.isEmpty) {
    titleWish.value = null;
    unawaited(tell(pages, title: t('guests_nobody'), detail: t('title_other_server')));
    return;
  }

  if (session == null) {
    // The same once it is said who they are.
    return;
  }

  titleWish.value = null;
  unawaited(
    session.account.serverId == serverId ? _open(pages, session, wish.address) : _changePerson(pages, wish, people),
  );
}

Future<void> _changePerson(BuildContext pages, TitleWish wish, List<Account> people) async {
  final Services(:accounts, :titleWish) = ServicesScope.of(pages);
  final next = await askQuestion<Account>(
    pages,
    title: t('title_elsewhere', {'server': people.first.serverName}),
    detail: t('title_elsewhere_detail'),
    answers: [for (final account in people) (account.userName, account)],
  );
  if (next == null || !pages.mounted) {
    return;
  }

  await switchTo(pages, next);
  if (accounts.active.value?.id == next.id) {
    titleWish.value = wish;
  }
}

Future<void> _open(BuildContext pages, Session session, TitleAddress address) async {
  final player = session.player;
  // Only the last one counts, so nothing starts any more that was on its way before this.
  var asked = player.ask();
  bool isWanted() => asked == player.asked.value && pages.mounted;
  if (address.isPlaying && player.hasVideo && player.state.value.item?.id == address.itemId) {
    // It is there still, where it was left.
    return player.unpause();
  }

  await attempt(pages, () async {
    final item = await _find(session, address.itemId);
    if (!isWanted()) {
      return;
    }

    if (item == null) {
      ServicesScope.of(pages).toasts.show(Toast(t('title_gone')));
      return;
    }

    if (address.isPlaying && playAtOnce(pages, item)) {
      return;
    }

    // Its page would lie over a video that goes on.
    if (player.hasVideo) {
      final stopped = player.stop();
      asked = player.asked.value;
      await stopped;
    }
    if (isWanted()) {
      session.commands.screen?.show(item);
    }
  });
}

/// Null when it is not there, or not for this person: they learn no more than that.
Future<BaseItemDto?> _find(Session session, String id) async {
  try {
    return await session.library.getItem(id);
  } on RequestRejected catch (error) {
    return error.statusCode == 404 ? null : throw error;
  }
}
