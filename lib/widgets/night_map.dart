import 'package:flutter/material.dart';

import '../theme.dart';

/// A light map made dark: its brightness turned around (light ground goes
/// near black, dark names go bright) and coloured from the app's night
/// towards its accent, so it wears the chosen theme. One filter over all of
/// a map's images (wrap the tile layer, not each image).
Widget nightMap(Widget map) {
  final accent = HuntrColors.orange;
  final ground = HuntrColors.night;
  // per channel: the ground, plus (how dark it was) x (a little grey and
  // half the accent)
  List<double> row(double accentChannel, double groundChannel) {
    final reach = 0.35 * 255 + 0.45 * accentChannel * 255;
    return [
      -reach * 0.2126 / 255,
      -reach * 0.7152 / 255,
      -reach * 0.0722 / 255,
      0,
      groundChannel * 255 + reach,
    ];
  }

  return ColorFiltered(
    colorFilter: ColorFilter.matrix([
      ...row(accent.r, ground.r),
      ...row(accent.g, ground.g),
      ...row(accent.b, ground.b),
      0,
      0,
      0,
      1,
      0,
    ]),
    child: map,
  );
}

/// [map] in greys only: its colours (e.g. a dark map's blue rivers) become
/// the grey of their brightness, so they fade into the ground.
Widget greyMap(Widget map) => ColorFiltered(
      colorFilter: const ColorFilter.matrix([
        0.2126, 0.7152, 0.0722, 0, 0, //
        0.2126, 0.7152, 0.0722, 0, 0, //
        0.2126, 0.7152, 0.0722, 0, 0, //
        0, 0, 0, 1, 0,
      ]),
      child: map,
    );

/// [map] in greys with its water darker than the land: water is the one
/// tinted colour on a dark map (bluer than it is red), so how much bluer is
/// taken off its brightness. A dark map's land (14) stays as it is, its
/// water (44, 53, 60) comes out near black (about 10); names and roads
/// (greys) stay as they are. Edges blend smoothly (one sum per pixel).
Widget darkWaterMap(Widget map) {
  // per channel: brightness, minus 2.6 x (blue - red)
  const row = [0.2126 + 2.6, 0.7152, 0.0722 - 2.6, 0.0, 0.0];
  return ColorFiltered(
    colorFilter: const ColorFilter.matrix([
      ...row,
      ...row,
      ...row,
      0, 0, 0, 1, 0, //
    ]),
    child: map,
  );
}
