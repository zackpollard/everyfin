import 'package:jellyfin_api/jellyfin_api.dart';

import 'item_abilities.dart';

/// Something to go on with, and when somebody last watched it or an episode before it.
typedef WatchedItem = ({BaseItemDto item, DateTime date});

/// Everything someone is in the middle of, by when they last watched it: films and episodes they [started], and the
/// episodes that are [nextUp].
///
/// A series is there once, with the episode that was started before the one that is next. [watched] has the last
/// episode watched of each series, because an episode that is next does not say when that was.
List<WatchedItem> keepWatching({
  required List<BaseItemDto> started,
  required List<BaseItemDto> nextUp,
  required List<BaseItemDto> watched,
}) {
  final seriesDates = {for (final episode in watched) ?episode.seriesId: episode.userData?.lastPlayedDate};
  // The first moment that a TV counts with as well, which gets these dates for its start page.
  final longAgo = DateTime.utc(1970);
  final entries = <String, WatchedItem>{};
  for (final list in [started, nextUp]) {
    // Both lists come newest first, so one without a date is about as old as the one before it.
    var before = longAgo;
    for (final item in list.where((item) => !item.isHolder)) {
      final date = _latest(item.userData?.lastPlayedDate, seriesDates[item.seriesId]) ?? before;
      entries.putIfAbsent(item.seriesId ?? item.id!, () => (item: item, date: date));
      before = date;
    }
  }

  final byDate = [...entries.values.indexed]
    ..sort((a, b) {
      final order = b.$2.date.compareTo(a.$2.date);
      return order == 0 ? a.$1.compareTo(b.$1) : order;
    });
  return [for (final (_, entry) in byDate) entry];
}

DateTime? _latest(DateTime? a, DateTime? b) => a == null || (b != null && b.isAfter(a)) ? b : a;
