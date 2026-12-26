import 'dart:typed_data';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../library/artwork.dart';
import '../library/item_facts.dart';
import '../library/keep_watching.dart';
import 'title_address.dart';

/// A title that a TV shows on its own start page, among those of other apps.
class StartTitle {
  const StartTitle({
    required this.address,
    required this.name,
    required this.isEpisode,
    required this.watchedAt,
    this.position = Duration.zero,
    this.length,
    this.episodeName,
    this.season,
    this.episode,
    this.picture,
  });

  StartTitle.of(WatchedItem watched, {required String serverId}) : this._of(watched.item, watched.date, serverId);

  StartTitle._of(BaseItemDto item, DateTime date, String serverId)
    : this(
        address: TitleAddress(serverId: serverId, itemId: item.id!, isPlaying: true),
        name: item.seriesName ?? item.name ?? '',
        isEpisode: item.type == BaseItemKind.episode,
        watchedAt: date,
        position: item.resumePosition,
        length: item.runtime,
        episodeName: item.type == BaseItemKind.episode ? item.name : null,
        season: item.parentIndexNumber,
        episode: item.indexNumber,
        // One of the series, which gives nothing away about what comes next.
        picture: item.seriesWide,
      );

  /// What a press on it opens.
  final TitleAddress address;

  /// Of the film, or of the series that an episode is from.
  final String name;
  final bool isEpisode;

  /// Or an episode before it, for one that comes next. The TV puts what all apps have there in the order of this.
  final DateTime watchedAt;

  /// Zero for an episode that comes next.
  final Duration position;
  final Duration? length;
  final String? episodeName;
  final int? season;
  final int? episode;
  final Artwork? picture;

  /// What the device keeps the picture by. Another version of it has another name.
  String? get pictureName => switch (picture) {
    Artwork(:final itemId, :final type, :final tag) => '$itemId-${type.value}-$tag'.replaceAll(_isStrange, ''),
    null => null,
  };

  static final _isStrange = RegExp('[^0-9A-Za-z-]');
}

/// The start page of a TV, as far as this app may have something there. Everybody in the room can read that, so who has
/// something there is up to `StartRow` alone.
abstract interface class StartPage {
  /// Which of the pictures with these [names] the device does not have yet.
  Future<List<String>> findMissing(List<String> names);

  Future<void> keepPicture(String name, Uint8List bytes);

  /// In place of what this app has there. What somebody took away there themselves stays away until it is watched again.
  /// From now on the device asks for this again now and then, also while the app does not run.
  Future<void> show(List<StartTitle> titles);

  /// Nothing of this app stands there any more, and the device asks for nothing.
  Future<void> clear();

  /// The device wants to know what there is by now. It waits until [onRenew] has completed.
  void answer(Future<void> Function() onRenew);
}
