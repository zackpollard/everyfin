import 'dart:async';
import 'dart:typed_data';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../accounts/account.dart';
import '../constants.dart';
import '../library/artwork.dart';
import '../library/item_facts.dart';
import '../library/keep_watching.dart';
import '../ports.dart';
import 'start_page.dart';

/// What somebody is in the middle of, and the episodes that come next, on the start page of a TV. That can be read by
/// everybody in the room, and by other apps. So it is only ever of [AccountStore.unguarded], and only as long as they want it.
class StartRow {
  StartRow({
    required StartPage page,
    required AccountStore accounts,
    required bool Function(Account account) isWanted,
    required Future<List<WatchedItem>> Function(Account account) find,
    required Future<Uint8List> Function(Account account, Artwork picture) loadPicture,
    required Logger logger,
  }) : _page = page,
       _accounts = accounts,
       _isWanted = isWanted,
       _find = find,
       _loadPicture = loadPicture,
       _logger = logger {
    _ownerId = _owner?.id;
    _stops = [accounts.all.listen((_) => check()), accounts.active.listen((_) => check())];
  }

  final StartPage _page;
  final AccountStore _accounts;
  final bool Function(Account account) _isWanted;
  final Future<List<WatchedItem>> Function(Account account) _find;
  final Future<Uint8List> Function(Account account, Artwork picture) _loadPicture;
  final Logger _logger;
  late final List<void Function()> _stops;

  /// Whose titles stand there, or would if they had any.
  String? _ownerId;
  int _attempt = 0;

  Account? get _owner => switch (_accounts.unguarded) {
    final Account account when _isWanted(account) => account,
    _ => null,
  };

  void close() {
    _attempt++;
    for (final stop in _stops) {
      stop();
    }
  }

  /// To be called when something may be different about who can have titles there. Those of anybody else go at once, without
  /// asking a server for others.
  void check() {
    final ownerId = _owner?.id;
    if (ownerId != _ownerId) {
      _ownerId = ownerId;
      _attempt++;
      unawaited(_try(_page.clear));
    }
  }

  /// Shows what there is by now. Without an answer from the server, what stood there stays.
  Future<void> renew() async {
    check();
    final attempt = ++_attempt;
    final owner = _owner;
    // Also what a program has left there that was ended before it could take it away.
    await _try(owner == null ? _page.clear : () => _show(owner, attempt));
  }

  Future<void> _show(Account owner, int attempt) async {
    final titles = [
      for (final watched in (await _find(owner)).where((watched) => _suits(watched.item)).take(startRowLimit))
        StartTitle.of(watched, serverId: owner.serverId),
    ];
    if (attempt == _attempt) {
      await _fetchPictures(owner, titles, attempt);
    }
    // Somebody else may be here by now.
    if (attempt == _attempt) {
      await _page.show(titles);
    }
  }

  /// Google wants films and series there, and nothing short. What people have filmed themselves is nobody else's business.
  static bool _suits(BaseItemDto item) =>
      item.type == BaseItemKind.movie || item.type == BaseItemKind.episode && !item.isMissing;

  Future<void> _fetchPictures(Account owner, List<StartTitle> titles, int attempt) async {
    final pictures = {for (final title in titles) ?title.pictureName: title.picture!};
    final missing = await _page.findMissing([...pictures.keys]);
    await [for (final name in missing) _fetchPicture(owner, name, pictures[name]!, attempt)].wait;
  }

  Future<void> _fetchPicture(Account owner, String name, Artwork picture, int attempt) async {
    try {
      final bytes = await _loadPicture(owner, picture);
      // Other apps can read it from then on, and it may have become somebody's secret since.
      await (attempt == _attempt ? _page.keepPicture(name, bytes) : null);
    } on Exception catch (error) {
      _logger.debug('A title on the start page has no picture: $error');
    }
  }

  Future<void> _try(Future<void> Function() work) async {
    try {
      await work();
    } on Exception catch (error, stack) {
      _logger.error('Could not change the start page', error, stack);
    }
  }
}
