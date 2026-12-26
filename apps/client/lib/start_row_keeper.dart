import 'dart:async';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'constants.dart';
import 'scope.dart';

/// Only looks after the start page, until the device ends the app again.
void keepStartPage(Services services) {
  if (services.platform.startPage case final StartPage page) {
    StartRowKeeper(services, page: page, session: Observable(null), isSeen: () => false);
  }
}

/// Keeps the row of this app on the start page of a TV true: whenever somebody leaves the app, and now and then when the device
/// wants to know. What may stand there is up to [StartRow].
class StartRowKeeper {
  StartRowKeeper(
    this._services, {
    required StartPage page,
    required Observable<Session?> session,
    required bool Function() isSeen,
  }) : _session = session {
    _row = StartRow(
      page: page,
      accounts: _services.accounts,
      isWanted: (account) => PersonPreferences(_services.platform.store, account.id).isOnStartPage.value,
      find: _find,
      loadPicture: _loadPicture,
      logger: _services.logger,
    );
    _stops = [_services.preferences.isAskingWho.listen((_) => _row.check()), session.listen((_) => _followWish())];
    _followWish();
    // Nobody sees the start page behind the app, and it is about to change anyway.
    page.answer(() => isSeen() ? Future.value() : renew());
  }

  final Services _services;
  final Observable<Session?> _session;
  late final StartRow _row;
  late final List<void Function()> _stops;
  void Function()? _stopWish;

  void close() {
    for (final stop in [..._stops, ?_stopWish]) {
      stop();
    }
    _row.close();
  }

  Future<void> renew() => _row.renew();

  void _followWish() {
    _stopWish?.call();
    _stopWish = _session.value?.preferences.isOnStartPage.listen((_) => _row.check());
  }

  Future<List<WatchedItem>> _find(Account account) async {
    try {
      final session = switch (_session.value) {
        final Session session when session.account.id == account.id => session,
        _ => _services.openSession(account),
      };
      return await session.home.getKeepWatching();
    } on RequestRejected catch (error) {
      if (error.isUnauthorized) {
        // Whoever the server has signed out has nothing there any more. The device would end the app before that is known.
        await _services.checkSignIn(account.token!);
      }
      rethrow;
    }
  }

  Future<Uint8List> _loadPicture(Account account, Artwork picture) => _services.pictures.load(
    picture.uri(_services.clientOf(account), width: startPictureWidth),
    serverId: account.serverId,
    isKept: false,
  );
}
