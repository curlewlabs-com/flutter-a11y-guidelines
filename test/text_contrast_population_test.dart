// Which text the text-contrast guideline measures: every text that paints,
// whatever the semantics tree says about it, less the text WCAG exempts or
// nobody can see.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_a11y_guidelines/flutter_a11y_guidelines.dart';

// #6E6E6E on white is about 5.1:1, under AAA's 7:1.
const Color _subAaa = Color(0xFF6E6E6E);
const Color _black = Color(0xFF000000);

Future<void> _pump(WidgetTester tester, Widget child) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.white,
        body: Center(child: SizedBox(width: 320, child: child)),
      ),
    ),
  );
}

// The shape built in a sub-AAA ink fails, and the same shape in black passes.
// Text the guideline skipped would pass in both inks.
Future<void> _expectMeasured(
  WidgetTester tester,
  Widget Function(Color ink) build,
) async {
  final handle = tester.ensureSemantics();
  await _pump(tester, build(_subAaa));
  await expectLater(tester, doesNotMeetGuideline(textContrastGuidelineAAA));
  await _pump(tester, build(_black));
  await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));
  handle.dispose();
}

// The skipped shape passes in a sub-AAA ink, and the twin that differs only in
// what makes it skipped fails in that same ink. Without the twin, a guideline
// that measured nothing would pass the skipped case.
Future<void> _expectSkipped(
  WidgetTester tester, {
  required Widget skipped,
  required Widget measured,
}) async {
  final handle = tester.ensureSemantics();
  await _pump(tester, skipped);
  await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));
  await _pump(tester, measured);
  await expectLater(tester, doesNotMeetGuideline(textContrastGuidelineAAA));
  handle.dispose();
}

TextStyle _ink(Color color) => TextStyle(color: color, fontSize: 14);

void main() {
  // The stock pairing finds text by its node's label, so each of these shapes
  // paints text that equals no label and went unmeasured.
  group('text is measured whatever its semantics', () {
    testWidgets('under a composed label over ExcludeSemantics', (tester) async {
      await _expectMeasured(
        tester,
        (ink) => Semantics(
          label: 'Billing: payment failed. Update card',
          child: ExcludeSemantics(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Payment failed', style: _ink(_black)),
                Text('Update card', style: _ink(ink)),
              ],
            ),
          ),
        ),
      );
    });

    testWidgets('under a MergeSemantics label', (tester) async {
      await _expectMeasured(
        tester,
        (ink) => MergeSemantics(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Invite someone', style: _ink(_black)),
              Text('Share a code', style: _ink(ink)),
            ],
          ),
        ),
      );
    });

    testWidgets('as a ListTile subtitle', (tester) async {
      await _expectMeasured(
        tester,
        (ink) => ListTile(
          onTap: () {},
          title: Text('Plan', style: _ink(_black)),
          subtitle: Text('Renews monthly', style: _ink(ink)),
        ),
      );
    });

    testWidgets('with its own semanticsLabel', (tester) async {
      await _expectMeasured(
        tester,
        (ink) =>
            Text('5 min', semanticsLabel: 'five minutes', style: _ink(ink)),
      );
    });

    testWidgets('as the contents of a labelled field', (tester) async {
      final controller = TextEditingController(text: 'Ada');
      await _expectMeasured(
        tester,
        (ink) => TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Name'),
          style: _ink(ink),
        ),
      );
      controller.dispose();
    });

    testWidgets('with no labelled node at all', (tester) async {
      await _expectMeasured(
        tester,
        (ink) =>
            ExcludeSemantics(child: Text('Updated just now', style: _ink(ink))),
      );
    });

    // Flutter reads a paragraph with a link through a node per span, and no
    // span's label is the whole paragraph.
    testWidgets('in a paragraph with an inline link', (tester) async {
      final recognizer = TapGestureRecognizer()..onTap = () {};
      await _expectMeasured(
        tester,
        (ink) => Text.rich(
          TextSpan(
            style: _ink(ink),
            children: [
              const TextSpan(text: 'Read the '),
              TextSpan(text: 'terms', recognizer: recognizer),
            ],
          ),
        ),
      );
      recognizer.dispose();
    });

    // A BlockSemantics drops the semantics of the siblings painted before it,
    // and the text it drops is still on screen.
    testWidgets('dropped from semantics by a BlockSemantics sibling', (
      tester,
    ) async {
      await _expectMeasured(
        tester,
        (ink) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Behind', style: _ink(ink)),
            BlockSemantics(child: Text('In front', style: _ink(_black))),
          ],
        ),
      );
    });

    // A disabled control the text is not merged with is on another branch of
    // the tree, and does not exempt the text beside it.
    testWidgets('beside a disabled control it is not merged with', (
      tester,
    ) async {
      await _expectMeasured(
        tester,
        (ink) => Row(
          children: [
            Text('Wi-Fi', style: _ink(ink)),
            const Switch(value: false, onChanged: null),
          ],
        ),
      );
    });

    // Every frame repaints only what changed, so text under a clean repaint
    // boundary paints nothing in the frame the guideline reads. It must still
    // count as painted.
    testWidgets('under a repaint boundary', (tester) async {
      await _expectMeasured(
        tester,
        (ink) => RepaintBoundary(child: Text('Cached', style: _ink(ink))),
      );
    });
  });

  // WCAG 1.4.3 exempts inactive components.
  group('text in a disabled control is not measured', () {
    testWidgets('a disabled button', (tester) async {
      await _expectSkipped(
        tester,
        skipped: TextButton(
          onPressed: null,
          child: Text('Send', style: _ink(_subAaa)),
        ),
        measured: TextButton(
          onPressed: () {},
          child: Text('Send', style: _ink(_subAaa)),
        ),
      );
    });

    testWidgets('a disabled list tile', (tester) async {
      await _expectSkipped(
        tester,
        skipped: ListTile(
          enabled: false,
          onTap: () {},
          title: Text('Plan', style: _ink(_subAaa)),
        ),
        measured: ListTile(
          onTap: () {},
          title: Text('Plan', style: _ink(_subAaa)),
        ),
      );
    });

    // The disabled node is detached once ExcludeSemantics starts excluding,
    // but its render object keeps it. Assistive technology no longer hears a
    // disabled control, so nothing exempts the text.
    testWidgets('a disabled node that semantics no longer builds', (
      tester,
    ) async {
      Widget excluded({required bool excluding}) => ExcludeSemantics(
        excluding: excluding,
        child: Semantics(
          container: true,
          enabled: false,
          child: Text('Sync', style: _ink(_subAaa)),
        ),
      );
      final handle = tester.ensureSemantics();
      await _pump(tester, excluded(excluding: false));
      await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));
      await _pump(tester, excluded(excluding: true));
      await expectLater(tester, doesNotMeetGuideline(textContrastGuidelineAAA));
      handle.dispose();
    });

    // Merged, the label and the switch are announced as one control, and it
    // is inactive.
    testWidgets('a label merged with a disabled switch', (tester) async {
      Widget row(ValueChanged<bool>? onChanged) => MergeSemantics(
        child: Row(
          children: [
            Text('Wi-Fi', style: _ink(_subAaa)),
            Switch(value: false, onChanged: onChanged),
          ],
        ),
      );
      await _expectSkipped(tester, skipped: row(null), measured: row((_) {}));
    });

    // The disabled child has a node of its own, merged into its parent, so
    // only the parent's published flags carry the disabled state.
    testWidgets('a label merged with a disabled child node', (tester) async {
      Widget group({required bool enabled}) => MergeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Backup', style: _ink(_subAaa)),
            Semantics(
              container: true,
              enabled: enabled,
              child: const SizedBox(width: 24, height: 24),
            ),
          ],
        ),
      );
      await _expectSkipped(
        tester,
        skipped: group(enabled: false),
        measured: group(enabled: true),
      );
    });
  });

  // Each of these keeps the text mounted, laid out and, for some, in the
  // semantics tree, while painting none of it. `paintsChild` reports the
  // Visibility and FadeTransition cases as painted.
  group('text that does not paint is not measured', () {
    Widget text() => Text('Hidden', style: _ink(_subAaa));

    testWidgets('under zero opacity', (tester) async {
      await _expectSkipped(
        tester,
        skipped: Opacity(opacity: 0, child: text()),
        measured: Opacity(opacity: 1, child: text()),
      );
    });

    testWidgets('under a hidden Visibility that maintains its child', (
      tester,
    ) async {
      Widget visibility({required bool visible}) => Visibility(
        visible: visible,
        maintainState: true,
        maintainAnimation: true,
        maintainSize: true,
        maintainSemantics: true,
        // Without it a hidden Visibility also ignores pointers, and the text
        // would be skipped as not hit-testable rather than as not painted.
        maintainInteractivity: true,
        child: text(),
      );
      await _expectSkipped(
        tester,
        skipped: visibility(visible: false),
        measured: visibility(visible: true),
      );
    });

    // 0.001 rounds to alpha 0, though the opacity value is above zero.
    testWidgets('under a fade that rounds to zero alpha', (tester) async {
      await _expectSkipped(
        tester,
        skipped: FadeTransition(
          opacity: const AlwaysStoppedAnimation<double>(0.001),
          child: text(),
        ),
        measured: FadeTransition(
          opacity: const AlwaysStoppedAnimation<double>(1),
          child: text(),
        ),
      );
    });

    testWidgets('under a zero SliverOpacity that keeps its semantics', (
      tester,
    ) async {
      Widget sliver(double opacity) => SizedBox(
        height: 200,
        child: CustomScrollView(
          slivers: [
            SliverOpacity(
              opacity: opacity,
              alwaysIncludeSemantics: true,
              sliver: SliverToBoxAdapter(child: text()),
            ),
          ],
        ),
      );
      await _expectSkipped(tester, skipped: sliver(0), measured: sliver(1));
    });

    testWidgets('under an Offstage', (tester) async {
      await _expectSkipped(
        tester,
        skipped: Offstage(child: text()),
        measured: Offstage(offstage: false, child: text()),
      );
    });

    // A boundary whose layer was not composited keeps its last layer; the
    // repaint must leave it unpainted rather than paint it back in.
    testWidgets('in a repaint boundary under zero opacity', (tester) async {
      await _expectSkipped(
        tester,
        skipped: Opacity(opacity: 0, child: RepaintBoundary(child: text())),
        measured: Opacity(opacity: 1, child: RepaintBoundary(child: text())),
      );
    });
  });

  group('text nobody reads as copy is not measured', () {
    testWidgets('text that paints only whitespace', (tester) async {
      await _expectSkipped(
        tester,
        skipped: Text('   ', style: _ink(_subAaa)),
        measured: Text(' a ', style: _ink(_subAaa)),
      );
    });

    // A span's semantics label is read aloud, not painted.
    testWidgets('a blank span with a semantics label', (tester) async {
      await _expectSkipped(
        tester,
        skipped: Text.rich(
          TextSpan(
            text: '  ',
            semanticsLabel: 'Continue',
            style: _ink(_subAaa),
          ),
        ),
        measured: Text.rich(
          TextSpan(
            text: ' Go ',
            semanticsLabel: 'Continue',
            style: _ink(_subAaa),
          ),
        ),
      );
    });

    // Text behind a modal barrier is painted under its scrim, so its declared
    // color is not what shows, and it is not the content in use.
    testWidgets('text under a modal barrier', (tester) async {
      await _expectSkipped(
        tester,
        skipped: Stack(
          alignment: Alignment.center,
          children: [
            Text('Behind the dialog', style: _ink(_subAaa)),
            const Positioned.fill(
              child: ModalBarrier(color: Colors.black54, dismissible: false),
            ),
          ],
        ),
        measured: Stack(
          alignment: Alignment.center,
          children: [Text('Behind the dialog', style: _ink(_subAaa))],
        ),
      );
    });
  });

  // A failure names the text: text no semantics node carries has no node to
  // name.
  testWidgets('a failure names the text it measured', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      ExcludeSemantics(child: Text('Updated just now', style: _ink(_subAaa))),
    );

    final Evaluation evaluation = await textContrastGuidelineAAA.evaluate(
      tester,
    );
    expect(evaluation.passed, isFalse);
    expect(evaluation.reason, contains('Text "Updated just now"'));
    handle.dispose();
  });
}
