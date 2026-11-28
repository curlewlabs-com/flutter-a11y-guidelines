import 'dart:ui' show Color;

import 'package:flutter_a11y_guidelines/flutter_a11y_guidelines.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('black and white have the maximum contrast ratio', () {
    const black = Color(0xFF000000);
    const white = Color(0xFFFFFFFF);
    expect(contrastRatio(black, white), 21.0);
  });

  test('contrast uses luminance for intermediate colors', () {
    const darkerGray = Color(0xFF777777);
    const lighterGray = Color(0xFFCCCCCC);
    // Mid-tones distinguish luminance from a ratio of encoded channels.
    expect(
      contrastRatio(lighterGray, darkerGray),
      closeTo(2.78847362913, 1e-10),
    );
  });

  test('a translucent foreground blends over its background', () {
    const red = Color.from(alpha: 0.5, red: 1, green: 0, blue: 0);
    const blue = Color(0xFF0000FF);
    const purple = Color.from(alpha: 1, red: 0.5, green: 0, blue: 0.5);
    // Swapping foreground and background would fully cover the red.
    expect(composited(red, blue), purple);
  });
}
