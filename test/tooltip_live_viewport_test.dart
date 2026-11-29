import 'package:flutter/material.dart';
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
