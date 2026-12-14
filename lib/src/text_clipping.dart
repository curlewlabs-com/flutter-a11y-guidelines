// Painted text that a line limit, an ellipsis or a clip keeps the reader from
// seeing.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'painting.dart';
import 'sampling.dart';

/// Decides whether a paragraph's line limit or ellipsis drops text by design.
///
/// Called with the `RichText` element of each paragraph the guideline checks;
/// a `Text` widget builds one. An exempt paragraph is still failed for glyphs
/// a clip cuts.
typedef TextClippingExemption = bool Function(Element element);

/// The default [TextClippingGuideline], with no exemptions.
const AccessibilityGuideline textClippingGuideline = TextClippingGuideline();

/// Painted text should be readable whole: no characters dropped by a line
/// limit or an ellipsis, and no glyphs cut off by a clip.
///
/// Flutter reports an overflow when a child does not fit its parent, but not
/// when a widget clips on purpose. A Material dialog's content, a fixed-height
/// box under a `ClipRect`, or a `Text` with `maxLines` loses the end of its
/// copy at a large text scale or a narrow width without any layout error, so
/// a test that only expects no exception passes a page whose text cannot be
/// read.
///
/// For each painted paragraph on the current route this reports:
/// - characters a line limit or an ellipsis left out of the layout. Only
///   visible characters count, so a limit that drops a trailing blank line
///   passes;
/// - glyph ink outside the paragraph's own clip, or outside a clip an
///   ancestor applies between the paragraph and the nearest scroll view.
///
/// Text that wraps across lines passes, and so does text a scroll view clips:
/// the reader can scroll to it. Ink is measured by laying the paragraph's
/// text out again, apart from the render tree, and drawing it with no clip,
/// so a glyph's empty side bearing is not mistaken for lost text, and a glyph
/// that overhangs its box is.
///
/// Skipped:
/// - paragraphs that did not paint, decided by repainting the views and
///   recording which renderers paint;
/// - paragraphs on a route that is not current, such as a page under a
///   dialog;
/// - icons, which `Icon` draws as a paragraph of one glyph;
/// - text dropped by the line limit or ellipsis of a paragraph [isExempt]
///   names.
///
/// `EditableText` is not checked: a field scrolls its own text into view.
class TextClippingGuideline extends AccessibilityGuideline {
  /// [isExempt] names paragraphs whose line limit or ellipsis is part of the
  /// design, such as a list title that ellipsizes by intent; the text it
  /// drops is not reported. Glyphs a clip cuts in such a paragraph still
  /// fail, since no ellipsis marks that loss. Scope the predicate to the
  /// widget that owns the paragraph, so the same loss elsewhere still fails.
  const TextClippingGuideline({this.isExempt});

  /// Paragraphs whose dropped text is intended; null exempts nothing.
  final TextClippingExemption? isExempt;

  @override
  String get description => 'Painted text should be readable without clipping';

  @override
  Future<Evaluation> evaluate(WidgetTester tester) async {
    if (pendingFrame(tester) case final Evaluation failure) return failure;
    final Set<RenderObject> painted = paintedRenderObjects(tester);
    final paragraphs = <RenderParagraph, Element>{
      for (final Element element
          in find
              .byWidgetPredicate((Widget widget) => widget is RichText)
              .evaluate())
        if (!_insideIcon(element))
          element.renderObject! as RenderParagraph: element,
    };
    if (painted.isEmpty && paragraphs.isNotEmpty) {
      throw StateError(noPaintReported);
    }

    // Everything the tree says is read in this pass, before the first await:
    // on a live binding a frame can be drawn while the ink is read back, and
    // the elements and paragraphs it rebuilt would no longer describe the
    // frame that was judged.
    var result = const Evaluation.pass();
    final reads = <_ParagraphRead>[];
    try {
      for (final MapEntry(key: paragraph, value: element)
          in paragraphs.entries) {
        if (!painted.contains(paragraph) || !_onCurrentRoutes(element)) {
          continue;
        }
        final bool dropsByDesign = isExempt?.call(element) ?? false;
        final String text = paragraph.text.toPlainText(
          includeSemanticsLabels: false,
        );
        final List<int> omitted = dropsByDesign
            ? const []
            : _omittedCopyOffsets(paragraph, text);
        final read = _ParagraphRead(
          text: text,
          dropped: omitted.isEmpty
              ? null
              : paragraph.overflow == TextOverflow.ellipsis
              ? 'ellipsis from offset ${omitted.first}'
              : 'line limit from offset ${omitted.first}',
        );
        reads.add(read);
        final clips = <_Clip, _ClipRegion>{
          if (_paragraphClip(paragraph) case final Rect own)
            _Clip.paragraph: _ClipRegion([(Matrix4.identity(), own)]),
          _Clip.ancestor: ?_ancestorClip(paragraph),
        };
        if (text.isEmpty || clips.isEmpty) continue;
        final Rect bounds = _inkBounds(paragraph, text);
        clips.removeWhere((_, _ClipRegion clip) => clip.holds(bounds));
        if (clips.isEmpty) continue;
        read.clips = clips;
        read.bounds = bounds;
        if (!_paintMeasurable(paragraph.text)) {
          read.refusal = 'paint not measurable';
          continue;
        }
        read.glyphs = _layOutAgain(paragraph);
        if (read.glyphs == null) read.refusal = 'layout not reproduced';
      }

      for (final _ParagraphRead read in reads) {
        final TextPainter? glyphs = read.glyphs;
        final losses = <String>[
          ?read.dropped,
          ?read.refusal,
          if (glyphs != null)
            for (final _Clip clip in await _clippedInk(
              tester,
              glyphs,
              read.bounds,
              read.clips,
            ))
              clip.label,
        ];
        if (losses.isEmpty) continue;
        result += Evaluation.fail(
          'Clipped or truncated text: "${read.text.trim()}" '
          '(${losses.join(', ')})',
        );
      }
    } finally {
      for (final _ParagraphRead read in reads) {
        read.glyphs?.dispose();
      }
    }
    return result;
  }
}

// One paragraph as the judged frame showed it.
class _ParagraphRead {
  _ParagraphRead({required this.text, required this.dropped});

  final String text;

  // How a line limit or ellipsis dropped visible characters, or null.
  final String? dropped;

  // The clips that cut into the ink bounds, empty when none can.
  Map<_Clip, _ClipRegion> clips = const {};
  Rect bounds = Rect.zero;

  // The paragraph's text laid out again, null when [refusal] says why its
  // ink cannot be measured.
  TextPainter? glyphs;
  String? refusal;
}

bool _insideIcon(Element element) {
  var inside = false;
  element.visitAncestorElements((Element ancestor) {
    inside = ancestor.widget is Icon;
    return !inside;
  });
  return inside;
}

enum _Clip {
  paragraph('clipped by its paragraph'),
  ancestor('clipped by an ancestor');

  const _Clip(this.label);

  final String label;
}

bool _onCurrentRoutes(Element element) {
  if (ModalRoute.isCurrentOf(element) == false) return false;
  var current = true;
  // A page can be current in a nested navigator whose own route sits behind
  // a modal of the root navigator.
  element.visitAncestorElements((Element ancestor) {
    if (ancestor.widget is Navigator &&
        ModalRoute.isCurrentOf(ancestor) == false) {
      current = false;
    }
    return current;
  });
  return current;
}

// Characters a reader never sees whether or not they are laid out, so a line
// limit that drops only these has lost nothing.
final RegExp _invisible = RegExp(
  r'[\s\u00ad\u061c\u200b-\u200f\u202a-\u202e\u2060-\u206f\ufeff\ufffc]',
);

List<int> _omittedCopyOffsets(RenderParagraph paragraph, String text) {
  if (!paragraph.didExceedMaxLines) return const [];
  final omitted = <int>[];
  var start = 0;
  for (final String grapheme in text.characters) {
    final int end = start + grapheme.length;
    // Offsets are counted over every character, breaks and placeholders
    // included, because the layout's selection boxes are.
    if (grapheme.replaceAll(_invisible, '').isNotEmpty &&
        paragraph
            .getBoxesForSelection(
              TextSelection(baseOffset: start, extentOffset: end),
            )
            .isEmpty) {
      omitted.add(start);
    }
    start = end;
  }
  return omitted;
}

// Clip rectangles, each in the coordinates of the render object reporting it,
// with the transform from the paragraph into those coordinates. Testing a
// point in each clip's own space keeps a rotated clip exact, where mapping
// the clip into the paragraph would widen it to its bounding box.
class _ClipRegion {
  _ClipRegion(this._rects);

  final List<(Matrix4, Rect)> _rects;

  bool contains(Offset point) => _rects.every(
    ((Matrix4, Rect) clip) =>
        clip.$2.contains(MatrixUtils.transformPoint(clip.$1, point)),
  );

  // A region that holds every corner of a rectangle holds all of it: a
  // transform that keeps lines straight keeps the mapped rectangle convex.
  bool holds(Rect rect) => [
    rect.topLeft,
    rect.topRight,
    rect.bottomLeft,
    rect.bottomRight,
  ].every(contains);
}

// The paragraph clips its own painting when it overflows with any overflow
// mode but visible.
Rect? _paragraphClip(RenderParagraph paragraph) {
  if (paragraph.overflow == TextOverflow.visible) return null;
  final Size textSize = paragraph.textSize;
  return paragraph.didExceedMaxLines ||
          textSize.width > paragraph.size.width ||
          textSize.height > paragraph.size.height
      ? paragraph.paintBounds
      : null;
}

// Every clip between the paragraph and the nearest scroll view. A paragraph
// hosting this one in an inline widget clips it as it clips its own text.
_ClipRegion? _ancestorClip(RenderParagraph paragraph) {
  final clips = <(Matrix4, Rect)>[];
  for (final (RenderObject parent, Rect? described) in ancestorPaintClips(
    paragraph,
  )) {
    // Scrolling can bring what a scroll view clips into view, so its clip
    // and every clip above it are left out.
    if (parent is RenderAbstractViewport) break;
    final Rect? reported = parent is RenderParagraph
        ? _paragraphClip(parent)
        : described;
    if (reported != null) {
      clips.add((paragraph.getTransformTo(parent), reported));
    }
  }
  return clips.isEmpty ? null : _ClipRegion(clips);
}

// Where the paragraph's glyphs can draw, in its own coordinates.
Rect _inkBounds(RenderParagraph paragraph, String text) {
  var bounds = Offset.zero & paragraph.textSize;
  for (final TextBox box in paragraph.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: text.length),
  )) {
    bounds = bounds.expandToInclude(box.toRect());
  }
  // Glyphs can draw outside their line and advance boxes, and a stroke or a
  // shadow farther still. The line height is marked visible-for-testing, and
  // this runs only inside a widget test.
  // ignore: invalid_use_of_visible_for_testing_member
  final double lineHeight = paragraph.preferredLineHeight;
  return bounds.inflate(
    lineHeight +
        _paintReach(paragraph.text, const TextStyle(), paragraph.textScaler),
  );
}

// How far past its glyphs any span's paint can draw: a stroked foreground or
// background by its stroke width, times the miter limit where its corners are
// mitered; a shadow by its offset and blur; a decoration by its thickness,
// taken as at most the font size times its multiplier. Every span counts,
// those without text too, since their styles pass down to the spans that
// have it.
double _paintReach(InlineSpan span, TextStyle inherited, TextScaler scaler) {
  final TextStyle style = inherited.merge(span.style?.copyWith(inherit: true));
  var reach = 0.0;
  for (final Paint? paint in [style.foreground, style.background]) {
    if (paint != null && paint.style == PaintingStyle.stroke) {
      final double corners = paint.strokeJoin == StrokeJoin.miter
          ? math.max(1, paint.strokeMiterLimit)
          : 1;
      reach = math.max(reach, paint.strokeWidth * corners);
    }
  }
  for (final Shadow shadow in style.shadows ?? const <Shadow>[]) {
    reach = math.max(
      reach,
      math.max(shadow.offset.dx.abs(), shadow.offset.dy.abs()) +
          2 * shadow.blurRadius,
    );
  }
  if (style.decoration case final TextDecoration decoration
      when decoration != TextDecoration.none) {
    final double size = scaler.scale(style.fontSize ?? 14);
    reach = math.max(reach, size * (style.decorationThickness ?? 1));
  }
  span.visitDirectChildren((InlineSpan child) {
    reach = math.max(reach, _paintReach(child, style, scaler));
    return true;
  });
  return reach;
}

// Whether every span's paint draws its ink where the copy can see it: alone,
// in its own pixels, over a transparent tile. A filter can move or spread
// ink, a shader can leave it transparent, and a blend mode other than
// source-over draws according to what is beneath, which the tile lacks.
bool _paintMeasurable(InlineSpan span) {
  final TextStyle? style = span.style;
  for (final Paint? paint in [style?.foreground, style?.background]) {
    if (paint != null &&
        (paint.maskFilter != null ||
            paint.imageFilter != null ||
            paint.colorFilter != null ||
            paint.shader != null ||
            paint.blendMode != BlendMode.srcOver)) {
      return false;
    }
  }
  var measurable = true;
  span.visitDirectChildren((InlineSpan child) {
    measurable = _paintMeasurable(child);
    return measurable;
  });
  return measurable;
}

// The paragraph's text in a painter of its own, laid out as RenderParagraph
// lays it out, or null when the copy cannot be shown to match: its size, its
// line limit, the selection boxes over the whole text and every inline
// widget's place must equal the paragraph's, and an inline widget's slot must
// be readable. Drawing the copy rather than painting the paragraph keeps the
// render tree out of the measurement: a render object's paint can lay out
// again or push layers.
//
// The paragraph's `hyphens` setting is not copied, since it needs a newer
// Flutter than this package supports. It decides whether a soft hyphen draws
// a hyphen, which no box shows, so text with a soft hyphen is not copied.
TextPainter? _layOutAgain(RenderParagraph paragraph) {
  // A soft hyphen's drawn hyphen depends on the paragraph's `hyphens`
  // setting, which the copy cannot read, and no character box shows it.
  if (paragraph.text
      .toPlainText(includeSemanticsLabels: false)
      .contains(_softHyphen)) {
    return null;
  }
  final placeholders = <PlaceholderDimensions>[];
  for (
    RenderBox? child = paragraph.firstChild;
    child != null;
    child = paragraph.childAfter(child)
  ) {
    final PlaceholderDimensions? slot = _placeholder(paragraph, child);
    if (slot == null) return null;
    placeholders.add(slot);
  }
  final painter = TextPainter(
    text: paragraph.text,
    textAlign: paragraph.textAlign,
    textDirection: paragraph.textDirection,
    textScaler: paragraph.textScaler,
    maxLines: paragraph.maxLines,
    ellipsis: paragraph.overflow == TextOverflow.ellipsis ? '\u2026' : null,
    locale: paragraph.locale,
    strutStyle: paragraph.strutStyle,
    textWidthBasis: paragraph.textWidthBasis,
    textHeightBehavior: paragraph.textHeightBehavior,
  )..setPlaceholderDimensions(placeholders);
  final BoxConstraints constraints = paragraph.constraints;
  painter.layout(
    minWidth: constraints.minWidth,
    maxWidth: paragraph.softWrap || paragraph.overflow == TextOverflow.ellipsis
        ? constraints.maxWidth
        : double.infinity,
  );
  if (!_sameLayout(painter, paragraph)) {
    painter.dispose();
    return null;
  }
  return painter;
}

bool _sameLayout(TextPainter copy, RenderParagraph paragraph) {
  if (copy.size != paragraph.textSize ||
      copy.didExceedMaxLines != paragraph.didExceedMaxLines) {
    return false;
  }
  final String text = paragraph.text.toPlainText(includeSemanticsLabels: false);
  final whole = TextSelection(baseOffset: 0, extentOffset: text.length);
  if (!listEquals(
    copy.getBoxesForSelection(whole),
    paragraph.getBoxesForSelection(whole),
  )) {
    return false;
  }
  final List<TextBox> slots = copy.inlinePlaceholderBoxes ?? const [];
  var index = 0;
  for (
    RenderBox? child = paragraph.firstChild;
    child != null;
    child = paragraph.childAfter(child), index++
  ) {
    final Offset? placed = (child.parentData! as TextParentData).offset;
    final Offset? copied = index < slots.length
        ? Offset(slots[index].left, slots[index].top)
        : null;
    if (placed != copied) return false;
  }
  return true;
}

const String _softHyphen = '\u00ad';

// An inline widget's slot, from the size and baseline it was laid out with,
// or null when its baseline cannot be read outside layout.
PlaceholderDimensions? _placeholder(
  RenderParagraph paragraph,
  RenderBox child,
) {
  final PlaceholderSpan? span = (child.parentData! as TextParentData).span;
  if (span == null) return PlaceholderDimensions.empty;
  double? baselineOffset;
  if (span.alignment == ui.PlaceholderAlignment.baseline) {
    // The dry baseline under the constraints the paragraph lays inline
    // widgets out with: the laid-out baseline may be read only during layout
    // or paint. A widget that cannot lay out dry, such as a LayoutBuilder,
    // throws here instead of answering.
    try {
      baselineOffset = child.getDryBaseline(
        BoxConstraints(maxWidth: paragraph.constraints.maxWidth),
        span.baseline!,
      );
    } on FlutterError {
      return null;
    }
  }
  return PlaceholderDimensions(
    size: child.size,
    alignment: span.alignment,
    baseline: span.baseline,
    baselineOffset: baselineOffset,
  );
}

// The side of a raster tile, in logical pixels: four megabytes of RGBA.
const double _tile = 1024;

// The clips some of the copy's ink falls outside. It reads nothing from the
// render tree. The copy is drawn a tile at a time, so a long unwrapped line
// costs time, not one bitmap as wide as the line; a tile every clip holds is
// not drawn, and drawing stops once every clip has cut some ink.
Future<List<_Clip>> _clippedInk(
  WidgetTester tester,
  TextPainter glyphs,
  Rect bounds,
  Map<_Clip, _ClipRegion> clips,
) async {
  final Set<_Clip>? clipped = await tester.runAsync(() async {
    final found = <_Clip>{};
    for (var top = bounds.top; top < bounds.bottom; top += _tile) {
      for (var left = bounds.left; left < bounds.right; left += _tile) {
        final Rect tile = Rect.fromLTRB(
          left,
          top,
          math.min(left + _tile, bounds.right),
          math.min(top + _tile, bounds.bottom),
        );
        final pending = {
          for (final MapEntry(key: kind, value: clip) in clips.entries)
            if (!found.contains(kind) && !clip.holds(tile)) kind: clip,
        };
        if (pending.isEmpty) continue;
        found.addAll(await _inkOutside(glyphs, tile, pending));
        if (found.length == clips.length) return found;
      }
    }
    return found;
  });
  if (clipped == null) {
    throw StateError('Could not measure paragraph clipping.');
  }
  return [
    for (final _Clip kind in _Clip.values)
      if (clipped.contains(kind)) kind,
  ];
}

// The clips among [clips] that some ink of [glyphs] falls outside within
// [tile].
Future<Set<_Clip>> _inkOutside(
  TextPainter glyphs,
  Rect tile,
  Map<_Clip, _ClipRegion> clips,
) async {
  final recorder = ui.PictureRecorder();
  glyphs.paint(ui.Canvas(recorder), -tile.topLeft);
  final ui.Picture picture = recorder.endRecording();
  try {
    final ui.Image image = await picture.toImage(
      tile.width.ceil(),
      tile.height.ceil(),
    );
    try {
      final pixels = await image.toByteData();
      if (pixels == null) {
        throw StateError('Could not read paragraph pixels.');
      }
      final found = <_Clip>{};
      for (var y = 0; y < image.height; y++) {
        for (var x = 0; x < image.width; x++) {
          if (pixels.getUint8((y * image.width + x) * 4 + 3) == 0) continue;
          final Offset point = tile.topLeft + Offset(x + 0.5, y + 0.5);
          for (final MapEntry(key: kind, value: clip) in clips.entries) {
            if (!clip.contains(point)) found.add(kind);
          }
          if (found.length == clips.length) return found;
        }
      }
      return found;
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}
