// The measurement the contrast guidelines share: capture what a render view
// painted, histogram the pixels in a box, and find the fill behind a mark of a
// declared color. A graphic and a glyph are the same measurement problem: a
// declared color, the fill it lands on, and the ratio between them.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// What one render view painted, at one pixel per logical pixel.
class PaintedView {
  /// Wraps captured pixels.
  const PaintedView(this.pixels, this.width, this.height);

  /// RGBA, four bytes per pixel, rows first.
  final ByteData pixels;

  /// Width in pixels.
  final int width;

  /// Height in pixels.
  final int height;

  /// Captures [renderView]'s layer tree.
  static Future<PaintedView?> capture(
    WidgetTester tester,
    RenderView renderView,
  ) async {
    final ContainerLayer layer = renderView.debugLayer!;
    final Size viewport = renderView.size;
    return tester.binding.runAsync<PaintedView?>(() async {
      // The root layer includes the window transform. Cancel it in the
      // capture scene so boxes in the render view's coordinates index pixels
      // directly, even when the test viewport is fitted into a larger window.
      final ui.Scene scene = layer.buildScene(
        ui.SceneBuilder()
          ..pushTransform(physicalToViewTransform(renderView).storage),
      );
      try {
        final ui.Image image = await scene.toImage(
          viewport.width.ceil(),
          viewport.height.ceil(),
        );
        try {
          final ByteData? data = await image.toByteData();
          return data == null
              ? null
              : PaintedView(data, image.width, image.height);
        } finally {
          image.dispose();
        }
      } finally {
        scene.dispose();
      }
    });
  }

  /// Color histogram of the pixels inside [bounds].
  Map<Color, int> colorsWithin(Rect bounds) {
    final Rect clipped = bounds.intersect(
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    );
    final counts = <int, int>{};
    for (var x = clipped.left.floor(); x < clipped.right.ceil(); x++) {
      for (var y = clipped.top.floor(); y < clipped.bottom.ceil(); y++) {
        final int rgba = pixels.getUint32((y * width + x) * 4);
        counts.update(rgba, (int count) => count + 1, ifAbsent: () => 1);
      }
    }
    return counts.map<Color, int>((int rgba, int count) {
      final int argb = (rgba << 24) | (rgba >> 8) & 0xFFFFFFFF;
      return MapEntry<Color, int>(Color(argb), count);
    });
  }
}

/// The part of [bounds] that [object]'s ancestors let it paint into.
///
/// [bounds] is in the coordinates `getTransformTo(null)` maps to. Every
/// ancestor that clips the subtree holding [object] - a scroll view, a sheet,
/// a `ClipRect` - cuts it to the clip that ancestor describes. Pixels outside
/// the clip belong to whatever is drawn there, so sampling them measures text
/// against a surface it is never seen on: a paragraph half scrolled out of a
/// sheet would be measured against the modal barrier behind the sheet.
///
/// The clip is each ancestor's `describeApproximatePaintClip`, an approximate
/// box. A viewport describes less than it paints where a pinned sliver
/// overlaps its content, so text under a pinned header loses that strip from
/// the sample - text the header covers in any case.
///
/// Text only. The graphic guideline samples a ring outside the mark's box,
/// and a clip that fits the mark would cut that ring away entirely.
Rect paintedPart(RenderObject object, Rect bounds) {
  Rect visible = bounds;
  for (final (RenderObject up, Rect? clip) in ancestorPaintClips(object)) {
    if (clip != null) {
      visible = visible.intersect(
        MatrixUtils.transformRect(up.getTransformTo(null), clip),
      );
    }
  }
  return visible;
}

/// Each ancestor of [object], nearest first, with the clip it describes for
/// the subtree holding [object] in its own coordinates, or null where it
/// describes none.
Iterable<(RenderObject, Rect?)> ancestorPaintClips(RenderObject object) sync* {
  RenderObject child = object;
  for (RenderObject? up = object.parent; up != null; up = up.parent) {
    yield (up, up.describeApproximatePaintClip(child));
    child = up;
  }
}

/// The most frequent color in [histogram] that is none of [marks], the colors
/// the marks in the box declare.
///
/// Excluding the declared colors removes the fully covered cores of the marks -
/// a paragraph's glyphs in each of its span colors, or a dot's. Every
/// remaining edge pixel is a partial-coverage blend spread thin across many
/// values, so what is left with a real count is the fill behind the marks.
/// Returns null when the box holds nothing but declared colors.
Color? backgroundBehind(Map<Color, int> histogram, Set<Color> marks) {
  Color? best;
  var bestCount = 0;
  for (final MapEntry<Color, int> entry in histogram.entries) {
    if (marks.contains(entry.key)) continue;
    if (entry.value > bestCount) {
      best = entry.key;
      bestCount = entry.value;
    }
  }
  return best;
}

/// The color seen when [declared] is painted over [background].
///
/// Translucent colors blend with what is behind them, so use this result to
/// measure their visible contrast. Blending requires a common color space
/// supported by [Color.alphaBlend].
Color composited(Color declared, Color background) =>
    declared.a < 1.0 ? Color.alphaBlend(declared, background) : declared;

/// The WCAG contrast ratio between [a] and [b], using relative luminance.
///
/// Pass opaque sRGB colors. For a translucent foreground, use [composited]
/// over the opaque background first so the ratio measures the visible color.
double contrastRatio(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Converts physical window coordinates to [view]'s logical viewport.
Matrix4 physicalToViewTransform(RenderView view) =>
    Matrix4.inverted(view.configuration.toMatrix());

/// [node]'s box in the logical viewport used by synthetic input and sampling.
Rect semanticsNodeViewRect(SemanticsNode node, Matrix4 physicalToView) {
  // The root semantics transform puts the accumulated bounds in physical
  // window coordinates. Apply the same inverse used for the capture scene.
  Rect bounds = node.rect;
  SemanticsNode? current = node;
  while (current != null) {
    final Matrix4? transform = current.transform;
    if (transform != null) {
      bounds = MatrixUtils.transformRect(transform, bounds);
    }
    current = current.parent;
  }
  return MatrixUtils.transformRect(physicalToView, bounds);
}
