// Which text the text-contrast guideline measures: every text that paints,
// whatever the semantics tree says about it, less the text WCAG exempts or
// nobody can see.

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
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

    // Only a disabled control that encloses the text exempts it. A disabled
    // switch beside the text is a different control, even when MergeSemantics
    // announces the two as one node.
    testWidgets('beside a disabled control', (tester) async {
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

    testWidgets('merged with a disabled control beside it', (tester) async {
      await _expectMeasured(
        tester,
        (ink) => MergeSemantics(
          child: Row(
            children: [
              Text('Wi-Fi', style: _ink(ink)),
              const Switch(value: false, onChanged: null),
            ],
          ),
        ),
      );
    });

    // Compiling semantics folds the disabled flag of a sibling with no node
    // of its own into the node the two branches share, so a check that read
    // compiled nodes would exempt the text on the other branch.
    testWidgets('beside a disabled sibling folded into a shared node', (
      tester,
    ) async {
      await _expectMeasured(
        tester,
        (ink) => Semantics(
          container: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                container: true,
                child: Text('Backup', style: _ink(ink)),
              ),
              Semantics(
                enabled: false,
                child: const SizedBox(width: 24, height: 24),
              ),
            ],
          ),
        ),
      );
    });

    // The stock guideline's off-screen cutoff skips a box that reaches 50
    // pixels past an edge, which a long line does while most of it shows.
    testWidgets('in a line that runs past the edges of the view', (
      tester,
    ) async {
      await _expectMeasured(
        tester,
        (ink) => OverflowBox(
          maxWidth: 3000,
          child: Text(
            'wide ' * 200,
            maxLines: 1,
            softWrap: false,
            style: _ink(ink),
          ),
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

    // The nearest control that declares an enabled state decides, so a
    // working button inside a disabled tile is still measured.
    testWidgets('a disabled tile, but not the working button inside it', (
      tester,
    ) async {
      Widget tile(Color buttonInk) => ListTile(
        enabled: false,
        title: Text('Plan', style: _ink(_subAaa)),
        trailing: TextButton(
          onPressed: () {},
          child: Text('Manage', style: _ink(buttonInk)),
        ),
      );
      await _expectSkipped(
        tester,
        skipped: tile(_black),
        measured: tile(_subAaa),
      );
    });

    // A list tile for a switch disables the whole tile, so its title is
    // inside the disabled control.
    testWidgets('the title of a disabled switch tile', (tester) async {
      Widget tile(ValueChanged<bool>? onChanged) => SwitchListTile(
        value: false,
        onChanged: onChanged,
        title: Text('Wi-Fi', style: _ink(_subAaa)),
      );
      await _expectSkipped(tester, skipped: tile(null), measured: tile((_) {}));
    });

    // The declaration decides, not the semantics tree, so a disabled control
    // stays exempt where semantics are excluded above it.
    testWidgets('a disabled control under ExcludeSemantics', (tester) async {
      Widget excluded({required bool enabled}) => ExcludeSemantics(
        child: Semantics(
          enabled: enabled,
          child: Text('Sync', style: _ink(_subAaa)),
        ),
      );
      await _expectSkipped(
        tester,
        skipped: excluded(enabled: false),
        measured: excluded(enabled: true),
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

  // A guideline checked before the next pump, with work still pending from a
  // scroll jump or an animation change, would judge a page mid-update: the
  // rows a jump brings in are not built yet, and a boundary a fade has just
  // hidden still has its old layer attached. It fails and asks for a pump.
  group('a page mid-update fails rather than being measured', () {
    Future<void> expectPending(WidgetTester tester) async {
      final Evaluation evaluation = await textContrastGuidelineAAA.evaluate(
        tester,
      );
      expect(evaluation.passed, isFalse);
      expect(evaluation.reason, contains('mid-update'));
    }

    testWidgets('after a scroll jump, until the next pump', (tester) async {
      final controller = ScrollController();
      await _pump(
        tester,
        SizedBox(
          height: 300,
          child: ListView.builder(
            controller: controller,
            itemCount: 100,
            itemBuilder: (context, index) => SizedBox(
              height: 50,
              child: Text('Row $index', style: _ink(_black)),
            ),
          ),
        ),
      );
      controller.jumpTo(3000);
      await expectPending(tester);
      await tester.pump();
      await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));
      controller.dispose();
    });

    testWidgets('after a fade changes, until the next pump', (tester) async {
      final controller = AnimationController(
        vsync: const TestVSync(),
        value: 1,
      );
      await _pump(
        tester,
        FadeTransition(
          opacity: controller,
          child: RepaintBoundary(child: Text('Fading', style: _ink(_subAaa))),
        ),
      );
      controller.value = 0;
      await expectPending(tester);
      await tester.pump();
      await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));
      controller.dispose();
    });

    testWidgets('after a pump that stopped at layout', (tester) async {
      final controller = AnimationController(
        vsync: const TestVSync(),
        value: 0,
      );
      await _pump(
        tester,
        FadeTransition(
          opacity: controller,
          child: RepaintBoundary(child: Text('Fading in', style: _ink(_black))),
        ),
      );
      controller.value = 1;
      await tester.pump(null, EnginePhase.layout);
      await expectPending(tester);
      // A pump draws only a scheduled frame, and the partial one consumed it.
      tester.binding.scheduleFrame();
      await tester.pump();
      await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));
      controller.dispose();
    });

    // Joining a selection area dirties only a paragraph's compositing bits,
    // with no layout or paint queued.
    testWidgets('after a paragraph joins a selection area', (tester) async {
      await _pump(tester, Text('Selectable', style: _ink(_black)));
      final RenderParagraph paragraph = tester.renderObject(
        find.text('Selectable'),
      );
      paragraph.registrar = _NoopSelectionRegistrar();
      await expectPending(tester);
      tester.binding.scheduleFrame();
      await tester.pump();
      await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));
      paragraph.registrar = null;
    });

    // A frame computes compositing bits after layout, and a render object's
    // compositing answer can depend on layout, so pending layout is reported
    // before the bits are flushed.
    testWidgets('with layout and compositing both pending', (tester) async {
      await _pump(
        tester,
        _LayoutDependentCompositing(
          child: Text('Composited', style: _ink(_black)),
        ),
      );
      final RenderObject box = tester.renderObject(
        find.byType(_LayoutDependentCompositing),
      );
      box
        ..markNeedsLayout()
        ..markNeedsCompositingBitsUpdate();
      final Evaluation evaluation = await textContrastGuidelineAAA.evaluate(
        tester,
      );
      expect(evaluation.passed, isFalse);
      expect(evaluation.reason, contains('layout is pending'));
      await tester.pump();
      await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));
    });

    // Until the state change is pumped, the screen shows the last frame,
    // and that is what is measured.
    testWidgets('but measures the last frame before a state change is pumped', (
      tester,
    ) async {
      final shown = ValueNotifier<bool>(false);
      await _pump(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: shown,
          builder: (context, value, _) => value
              ? Text('Loaded', style: _ink(_subAaa))
              : Text('Loading', style: _ink(_black)),
        ),
      );
      shown.value = true;
      await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));
      await tester.pump();
      final Evaluation evaluation = await textContrastGuidelineAAA.evaluate(
        tester,
      );
      expect(evaluation.passed, isFalse);
      expect(evaluation.reason, contains('Text "Loaded"'));
      expect(evaluation.reason, contains('Expected contrast ratio'));
      shown.dispose();
    });

    // A boundary no ancestor composites is skipped by the next frame's paint
    // even when marked, so marking it leaves nothing pending.
    testWidgets('but not for a hidden boundary marked for paint', (
      tester,
    ) async {
      Widget page(double opacity) => Opacity(
        opacity: opacity,
        child: RepaintBoundary(child: Text('Hidden', style: _ink(_subAaa))),
      );
      await _pump(tester, page(1));
      await _pump(tester, page(0));
      final RenderObject boundary = tester.renderObject(
        find.byType(RepaintBoundary).last,
      );
      boundary.markNeedsPaint();
      await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));
    });

    // An owner adopted below a view's owner, with no view of its own, is
    // still laid out and composited by the next frame, so its pending work
    // counts, and its layout is checked before its compositing bits are
    // flushed. Settled, it does not hold the page mid-update.
    testWidgets('in an owner adopted below a view', (tester) async {
      await _pump(tester, Text('Settled', style: _ink(_black)));
      final PipelineOwner viewOwner = tester.binding.renderViews.single.owner!;
      // Semantics are on in a widget test, and an adopted owner then needs
      // somewhere to send its updates.
      final child = PipelineOwner(onSemanticsUpdate: (_) {});
      final root = _RenderLayoutDependentRoot();
      viewOwner.adoptChild(child);
      child.rootNode = root;
      try {
        root.scheduleInitialLayout();
        // Queuing the initial layout requests no frame of its own.
        tester.binding.scheduleFrame();
        await tester.pump();
        await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));

        root
          ..markNeedsLayout()
          ..markNeedsCompositingBitsUpdate();
        final Evaluation evaluation = await textContrastGuidelineAAA.evaluate(
          tester,
        );
        expect(evaluation.passed, isFalse);
        expect(evaluation.reason, contains('layout is pending'));

        await tester.pump();
        await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));
      } finally {
        child.rootNode = null;
        viewOwner.dropChild(child);
        child.dispose();
      }
    });

    // The guideline's own repaint must leave nothing pending, or a second
    // guideline checked after it would refuse a settled page.
    testWidgets('but not after the guideline itself has run', (tester) async {
      await _pump(tester, Text('Settled', style: _ink(_black)));
      await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));
      await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));
    });

    // A page that animates forever always has a frame scheduled, but nothing
    // is pending between frames.
    testWidgets('but not while an indicator spins', (tester) async {
      await _pump(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            Text('Loading', style: _ink(_black)),
          ],
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.binding.hasScheduledFrame, isTrue);
      await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));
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

  // Nothing in the guideline reads the semantics tree, so it measures a test
  // that never turned semantics on rather than passing it unexamined.
  testWidgets('measures with semantics off', semanticsEnabled: false, (
    tester,
  ) async {
    await _pump(tester, Text('Updated', style: _ink(_subAaa)));
    await expectLater(tester, doesNotMeetGuideline(textContrastGuidelineAAA));
    await _pump(tester, Text('Updated', style: _ink(_black)));
    await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));
  });

  // An integration test can be typing a real credential or code into a field,
  // and an obscured one paints the latest typed character in the clear for a
  // moment, so a failure must not print what any field holds.
  // A field failure is named `EditableText:` with nothing after the name,
  // which a dumped span would not be.
  testWidgets('a failure does not print a field\'s contents', (tester) async {
    final controller = TextEditingController(text: 'hunter2');
    await _pump(
      tester,
      TextField(
        controller: controller,
        decoration: const InputDecoration(labelText: 'Code'),
        style: _ink(_subAaa),
      ),
    );

    final Evaluation evaluation = await textContrastGuidelineAAA.evaluate(
      tester,
    );
    expect(evaluation.passed, isFalse);
    expect(evaluation.reason, contains('EditableText:\n'));
    expect(evaluation.reason, isNot(contains('hunter2')));
    controller.dispose();
  });

  // Typing one character into an obscured field paints it in the clear until
  // the cursor has blinked a few times. The failure is read inside that window.
  testWidgets('a failure does not print an obscured field\'s revealed '
      'character', (tester) async {
    tester.platformDispatcher.brieflyShowPasswordTestValue = true;
    addTearDown(tester.platformDispatcher.resetBrieflyShowPassword);
    final controller = TextEditingController();
    await _pump(
      tester,
      TextField(
        controller: controller,
        obscureText: true,
        style: _ink(_subAaa),
      ),
    );
    await tester.showKeyboard(find.byType(TextField));
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'hunte',
        selection: TextSelection.collapsed(offset: 5),
      ),
    );
    await tester.pump();
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'hunteQ',
        selection: TextSelection.collapsed(offset: 6),
      ),
    );
    await tester.pump();
    final RenderEditable editable = tester.allRenderObjects
        .whereType<RenderEditable>()
        .single;
    expect(editable.text!.toPlainText(), contains('Q'));

    final Evaluation evaluation = await textContrastGuidelineAAA.evaluate(
      tester,
    );
    expect(evaluation.passed, isFalse);
    expect(evaluation.reason, contains('EditableText:\n'));
    expect(evaluation.reason, isNot(contains('Q')));
    controller.dispose();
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

class _NoopSelectionRegistrar implements SelectionRegistrar {
  @override
  void add(Selectable selectable) {}

  @override
  void remove(Selectable selectable) {}
}

// Answers whether it needs compositing from its layout once it has one, as a
// getter reading a paragraph's `didExceedMaxLines` would, and asserts if asked
// while that layout is pending. Flutter asks once before the first layout.
class _LayoutDependentCompositing extends SingleChildRenderObjectWidget {
  const _LayoutDependentCompositing({super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderLayoutDependentCompositing();
}

class _RenderLayoutDependentCompositing extends RenderProxyBox {
  bool _laidOut = false;

  @override
  void performLayout() {
    super.performLayout();
    _laidOut = true;
  }

  @override
  bool get alwaysNeedsCompositing {
    if (!_laidOut) return false;
    assert(!debugNeedsLayout);
    return false;
  }
}

// The root of an owner with no view: it has no parent to give it
// constraints, so it lays itself out, and like the box above it answers
// whether it needs compositing from that layout once it has one.
class _RenderLayoutDependentRoot extends RenderObject {
  bool _laidOut = false;

  @override
  void performLayout() => _laidOut = true;

  @override
  void performResize() {}

  @override
  void debugAssertDoesMeetConstraints() {}

  @override
  Rect get paintBounds => Rect.zero;

  @override
  Rect get semanticBounds => Rect.zero;

  @override
  bool get alwaysNeedsCompositing {
    if (!_laidOut) return false;
    assert(!debugNeedsLayout);
    return false;
  }
}
