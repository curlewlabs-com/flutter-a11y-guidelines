import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_a11y_guidelines/flutter_a11y_guidelines.dart';

// A 10px status dot that fades and scales in, the shape the guideline is
// written for. The entrance matters: mid-flight no pixel on screen is the
// declared color.
class _Dot extends StatefulWidget {
  const _Dot({required this.color});

  final Color color;

  @override
  State<_Dot> createState() => _DotState();
}

class _DotState extends State<_Dot> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    duration: const Duration(milliseconds: 360),
    vsync: this,
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _controller,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.6, end: 1).animate(_controller),
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: widget.color,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

const AccessibilityGuideline _dotContrast = GraphicContrastGuideline<_Dot>(
  colorOf: _dotColor,
  hint: 'Status colors live in the palette.',
);

Color _dotColor(_Dot dot) => dot.color;

// 1.38:1 on white: a pale fill, under 1.4.11's 3:1.
const Color _paleGreen = Color(0xFFCFE0CF);
// About 4:1 on white.
const Color _markGreen = Color(0xFF5A8A57);

Future<void> _pumpDot(WidgetTester tester, Color color) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.white,
        body: Center(child: _Dot(color: color)),
      ),
    ),
  );
}

// Close enough to [_markGreen] that the dot measures about 1:1 against it:
// what the dot would be measured against if the fill beyond a clip counted.
const Color _nearMarkGreen = Color(0xFF5B8B58);

// A dot scrolled almost out of the top of a clipping scroll view, with a fill
// beyond the clip that the dot would fail against. One row of the dot stays in
// view, on white.
Future<void> _pumpDotAtClipEdge(WidgetTester tester, Color color) async {
  const double lead = 200;
  final controller = ScrollController(initialScrollOffset: lead + 9);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        backgroundColor: _nearMarkGreen,
        body: Padding(
          padding: const EdgeInsets.only(top: 300),
          child: SizedBox(
            height: 200,
            child: ColoredBox(
              color: Colors.white,
              child: SingleChildScrollView(
                controller: controller,
                child: Column(
                  children: [
                    const SizedBox(height: lead),
                    _Dot(color: color),
                    const SizedBox(height: 600),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('rejects a sub-3:1 graphic, naming its type and the hint', (
    tester,
  ) async {
    await _pumpDot(tester, _paleGreen);
    await tester.pumpAndSettle();

    final Evaluation evaluation = await _dotContrast.evaluate(tester);
    expect(evaluation.passed, isFalse);
    expect(evaluation.reason, contains('_Dot('));
    expect(evaluation.reason, contains('Status colors live in the palette.'));
  });

  // The passing control: a guideline that rejected everything, or sampled the
  // wrong pixels, would satisfy the case above.
  testWidgets('accepts a graphic at 3:1 or more', (tester) async {
    await _pumpDot(tester, _markGreen);
    await tester.pumpAndSettle();

    await expectLater(tester, meetsGuideline(_dotContrast));
  });

  // Mid-entrance the dot is scaled and partly transparent, so no pixel carries
  // the declared color. A guideline that skipped a graphic it could not find
  // on screen would pass here on a dot that fails at rest - on every page, at
  // every frame of its entrance.
  testWidgets('rejects a sub-3:1 graphic mid-entrance, before it settles', (
    tester,
  ) async {
    await _pumpDot(tester, _paleGreen);
    await tester.pump(const Duration(milliseconds: 120));

    await expectLater(tester, doesNotMeetGuideline(_dotContrast));
    await tester.pumpAndSettle();
  });

  // Only the named type is measured: a quiet divider or border elsewhere is
  // not held to 3:1.
  testWidgets('ignores graphics of other types', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.white,
          body: Center(
            child: SizedBox(
              width: 10,
              height: 10,
              child: ColoredBox(color: _paleGreen),
            ),
          ),
        ),
      ),
    );

    await expectLater(tester, meetsGuideline(_dotContrast));
  });
  // The false failure this guards: the part of the dot's box outside the
  // scroll view's clip was sampled, so the fill there outvoted the white the
  // visible row sits on.
  testWidgets('measures a partly clipped graphic against the fill it is seen '
      'on', (tester) async {
    await _pumpDotAtClipEdge(tester, _markGreen);
    await expectLater(tester, meetsGuideline(_dotContrast));
  });

  // The rejecting twin: clipping narrows the sample, it does not excuse the
  // visible part.
  testWidgets('still rejects a partly clipped graphic below 3:1', (
    tester,
  ) async {
    await _pumpDotAtClipEdge(tester, _paleGreen);
    await expectLater(tester, doesNotMeetGuideline(_dotContrast));
  });
}
