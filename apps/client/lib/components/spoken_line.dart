import 'package:core/core.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../i18n.dart';

/// The line of something that plays, for whoever cannot see it: where it is, and the way along it in steps.
class SpokenLine extends StatelessWidget {
  const SpokenLine({
    super.key,
    required this.item,
    required this.value,
    required this.valueAfter,
    required this.onStep,
    this.isSpoken = true,
    required this.child,
  });

  final BaseItemDto? item;
  final String value;

  /// What [value] is after a step: back with -1, on with 1.
  final String Function(int direction) valueAfter;

  /// Null where nobody can go along it.
  final ValueChanged<int>? onStep;

  /// Whether anything is said. Where that changes with the hand in use this stays around the line: one that is built anew
  /// loses the finger that takes hold of it.
  final bool isSpoken;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics.fromProperties(
    container: isSpoken,
    excludeSemantics: isSpoken,
    properties: isSpoken ? _words : const SemanticsProperties(),
    child: child,
  );

  SemanticsProperties get _words => SemanticsProperties(
    slider: true,
    label: switch (item) {
      BaseItemDto(type: BaseItemKind.audioBook) => t('place_in_book'),
      BaseItemDto(isSong: true) => t('place_in_song'),
      _ => t('place_in_video'),
    },
    value: value,
    increasedValue: onStep == null ? null : valueAfter(1),
    decreasedValue: onStep == null ? null : valueAfter(-1),
    onIncrease: onStep == null ? null : () => onStep!(1),
    onDecrease: onStep == null ? null : () => onStep!(-1),
  );
}
