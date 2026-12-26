import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../constants.dart';
import 'hands.dart';

/// Gives fingers their room without moving anything. What is drawn smaller than [fingerRoom] is pressed from as much of
/// the gap around it as is missing. In it is everything that may lie next to something small.
class Reach extends SingleChildRenderObjectWidget {
  const Reach({super.key, required this.hands, required super.child});

  final Hands hands;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderReach(hands);
}

/// Takes presses in its place, so that is no gap.
class Reachable extends SingleChildRenderObjectWidget {
  const Reachable({super.key, required this.hands, required this.isWide, this.isLine = false, required super.child});

  final Hands hands;

  /// Whether it is pressed from the gap around it too.
  final bool isWide;

  /// Whether a mark goes along it from side to side. At both ends half of that stands out, and a finger takes hold of it
  /// there as well.
  final bool isLine;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderReachable(hands, isWide: isWide, isLine: isLine);

  @override
  void updateRenderObject(BuildContext context, RenderReachable renderObject) => renderObject.isWide = isWide;
}

class RenderReachable extends RenderProxyBox {
  RenderReachable(this._hands, {required this.isWide, required this.isLine});

  final Hands _hands;
  final bool isLine;
  bool isWide;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _hands.reachable.add(this);
  }

  @override
  void detach() {
    _hands.reachable.remove(this);
    super.detach();
  }

  /// The closest place in it to [press], which has missed it by little. Null when it did not, or by more.
  Offset? _placeFor(Offset press, {required double room, required RenderObject within}) {
    if (!isWide || !hasSize || (!isLine && size.width >= room && size.height >= room)) {
      return null;
    }

    final place = MatrixUtils.transformRect(getTransformTo(within), Offset.zero & size);
    final wide = Rect.fromCenter(center: place.center, width: max(place.width, room), height: max(place.height, room));
    // No higher than the line there, because beside its ends there is often something of its own above and below it.
    final isAtEnd =
        isLine && Rect.fromLTRB(place.left - room / 2, place.top, place.right + room / 2, place.bottom).contains(press);
    if (place.isEmpty || place.contains(press) || !(wide.contains(press) || isAtEnd)) {
      return null;
    }

    // The last edge is not in it any more.
    final inside = place.deflate(min(0.5, place.shortestSide / 2));
    return Offset(press.dx.clamp(inside.left, inside.right), press.dy.clamp(inside.top, inside.bottom));
  }
}

class _RenderReach extends RenderProxyBox {
  _RenderReach(this._hands);

  final Hands _hands;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      super.hitTest(result, position: _hands.hasFinger ? _aim(position) : position);

  Offset _aim(Offset press) {
    final room = fingerRoom / getTransformTo(null).getMaxScaleOnAxis();
    final near = [
      for (final target in _hands.reachable)
        if (target._placeFor(press, room: room, within: this) case final Offset place) (target: target, place: place),
    ];
    if (near.isEmpty || _whatIsAt(press).isNotEmpty) {
      return press;
    }

    near.sort((a, b) => (a.place - press).distanceSquared.compareTo((b.place - press).distanceSquared));
    for (final (:target, :place) in near) {
      // It may be on another page, or something may lie in front of it.
      if (_whatIsAt(place).contains(target)) {
        return place;
      }
    }
    return press;
  }

  Set<RenderReachable> _whatIsAt(Offset place) {
    final result = BoxHitTestResult();
    super.hitTest(result, position: place);
    return {
      for (final entry in result.path)
        if (entry.target case final RenderReachable target) target,
    };
  }
}
