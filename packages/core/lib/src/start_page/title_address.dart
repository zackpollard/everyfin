import '../constants.dart';

/// What another app has this one open: a title, on a server that somebody here is signed in to. The start page of a TV has
/// such addresses, and `docs/addresses.md` describes them for whoever makes another app.
class TitleAddress {
  const TitleAddress({required this.serverId, required this.itemId, this.isPlaying = false});

  final String serverId;
  final String itemId;

  /// Whether it goes on playing at once, or shows its page.
  final bool isPlaying;

  static const _kind = 'title';

  /// Both IDs become part of what a server is asked, and anybody can make such an address up.
  static final _isId = RegExp(r'^[0-9a-z-]+$', caseSensitive: false);

  /// Null when [text] is something else, or not all there.
  static TitleAddress? tryParse(String text) {
    final read = Uri.tryParse(text.trim());
    if (read == null || read.scheme != titleScheme || read.host != _kind) {
      return null;
    }

    return switch (read.pathSegments) {
      [final serverId, final itemId] ||
      [final serverId, final itemId, ''] when _areIds(serverId, itemId) => TitleAddress(
        serverId: serverId.replaceAll('-', ''),
        itemId: itemId.replaceAll('-', ''),
        isPlaying: read.query.split('&').contains('play=1'),
      ),
      _ => null,
    };
  }

  static bool _areIds(String serverId, String itemId) => _isId.hasMatch(serverId) && _isId.hasMatch(itemId);

  @override
  String toString() => '$titleScheme://$_kind/$serverId/$itemId${isPlaying ? '?play=1' : ''}';

  @override
  bool operator ==(Object other) =>
      other is TitleAddress && (other.serverId, other.itemId, other.isPlaying) == (serverId, itemId, isPlaying);

  @override
  int get hashCode => Object.hash(serverId, itemId, isPlaying);
}
