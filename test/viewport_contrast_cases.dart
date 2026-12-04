// Public contrast verdicts exercised with each widget-test viewport.

// These viewport cases also cover the SDK tooltip behavior.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_a11y_guidelines/flutter_a11y_guidelines.dart';
import 'package:flutter_test/flutter_test.dart';

const _label = 'Settings';
const _anchor = Key('settings');
const _tooltip = Key('tooltip');
const _gray = Color(0xff999999);
const _pale = Color(0xffdddddd);

void viewportContrastCases({
  Future<void> Function(WidgetTester tester)? configure,
}) {
  for (final passes in [true, false]) {
    final Color ink = passes ? Colors.black : _gray;
    final Color mark = passes ? Colors.black : _pale;

    testWidgets('samples ordinary text in viewport coordinates ($passes)', (
      tester,
    ) async {
      await configure?.call(tester);
      await _pump(
        tester,
        _nearTop(Text('Page label', style: TextStyle(color: ink))),
      );
      await _expectContrast(tester, textContrastGuidelineAAA, passes);
    });

    testWidgets('samples graphics in viewport coordinates ($passes)', (
      tester,
    ) async {
      await configure?.call(tester);
      await _pump(tester, _nearTop(_Mark(mark)));
      await _expectContrast(
        tester,
        const GraphicContrastGuideline<_Mark>(colorOf: _markColor),
        passes,
      );
    });

    testWidgets('samples a showing tooltip in viewport coordinates ($passes)', (
      tester,
    ) async {
      await configure?.call(tester);
      await _pump(tester, _control(ink, () {}));
      tester.state<TooltipState>(find.byKey(_tooltip)).ensureTooltipVisible();
      await tester.pumpAndSettle();
      expect(find.text(_label), findsOneWidget);
      expect(find.text(_label).hitTestable(), findsNothing);
      await _expectContrast(tester, textContrastGuidelineAAA, passes);
    });

    testWidgets('reaches a delayed tooltip in viewport coordinates ($passes)', (
      tester,
    ) async {
      await configure?.call(tester);
      var hovered = false;
      await _pump(tester, _control(ink, () => hovered = true));
      expect(find.byKey(_anchor).hitTestable(), findsOneWidget);
      expect(find.text(_label), findsNothing);
      await _expectContrast(tester, stateContrastGuidelineAAA, passes);
      expect(hovered, isTrue);
      expect(find.text(_label), findsNothing);
    });
  }
}

Future<void> _pump(WidgetTester tester, Widget body) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(backgroundColor: Colors.white, body: body),
  ),
);

// This paint lies above where the fitted scene starts in the letterboxed test.
Widget _nearTop(Widget child) => Align(
  alignment: Alignment.topLeft,
  child: Padding(padding: const EdgeInsets.all(16), child: child),
);

Widget _control(Color ink, VoidCallback onHover) => Align(
  // The window-space center of this anchor lies outside the layout viewport.
  alignment: Alignment.bottomLeft,
  child: MouseRegion(
    onEnter: (_) => onHover(),
    child: Tooltip(
      key: _tooltip,
      message: _label,
      positionDelegate: _top,
      waitDuration: const Duration(milliseconds: 500),
      decoration: const BoxDecoration(color: Colors.white),
      textStyle: TextStyle(color: ink, fontSize: 14),
      child: IconButton(
        key: _anchor,
        icon: const Icon(Icons.settings),
        onPressed: () {},
      ),
    ),
  ),
);

Offset _top(TooltipPositionContext context) => const Offset(20, 20);

Future<void> _expectContrast(
  WidgetTester tester,
  AccessibilityGuideline guideline,
  bool passes,
) => expectLater(
  tester,
  passes ? meetsGuideline(guideline) : doesNotMeetGuideline(guideline),
);

class _Mark extends StatelessWidget {
  const _Mark(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: color, child: const SizedBox.square(dimension: 18));
}

Color _markColor(_Mark mark) => mark.color;
