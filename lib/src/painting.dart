// Which render objects the last frame painted, and whether that frame is the
// page on screen, for guidelines that judge only what paints.

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Why [paintedRenderObjects] can come back empty on a page that shows
/// something.
const String noPaintReported =
    'No render object reported painting. The guideline reads paints through '
    'debugOnProfilePaint, which runs only with asserts enabled, as widget '
    'tests normally run.';

/// A failure naming the layout or paint still pending, or null when the last
/// frame drawn is the page on screen.
///
/// A guideline fails here rather than pumping, which would drive frames, and
/// spend real time on a live binding, on the caller's behalf.
Evaluation? pendingFrame(WidgetTester tester) {
  final String? pending = _pendingWork(tester);
  if (pending == null) return null;
  return Evaluation.fail(
    'The page is mid-update: $pending. Pump until it shows the state to '
    'measure, then check this guideline. After a pump that stopped at an '
    'EnginePhase, call tester.binding.scheduleFrame() first: a pump draws '
    'only a scheduled frame.',
  );
}

// Layout or paint a view's pipeline still holds. Either makes a repaint of
// the views draw something other than what is on screen. A widget waiting to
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

/// Every render object that paints in a full repaint of every view. Call it
/// once [pendingFrame] has passed, so the repaint draws the page on screen.
//
// Whether something paints is decided by its ancestors' paint methods, and
// no property states it reliably: `paintsChild` answers true for a hidden
// `Visibility.maintain` and for a `FadeTransition` whose opacity rounds to
// zero alpha, and neither paints. Recording the paint calls themselves asks
// the framework rather than modelling it. Nothing is drawn differently: a
// repaint of an unchanged tree records the same layers again. Its only side
// effect is the frame that marking paint schedules, which the next pump
// services.
Set<RenderObject> paintedRenderObjects(WidgetTester tester) {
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
