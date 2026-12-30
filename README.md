# flutter_a11y_guidelines

## What it is

Accessibility guidelines for Flutter widget tests. Each one is an
`AccessibilityGuideline` from `flutter_test`, so you check it the same way as
the stock guidelines, with `meetsGuideline`:

- `textContrastGuidelineAAA`: WCAG AAA text contrast (7:1, or 4.5:1 for large
  text). It measures the color the text declares against the background
  actually painted behind it, including showing Material tooltip text.
- `stateContrastGuidelineAAA`: measures text contrast while hovering and
  focusing enabled controls and showing their tooltips. It also checks the
  pressed state in automated widget tests and walks vertical scrollables.
- `GraphicContrastGuideline<T>`: WCAG 1.4.11's 3:1 for the non-text graphics
  you name, such as a status dot, measured against what each is drawn on.
- `explicitSemanticsLabelGuideline`: rejects a tappable node whose only label is
  a widget-type word such as "Button".
- `headingLabelQualityGuideline`: WCAG 2.4.6 for headings. A header node needs a
  label that is neither empty nor a widget-type word.
- `headingLevelGuideline`: a heading marked only by the header flag carries a
  heading level, which VoiceOver, and TalkBack outside a scrolling list, need
  to treat it as a heading.
- `pageTitledGuideline`: WCAG 2.4.2. The screen exposes a route title that
  assistive technology announces on navigation.
- `localizationScopeGuideline`: the tree resolves a content locale through a
  `Localizations` ancestor.
- `textClippingGuideline`: painted text that a line limit, an ellipsis or a
  clip cuts short, such as a dialog's content at a large text scale.

## Why it exists

`flutter_test` ships tap-target, label and text-contrast guidelines. They leave
gaps that real apps fall into:

- **Its contrast verdict depends on the font.** The stock
  `textContrastGuideline` and `MinimumTextContrastGuidelineAAA` read both colors
  off rendered pixels. Under the test's default box font every glyph pixel is
  fully covered, and the reading is right. Load your app's real fonts, which you
  should do for layout tests anyway, and antialiased strokes leave most glyph
  pixels part-covered. The "text color" the stock guideline finds is then a
  blend of the text and its background, so it fails text whose declared colors
  pass. `textContrastGuidelineAAA` takes the foreground from the declared style,
  including each styled span of a `Text.rich`. It still samples the background,
  so an image or an unplanned fill behind the text is caught. It also uses
  WCAG's large-text sizes (24px, or 18.66px bold) where the stock ones use
  18px, or 14px bold.
- **It measures only text that equals a semantics label.** The stock guideline
  walks the semantics tree and looks for text whose characters are a node's
  label. Text under a composed or merged label (a `ListTile` subtitle, a card
  that announces one sentence), text with its own `semanticsLabel`, and text
  excluded from semantics are never measured. Contrast is for the reader who
  sees the text, so `textContrastGuidelineAAA` measures every `Text` and
  `EditableText` that paints, whatever the semantics tree says about it.
- **It measures only the page at rest.** A button whose hover overlay darkens
  the fill under its label, or whose pressed label turns grey, passes every
  resting check. `TextButton.styleFrom(foregroundColor: x)` does this by
  default: it derives an `x`-tinted overlay for hover, focus and press.
- **Clipping raises no error.** Flutter reports an overflow when a child does
  not fit its parent, not when a widget clips on purpose. A Material dialog
  with plain `content` text, a `Text` with `maxLines`, or a fixed-height box
  under a clip loses the end of its copy at a large text scale or a narrow
  width with no exception, so a test that expects none still passes.
- **Non-empty is not meaningful.** `labeledTapTargetGuideline` accepts a label
  of "Button". It has nothing to say about headings, page titles or non-text
  contrast.
- **The header flag no longer makes a heading on a phone.** Flutter's Android
  and iOS accessibility bridges mark a node as a heading from its
  `headingLevel`. The `header` flag reaches only TalkBack, and only for an
  item of a scrolling list. A `Semantics(header: true)` with no level, or a
  stock `AppBar` title, is read as plain text and skipped by a reader moving
  by headings, and nothing fails.

## How to use it

This package is not on pub.dev. For the Git dependency entry, see the
[latest release notes](https://github.com/curlewlabs-com/flutter-a11y-guidelines/releases/latest).
If the notes omit the entry, substitute the release tag for `<tag>` below.

```yaml
dev_dependencies:
  flutter_a11y_guidelines:
    git:
      url: https://github.com/curlewlabs-com/flutter-a11y-guidelines.git
      ref: <tag>
```

Then check each guideline in a widget test, after the stock ones:

```dart
import 'package:flutter_a11y_guidelines/flutter_a11y_guidelines.dart';
import 'package:flutter_test/flutter_test.dart';

testWidgets('settings page meets the accessibility guidelines', (tester) async {
  await tester.pumpWidget(const MyApp(home: SettingsPage()));

  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuidelineAAA));
  await expectLater(tester, meetsGuideline(explicitSemanticsLabelGuideline));
  await expectLater(tester, meetsGuideline(headingLabelQualityGuideline));
  await expectLater(tester, meetsGuideline(headingLevelGuideline));
  await expectLater(tester, meetsGuideline(pageTitledGuideline));
  await expectLater(tester, meetsGuideline(localizationScopeGuideline));
  await expectLater(tester, meetsGuideline(textClippingGuideline));
  // Last: it moves the pointer, focus and scroll position, and a guideline
  // after it would measure whatever it left behind.
  await expectLater(tester, meetsGuideline(stateContrastGuidelineAAA));
});
```

Wrap these calls in one helper of your own and call it from every page test.
Then each page reports every violation in one run, and adding a guideline is a
one-line change.

`testWidgets` turns semantics on by default. The text contrast and clipping
guidelines do not need semantics. The others read the semantics tree, so a test that turns semantics
off must call `tester.ensureSemantics()` before checking them.

### For token tests

`contrastRatio` checks sRGB token pairs with the same calculation as the
widget guidelines.

Use the opaque sRGB color behind the text as `opaqueSurfaceColor`. If the
surface token is translucent, resolve it over its actual backdrop first. The
example blends the label over that surface and checks AAA contrast for normal
text.

```dart
final visibleLabel = composited(labelColor, opaqueSurfaceColor);
expect(
  contrastRatio(visibleLabel, opaqueSurfaceColor),
  greaterThanOrEqualTo(7.0),
);
```

### Configuring the contrast guidelines

**A logotype exemption.** WCAG 1.4.3 exempts text that is part of a logo. Name
your logotype widget, not its color: the same color used for ordinary copy
elsewhere should still fail.

```dart
bool isLogotype(Element element) =>
    element.findAncestorWidgetOfExactType<CompanyLogo>() != null;

const textContrast = DeclaredColorTextContrastGuidelineAAA(isExempt: isLogotype);

// Hand the same instance to the state guideline, so the exemption holds while
// a control is hovered, pressed or focused too.
const stateContrast = StateContrastGuidelineAAA(textContrast: textContrast);
```

**Graphics that carry meaning.** WCAG 1.4.11 asks 3:1 only of graphics needed
to understand the content, so name those types yourself:

```dart
const statusDotContrast = GraphicContrastGuideline<StatusDot>(
  colorOf: statusDotColor,
  hint: 'Status colors are defined in AppColors.',
);

Color statusDotColor(StatusDot dot) => dot.color;
```

The guideline expects a solid mark of one color. It samples a ring a few
logical pixels wide around the widget's box and takes the most frequent color
that is not the mark's own as the background.

### An intended ellipsis

A paragraph that ellipsizes by design, such as a one-line list title whose
full text is a tap away, can have its dropped text exempted from
`textClippingGuideline`. Glyphs a clip cuts in that paragraph still fail,
since no ellipsis marks them. Name the widget that owns it, so the same loss
elsewhere still fails:

```dart
const textClipping = TextClippingGuideline(isExempt: isInboxPreview);

bool isInboxPreview(Element element) =>
    element.findAncestorWidgetOfExactType<InboxPreview>() != null;
```

## What each guideline rejects

| Guideline                         | A widget it rejects                                                                                                                                                                   |
| --------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `textContrastGuidelineAAA`        | `Text('Hi', style: TextStyle(color: Color(0xFF6E6E6E), fontSize: 14))` on white (5.1:1)                                                                                               |
| `stateContrastGuidelineAAA`       | `TextButton(style: TextButton.styleFrom(foregroundColor: Color(0xFF244A6A)), ...)` on `Color(0xFFECE4D5)`: passes at rest; its hover, press and focus overlays each take it under 7:1 |
| `GraphicContrastGuideline<T>`     | A 10px `T` filled `Color(0xFFCFE0CF)` on white (1.38:1)                                                                                                                               |
| `explicitSemanticsLabelGuideline` | `Semantics(button: true, label: 'Button', child: GestureDetector(onTap: ...))`                                                                                                        |
| `headingLabelQualityGuideline`    | `Semantics(header: true, label: 'Tab', child: ...)`                                                                                                                                   |
| `headingLevelGuideline`           | `AppBar(title: Text('Settings'))`, or `Semantics(header: true, child: Text('Settings'))`                                                                                              |
| `pageTitledGuideline`             | A `Scaffold` with body text, no `AppBar` title and no `namesRoute` node                                                                                                               |
| `localizationScopeGuideline`      | A tree pumped under a bare `Directionality`, with no `WidgetsApp` or `Localizations`                                                                                                  |
| `textClippingGuideline`           | `SizedBox(width: 80, child: Text('A label the page clips', maxLines: 1, overflow: TextOverflow.ellipsis))`                                                                            |

The tests under `test/` hold each of these cases, and a passing one beside it.

## Behavior to know about

- **Load your real fonts in tests.** The text guideline gives the same verdict
  under any font. Your layout tests do not, and loading fonts is what makes the
  stock guideline disagree with this one. `test/flutter_test_config.dart` in
  this repository shows a `FontLoader` setup.
- **Every painted text is measured, with WCAG's exemptions.** The text
  guideline measures every `Text` and `EditableText` that paints. It skips
  text that did not paint (zero opacity, a hidden `Visibility`, an
  `Offstage`), text under a modal barrier, whitespace, and text inside a
  widget that declares itself disabled, such as a button with no `onPressed`
  or a `SwitchListTile` with no `onChanged`. A label beside a disabled control
  is measured unless the control encloses it, as those list tiles do.
- **Pump before checking.** The text contrast and clipping guidelines measure
  the last frame drawn, so a state change you have not pumped is not measured
  yet. If layout or paint is still pending, as after a scroll jump before the
  next pump, each fails and
  says so rather than judge a page mid-update. After a pump that stopped at an
  `EnginePhase`, call `tester.binding.scheduleFrame()` before the next pump,
  which otherwise draws nothing. To find what painted, each
  repaints the views, which schedules a frame that your next pump services.
- **Text with no color fails.** A style with a `foreground` paint (gradient or
  shader text), or a gap in the `DefaultTextStyle` chain, declares no single
  color to measure. The guideline fails it rather than drop it from coverage.
- **Pressed-state checks run in automated widget tests.** The guideline
  cancels the held press so it does not complete a tap. When it detects a
  long-press action, it limits the pump duration to sample part-way through
  the press animation. Live widget tests cover hover, focus, and tooltips.
  They skip held presses because a real-time gesture timer can expire while
  the guideline waits for rendering or pixel readback. Disabled controls are
  not driven, since WCAG exempts inactive components. The guideline steps
  every vertical scrollable from its start to its end half a viewport at a
  time, nested ones included where they appear, and settles the page for
  every state of every control. Its cost grows with the length of the page
  and the number of controls on it.
- **Tooltips are measured while they show.** The state walk waits for a
  tooltipped control's configured hover delay and samples the resulting
  frame. Translucent fills are measured over the page beneath them, so the
  same tooltip can have a different background after a scroll. Use the
  same `isExempt` predicate to exempt its text in both guidelines.
- **Scaled text is measured as painted.** Large text is judged at the
  smaller of its declared and its painted size: an app
  that scales text down below the large sizes loses the large-text bar, and a
  larger text setting, which WCAG's definition of large text excludes, cannot
  earn it.
- **Text you can scroll to is not clipped.** `textClippingGuideline` follows
  a paragraph's clipping ancestors up to the nearest scroll view and no
  further, so wrapped text and text a scroll view hides pass. It reports
  visible characters a line limit or an ellipsis dropped, from the offset of
  the first, and glyph ink outside a clip: a clip through a glyph's empty
  side bearing loses nothing. It checks only the current route, so a page
  under a dialog is checked once the dialog closes, and skips icons.
- **Clipped text is measured from a copy of its layout.** To find the ink a
  clip cuts, `textClippingGuideline` lays the paragraph's text out again on
  its own and draws that, rather than painting your widgets a second time.
  If the copy does not lay out as the paragraph did, with the same size, the
  same selection boxes over the whole text and each inline widget in the
  same place, the guideline fails it as "layout not reproduced" instead of
  guessing. Two cases always do, when a clip comes
  near the paragraph: text with a soft hyphen (U+00AD), since whether its
  hyphen is drawn is the paragraph's `hyphens` setting, which the copy cannot
  read; and a baseline-aligned inline widget that cannot lay out without
  being built, such as a `LayoutBuilder`. Remove the soft hyphen or the
  baseline alignment, or give the paragraph room so the clip cannot reach
  it.
- **Text painted with effects near a clip fails as "paint not measurable".**
  A copy drawn on its own cannot show where a mask filter, an image filter, a
  color filter or a shader puts the ink, or what a blend mode other than
  source-over draws over the content beneath. So when a clip comes near a
  paragraph whose `foreground` or `background` paint uses one, the guideline
  fails it rather than pass it unmeasured. Give that paragraph room so the
  clip cannot reach it, or move the effect to a widget around the text. "Near"
  means within the area the guideline checks, described under Limits.
- **Generic words are matched whole.** "Button", "IconButton", "Switch",
  "Toggle", "Checkbox", "Radio" and "Tab" are rejected in any case; "Switch
  accounts" is a real label.
- **What satisfies `pageTitledGuideline` depends on the target platform.** On
  Android, Fuchsia, Linux and Windows (`flutter_test` defaults to Android), an
  `AppBar` title is flagged `namesRoute`, and `AlertDialog` and `SimpleDialog`
  carry a built-in route announcement ("Alert", "Dialog") that the guideline
  accepts. On iOS and macOS Flutter flags neither, so see Limits.
- **A heading takes a level from 1 to 6.** Neither mobile reader announces
  the number, only that the node is a heading; the web renders it as the
  matching `<h1>` to `<h6>`. Unless an explicit `role` takes precedence, the
  web renders a labeled header with no level and no semantics children as an
  `<h2>`, so level 2 leaves it as it was. A
  level set on a widget inside an `AppBar` title merges into the title's node,
  which is how a stock app bar title passes `headingLevelGuideline`:
  `AppBar(title: Semantics(headingLevel: 1, child: Text('Settings')))`.
- **A flagged container is a landmark, not a heading.** On the web, a node
  flagged `header` that has semantics children of its own, such as a banner
  holding a button, is a `<header>` landmark, and a level would make it a
  heading. `headingLevelGuideline` judges only a flagged node with a label and
  no children, which the web already treats as a heading, unless an explicit
  `role` takes precedence; a level changes nothing on the web there either.
- **A web build is not judged for levels.** In a test compiled for the web
  (`flutter test --platform chrome`), `headingLevelGuideline` passes: the flag
  alone makes a heading there, and Flutter's own widgets may leave the level
  off on the web for that reason. Run it on the default test platform to
  check what phones get.
- **`localizationScopeGuideline` supports WCAG 3.1.1 but does not check it.**
  3.1.1 is about the platform telling assistive technology the content
  language, which happens in the engine, below what a widget test can see. The
  guideline checks the floor under it: a localization scope exists.

## Limits

These are where the measurement model stops. Each one lets a real violation
pass, or measures less than the guideline's name suggests, so a page that
passes is not proven compliant.

`textClippingGuideline` is for the common way text gets cut off in a widget
test: a line limit, an ellipsis, or a fixed-size container such as a dialog,
a `ClipRect` or a `Stack` that is too small for its text at a large text
scale or a narrow width. It is not proof that no text is clipped anywhere:
it checks only the paragraphs on screen in the state you pumped, at the
size and text scale you set up, and the items below describe what it
cannot see. Run it at the sizes and text scales you support.

- **One background per text element.** The background is the most frequent
  color around the element's box that none of its spans declares. The box is
  cut to what its clipping ancestors, such as a scroll view, let it paint
  into, so text half scrolled out of view is measured against the fill under
  its visible lines. Spans
  of one paragraph drawn over different fills share that one background, and
  text on a fill of exactly its own color is measured against whatever
  surrounds the fill: by color alone, the fill cannot be told from the glyphs.
  A large translucent graphic can likewise be measured against its own
  composited pixels.
- **Text is found by hit-testing its center.** That is how text under a modal
  barrier is told from the content in use. It also skips text under an
  `IgnorePointer` or `AbsorbPointer`, and text whose center is covered or
  clipped out of view. The exception is a showing tooltip with an isolated
  fade layer, as provided by Flutter's Material tooltip and `material_ui`.
  For a pointer-transparent tooltip, the guideline reads that layer to
  locate opaque coverage. Underlying text stays eligible through the
  translucent part of a fill. Flutter's view hit test still applies. Arbitrary
  `RawTooltip` builders without that layer use the ordinary hit-test path.
  Pointer-transparent covers, including translucent tooltips, can affect
  the sampled background and alter the visible foreground. The guideline
  still uses the underlying text's declared foreground color.
- **The contrast guidelines read `Text` and `EditableText` only.** A bare
  `RichText`, or text a custom render object paints, is not measured.
- **Text a `Flow` paints at zero alpha is measured.** Whether text painted is
  read from the paint calls, and a `FlowDelegate` that paints a child at an
  opacity rounding to zero still paints it, into a layer that shows nothing.
  Such text is measured as if it showed. Exempt it with `isExempt`.
- **Faded text is measured at full strength.** An `Opacity` or `FadeTransition`
  above text is not applied: from the pixels alone, the guideline cannot tell
  whether the fill behind the text is faded with it, which decides what the
  faded text is measured against. Graphics are measured at their declared
  color too, deliberately: an entrance animation must not hide a color that
  fails at rest.
- **Clipping is found only where a clip is reported.**
  `textClippingGuideline` reads the clips render objects describe, which are
  rectangles: a `ClipRRect` corner or a custom clip path is taken as its
  bounding box, and text running off the screen edge, which no render object
  clips, is not reported. A span's
  `backgroundColor`, a `foreground` or `background` paint, stroked or not,
  and its `shadows` all count as ink, so a clip through a highlight or a shadow beside
  the glyphs fails. It checks `Text` and `RichText`, not
  `EditableText`, which scrolls its own text, or text a custom render object
  paints.
- **Filtered paint can reach past the area checked.** For each paragraph
  the guideline checks the area its glyphs can draw in: the laid-out text,
  plus a line height, plus whatever strokes, shadows and decorations add. A
  blur from a mask filter, or an image filter that moves or spreads the
  ink, can draw beyond that area, and a clip that cuts only that part is not
  reported. Keep such effects well inside their container, or put the
  filter on a widget around the text and check that widget's size instead.
- **Clips above a scroll view are not checked.** `textClippingGuideline`
  stops at the nearest scroll view, since scrolling can bring what it clips
  into view. It does not tell which way a scroll view scrolls or whether it
  can scroll at all, so a clip above one is never counted: a narrow
  `ClipRect` around a vertical list that cuts the ends of its long lines, or
  a short clip around a scroll view whose content fits, passes. Put such a
  clip inside the scroll view, or check the list's rows in a test of their
  own, where the clip is not behind a scroll view.
- **Inline widgets a line limit drops are not reported.** Text inside a
  `WidgetSpan`, such as a link, is its own paragraph. When the host's
  `maxLines` leaves the widget out, nothing of it paints, and the guideline
  checks only what paints. A host paragraph with inline widgets should not
  have a line limit; if it needs one, check in your test that the last
  inline widget is laid out:
  `expect(find.text('Terms').hitTestable(), findsOneWidget)`. A dropped
  widget is still found by `find.text`, but not hit-testable.
- **A heading needs a node of its own.** A heading `Semantics` with no
  `container: true` merges into the nearest enclosing node, and inside a
  `Card` that makes the card's text and controls the heading. A merged node
  cannot be told from a long heading, so the heading guidelines judge the
  merged node's level and label and pass it. A heading inside a switch or
  checkbox row, such as a `SwitchListTile` title, passes once it has a level,
  but the row merges everything in it, a `Semantics(container: true)`
  included, into one node that VoiceOver presents as a switch and leaves out
  of heading navigation. Put the heading beside the row, with its own level.
- **A heading that is a text field is not judged.** `headingLevelGuideline`
  skips text-field nodes, as the label guidelines do. A header-flagged
  `Semantics` around a `SelectableText` puts the heading on the field's node,
  whose text is its value rather than its label, so it is never failed for a
  missing level, and phones read it as plain text if it has none. Give such a
  heading a `headingLevel` and assert the level in the widget's own test.
- **Android before API 28 has no heading property.** TalkBack there gets a
  heading from Flutter only for a header-flagged item of a scrolling list, and
  no level changes what it announces.
- **One view.** The guidelines are written for a test with a single
  `FlutterView`; pointers are sent to the default view.
- **Apple platforms.** Under `debugDefaultTargetPlatformOverride` set to iOS
  or macOS, `pageTitledGuideline` fails a standard `AppBar`-titled screen and an
  untitled dialog, because it reads the route name Flutter exposes, and Flutter
  flags neither `namesRoute` there. `stateContrastGuidelineAAA` drives focus
  through the semantics focus action, as assistive technology does, and
  Flutter does not offer that action on iOS, so no focus state is driven there.

## Requirements

Flutter 3.47 or later (Dart 3.13). CI runs the tests on the Flutter release
pinned in `.github/workflows/ci.yml`, on Linux and macOS.

## License

Licensed under either of

- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE))
- MIT license ([LICENSE-MIT](LICENSE-MIT))

at your option. Releases published under the MIT license alone may also be used
under either license.

### Contribution

By submitting a contribution for inclusion in this project, you agree that it
is dual licensed as above, without any additional terms or conditions.

The test font under `test/fonts/` is Plus Jakarta Sans, under the SIL Open Font
License beside it; it is used by the tests only and is not part of the
library.
