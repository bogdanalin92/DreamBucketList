import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/bucket_list_item.dart';
import '../utils/stable_hash.dart';
import '../utils/theme.dart';

/// Height of the horizon line, as a fraction of the widget's height.
const double horizonLine = 0.55;

/// Dots drawn per group; the semantics label still counts every dream.
const int maxDotsPerGroup = 20;

/// One dream's dot in unit space (0..1 on both axes).
typedef HorizonDot = ({double x, double y, bool reached});

/// Places each dream from a stable hash of its id, so a dream keeps its spot
/// across launches and list orders (String.hashCode is not stable).
List<HorizonDot> horizonDots(Iterable<(String id, bool reached)> dreams) {
  final dots = <HorizonDot>[];
  var reached = 0, ahead = 0;
  for (final (id, done) in dreams) {
    if (done ? reached++ >= maxDotsPerGroup : ahead++ >= maxDotsPerGroup) {
      continue;
    }
    final h = stableHash(id);
    final x = 0.04 + (h & 0xFFFF) / 0xFFFF * 0.92;
    final band = ((h >> 16) & 0xFF) / 0xFF;
    // Reached rise into the sky (10–45%), the rest wait below (65–92%).
    final y = done ? 0.10 + band * 0.35 : 0.65 + band * 0.27;
    dots.add((x: x, y: y, reached: done));
  }
  return dots;
}

/// The Home header: reached dreams as Dawn dots above the horizon, the ones
/// still ahead as Mist rings below.
///
/// Used by: Mainscreen (G4), SharedBucketListScreen (G6), sign-in (G7)
class DreamHorizon extends StatelessWidget {
  const DreamHorizon({super.key, required List<BucketListItem> this.items})
    : _reached = 0,
      _ahead = 0;

  /// An illustration with no real dreams, for screens like sign-in.
  const DreamHorizon.decorative({super.key, int reached = 2, int ahead = 5})
    : items = null,
      _reached = reached,
      _ahead = ahead;

  final List<BucketListItem>? items;
  final int _reached, _ahead;

  static const double height = 100;

  @override
  Widget build(BuildContext context) {
    final list = items;
    final dreams =
        list == null
            ? [
              for (var i = 0; i < _reached; i++) ('reached $i', true),
              for (var i = 0; i < _ahead; i++) ('ahead $i', false),
            ]
            : [for (final item in list) (item.id, item.complete)];
    final painted = RepaintBoundary(
      child: CustomPaint(
        size: const Size(double.infinity, height),
        painter: _HorizonPainter(horizonDots(dreams), DreamPalette.of(context)),
      ),
    );
    if (list == null) return ExcludeSemantics(child: painted);
    final done = list.where((item) => item.complete).length;
    return Semantics(
      label: '$done of ${list.length} dreams reached',
      excludeSemantics: true,
      child: painted,
    );
  }
}

class _HorizonPainter extends CustomPainter {
  _HorizonPainter(this.dots, this.palette);

  final List<HorizonDot> dots;
  final DreamPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final lineY = size.height * horizonLine;
    // A low Dawn glow just above the line.
    final glow = Rect.fromLTRB(0, lineY - 28, size.width, lineY);
    canvas.drawRect(
      glow,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            palette.dawn.withValues(alpha: 0),
            palette.dawn.withValues(alpha: 0.18),
          ],
        ).createShader(glow),
    );
    canvas.drawLine(
      Offset(0, lineY),
      Offset(size.width, lineY),
      Paint()
        ..color = palette.mist
        ..strokeWidth = 1.5,
    );
    final filled = Paint()..color = palette.dawn;
    final ring =
        Paint()
          ..color = palette.mist
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2;
    for (final d in dots) {
      final c = Offset(d.x * size.width, d.y * size.height);
      canvas.drawCircle(c, d.reached ? 6 : 5, d.reached ? filled : ring);
    }
  }

  @override
  bool shouldRepaint(_HorizonPainter old) =>
      old.palette != palette || !listEquals(old.dots, dots);
}
