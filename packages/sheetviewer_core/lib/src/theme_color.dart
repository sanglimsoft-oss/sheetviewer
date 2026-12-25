import 'dart:math';

/// The default Office theme, in the order colors are indexed by styles:
/// lt1, dk1, lt2, dk2, accent1-6, hyperlink, followed hyperlink.
const List<int> defaultThemeColors = [
  0xffffffff, 0xff000000, 0xffe7e6e6, 0xff44546a, 0xff4472c4, 0xffed7d31, //
  0xffa5a5a5, 0xffffc000, 0xff5b9bd5, 0xff70ad47, 0xff0563c1, 0xff954f72,
];

/// Lightens (positive [tint]) or darkens (negative) an ARGB color by changing
/// its HSL lightness, as OOXML specifies.
int applyTint(int argb, double tint) {
  if (tint == 0) return argb;
  final r = (argb >> 16 & 0xff) / 255;
  final g = (argb >> 8 & 0xff) / 255;
  final b = (argb & 0xff) / 255;
  final high = max(r, max(g, b));
  final low = min(r, min(g, b));
  final delta = high - low;
  var lightness = (high + low) / 2;
  var hue = 0.0;
  var saturation = 0.0;
  if (delta != 0) {
    saturation = delta / (1 - (2 * lightness - 1).abs());
    if (high == r) {
      hue = (g - b) / delta % 6;
    } else if (high == g) {
      hue = (b - r) / delta + 2;
    } else {
      hue = (r - g) / delta + 4;
    }
  }
  final t = tint.clamp(-1.0, 1.0);
  lightness = t < 0 ? lightness * (1 + t) : lightness * (1 - t) + t;
  final chroma = (1 - (2 * lightness - 1).abs()) * saturation;
  final x = chroma * (1 - (hue % 2 - 1).abs());
  final (r1, g1, b1) = switch (hue.floor()) {
    0 => (chroma, x, 0.0),
    1 => (x, chroma, 0.0),
    2 => (0.0, chroma, x),
    3 => (0.0, x, chroma),
    4 => (x, 0.0, chroma),
    _ => (chroma, 0.0, x),
  };
  final m = lightness - chroma / 2;
  int channel(double v) => ((v + m) * 255).round().clamp(0, 255);
  return argb & 0xff000000 | channel(r1) << 16 | channel(g1) << 8 | channel(b1);
}
