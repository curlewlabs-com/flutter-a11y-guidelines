import 'package:flutter_a11y_guidelines/flutter_a11y_guidelines.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flutter_test_config.dart';

// Clipping is decided from glyph ink, which differs between the test's box
// font and a real face, so every case renders in the real one.
const TextStyle _font = TextStyle(fontFamily: testFontFamily);

Future<void> _show(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      body: DefaultTextStyle(style: _font, child: child),
    ),
  ),
);

Future<Evaluation> _evaluate(WidgetTester tester) async =>
    textClippingGuideline.evaluate(tester);

// The laid-out height of [text] in the test face at [style]'s size.
double _textHeight(String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: _font.merge(style)),
    textDirection: TextDirection.ltr,
  )..layout();
  final double height = painter.height;
  painter.dispose();
  return height;
}

// The laid-out width of [text] in the test face at [style]'s size.
double _textWidth(String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: _font.merge(style)),
    textDirection: TextDirection.ltr,
  )..layout();
  final double width = painter.width;
  painter.dispose();
  return width;
}

void main() {
  testWidgets('reports omitted copy but accepts an invisible last line', (
    tester,
  ) async {
    // Exceeding maxLines alone does not say whether readable copy was lost.
    await _show(
      tester,
      const Column(
        children: [
          Text('Read\n\u200b', maxLines: 1),
          Text('Read\nMore', maxLines: 1),
        ],
      ),
    );
    final Evaluation result = await _evaluate(tester);
    expect(result.passed, isFalse);
    expect(result.reason, contains('"Read\nMore" (line limit from offset 5)'));
    expect(result.reason, isNot(contains('\u200b')));
  });

  for (final bool forced in [true, false]) {
    testWidgets('a line limit that keeps all the copy fails only when its '
        'line is clipped (forced short strut: $forced)', (tester) async {
      // maxLines drops only blank lines, so the paragraph's own clip is the
      // one thing that can cut the retained line.
      await _show(
        tester,
        Text(
          'Retained ink\n\n',
          maxLines: 1,
          style: const TextStyle(fontSize: 50),
          strutStyle: forced
              ? const StrutStyle(
                  fontFamily: testFontFamily,
                  fontSize: 50,
                  height: 0.2,
                  forceStrutHeight: true,
                )
              : null,
        ),
      );
      final Evaluation result = await _evaluate(tester);
      expect(result.passed, !forced, reason: result.reason);
      if (forced) {
        expect(result.reason, contains('clipped by its paragraph'));
      }
    });
  }

  for (final double width in [12.0, 20.0]) {
    testWidgets('measures painted ink, not the advance, in a $width px clip', (
      tester,
    ) async {
      // The face leaves empty advance to the right of a painted I, so a clip
      // through that space loses nothing and one through the stroke does.
      await _show(
        tester,
        SingleChildScrollView(
          child: Column(
            children: [
              SizedBox(
                width: width,
                height: 140,
                child: const ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    minWidth: 100,
                    maxWidth: 100,
                    child: Text('I', style: TextStyle(fontSize: 100)),
                  ),
                ),
              ),
              const SizedBox(height: 700),
            ],
          ),
        ),
      );
      final Evaluation result = await _evaluate(tester);
      expect(result.passed, width == 20, reason: result.reason);
    });
  }

  for (final bool scrolls in [true, false]) {
    testWidgets('wrapped text past a fixed box passes only if it scrolls '
        '(scrolls: $scrolls)', (tester) async {
      // A scroll viewport clips too, but the reader can bring the rest into
      // view, so the clip search stops there.
      const Widget copy = Text(
        'PotentiallyUnbrokenCompanyName',
        style: TextStyle(fontSize: 24),
      );
      await _show(
        tester,
        SizedBox(
          width: 60,
          height: 25,
          child: scrolls
              ? const SingleChildScrollView(child: copy)
              : const ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    maxHeight: double.infinity,
                    child: copy,
                  ),
                ),
        ),
      );
      final Evaluation result = await _evaluate(tester);
      expect(result.passed, scrolls, reason: result.reason);
      if (!scrolls) expect(result.reason, contains('clipped by an ancestor'));
    });
  }

  for (final bool cut in [true, false]) {
    testWidgets('a clip found only on a later raster tile (cut: $cut)', (
      tester,
    ) async {
      // The line is drawn in tiles a little over a thousand pixels wide. The
      // first tile lies wholly inside the clip, so only a later one can show
      // ink outside it; the passing twin clips just past the last glyph.
      final String copy = List.filled(300, 'word').join(' ');
      final double width = _textWidth(copy, const TextStyle());
      await _show(
        tester,
        OverflowBox(
          alignment: Alignment.topLeft,
          maxWidth: double.infinity,
          child: SizedBox(
            width: cut ? 1500 : width + 4,
            height: 60,
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topLeft,
                maxWidth: double.infinity,
                child: Text(copy, softWrap: false),
              ),
            ),
          ),
        ),
      );
      final Evaluation result = await _evaluate(tester);
      expect(result.passed, !cut, reason: result.reason);
      if (cut) expect(result.reason, contains('clipped by an ancestor'));
    });
  }

  for (final (String kind, TextSpan Function(String) styled) in [
    (
      'a shadow set on a span with no text',
      (String copy) => TextSpan(
        style: const TextStyle(
          shadows: [Shadow(offset: Offset(40, 0), color: Color(0xFF000000))],
        ),
        children: [TextSpan(text: copy)],
      ),
    ),
    (
      'a stroked background',
      (String copy) => TextSpan(
        text: copy,
        style: TextStyle(
          background: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 60,
        ),
      ),
    ),
  ]) {
    for (final double gap in [25.0, 80.0]) {
      testWidgets('$kind is ink a clip can cut (clip $gap px past the text)', (
        tester,
      ) async {
        // Both reach farther past the glyphs than the line height the ink
        // bounds otherwise allow for.
        const String copy = 'Outlined';
        final double width = _textWidth(copy, const TextStyle());
        await _show(
          tester,
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 60 + width + gap,
              height: 200,
              child: ClipRect(
                child: Padding(
                  padding: const EdgeInsets.only(left: 60, top: 60),
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    minWidth: 0,
                    minHeight: 0,
                    maxWidth: double.infinity,
                    child: Text.rich(styled(copy)),
                  ),
                ),
              ),
            ),
          ),
        );
        final Evaluation result = await _evaluate(tester);
        expect(result.passed, gap == 80, reason: result.reason);
      });
    }
  }

  for (final bool blends in [true, false]) {
    testWidgets('a paint the copy cannot draw alone is not measured '
        '(blend mode: $blends)', (tester) async {
      // srcIn draws only where something is already painted, and the copy is
      // drawn over nothing, so its ink would read as none at all.
      final style = TextStyle(
        foreground: Paint()
          ..color = const Color(0xFF000000)
          ..blendMode = blends ? BlendMode.srcIn : BlendMode.srcOver,
      );
      await _show(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 300,
            child: ClipRect(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text('Blended label', style: style),
              ),
            ),
          ),
        ),
      );
      final Evaluation result = await _evaluate(tester);
      expect(result.passed, !blends, reason: result.reason);
      if (blends) expect(result.reason, contains('paint not measurable'));
    });
  }

  for (final double gap in [25.0, 100.0]) {
    testWidgets('a thick underline is ink a clip can cut '
        '(clip $gap px below the text)', (tester) async {
      // A decoration's thickness scales with its multiplier, so it can reach
      // farther below the text than the line height the bounds allow for.
      const style = TextStyle(
        decoration: TextDecoration.underline,
        decorationThickness: 100,
      );
      const String copy = 'Underlined';
      final double height = _textHeight(copy, style);
      await _show(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 400,
            height: 60 + height + gap,
            child: const ClipRect(
              child: Padding(
                padding: EdgeInsets.only(left: 60, top: 60),
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: 0,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: Text(copy, style: style),
                ),
              ),
            ),
          ),
        ),
      );
      final Evaluation result = await _evaluate(tester);
      expect(result.passed, gap == 100, reason: result.reason);
    });
  }

  for (final double gap in [25.0, 80.0]) {
    testWidgets('a stroke past the glyphs is ink a clip can cut '
        '(clip $gap px past the text)', (tester) async {
      // The stroke reaches half its width past each glyph, farther than the
      // line height the ink bounds otherwise allow for.
      const String copy = 'Outlined';
      final style = TextStyle(
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 60,
      );
      final double width = _textWidth(copy, style);
      await _show(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 60 + width + gap,
            height: 200,
            child: ClipRect(
              child: Padding(
                padding: const EdgeInsets.only(left: 60, top: 60),
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: 0,
                  minHeight: 0,
                  maxWidth: double.infinity,
                  child: Text(copy, style: style),
                ),
              ),
            ),
          ),
        ),
      );
      final Evaluation result = await _evaluate(tester);
      expect(result.passed, gap == 80, reason: result.reason);
    });
  }

  for (final double height in [12.0, 60.0]) {
    testWidgets('an inline widget clipped by its paragraph fails '
        '(box $height px)', (tester) async {
      // The inline text is its own paragraph, so the clip that cuts it is the
      // host paragraph's, found as an ancestor.
      await _show(
        tester,
        SizedBox(
          height: height,
          child: const Text.rich(
            TextSpan(
              children: [
                WidgetSpan(
                  child: Text('Terms', style: TextStyle(fontSize: 30)),
                ),
              ],
            ),
          ),
        ),
      );
      final Evaluation result = await _evaluate(tester);
      expect(result.passed, height == 60, reason: result.reason);
      if (height == 12) expect(result.reason, contains('"Terms"'));
    });
  }

  for (final double height in [12.0, 60.0]) {
    testWidgets('a baseline-aligned inline widget is laid out again '
        '(box $height px)', (tester) async {
      // Its slot is placed by the baseline it was laid out with, which may be
      // read only during layout, so the copy reads the dry baseline.
      await _show(
        tester,
        SizedBox(
          height: height,
          child: const Text.rich(
            TextSpan(
              children: [
                TextSpan(text: 'Read the ', style: TextStyle(fontSize: 30)),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: Text('terms', style: TextStyle(fontSize: 30)),
                ),
              ],
            ),
          ),
        ),
      );
      final Evaluation result = await _evaluate(tester);
      expect(result.passed, height == 60, reason: result.reason);
      if (height == 12) expect(result.reason, contains('clipped by'));
      expect(result.reason, isNot(contains('layout not reproduced')));
    });
  }

  for (final bool soft in [true, false]) {
    testWidgets('text with a soft hyphen near a clip is not measured from a '
        'copy (soft hyphen: $soft)', (tester) async {
      // Whether a soft hyphen draws is a setting the copy cannot read, and no
      // character box shows it, so the copy is not trusted with one.
      await _show(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 400,
            child: ClipRect(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  soft
                      ? 'Accessibility\u00adguidelines'
                      : 'Accessibility guidelines',
                ),
              ),
            ),
          ),
        ),
      );
      final Evaluation result = await _evaluate(tester);
      expect(result.passed, !soft, reason: result.reason);
      if (soft) expect(result.reason, contains('layout not reproduced'));
    });
  }

  for (final double height in [12.0, 60.0]) {
    testWidgets('an inline widget that cannot lay out dry fails only its own '
        'paragraph (box $height px)', (tester) async {
      // A LayoutBuilder answers no dry baseline, so its slot cannot be copied;
      // the paragraph beside it is still judged.
      await _show(
        tester,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: height,
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(
                      text: 'Read the ',
                      style: TextStyle(fontSize: 30),
                    ),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.baseline,
                      baseline: TextBaseline.alphabetic,
                      child: LayoutBuilder(
                        builder: (_, _) =>
                            const Text('terms', style: TextStyle(fontSize: 30)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(
              width: 80,
              child: Text(
                'A label the page clips',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
      final Evaluation result = await _evaluate(tester);
      expect(result.passed, isFalse);
      expect(result.reason, contains('"A label the page clips" (ellipsis'));
      expect(
        result.reason!.contains('"Read the'),
        height == 12,
        reason: result.reason,
      );
      if (height == 12) {
        expect(result.reason, contains('layout not reproduced'));
      }
    });
  }

  for (final double top in [-18.0, 0.0]) {
    testWidgets('text positioned at $top in a fixed box', (tester) async {
      // A Stack clips its children to its own box, so text pushed above it
      // loses its top with no overflow reported.
      await _show(
        tester,
        SizedBox(
          height: 60,
          width: 240,
          child: Stack(
            children: [
              Positioned(
                top: top,
                left: 0,
                child: const Text(
                  'Scanner message',
                  style: TextStyle(fontSize: 24),
                ),
              ),
            ],
          ),
        ),
      );
      final Evaluation result = await _evaluate(tester);
      expect(result.passed, top == 0, reason: result.reason);
      if (top < 0) {
        expect(
          result.reason,
          contains('"Scanner message" (clipped by an ancestor)'),
        );
      }
    });
  }

  for (final double side in [100.0, 160.0]) {
    testWidgets('a clip is tested in its own space under a rotation '
        '(clip $side px)', (tester) async {
      // The label turns inside a square clip. Mapped into the label's
      // coordinates the clip would widen to its bounding box, which holds
      // the label's ends although the square cuts them off.
      await _show(
        tester,
        Center(
          child: ClipRect(
            child: SizedBox.square(
              dimension: side,
              child: Center(
                // An eighth of a turn.
                child: Transform.rotate(
                  angle: 0.7853981633974483,
                  child: const OverflowBox(
                    maxWidth: double.infinity,
                    child: Text('Turned label', style: TextStyle(fontSize: 24)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final Evaluation result = await _evaluate(tester);
      expect(result.passed, side == 160, reason: result.reason);
      if (side == 100) {
        expect(result.reason, contains('clipped by an ancestor'));
      }
    });
  }

  group('a short dialog', () {
    // The case this guideline was written for: a dialog sizes its content to
    // the screen and clips the rest, without a layout exception.
    const String body =
        'We received your report and will look into it. You can keep using '
        'the app in the meantime, and we will write back if we need more '
        'detail about what happened.';

    Future<void> showDialogAt(WidgetTester tester, {required bool scrolls}) {
      tester.view
        ..physicalSize = const Size(320, 420)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      return tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: testFontFamily),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: AlertDialog(
              title: const Text('Report sent'),
              content: scrolls
                  ? const SingleChildScrollView(child: Text(body))
                  : const Text(body),
            ),
          ),
        ),
      );
    }

    for (final bool scrolls in [false, true]) {
      testWidgets('fails clipped content and passes scrollable content '
          '(scrolls: $scrolls)', (tester) async {
        await showDialogAt(tester, scrolls: scrolls);
        expect(tester.takeException(), isNull);
        final Evaluation result = await _evaluate(tester);
        expect(result.passed, scrolls, reason: result.reason);
        if (!scrolls) expect(result.reason, contains('We received'));
      });
    }
  });

  for (final bool open in [true, false]) {
    testWidgets('a page under a dialog is not checked (dialog open: $open)', (
      tester,
    ) async {
      // A page covered by a modal route is checked when it is current again.
      await _show(
        tester,
        const SizedBox(
          width: 80,
          child: Text(
            'A label the page clips',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
      if (open) {
        showDialog<void>(
          context: tester.element(find.byType(Scaffold)),
          builder: (_) => const AlertDialog(content: Text('Done')),
        );
        await tester.pumpAndSettle();
      }
      final Evaluation result = await _evaluate(tester);
      expect(result.passed, open, reason: result.reason);
    });
  }

  for (final double height in [56.0, 12.0]) {
    testWidgets('an exempt ellipsis still fails a clip (box $height px)', (
      tester,
    ) async {
      // The exemption is for the text an ellipsis drops and marks; a clip
      // through the remaining glyphs is a loss nothing marks.
      await _show(
        tester,
        SizedBox(
          width: 100,
          height: height,
          child: const Text(
            'A long title that ellipsizes by design',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 20),
          ),
        ),
      );
      final guideline = TextClippingGuideline(isExempt: (_) => true);
      final Evaluation result = await guideline.evaluate(tester);
      expect(result.passed, height == 56, reason: result.reason);
      if (height == 12) {
        expect(result.reason, contains('clipped by its paragraph'));
        expect(result.reason, isNot(contains('ellipsis from offset')));
      }
    });
  }

  for (final bool limited in [true, false]) {
    testWidgets('a RichText subclass is checked like RichText '
        '(line limit: $limited)', (tester) async {
      // Matched by exact type, a subclass would drop out of the check.
      await _show(
        tester,
        limited
            ? _OwnRichText(
                text: const TextSpan(text: 'Read\nMore'),
                maxLines: 1,
              )
            : _OwnRichText(text: const TextSpan(text: 'Read\nMore')),
      );
      final Evaluation result = await _evaluate(tester);
      expect(result.passed, !limited, reason: result.reason);
    });
  }

  for (final bool exempt in [true, false]) {
    testWidgets('isExempt passes the paragraph it names (exempt: $exempt)', (
      tester,
    ) async {
      const String copy = 'A long title that ellipsizes by design';
      await _show(
        tester,
        const Column(
          children: [
            SizedBox(
              width: 100,
              child: ListTile(
                title: Text(copy, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
        ),
      );
      final guideline = TextClippingGuideline(
        isExempt: exempt
            ? (element) =>
                  element.findAncestorWidgetOfExactType<ListTile>() != null
            : null,
      );
      final Evaluation result = await guideline.evaluate(tester);
      expect(result.passed, exempt, reason: result.reason);
      if (!exempt) expect(result.reason, contains('ellipsis from offset'));
    });
  }
}

class _OwnRichText extends RichText {
  _OwnRichText({required super.text, super.maxLines});
}
