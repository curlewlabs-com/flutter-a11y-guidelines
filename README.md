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
- `pageTitledGuideline`: WCAG 2.4.2. The screen exposes a route title that
  assistive technology announces on navigation.
- `localizationScopeGuideline`: the tree resolves a content locale through a
  `Localizations` ancestor.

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
- **Non-empty is not meaningful.** `labeledTapTargetGuideline` accepts a label
  of "Button". It has nothing to say about headings, page titles or non-text
  contrast.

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
  await expectLater(tester, meetsGuideline(pageTitledGuideline));
  await expectLater(tester, meetsGuideline(localizationScopeGuideline));
  // Last: it moves the pointer, focus and scroll position, and a guideline
  // after it would measure whatever it left behind.
  await expectLater(tester, meetsGuideline(stateContrastGuidelineAAA));
});
```

Wrap these calls in one helper of your own and call it from every page test.
Then each page reports every violation in one run, and adding a guideline is a
one-line change.

`testWidgets` turns semantics on by default. The text guideline does not need
semantics. The others read the semantics tree, so a test that turns semantics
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
logical pixels wide around the widget's box, cut to the part any clipping
ancestor lets it paint into, and takes the most frequent color that is not the
mark's own as the background.

## What each guideline rejects

| Guideline                         | A widget it rejects                                                                                                                                                                   |
| --------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `textContrastGuidelineAAA`        | `Text('Hi', style: TextStyle(color: Color(0xFF6E6E6E), fontSize: 14))` on white (5.1:1)                                                                                               |
| `stateContrastGuidelineAAA`       | `TextButton(style: TextButton.styleFrom(foregroundColor: Color(0xFF244A6A)), ...)` on `Color(0xFFECE4D5)`: passes at rest; its hover, press and focus overlays each take it under 7:1 |
| `GraphicContrastGuideline<T>`     | A 10px `T` filled `Color(0xFFCFE0CF)` on white (1.38:1)                                                                                                                               |
| `explicitSemanticsLabelGuideline` | `Semantics(button: true, label: 'Button', child: GestureDetector(onTap: ...))`                                                                                                        |
| `headingLabelQualityGuideline`    | `Semantics(header: true, label: 'Tab', child: ...)`                                                                                                                                   |
| `pageTitledGuideline`             | A `Scaffold` with body text, no `AppBar` title and no `namesRoute` node                                                                                                               |
| `localizationScopeGuideline`      | A tree pumped under a bare `Directionality`, with no `WidgetsApp` or `Localizations`                                                                                                  |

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
- **Pump before checking.** The text guideline measures the last frame drawn,
  so a state change you have not pumped is not measured yet. If layout or paint
  is still pending, as after a scroll jump before the next pump, it fails and
  says so rather than judge a page mid-update. After a pump that stopped at an
  `EnginePhase`, call `tester.binding.scheduleFrame()` before the next pump,
  which otherwise draws nothing. To find what painted, it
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
- **Generic words are matched whole.** "Button", "IconButton", "Switch",
  "Toggle", "Checkbox", "Radio" and "Tab" are rejected in any case; "Switch
  accounts" is a real label.
- **What satisfies `pageTitledGuideline` depends on the target platform.** On
  Android, Fuchsia, Linux and Windows (`flutter_test` defaults to Android), an
  `AppBar` title is flagged `namesRoute`, and `AlertDialog` and `SimpleDialog`
  carry a built-in route announcement ("Alert", "Dialog") that the guideline
  accepts. On iOS and macOS Flutter flags neither, so see Limits.
- **`localizationScopeGuideline` supports WCAG 3.1.1 but does not check it.**
  3.1.1 is about the platform telling assistive technology the content
  language, which happens in the engine, below what a widget test can see. The
  guideline checks the floor under it: a localization scope exists.

## Limits

These are where the measurement model stops. Each one lets a real violation
pass, or measures less than the guideline's name suggests, so a page that
passes is not proven compliant:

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
- **`Text` and `EditableText` only.** A bare `RichText`, or text a custom
  render object paints, is not measured.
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
