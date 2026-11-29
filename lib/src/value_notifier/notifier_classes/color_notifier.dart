import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';

/// A listenable color that can re-emit its current value.
class ColorNotifier extends ValueNotifier<Color> {
  /// Creates a notifier that stores a [Color] value.
  ColorNotifier(super.initial);

  @override
  void notifyListeners() {
    try {
      super.notifyListeners();
    } catch (_) {}
  }

  /// Re-emits the current color without replacing it.
  void refresh() => notifyListeners();

  /// Sets [newValue] and notifies listeners even when it equals [value].
  void update(Color newValue) {
    final shouldForceNotify = value == newValue;
    value = newValue;
    if (shouldForceNotify) {
      notifyListeners();
    }
  }
}

/// Color channels and pure color transforms for a [ValueListenable].
extension FHUColorValueNotifierExtension on ValueListenable<Color> {
  /// The alpha channel, from 0.0 (transparent) to 1.0 (opaque).
  double get alpha => value.a;

  /// **Deprecated:** Use [alpha] instead.
  ///
  /// The alpha channel of this color as a double.
  ///
  /// A value of 0.0 means this color is fully transparent. A value of 1.0 means
  /// this color is fully opaque.
  @Deprecated('Use alpha instead. This will be removed in future versions.')
  double get opacity => value.a;

  /// The red component in the color’s color space. See [Color.r].
  double get red => value.r;

  /// The green component in the color’s color space. See [Color.g].
  double get green => value.g;

  /// The blue component in the color’s color space. See [Color.b].
  double get blue => value.b;

  /// Returns a new color that matches this color with the alpha channel
  /// replaced with `a` (which ranges from 0 to 255).
  ///
  /// Out of range values will have unexpected effects.
  Color withAlpha(int a) => value.withAlpha(a);

  /// Returns a new color that matches this color with the alpha channel
  /// replaced with the given `opacity` (which ranges from 0.0 to 1.0).
  ///
  /// Out of range values will have unexpected effects.
  Color withOpacity(double opacity) => value.withValues(alpha: opacity);

  /// Returns a new color that matches this color with the red channel replaced
  /// with `r` (which ranges from 0 to 255).
  ///
  /// Out of range values will have unexpected effects.
  Color withRed(int r) => value.withRed(r);

  /// Returns a new color that matches this color with the green channel
  /// replaced with `g` (which ranges from 0 to 255).
  ///
  /// Out of range values will have unexpected effects.
  Color withGreen(int g) => value.withGreen(g);

  /// Returns a new color that matches this color with the blue channel replaced
  /// with `b` (which ranges from 0 to 255).
  ///
  /// Out of range values will have unexpected effects.
  Color withBlue(int b) => value.withBlue(b);

  /// Returns a brightness value between 0 for darkest and 1 for lightest.
  ///
  /// Represents the relative luminance of the color. This value is computationally
  /// expensive to calculate.
  ///
  /// See <https://en.wikipedia.org/wiki/Relative_luminance>.
  double computeLuminance() => value.computeLuminance();
}
