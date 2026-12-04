import 'dart:async';

// The paired fixture deliberately exercises the SDK Tooltip implementation.
// ignore: deprecated_member_use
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

  for (final (position, fill, passes) in [
    ('margin', _dark, false),
    ('translucent fill', const Color(0x03444444), false),
    ('opaque fill', _dark, true),
  ]) {
    // An ignored pointer rectangle includes margins that paint nothing. A
    // failing page label can be skipped only where the tooltip really covers it.
    testWidgets('page text under a tooltip $position', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox.expand(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Transform.translate(
                    offset: position == 'margin'
                        ? const Offset(0, -60)
                        : const Offset(0, -11),
                    child: const Text(_page, style: TextStyle(color: _poor)),
                  ),
                  Positioned(
                    left: 30,
                    top: 30,
                    child: Tooltip(
                      key: _tip,
                      message: _label,
                      margin: const EdgeInsets.all(65),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: fill),
                      textStyle: TextStyle(
                        color: passes || position == 'margin'
                            ? Colors.white
                            : Colors.black,
                        fontSize: 14,
                      ),
                      positionDelegate: _center,
                      child: const Icon(Icons.settings),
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
      expect(result.passed, passes, reason: result.reason);
      if (!passes) expect(result.reason, contains(_page));
    });
  }

  // Touch reaches ancestor listeners even when the inner RawTooltip owns
  // the hover. A busy frame loop keeps the press alive to its settle cap.
  testWidgets('bounds a press for nested long-press tooltip listeners', (
    tester,
  ) async {
    var outerTriggers = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            alignment: Alignment.center,
            children: [
              const Positioned(
                left: 0,
                top: 0,
                child: CircularProgressIndicator(),
              ),
              Tooltip(
                message: 'Outer tooltip',
                onTriggered: () => outerTriggers++,
                child: Tooltip(
                  message: 'Inner tooltip',
                  triggerMode: TooltipTriggerMode.manual,
                  child: IconButton(
                    onPressed: () {},
                    icon: const Icon(Icons.settings),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await stateContrastGuidelineAAA.evaluate(tester);
    expect(outerTriggers, 0);
  });

  // A release has to clear a newly painted tooltip even if it finishes its
  // entrance without scheduling another frame.
  testWidgets('clears a tooltip that first paints after a canceled press', (
    tester,
  ) async {
    final raw = GlobalKey<RawTooltipState>();
    var shownOnRelease = false;
    var nextHover = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox.expand(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  top: 10,
                  left: 10,
                  child: GestureDetector(
                    onTap: () {},
                    child: Listener(
                      onPointerCancel: (_) {
                        Timer(const Duration(milliseconds: 25), () {
                          shownOnRelease = raw.currentState!
                              .ensureTooltipVisible();
                        });
                      },
                      child: const Text('First action'),
                    ),
                  ),
                ),
                MouseRegion(
                  onEnter: (_) => nextHover++,
                  child: TextButton(
                    onPressed: () {},
                    child: const Text('Next action'),
                  ),
                ),
                Positioned(
                  left: 20,
                  bottom: 20,
                  child: RawTooltip(
                    key: raw,
                    semanticsTooltip: null,
                    animationStyle: AnimationStyle.noAnimation,
                    positionDelegate: _center,
                    tooltipBuilder: (_, animation) => FadeTransition(
                      opacity: animation,
                      child: const SizedBox(
                        width: 200,
                        height: 100,
                        child: ColoredBox(
                          color: _dark,
                          child: Center(
                            child: Text(
                              _label,
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                      ),
                    ),
                    child: const Icon(Icons.info),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final result = await stateContrastGuidelineAAA.evaluate(tester);
    expect(shownOnRelease, isTrue);
    expect(nextHover, 1, reason: result.reason);
    expect(find.text(_label), findsNothing);
  });

  // A portal can own a live fade whose layout has no area.
  testWidgets('keeps page text when the tooltip has zero size', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              Text(_page, style: TextStyle(color: _poor)),
              Tooltip(
                key: _tip,
                message: _label,
                constraints: BoxConstraints.tightFor(width: 0, height: 0),
                margin: EdgeInsets.zero,
                padding: EdgeInsets.zero,
                child: Icon(Icons.settings),
              ),
            ],
          ),
        ),
      ),
    );
    tester.state<TooltipState>(find.byKey(_tip)).ensureTooltipVisible();
    await tester.pumpAndSettle();
    final result = await textContrastGuidelineAAA.evaluate(tester);
    expect(result.passed, isFalse);
    expect(result.reason, contains(_page));
  });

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
