# Changelog

## 0.8.0

### Added

`headingLevelGuideline` fails a heading marked only by the header flag: a
node flagged `header`, with a label, no semantics children and no heading
level. Flutter's iOS accessibility bridge marks a node as a heading only when
its `headingLevel` is above zero, and so does the Android bridge's heading
property (API 28 and later). Android reads the flag only for an item of a
scrolling list. So VoiceOver, and TalkBack outside a list, read such a node as
plain text and skip it when moving by headings. A flagged node with children
of its own, a `<header>` landmark on the web, is not judged, nor is a heading
whose node is a text field, such as one around a `SelectableText`; a test
compiled for the web passes.

A screen with Material's `AppBar` fails it, whether it comes from the Flutter
SDK or from `material_ui`: `AppBar` flags its title as a header and sets no
level
([flutter/flutter#198123](https://github.com/flutter/flutter/issues/198123)).
Give the title a level until the `AppBar` you use sets one:
`AppBar(title: Semantics(headingLevel: 1, child: Text('Settings')))`. For a
heading of your own, add `headingLevel` beside `header: true`; for a heading
inside a switch or checkbox row, such as a `SwitchListTile` title, put the
heading beside the row instead, since VoiceOver presents the merged row as a
switch whatever its level. Unless an explicit `role` takes precedence, the web
renders the nodes this guideline fails as `<h2>`, so level 2 leaves its output
the same.

### Changed

`pageTitledGuideline`'s failure message now suggests
`Semantics(container: true, header: true, headingLevel: 1, namesRoute: true)`
for a screen with no `AppBar` title: the level makes the headline a heading on
phones, and `container` keeps body text from merging into it. What it accepts
is unchanged.

No existing guideline changes what it accepts.

## 0.7.2

Updated the example and test dependency material_ui to 1.13.0.

## 0.7.1

Updated the example and test dependency material_ui to 1.12.0.

## 0.7.0

### Added

`textClippingGuideline`, with `TextClippingGuideline` and its `isExempt`
predicate for an ellipsis by design, fails painted text that the reader cannot
see whole: characters a line limit or an ellipsis dropped, and glyphs cut by
the paragraph's own clip or by an ancestor's below the nearest scroll view. A
short Material dialog that cuts off its content at a large text scale, with no
layout exception, is the case it was written for. Wrapped text and text in a
scroll view pass. The README's Limits section lists what it does not check:
clips above a scroll view, and inline widgets a line limit drops.

No existing guideline changes what it accepts.

## 0.6.0

### Changed

`textContrastGuidelineAAA` and `stateContrastGuidelineAAA` now sample only
the part of a text element's box that its clipping ancestors let it paint
into. Before, the whole box was sampled, so text partly scrolled out of a
clipping scroll view was measured against whatever lay beyond the clip. For
example, a paragraph half scrolled out of a bottom sheet was measured against
the modal barrier behind the sheet. `GraphicContrastGuideline` is unchanged.

Mostly this removes failures that came from pixels outside a clip. It can
also add one: text that passed only because pixels beyond a clip outvoted a
low-contrast fill under its visible lines now fails against that fill.

## 0.5.0

### Changed

Both AAA contrast guidelines now measure showing Material tooltip text,
including messages that ignore pointers. The state guideline waits for each
control's hover delay to show its tooltip. The check uses Flutter's isolated
tooltip fade layer and supports both SDK Material and `material_ui` tooltips.
Text and graphic sampling and the state walk also handle the smaller logical
viewport of a letterboxed live widget test.

Live widget tests measure hover, focus, and tooltips. Use an automated
widget test for pressed-state contrast coverage.

This is stricter. A suite that passed on 0.4.0 can fail when tooltip text falls
short of AAA. Adjust the text or fill colors. For a translucent fill, check
how it composites over the page. Use `isExempt` for text outside the floor.

## 0.4.0

### Changed

`textContrastGuidelineAAA` now measures every hit-testable `Text` and
`EditableText` that paints, whatever the semantics tree says about it, and no
longer needs semantics to do so. Text whose center is covered, clipped out of
view, or under an `IgnorePointer` still goes unmeasured; the README's Limits
list these. `stateContrastGuidelineAAA` measures with it in each state it
drives, and still finds the controls to drive through semantics, so it needs
semantics on.

Earlier versions measured only text whose characters equal some semantics
node's label (or, for a node with no label, its value), so text under a
composed or merged label, text with its own `semanticsLabel`, a labelled
field's contents, and text excluded from semantics went unmeasured. This is
stricter: a suite that passed on 0.3.0 can fail on 0.4.0 where text really
falls short of the floor.

- Text that does not paint is skipped, decided by recording paint calls rather
  than by `paintsChild`, so a hidden `Visibility.maintain` and a fade at zero
  alpha are skipped.
- Text is exempt as part of an inactive component when the nearest control
  enclosing it declares itself disabled. A disabled control beside the text no
  longer exempts it.
- A page with layout or paint still pending, as after a scroll jump before the
  next pump, fails with a message asking for a pump instead of being measured.
- A long line that runs past the edges of the view is measured while its center
  is in view; the stock off-screen cutoff is gone.
- Text-contrast failures name the text instead of a semantics node, and name a
  field as `EditableText` without reading its contents. The state guideline
  still names the control it drove by its semantics label or tooltip.

To move: pump to the state you want measured before checking the guideline,
and fix newly measured text that falls short. Reserve `isExempt` for text the
contrast floor does not apply to, such as a logotype.

## 0.3.0

### Added

- `contrastRatio` measures the contrast of an opaque sRGB color pair.
- `composited` blends a foreground over its background so token tests can
  account for alpha before measuring contrast.

Use the `v0.3.0` git tag to import both helpers from the package entry.

### License

The package is available under either the MIT or Apache-2.0 license. The MIT
text moved from `LICENSE` to `LICENSE-MIT`. The Apache-2.0 text is in
`LICENSE-APACHE`.

## 0.2.0

### Removed

- `GraphicContrastGuideline(ring:)`. The sampled ring is a fixed width wide
  enough for any solid mark's antialiased edge. To move, drop the argument.

### Changed

Each change below makes a guideline measure more of what is painted, so a test
that passed on 0.1.0 can fail on 0.2.0 where the page really falls short.

- `textContrastGuidelineAAA`:
  - large text is judged at the smaller of its declared and its painted size;
  - every color a paragraph's spans declare is set aside when finding the
    background, so a short span is not measured against a longer span's glyphs;
  - an `EditableText` is measured in the spans its controller paints.
- `stateContrastGuidelineAAA`:
  - steps each vertical scrollable from its start, half a viewport at a time;
  - walks scrollables that only appear further down, and nested lazy lists,
    where they appear, instead of driving one that was disposed;
  - drives a control again as more of it comes into view.
- `pageTitledGuideline` does not count a hidden or invisible title.
- `localizationScopeGuideline` checks every leaf of the tree, not one.

The README's Known issues section is now Limits, and lists what remains.

## 0.1.0

First release: `textContrastGuidelineAAA` and
`DeclaredColorTextContrastGuidelineAAA`, `stateContrastGuidelineAAA` and
`StateContrastGuidelineAAA`, `GraphicContrastGuideline`,
`explicitSemanticsLabelGuideline`, `headingLabelQualityGuideline`,
`pageTitledGuideline`, and `localizationScopeGuideline`.
