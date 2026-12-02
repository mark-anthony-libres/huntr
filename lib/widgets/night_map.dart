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

/// [map] in greys, a little lighter than it is, with its water darker
/// than the land: water is the one tinted colour on a dark map (bluer than
/// it is red), so how much bluer is taken off its brightness. A dark map's
/// land (14) comes out about 32, its water (44, 53, 60) about 12; names and
/// roads (greys) stay about as they are. Edges blend smoothly (one sum per
/// pixel).
Widget darkWaterMap(Widget map) {
  // per channel: 0.9 x brightness + 19, minus 3.36 x (blue - red)
  const row = [
    0.9 * 0.2126 + 3.36,
    0.9 * 0.7152,
    0.9 * 0.0722 - 3.36,
    0.0,
    19.4,
  ];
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
