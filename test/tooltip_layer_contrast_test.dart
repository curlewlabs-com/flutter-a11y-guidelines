import 'package:flutter/material.dart';
import 'package:flutter_a11y_guidelines/flutter_a11y_guidelines.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' as material_ui;

const _label = 'Settings';
const _tip = Key('tooltip');
const _button = Key('button');
const _page = 'Page label';
const _poor = Color(0xFF777777);
const _dark = Color(0xFF444444);

Offset _center(TooltipPositionContext context) =>
    context.overlaySize.center(Offset.zero) -
    context.tooltipSize.center(Offset.zero);

Future<void> _sdkPage(
  WidgetTester tester,
  Color text, {
  Duration wait = Duration.zero,
  VoidCallback? onPressed,
}) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      body: Center(
        child: Tooltip(
          key: _tip,
          message: _label,
          decoration: const BoxDecoration(color: _dark),
          textStyle: TextStyle(color: text, fontSize: 14),
          waitDuration: wait,
          child: IconButton(
            key: _button,
            onPressed: onPressed ?? () {},
            icon: const Icon(Icons.settings),
          ),
        ),
      ),
    ),
  ),
);

Future<void> _packagePage(WidgetTester tester, bool passing) =>
    tester.pumpWidget(
      material_ui.MaterialApp(
        theme: material_ui.ThemeData(
          brightness: Brightness.light,
          scaffoldBackgroundColor: Colors.white,
          tooltipTheme: passing
              ? const material_ui.TooltipThemeData(
                  decoration: BoxDecoration(color: _dark),
                  textStyle: TextStyle(color: Colors.white, fontSize: 14),
                )
              : null,
        ),
        home: material_ui.Scaffold(
          body: Center(
            child: material_ui.IconButton(
              key: _button,
              tooltip: _label,
              onPressed: () {},
              icon: const Icon(Icons.settings),
            ),
          ),
        ),
      ),
    );

Future<void> _expectVerdict(
  WidgetTester tester,
  AccessibilityGuideline guideline,
  bool passes,
) async {
  final result = await guideline.evaluate(tester);
  expect(result.passed, passes, reason: result.reason);
  if (!passes) expect(result.reason, contains(_label));
}

void main() {
  for (final passes in [false, true]) {
    // Pointer-transparent tooltips paint legible text in both Material
    // implementations even though the controls have no visible label.
    for (final package in [false, true]) {
      testWidgets(
        'measures tooltip text in both entry points (package=$package, passes=$passes)',
        (tester) async {
          Future<void> pump() => package
              ? _packagePage(tester, passes)
              : _sdkPage(tester, passes ? Colors.white : _poor);

          await pump();
          await _expectVerdict(tester, textContrastGuidelineAAA, true);
          await tester.longPress(find.byKey(_button));
          await tester.pumpAndSettle();
          expect(find.text(_label), findsOneWidget);
          expect(find.text(_label).hitTestable(), findsNothing);
          await _expectVerdict(tester, textContrastGuidelineAAA, passes);
          expect(find.text(_label).hitTestable(), findsNothing);

          RawTooltip.dismissAllToolTips();
          await tester.pumpAndSettle();
          await _expectVerdict(tester, stateContrastGuidelineAAA, passes);
          expect(find.text(_label), findsNothing);
        },
      );
    }
  }

  // A common delay outlasts a settle on a screen with no animations.
  testWidgets('waits for a delayed hover without completing a tap', (
    tester,
  ) async {
    var taps = 0;
    await _sdkPage(
      tester,
      _poor,
      wait: const Duration(milliseconds: 500),
      onPressed: () => taps++,
    );
    final result = await stateContrastGuidelineAAA.evaluate(tester);
    expect(result.passed, isFalse);
    expect(result.reason, contains('While showing a tooltip'));
    expect(result.reason, contains(_label));
    expect(taps, 0);
  });

  for (final paintedCenter in [false, true]) {
    // An ignored pointer rectangle includes margins that paint nothing. A
    // failing page label can be skipped only where the tooltip really covers it.
    testWidgets('page text under tooltip bounds (painted=$paintedCenter)', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox.expand(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Transform.translate(
                    offset: paintedCenter ? Offset.zero : const Offset(0, -60),
                    child: const Text(_page, style: TextStyle(color: _poor)),
                  ),
                  const Positioned(
                    left: 30,
                    top: 30,
                    child: Tooltip(
                      key: _tip,
                      message: _label,
                      margin: EdgeInsets.all(65),
                      padding: EdgeInsets.all(8),
                      decoration: BoxDecoration(color: _dark),
                      textStyle: TextStyle(color: Colors.white, fontSize: 14),
                      positionDelegate: _center,
                      child: Icon(Icons.settings),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      tester.state<TooltipState>(find.byKey(_tip)).ensureTooltipVisible();
      await tester.pumpAndSettle();
      final result = await textContrastGuidelineAAA.evaluate(tester);
      expect(result.passed, paintedCenter, reason: result.reason);
      if (!paintedCenter) expect(result.reason, contains(_page));
    });
  }

  // The alpha mask describes the tooltip in isolation. The view hit path
  // must still exclude it when a later overlay blocks its center.
  testWidgets('keeps modal barriers in front of a painted tooltip', (
    tester,
  ) async {
    await _sdkPage(tester, _poor);
    tester.state<TooltipState>(find.byKey(_tip)).ensureTooltipVisible();
    await tester.pumpAndSettle();
    await _expectVerdict(tester, textContrastGuidelineAAA, false);
    final cover = OverlayEntry(
      builder: (_) => const Positioned.fill(
        child: ModalBarrier(dismissible: false, color: Colors.black54),
      ),
    );
    Overlay.of(tester.element(find.byKey(_tip))).insert(cover);
    await tester.pumpAndSettle();
    expect(find.text(_label), findsOneWidget);
    await _expectVerdict(tester, textContrastGuidelineAAA, true);
    cover.remove();
    await tester.pumpAndSettle();
    cover.dispose();
  });

  // An offstage anchor can still own a layer on the active route. After
  // navigation hides the route, that same portal must not block the walk.
  testWidgets('distinguishes an offstage anchor from an inactive route', (
    tester,
  ) async {
    var hidden = false;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, setState) {
              update = setState;
              return Offstage(
                offstage: hidden,
                child: const Center(
                  child: Tooltip(
                    key: _tip,
                    message: _label,
                    decoration: BoxDecoration(color: _dark),
                    textStyle: TextStyle(color: _poor, fontSize: 14),
                    positionDelegate: _center,
                    child: Icon(Icons.settings),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    final context = tester.element(find.byKey(_tip));
    tester.state<TooltipState>(find.byKey(_tip)).ensureTooltipVisible();
    await tester.pumpAndSettle();
    update(() => hidden = true);
    await tester.pumpAndSettle();
    expect(find.text(_label), findsNothing);
    await _expectVerdict(tester, textContrastGuidelineAAA, false);

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: IconButton(onPressed: () {}, icon: const Icon(Icons.info)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(_label, skipOffstage: false), findsOneWidget);
    await _expectVerdict(tester, stateContrastGuidelineAAA, true);
  });

  // The same mounted control can cross from a dark backdrop to a light one.
  testWidgets('resamples a translucent tooltip across scroll stops', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              const Positioned.fill(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: ColoredBox(color: Colors.white)),
                    Expanded(child: ColoredBox(color: Colors.black)),
                  ],
                ),
              ),
              ListView(
                children: [
                  const SizedBox(height: 420),
                  Center(
                    child: Tooltip(
                      key: _tip,
                      message: _label,
                      decoration: const BoxDecoration(color: Color(0x66000000)),
                      textStyle: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                      ),
                      child: IconButton(
                        onPressed: () {},
                        icon: const Icon(Icons.settings),
                      ),
                    ),
                  ),
                  const SizedBox(height: 600),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    final tooltip = tester.state<TooltipState>(find.byKey(_tip));
    tooltip.ensureTooltipVisible();
    await tester.pumpAndSettle();
    await _expectVerdict(tester, textContrastGuidelineAAA, true);
    RawTooltip.dismissAllToolTips();
    await tester.pumpAndSettle();

    await _expectVerdict(tester, stateContrastGuidelineAAA, false);
    expect(tester.state<TooltipState>(find.byKey(_tip)), same(tooltip));
  });

  // Interactive rich messages are already eligible through the actual hit path.
  testWidgets('measures a rich tooltip once', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Tooltip(
              key: _tip,
              richMessage: TextSpan(text: _label),
              decoration: BoxDecoration(color: _dark),
              textStyle: TextStyle(color: _poor, fontSize: 14),
              child: Icon(Icons.settings),
            ),
          ),
        ),
      ),
    );
    tester.state<TooltipState>(find.byKey(_tip)).ensureTooltipVisible();
    await tester.pumpAndSettle();
    expect(find.text(_label).hitTestable(), findsOneWidget);
    final result = await textContrastGuidelineAAA.evaluate(tester);
    expect(result.passed, isFalse);
    expect(
      RegExp('Expected contrast ratio').allMatches(result.reason ?? ''),
      hasLength(1),
    );
  });

  // A custom RawTooltip can paint directly into the surrounding layer. The
  // guideline has no isolated alpha mask for such a builder.
  testWidgets('a RawTooltip without a fade keeps native visibility', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: RawTooltip(
              key: _tip,
              semanticsTooltip: null,
              ignorePointer: true,
              tooltipBuilder: (_, _) => const ColoredBox(
                color: _dark,
                child: Text(_label, style: TextStyle(color: _poor)),
              ),
              child: const Icon(Icons.settings),
            ),
          ),
        ),
      ),
    );
    tester.state<RawTooltipState>(find.byKey(_tip)).ensureTooltipVisible();
    await tester.pumpAndSettle();
    expect(find.text(_label), findsOneWidget);
    await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));
  });
}
