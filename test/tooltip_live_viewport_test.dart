// The live tooltip fixture exercises the SDK overlay.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_a11y_guidelines/flutter_a11y_guidelines.dart'
    show stateContrastGuidelineAAA;
import 'package:flutter_a11y_guidelines/src/tooltip_overlay.dart';
import 'package:flutter_test/flutter_test.dart';

import 'viewport_contrast_cases.dart';

void main() {
  final binding = LiveTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;

  Future<void> configure(WidgetTester tester) async {
    tester.view.physicalSize = const Size(2400, 1800);
    tester.view.devicePixelRatio = 3.0;
    await binding.setSurfaceSize(const Size(400, 200));
    addTearDown(() async {
      await binding.setSurfaceSize(null);
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  viewportContrastCases(configure: configure);

  for (final passes in [true, false]) {
    // A real-time long-press timer can fire during pixel readback. Checking
    // pointer-down catches even a held press cancelled before that deadline.
    testWidgets('walks live hover and focus without pressing ($passes)', (
      tester,
    ) async {
      await configure(tester);
      var downs = 0;
      var taps = 0;
      var longPresses = 0;
      var hovers = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            backgroundColor: Colors.white,
            body: Center(
              child: Listener(
                onPointerDown: (_) => downs++,
                child: TextButton(
                  style: ButtonStyle(
                    foregroundColor: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.pressed) ||
                          (!passes && states.contains(WidgetState.focused))) {
                        return Colors.grey;
                      }
                      return Colors.black;
                    }),
                    overlayColor: const WidgetStatePropertyAll(
                      Colors.transparent,
                    ),
                  ),
                  onHover: (hovered) {
                    if (hovered) hovers++;
                  },
                  onPressed: () => taps++,
                  onLongPress: () => longPresses++,
                  child: const Text('Application action'),
                ),
              ),
            ),
          ),
        ),
      );

      final result = await stateContrastGuidelineAAA.evaluate(tester);

      expect(downs, 0);
      expect(taps, 0);
      expect(longPresses, 0);
      expect(hovers, greaterThan(0));
      expect(result.passed, passes, reason: result.reason);
      if (!passes) expect(result.reason, contains('While focusing'));
    });
  }

  for (final passes in [true, false]) {
    // The inner center is hittable at either outer stop. If the rewalk
    // key uses the window's clip, the inner viewport looks fully visible
    // at both stops and the first walk suppresses the one that sees its tail.
    testWidgets(
      'rewalks a nested list clipped by the live viewport ($passes)',
      (tester) async {
        await configure(tester);
        final outer = ScrollController();
        final inner = ScrollController();
        addTearDown(outer.dispose);
        addTearDown(inner.dispose);
        const outerList = Key('outer list');
        const innerList = Key('inner list');
        const tail = Key('tail action');
        final hoverOffsets = <double>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              backgroundColor: Colors.white,
              body: OverflowBox(
                alignment: Alignment.topCenter,
                minHeight: 280,
                maxHeight: 280,
                child: ListView(
                  key: outerList,
                  controller: outer,
                  children: [
                    const SizedBox(height: 100),
                    SizedBox(
                      height: 140,
                      child: ListView(
                        key: innerList,
                        controller: inner,
                        children: [
                          const SizedBox(height: 360),
                          Center(
                            child: TextButton(
                              key: tail,
                              onPressed: () {},
                              onHover: (hovered) {
                                if (hovered) hoverOffsets.add(outer.offset);
                              },
                              style: ButtonStyle(
                                foregroundColor:
                                    WidgetStateProperty.resolveWith(
                                      (states) =>
                                          !passes &&
                                              states.contains(
                                                WidgetState.hovered,
                                              )
                                          ? const Color(0xff999999)
                                          : Colors.black,
                                    ),
                                overlayColor: const WidgetStatePropertyAll(
                                  Colors.transparent,
                                ),
                              ),
                              child: const Text('Tail action'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 100),
                  ],
                ),
              ),
            ),
          ),
        );

        final viewport = binding.renderViews.single.size;
        expect(
          tester.getRect(find.byKey(outerList)).bottom,
          greaterThan(viewport.height),
        );
        expect(find.byKey(innerList).hitTestable(), findsOneWidget);
        final innerState = tester.state<ScrollableState>(
          find.descendant(
            of: find.byKey(innerList),
            matching: find.byType(Scrollable),
          ),
        );
        inner.jumpTo(inner.position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(find.byKey(tail).hitTestable(), findsNothing);
        final revealOffset = outer.position.maxScrollExtent;
        outer.jumpTo(revealOffset);
        await tester.pumpAndSettle();
        expect(find.byKey(innerList).hitTestable(), findsOneWidget);
        expect(
          tester.state<ScrollableState>(
            find.descendant(
              of: find.byKey(innerList),
              matching: find.byType(Scrollable),
            ),
          ),
          same(innerState),
        );
        expect(find.byKey(tail).hitTestable(), findsOneWidget);
        inner.jumpTo(inner.position.minScrollExtent);
        outer.jumpTo(outer.position.minScrollExtent);
        await tester.pumpAndSettle();

        await expectLater(
          tester,
          passes
              ? meetsGuideline(stateContrastGuidelineAAA)
              : doesNotMeetGuideline(stateContrastGuidelineAAA),
        );
        expect(hoverOffsets, contains(revealOffset));
      },
    );
  }

  // A live test's window and render view can use different coordinates.
  testWidgets(
    'letterboxed tooltip centers agree with the normal view hit path',
    (tester) async {
      await configure(tester);
      const tip = ValueKey('tip');
      const anchor = ValueKey('anchor');
      var downs = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 80, top: 30),
                child: Tooltip(
                  key: tip,
                  message: 'Low contrast message',
                  textStyle: const TextStyle(color: Color(0xff666666)),
                  decoration: const BoxDecoration(color: Color(0xff555555)),
                  child: Listener(
                    key: anchor,
                    onPointerDown: (_) => downs++,
                    child: const SizedBox(
                      width: 70,
                      height: 40,
                      child: ColoredBox(color: Colors.blue),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final center = tester.getCenter(find.byKey(anchor));
      final renderView = binding.renderViews.single;
      expect(binding.localToGlobal(center, renderView), isNot(center));
      expect(find.byKey(anchor).hitTestable(), findsOneWidget);
      expect(tooltipsAt(tester, center), hasLength(1));
      final finger = await tester.startGesture(center);
      await finger.cancel();
      expect(downs, 1);

      tester.state<TooltipState>(find.byKey(tip)).ensureTooltipVisible();
      await tester.pump();
      await tester.pumpAndSettle();
      final message = find.text('Low contrast message');
      expect(message, findsOneWidget);
      expect(message.hitTestable(), findsNothing);
      expect(
        await visibleText(tester, (widget) => widget is Text),
        contains(tester.element(message)),
      );
    },
  );
}
