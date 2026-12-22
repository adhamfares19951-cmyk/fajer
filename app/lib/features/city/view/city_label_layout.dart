import 'dart:ui';

/// What is left of a place label after the crowded ones made room.
enum LabelDisplay { full, badge, hidden }

/// A label that wants to stand with its top center at [anchor].
class LabelRequest {
  const LabelRequest({
    required this.anchor,
    required this.badge,
    required this.priority,
    this.full,
  });

  final Offset anchor;

  /// Size of the round badge alone, and with the name beside it (null = no name).
  final Size badge;
  final Size? full;

  /// Lower numbers choose their place first.
  final int priority;
}

typedef LabelPlacement = ({LabelDisplay display, double dy});

/// Places labels so that none overlaps another or an [obstacles] rect.
///
/// A label that finds its place taken is nudged down, then up; if that is not enough it
/// drops its name, and only then disappears. The result does not depend on panning.
List<LabelPlacement> layoutLabels(
  List<LabelRequest> labels, {
  List<Rect> obstacles = const [],
}) {
  const gap = 2.0;
  const nudges = [0.0, 6.0, 12.0, 18.0, 24.0, -6.0, -12.0];

  final taken = [...obstacles];
  final result = List<LabelPlacement>.filled(
      labels.length, (display: LabelDisplay.hidden, dy: 0));
  final order = List.generate(labels.length, (i) => i)
    ..sort((a, b) {
      final byPriority = labels[a].priority.compareTo(labels[b].priority);
      return byPriority != 0 ? byPriority : a.compareTo(b);
    });

  bool place(int index, Size size, LabelDisplay display) {
    final anchor = labels[index].anchor;
    for (final dy in nudges) {
      final rect = Rect.fromLTWH(
          anchor.dx - size.width / 2, anchor.dy + dy, size.width, size.height);
      if (taken.any((t) => t.overlaps(rect.inflate(gap)))) continue;
      taken.add(rect);
      result[index] = (display: display, dy: dy);
      return true;
    }
    return false;
  }

  for (final i in order) {
    final full = labels[i].full;
    if (full != null && place(i, full, LabelDisplay.full)) continue;
    place(i, labels[i].badge, LabelDisplay.badge);
  }
  return result;
}
