// AAA text contrast measured against the color a widget declares, over the
// background actually painted behind it.

// The stock AAA guideline is marked visible-for-testing, and this library is
// test code: it runs only inside a widget test, where using it is the intent.
// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sampling.dart';
import 'tooltip_overlay.dart';

/// Decides whether a text element is exempt from the contrast floor.
///
/// Called with each element whose text the guideline would measure.
typedef TextContrastExemption = bool Function(Element element);

/// The default [DeclaredColorTextContrastGuidelineAAA], with no exemptions.
const AccessibilityGuideline textContrastGuidelineAAA =
    DeclaredColorTextContrastGuidelineAAA();

/// WCAG AAA text contrast (7:1, or 4.5:1 for large text), measured from the
/// color the text declares over the background painted behind it.
///
/// Flutter's `MinimumTextContrastGuidelineAAA` derives foreground and
/// background from rendered pixels: it histograms the text's box, splits the
/// colors at the box's average lightness, and takes the most frequent color on
/// each side. Those modes equal the declared pair only where glyphs cover their
/// pixels fully. That is true of `flutter_test`'s placeholder box font and
/// false of every real face, whose antialiased strokes leave most glyph pixels
/// partly covered. The dark mode then lands on a blend of the text color into
/// its background, and the ratio comes out well below the declared one. A
/// contrast verdict that depends on which font the test happened to load is not
/// measuring the app, so this measures the specified colors, which is what WCAG
/// defines the ratio over.
///
/// Blending toward the background can only lower a ratio, so the stock
/// guideline fails compliant pairs rather than passing non-compliant ones. It
/// was never unsafe, only wrong in the strict direction.
///
/// The background stays sampled, because sampling is what a rendered-tree
/// check adds over a palette test: it reports what is actually behind the
/// text - an image, a gradient, a container fill nobody paired with this
/// foreground on purpose.
///
/// Every `Text` and `EditableText` that paints is measured, whatever the
/// semantics tree says about it. Contrast is for the reader who sees the text,
/// so text a screen reader reads under a composed or merged label, under its
/// own `semanticsLabel`, or not at all is held to the same floor as text whose
/// characters are its node's label. The stock guideline instead measures only
/// text that equals some node's label.
///
/// Skipped:
/// - text that did not paint, decided by repainting the views and recording
///   which renderers paint (a `Flow` child painted at zero alpha still counts
///   as painted);
/// - text whose box center hit-tests to something else, such as a modal
///   barrier, and text under an `IgnorePointer`. Supported tooltip overlays
///   participate in the hit test where their isolated layer paints;
///   other pointer-transparent covers can still affect the sampled pixels;
/// - text whose painted characters are all whitespace;
/// - text whose nearest enclosing control declares itself disabled to
///   semantics, such as a button with no `onPressed`, which WCAG 1.4.3 exempts
///   as an inactive component;
/// - text [isExempt] names.
///
/// The size thresholds differ from the stock guideline's, which counts any text
/// at 18 logical pixels or more as large. WCAG's large text is 18pt, or 14pt
/// bold, and at the 96 per inch logical pixel `dart:ui` defines that is 24px,
/// or 18.66px bold; text between the two is normal text, held to 7:1.
///
/// Each styled span of a `Text.rich` is measured in its own style, size and
/// weight, so a sub-AAA span cannot pass under an AAA paragraph default.
///
/// Text whose style resolves no color (a `foreground` paint, or a gap in the
/// `DefaultTextStyle` chain) fails rather than being skipped: the guideline
/// cannot measure it, and passing it silently would drop it from coverage.
class DeclaredColorTextContrastGuidelineAAA extends AccessibilityGuideline {
  /// [isExempt] names text the contrast floor does not apply to. WCAG 1.4.3
  /// exempts text that is part of a logo or brand name; scope the exemption to
  /// the logotype widget, never to a color, so the same color used for
  /// ordinary copy elsewhere still fails.
  const DeclaredColorTextContrastGuidelineAAA({this.isExempt});

  /// Text the contrast floor does not apply to; null exempts nothing.
  final TextContrastExemption? isExempt;

  static const double _largeTextSize = 24.0;
  static const double _largeBoldTextSize = 18.66;

  // CSS's `bold` keyword. WCAG names no weight.
  static const FontWeight _boldWeight = FontWeight.w700;

  // The stock guideline's own slack, kept so a pair sitting exactly on the bar
  // (#595959 on white is 7.00:1) is not failed by float error.
  static const double _tolerance = -0.01;

  @override
  String get description => 'Text contrast should follow WCAG AAA guidelines';

  @override
  Future<Evaluation> evaluate(WidgetTester tester) async {
    // A scroll jump or animation change since the last frame leaves layout or
    // paint pending, and the repaint below would then draw a page that is not
    // the one on screen: a lazy list's new rows are not built, and a boundary
    // hidden since the last frame still has its old layer attached. Pumping
    // here instead would drive frames, and spend real time on a live binding,
    // on the caller's behalf.
    final String? pending = _pendingWork(tester);
    if (pending != null) {
      return Evaluation.fail(
        'The page is mid-update: $pending. Pump until it shows the state to '
        'measure, then check this guideline. After a pump that stopped at an '
        'EnginePhase, call tester.binding.scheduleFrame() first: a pump draws '
        'only a scheduled frame.',
      );
    }
    final Set<RenderObject> paintedRenderers = _paintedRenderers(tester);
    final List<Element> candidates = await visibleText(
      tester,
      (Widget widget) => widget is Text || widget is EditableText,
    );
    if (paintedRenderers.isEmpty && candidates.isNotEmpty) {
      throw StateError(
        'No render object reported painting. The guideline reads paints '
        'through debugOnProfilePaint, which runs only with asserts enabled, '
        'as widget tests normally run.',
      );
    }

    var result = const Evaluation.pass();
    for (final RenderView renderView in tester.binding.renderViews) {
      final PaintedView? painted = await PaintedView.capture(
        tester,
        renderView,
      );
      if (painted == null) {
        throw StateError('Could not read the pixels of $renderView');
      }
      for (final Element element in candidates) {
        final RenderObject? text = _textRenderer(element);
        if (text == null) {
          throw StateError(
            'No text renderer under ${element.widget.runtimeType}',
          );
        }
        if (!identical(_rootOf(text), renderView)) continue;
        if (!paintedRenderers.contains(text)) continue;
        if (_paintsOnlyWhitespace(text)) continue;
        if (_isInsideDisabledControl(text)) continue;
        if (isExempt?.call(element) ?? false) continue;
        result += _evaluateElement(element, painted, renderView);
      }
    }
    return result;
  }

  // Layout or paint a view's pipeline still holds. Either makes the repaint
  // below draw something other than what is on screen. A widget waiting to
  // rebuild does not: until it rebuilds, the screen shows the last frame,
  // which is what gets measured, and a settled page routinely leaves focus
  // scopes marked for a rebuild that changes nothing. The pipeline's own
  // lists are read, rather than each render object's flags, because a render
  // object that never paints, under zero opacity for instance, keeps its paint
  // flag set in a settled page. The lists are protected for subclasses that
  // optimize around them; reading them changes nothing.
  //
  // Compositing bits have no such list to read, so once layout is known to be
  // settled they are flushed, as the next frame would: that builds and lays
  // out nothing, and a change it finds marks paint, which the paint list then
  // shows. A paragraph joining a
  // selection area dirties only its compositing bits, and painting over dirty
  // bits asserts after clearing a layer's children.
  String? _pendingWork(WidgetTester tester) {
    // Every owner the flushes below reach, each view's and any adopted under
    // them, since each owner's lists hold only its own nodes.
    final PipelineOwner root = tester.binding.rootPipelineOwner;
    final owners = <PipelineOwner>[];
    void collect(PipelineOwner owner) {
      owners.add(owner);
      owner.visitChildren(collect);
    }

    collect(root);
    // Layout first, in every owner: compositing runs after layout in a frame,
    // and a render object's compositing answer can read layout results.
    for (final PipelineOwner owner in owners) {
      // ignore: invalid_use_of_protected_member
      final Iterable<RenderObject> layout = owner.nodesNeedingLayout;
      if (layout.any((node) => node.debugNeedsLayout && node.owner == owner)) {
        return 'layout is pending';
      }
    }
    root.flushCompositingBits();
    for (final PipelineOwner owner in owners) {
      // ignore: invalid_use_of_protected_member
      final Iterable<RenderObject> paint = owner.nodesNeedingPaint;
      if (paint.any(
        (node) =>
            (node.debugNeedsPaint || node.debugNeedsCompositedLayerUpdate) &&
            node.owner == owner &&
            (node.debugLayer?.attached ?? false),
      )) {
        return 'paint is pending';
      }
    }
    return null;
  }

  // Every render object that paints in a full repaint of every view.
  //
  // Whether something paints is decided by its ancestors' paint methods, and
  // no property states it reliably: `paintsChild` answers true for a hidden
  // `Visibility.maintain` and for a `FadeTransition` whose opacity rounds to
  // zero alpha, and neither paints. Recording the paint calls themselves asks
  // the framework rather than modelling it. Nothing is drawn differently: a
  // repaint of an unchanged tree records the same layers again. Its only side
  // effect is the frame that marking paint schedules, which the next pump
  // services.
  Set<RenderObject> _paintedRenderers(WidgetTester tester) {
    final Set<RenderObject> painted = Set<RenderObject>.identity();
    final ProfilePaintCallback? previous = debugOnProfilePaint;
    debugOnProfilePaint = (RenderObject renderObject) {
      previous?.call(renderObject);
      painted.add(renderObject);
    };
    try {
      for (final RenderView renderView in tester.binding.renderViews) {
        _markBoundariesForPaint(renderView);
        renderView.owner!.flushPaint();
      }
    } finally {
      debugOnProfilePaint = previous;
    }
    return painted;
  }

  // A boundary repaints its subtree down to the next boundary, which
  // otherwise reuses the layer it last recorded without painting into it, so
  // every boundary is marked. One its ancestors did not composite in the last
  // frame is left unpainted by flushPaint, as a frame leaves it. That frame is
  // current because nothing was pending when the evaluation began.
  void _markBoundariesForPaint(RenderObject renderObject) {
    if (renderObject.isRepaintBoundary) renderObject.markNeedsPaint();
    renderObject.visitChildren(_markBoundariesForPaint);
  }

  RenderObject? _textRenderer(Element element) => switch (element.widget) {
    EditableText() => _descendant<RenderEditable>(element.renderObject),
    _ => _descendant<RenderParagraph>(element.renderObject),
  };

  RenderObject _rootOf(RenderObject renderObject) {
    RenderObject root = renderObject;
    for (RenderObject? up = root.parent; up != null; up = up.parent) {
      root = up;
    }
    return root;
  }

  // Judged by the characters painted, so a span's `semanticsLabel` or a
  // placeholder's widget does not make blank text look like copy.
  bool _paintsOnlyWhitespace(RenderObject text) {
    final InlineSpan? span = switch (text) {
      RenderParagraph(:final InlineSpan text) => text,
      RenderEditable(:final InlineSpan? text) => text,
      _ => null,
    };
    return span
            ?.toPlainText(
              includeSemanticsLabels: false,
              includePlaceholders: false,
            )
            .trim()
            .isEmpty ??
        true;
  }

  // The nearest render object enclosing the text that declares an enabled
  // state decides, so a working button inside a disabled tile is measured
  // while the tile's own title is not. Each is asked what it declares, rather
  // than read from the compiled semantics tree: compiling folds a disabled
  // sibling's flag into a node it shares with unrelated text, and keeps a stale
  // node on a render object semantics no longer builds. A disabled control the
  // text is not inside is never asked. The method is protected because the
  // framework calls it while building semantics; it only fills in the
  // configuration it is handed.
  bool _isInsideDisabledControl(RenderObject text) {
    for (RenderObject? up = text; up != null; up = up.parent) {
      final config = SemanticsConfiguration();
      // ignore: invalid_use_of_protected_member
      up.describeSemanticsConfiguration(config);
      if (config.isEnabled case final bool enabled) return !enabled;
    }
    return false;
  }

  Evaluation _evaluateElement(
    Element element,
    PaintedView painted,
    RenderView renderView,
  ) {
    final RenderObject? renderObject = element.renderObject;
    if (renderObject is! RenderBox) {
      throw StateError('Unexpected renderObject type: $renderObject');
    }

    final Matrix4 globalTransform = renderObject.getTransformTo(null);
    final Rect sampleBounds = paintedPart(
      renderObject,
      MatrixUtils.transformRect(
        globalTransform,
        renderObject.paintBounds.inflate(4.0),
      ),
    );
    if (sampleBounds.isEmpty) return const Evaluation.pass();

    final List<TextStyle> segments = _paintedSegments(element);
    // Every span's own color is a glyph color, never the background, so a
    // short span among a longer one's glyphs is not measured against them.
    final Set<Color> marks = {
      for (final TextStyle style in segments)
        if (style.color case final Color color) color,
    };

    final Map<Color, int> histogram = painted.colorsWithin(sampleBounds);
    if (histogram.isEmpty) return const Evaluation.pass();

    final TextScaler scaler = _paintedScaler(element, renderObject);
    final String subject = _describe(element);
    var result = const Evaluation.pass();
    for (final TextStyle style in segments) {
      result += _evaluateSegment(subject, style, histogram, marks, scaler);
    }
    return result;
  }

  // Names the text in a failure, since text no semantics node carries has no
  // node to name. A field is named without its contents: an integration test
  // can be typing a real credential or code, and an obscured field paints the
  // latest character in the clear while typing.
  String _describe(Element element) {
    if (element.widget is EditableText) return 'EditableText';
    final RenderObject? text = _textRenderer(element);
    final String characters = text is RenderParagraph
        ? text.text.toPlainText()
        : '';
    return '${element.widget.runtimeType} "$characters"';
  }

  Evaluation _evaluateSegment(
    String subject,
    TextStyle style,
    Map<Color, int> histogram,
    Set<Color> marks,
    TextScaler scaler,
  ) {
    final Color? declared = style.color;
    if (declared == null) {
      return Evaluation.fail(
        '$subject:\n'
        'Text declares no color, so its contrast against the background '
        'cannot be measured. Give the style an explicit color, or a '
        'DefaultTextStyle ancestor that resolves one.',
      );
    }

    final Color? background = backgroundBehind(histogram, marks);
    if (background == null) {
      return Evaluation.fail(
        '$subject:\n'
        'Every pixel in the text box is the text color $declared, so there is '
        'no background to measure the text against.',
      );
    }

    final Color foreground = composited(declared, background);
    final double ratio = contrastRatio(foreground, background);
    final double target = _isLargeText(style, scaler)
        ? MinimumTextContrastGuidelineAAA.kAAAMinimumRatioLargeText
        : MinimumTextContrastGuidelineAAA.kAAAMinimumRatioNormalText;
    if (ratio - target >= _tolerance) return const Evaluation.pass();

    return Evaluation.fail(
      '$subject:\n'
      'Expected contrast ratio of at least $target but found '
      '${ratio.toStringAsFixed(2)} for a font size of ${style.fontSize}.\n'
      'Declared text color: $foreground\n'
      'Sampled background: $background\n'
      'See also: '
      'https://www.w3.org/TR/UNDERSTANDING-WCAG20/visual-audio-contrast-contrast.html',
    );
  }

  // A style with no resolved size is measured as normal text, the stricter bar.
  // The size is the smaller of the declared and the painted one: text the app
  // scales down below the large sizes is not large, and a larger text setting
  // - which WCAG's definition of large text excludes - cannot make it so.
  bool _isLargeText(TextStyle style, TextScaler scaler) {
    final double? declared = style.fontSize;
    if (declared == null) return false;
    final double size = math.min(declared, scaler.scale(declared));
    final bool bold = (style.fontWeight?.value ?? 0) >= _boldWeight.value;
    return size >= _largeTextSize || (bold && size >= _largeBoldTextSize);
  }

  // Every run of text the element paints, with the style it is painted in.
  //
  // One style per element is wrong, and quietly: `find.text` matches a
  // `Text.rich` by the plain text of its spans, so a paragraph whose colors
  // live on child `TextSpan`s would be measured against the ancestor or
  // DefaultTextStyle color instead, and a sub-AAA span under an AAA default
  // would pass. The stock guideline does not have that hole, because it reads
  // the pixels the spans actually painted; reading declared colors is what
  // makes the span tree something this has to walk.
  //
  // Per segment rather than per paragraph also fixes the size half of the same
  // problem, which the stock guideline does have: it takes `fontSize` and
  // weight off the outer widget style, so a 15px span inside a large-text
  // paragraph is held to the large-text bar instead of 7:1.
  List<TextStyle> _paintedSegments(Element element) {
    final Widget widget = element.widget;
    if (widget is EditableText) {
      // What a field paints is its RenderEditable's span tree, as the tree
      // resolves it: a controller's buildTextSpan returns it, and nothing of
      // the widget's style reaches a span that does not carry it. An
      // unresolved color fails, and an unresolved size is normal text.
      final InlineSpan? painted = _descendant<RenderEditable>(
        element.renderObject,
      )?.text;
      if (painted == null) return <TextStyle>[widget.style];
      final segments = <TextStyle>{};
      _collectSpanStyles(painted, const TextStyle(), segments);
      return segments.toList();
    }
    if (widget is! Text) {
      throw StateError('Unexpected widget type: ${widget.runtimeType}');
    }

    final TextStyle? declared = widget.style;
    final TextStyle base = declared == null || declared.inherit
        ? DefaultTextStyle.of(element).style.merge(declared)
        : declared;
    if (widget.data != null) return <TextStyle>[base];

    // Deduped: a paragraph alternating between styles poses one contrast
    // question per style, however many runs it splits into, and one failure
    // per style reads better than one per run.
    final segments = <TextStyle>{};
    _collectSpanStyles(widget.textSpan!, base, segments);
    return segments.toList();
  }

  void _collectSpanStyles(
    InlineSpan span,
    TextStyle inherited,
    Set<TextStyle> into,
  ) {
    // Inside a span tree a child always takes its parent's unspecified
    // fields, whatever its `inherit` says (`TextStyle.inherit`); the flag only
    // governs merging with DefaultTextStyle, which the root handled above.
    final TextStyle? own = span.style;
    final TextStyle resolved = own == null
        ? inherited
        : inherited.merge(own.copyWith(inherit: true));

    if (span is TextSpan) {
      if (span.text?.isNotEmpty ?? false) into.add(resolved);
      for (final InlineSpan child in span.children ?? const <InlineSpan>[]) {
        _collectSpanStyles(child, resolved, into);
      }
    }
    // A PlaceholderSpan contributes no text of its own - the widget it hosts is
    // its own element, found and measured by its own `find.text` match.
  }

  // The scaler the text was laid out with, as the renderer that paints this
  // widget's own text holds it - a field's RenderEditable, never a paragraph
  // inside one of its inline widgets.
  TextScaler _paintedScaler(Element element, RenderObject renderObject) =>
      switch (element.widget) {
        EditableText() => _descendant<RenderEditable>(renderObject)?.textScaler,
        _ => _descendant<RenderParagraph>(renderObject)?.textScaler,
      } ??
      TextScaler.noScaling;

  T? _descendant<T extends RenderObject>(RenderObject? root) {
    if (root == null || root is T) return root as T?;
    T? found;
    root.visitChildren((RenderObject child) {
      found ??= _descendant<T>(child);
    });
    return found;
  }
}
