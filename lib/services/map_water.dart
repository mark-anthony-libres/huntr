import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:http/http.dart' as http;

import '../widgets/explore/explore_map.dart' show MapTiles;

/// Whether a spot is on water (sea, a bay, a lake, a river) as the map
/// draws it: the colour under it on the map's image. Water is tinted blue;
/// land, roads and names are grey. False when it can't be told (no image).
Future<bool> isWaterOnMap(MapTiles tiles, double latitude, double longitude,
    {http.Client? client}) async {
  for (final source in tiles.inOrder) {
    if (source.url.isEmpty) continue;
    final zoom = math.min(_zoom, source.maxNativeZoom);
    final n = 1 << zoom;
    final x = (longitude + 180) / 360 * n;
    final rad = latitude * math.pi / 180;
    final y =
        (1 - math.log(math.tan(rad) + 1 / math.cos(rad)) / math.pi) / 2 * n;
    final url = source.url
        .replaceAll('{z}', '$zoom')
        .replaceAll('{x}', '${x.floor()}')
        .replaceAll('{y}', '${y.floor()}')
        .replaceAll('{r}', '')
        .replaceAll('{s}', 'a');
    final image = await _tile(url, client);
    // this source gave nothing: the next one (as the map does)
    if (image == null) continue;
    final (pixels, size) = image;
    final px = ((x - x.floor()) * size).floor();
    final py = ((y - y.floor()) * size).floor();
    // a few pixels around the spot (a thin line or a letter over water
    // doesn't make it land)
    var water = 0, all = 0;
    for (var dy = -2; dy <= 2; dy++) {
      for (var dx = -2; dx <= 2; dx++) {
        final cx = px + dx, cy = py + dy;
        if (cx < 0 || cy < 0 || cx >= size || cy >= size) continue;
        final i = (cy * size + cx) * 4;
        all++;
        if (isWaterColour(pixels[i], pixels[i + 1], pixels[i + 2])) water++;
      }
    }
    return all > 0 && water * 2 > all;
  }
  return false;
}

/// The map's water: the flat colour seas, lakes and rivers are filled with
/// (CARTO's dark map's, or its light map's). Names are bluish too, but
/// not this colour, and only a few pixels.
bool isWaterColour(int r, int g, int b) => _water.any((w) =>
    (r - w.$1).abs() <= 4 && (g - w.$2).abs() <= 4 && (b - w.$3).abs() <= 4);

const _water = [(212, 218, 220), (44, 53, 60)];

/// Close enough to tell a shore from the water within a street or two.
const _zoom = 14;

/// Recent images (their pixels and width), so moving the pin nearby doesn't
/// fetch again.
final _recent = <String, (Uint8List, int)>{};

Future<(Uint8List, int)?> _tile(String url, http.Client? client) async {
  final known = _recent[url];
  if (known != null) return known;
  final http.Response response;
  try {
    response = await (client?.get(Uri.parse(url)) ?? http.get(Uri.parse(url)));
  } catch (_) {
    return null;
  }
  if (response.statusCode != 200) return null;
  try {
    final codec = await ui.instantiateImageCodec(response.bodyBytes);
    final frame = await codec.getNextFrame();
    final data =
        await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final width = frame.image.width;
    frame.image.dispose();
    if (data == null) return null;
    final tile = (data.buffer.asUint8List(), width);
    if (_recent.length >= 24) _recent.remove(_recent.keys.first);
    return _recent[url] = tile;
  } catch (_) {
    return null;
  }
}
