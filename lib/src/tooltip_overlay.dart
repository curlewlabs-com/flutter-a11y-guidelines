// Ownership and center visibility of RawTooltip's composited fade overlay.

import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tooltip anchors at [center], in hit order. Hover selects the first
/// tooltip, while touch can reach listeners on its ancestors too.
Iterable<RawTooltipState> tooltipsAt(WidgetTester tester, Offset center) sync* {
  final anchors = {
    for (final raw in _rawTooltips(tester, skipOffstage: true))
      if (_portal(raw)?.renderObject case final RenderObject anchor)
        anchor: raw,
  };
  if (anchors.isEmpty) return;
  for (final entry in _hitInView(tester, center, tester.view.viewId).path) {
    if (anchors[entry.target] case final RawTooltipState raw) yield raw;
  }
}

HitTestResult _hitInView(WidgetTester tester, Offset center, int viewId) {
  // Render-box centers are already view-logical, like the coordinates
  // find.hitTestable uses. The tester wrapper applies the live viewport
  // transform, which can scale and translate a letterboxed view.
  final hit = HitTestResult();
  tester.binding.hitTestInView(hit, center, viewId);
  return hit;
}

Iterable<RawTooltipState> _rawTooltips(
  WidgetTester tester, {
  required bool skipOffstage,
}) => tester.stateList<RawTooltipState>(
  find.bySubtype<RawTooltip>(skipOffstage: skipOffstage),
);

Element? _portal(RawTooltipState raw) {
  // An empty RawTooltip returns its application child, which may own a
  // portal unrelated to the tooltip.
  if (raw.widget.semanticsTooltip?.isEmpty ?? false) return null;
  Element? portal;
  raw.context.visitChildElements((child) {
    if (child.widget is OverlayPortal) portal = child;
  });
  return portal;
}

Iterable<_TooltipSurface> _surfaces(WidgetTester tester) sync* {
  for (final raw in _rawTooltips(tester, skipOffstage: false)) {
    final portal = _portal(raw);
    if (portal == null) continue;
    final widget = portal.widget as OverlayPortal;
    if (!widget.controller.isShowing) continue;

    // Both Material libraries put the fade immediately inside the raw
    // tooltip's pointer wrappers. Look on the portal's overlay branch, since
    // either the anchor or the message can have fades of its own.
    RenderIgnorePointer? gate;
    void visit(Element element) {
      if (gate != null || identical(element.widget, widget.child)) return;
      if (element case RenderObjectElement(
        renderObject: final RenderIgnorePointer pointer,
      )) {
        gate = pointer;
        return;
      }
      element.visitChildren(visit);
    }

    portal.visitChildren(visit);
    // The fade must own a layer in the last painted frame. A portal can be
    // open while transparent or retained underneath an opaque route.
    if (gate case final RenderIgnorePointer pointer) {
      if (pointer.child case RenderMouseRegion(
        child: final RenderAnimatedOpacity fade,
      )) {
        if (fade.debugLayer case final OpacityLayer layer
            when layer.attached &&
                (layer.alpha ?? 0) > 0 &&
                fade.hasSize &&
                !fade.paintBounds.isEmpty) {
          yield _TooltipSurface(pointer, fade, layer);
        }
      }
    }
  }
}

/// Whether a supported tooltip has a live painted layer in the view.
bool hasPaintedTooltip(WidgetTester tester) => _surfaces(tester).isNotEmpty;

/// Finds visible page and tooltip text. The ordinary finder uses
/// Flutter's center hit test directly when there are no tooltip layers.
Future<List<Element>> visibleText(
  WidgetTester tester,
  WidgetPredicate isText,
) async {
  final Finder ordinaryText = find.byWidgetPredicate(isText);
  final List<_TooltipSurface> surfaces = _surfaces(tester).toList();
  if (surfaces.isEmpty) return ordinaryText.hitTestable().evaluate().toList();

  final masks = <_TooltipSurface, _AlphaMask>{};
  for (final surface in surfaces) {
    if (surface.gate.ignoring) masks[surface] = await surface.readMask(tester);
  }
  final Set<Element> ordinary = ordinaryText.evaluate().toSet();
  final result = <Element>[];
  for (final element
      in find.byWidgetPredicate(isText, skipOffstage: false).evaluate()) {
    final RenderObject? object = element.renderObject;
    if (object is! RenderBox || !object.hasSize) continue;
    if (!ordinary.contains(element) &&
        !surfaces.any((surface) => surface.owns(object))) {
      continue;
    }
    final Offset center = object.localToGlobal(object.size.center(Offset.zero));
    if (!center.isFinite) continue;
    final int? viewId = element
        .findAncestorWidgetOfExactType<View>()
        ?.view
        .viewId;
    if (viewId == null) continue;
    final gates = <RenderIgnorePointer>{
      for (final MapEntry(key: surface, value: mask) in masks.entries)
        if (surface.owns(object) ||
            mask.occludes(surface.fade.globalToLocal(center)))
          surface.gate,
    };

    // Flutter still decides clipping, barrier and overlay order. A tooltip
    // may own visible glyphs around a transparent center, so its own text
    // takes the same center test that an interactive tooltip takes.
    try {
      for (final gate in gates) {
        gate.ignoring = false;
      }
      final hit = _hitInView(tester, center, viewId);
      if (hit.path.any(
        (entry) => isRenderObjectAncestorOfTarget(object, entry.target),
      )) {
        result.add(element);
      }
    } finally {
      for (final gate in gates) {
        gate.ignoring = true;
      }
    }
  }
  return result;
}

class _TooltipSurface {
  const _TooltipSurface(this.gate, this.fade, this.layer);

  final RenderIgnorePointer gate;
  final RenderAnimatedOpacity fade;
  final OpacityLayer layer;

  bool owns(RenderObject object) =>
      isRenderObjectAncestorOfTarget(fade, object);

  Future<_AlphaMask> readMask(WidgetTester tester) async {
    final Rect bounds = fade.paintBounds;
    final _AlphaMask? mask = await tester.runAsync<_AlphaMask?>(() async {
      final image = await layer.toImage(bounds);
      try {
        final ByteData? rgba = await image.toByteData();
        if (rgba == null) return null;
        return _AlphaMask(bounds.topLeft, image.width, image.height, rgba);
      } finally {
        image.dispose();
      }
    });
    if (mask == null) throw StateError('Could not read the painted tooltip.');
    return mask;
  }
}

class _AlphaMask {
  const _AlphaMask(this.origin, this.width, this.height, this.rgba);

  final Offset origin;
  final int width;
  final int height;
  final ByteData rgba;

  bool occludes(Offset point) {
    final Offset pixel = point - origin;
    if (!pixel.isFinite ||
        pixel.dx < 0 ||
        pixel.dy < 0 ||
        pixel.dx >= width ||
        pixel.dy >= height) {
      return false;
    }
    // A translucent pixel still lets the reader see the text below it.
    final int index = (pixel.dy.floor() * width + pixel.dx.floor()) * 4 + 3;
    return rgba.getUint8(index) == 0xff;
  }
}
