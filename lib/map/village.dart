import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'mvt.dart';
import 'storybook_painter.dart';

/// Decodes a zoom-14 tile and gets it ready to draw. Takes a while, so run it
/// off the UI thread.
Map<String, VtLayer> prepareTile((Uint8List bytes, int tileY) input) {
  final layers = decodeVectorTile(input.$1);
  // One feature often holds every building of the same height. Split up, each
  // small tile can skip the ones it doesn't show.
  if (layers['building'] case final b?) {
    layers['building'] = VtLayer(b.name, b.extent, [
      for (final f in b.features)
        if (f.geometry == VtGeometry.polygon)
          for (final polygon in splitPolygons(f.parts)) VtFeature(f.geometry, f.tags, polygon),
    ]);
  }
  addVillage(layers, tileY: input.$2);
  return layers;
}

/// Name of the layer [addVillage] adds.
const villageLayer = 'village';

/// OpenStreetMap often has a street's house numbers but not its buildings.
/// This puts a small house at each number that has none, facing the street,
/// so those streets don't look empty.
///
/// Works on a whole zoom-14 tile at once, so every tile drawn from it agrees.
void addVillage(Map<String, VtLayer> layers, {required int tileY}) {
  final numbers = layers['housenumber'];
  if (numbers == null) return;
  final extent = numbers.extent.toDouble();
  final n = math.pi * (1 - 2 * (tileY + 0.5) / (1 << sourceZoom));
  final lat = math.atan((math.exp(n) - math.exp(-n)) / 2);
  final perMeter = extent * (1 << sourceZoom) / (40075016.7 * math.cos(lat));
  double m(double meters) => meters * perMeter;

  final grid = _Grid(m(40));
  final roads = layers['transportation'];
  if (roads != null) {
    final k = extent / roads.extent;
    for (final f in roads.features) {
      final width = roadWidth(f.tags['class']);
      if (f.geometry != VtGeometry.line || width == null) continue;
      for (final part in f.parts) {
        for (var i = 1; i < part.length; i++) {
          grid.addRoad(part[i - 1] * k, part[i] * k, m(width) / 2);
        }
      }
    }
  }
  for (final name in const ['building', 'water']) {
    final layer = layers[name];
    if (layer == null) continue;
    final k = extent / layer.extent;
    for (final f in layer.features) {
      for (final polygon in splitPolygons(f.parts)) {
        grid.addArea([for (final p in polygon.first) p * k]);
      }
    }
  }

  final houses = <VtFeature>[];
  for (final f in numbers.features) {
    for (final part in f.parts) {
      for (final at in part) {
        final rng = math.Random((at.dx.toInt() * 73856093 ^ at.dy.toInt() * 19349663) & 0x3fffffff);
        final halfWidth = m(4 + rng.nextDouble() * 2);
        final halfDepth = m(4 + rng.nextDouble() * 1.5);
        final reach = math.max(halfWidth, halfDepth);
        var center = at;
        var along = const Offset(1, 0);
        final street = grid.nearestRoad(at);
        if (street != null) {
          along = street.along;
          final away = at - street.point;
          final gap = street.halfWidth + halfDepth + m(1.5);
          if (away.distance < gap) {
            final normal = away.distance > 0.5 ? away / away.distance : Offset(-along.dy, along.dx);
            center = street.point + normal * gap;
          }
        }
        // Whole houses only: a neighbor tile can't draw the other half.
        final margin = reach + m(12);
        if (center.dx < margin || center.dy < margin || center.dx > extent - margin || center.dy > extent - margin) {
          continue;
        }
        if (!grid.isFree(center, reach)) continue;
        grid.addHouse(center, reach);
        final x = along * halfWidth;
        final y = Offset(-along.dy, along.dx) * halfDepth;
        houses.add(VtFeature(
          VtGeometry.polygon,
          {'render_height': 4 + rng.nextInt(9)},
          [
            [center - x - y, center + x - y, center + x + y, center - x + y],
          ],
        ));
      }
    }
  }
  layers[villageLayer] = VtLayer(villageLayer, numbers.extent, houses);
}

/// Buckets everything by position, so each house only checks its neighbors.
class _Grid {
  _Grid(this.cell);
  final double cell;
  final Map<(int, int), List<(Offset, Offset, double)>> _roads = {};
  final Map<(int, int), List<(List<Offset>, Rect)>> _areas = {};
  final Map<(int, int), List<(Offset, double)>> _houses = {};

  Iterable<(int, int)> _cells(Rect r) sync* {
    for (var x = (r.left / cell).floor(); x <= (r.right / cell).floor(); x++) {
      for (var y = (r.top / cell).floor(); y <= (r.bottom / cell).floor(); y++) {
        yield (x, y);
      }
    }
  }

  void addRoad(Offset a, Offset b, double halfWidth) {
    // Cut into short pieces, so long diagonals don't fill a huge rectangle.
    final pieces = math.max(1, ((b - a).distance / cell).ceil());
    for (var i = 0; i < pieces; i++) {
      final p = Offset.lerp(a, b, i / pieces)!, q = Offset.lerp(a, b, (i + 1) / pieces)!;
      for (final c in _cells(Rect.fromPoints(p, q))) {
        (_roads[c] ??= []).add((p, q, halfWidth));
      }
    }
  }

  void addArea(List<Offset> ring) {
    final bounds = VtFeature(VtGeometry.polygon, const {}, [ring]).bounds;
    for (final c in _cells(bounds)) {
      (_areas[c] ??= []).add((ring, bounds));
    }
  }

  void addHouse(Offset center, double reach) {
    for (final c in _cells(Rect.fromCircle(center: center, radius: reach))) {
      (_houses[c] ??= []).add((center, reach));
    }
  }

  ({Offset point, Offset along, double halfWidth})? nearestRoad(Offset p) {
    ({Offset point, Offset along, double halfWidth})? best;
    var bestDistance = double.infinity;
    for (final c in _cells(Rect.fromCircle(center: p, radius: cell))) {
      for (final (a, b, halfWidth) in _roads[c] ?? const <(Offset, Offset, double)>[]) {
        if (a == b) continue;
        final q = closestOnSegment(p, a, b);
        final d = (p - q).distance;
        if (d >= bestDistance) continue;
        bestDistance = d;
        best = (point: q, along: (b - a) / (b - a).distance, halfWidth: halfWidth);
      }
    }
    return best;
  }

  bool isFree(Offset center, double reach) {
    final around = Rect.fromCircle(center: center, radius: reach);
    for (final c in _cells(around)) {
      for (final (at, other) in _houses[c] ?? const <(Offset, double)>[]) {
        if ((at - center).distance < (reach + other) * 0.92) return false;
      }
      for (final (a, b, halfWidth) in _roads[c] ?? const <(Offset, Offset, double)>[]) {
        if ((center - closestOnSegment(center, a, b)).distance < halfWidth + reach * 0.8) return false;
      }
      for (final (ring, bounds) in _areas[c] ?? const <(List<Offset>, Rect)>[]) {
        if (!bounds.overlaps(around)) continue;
        final corners = [center, around.topLeft, around.topRight, around.bottomLeft, around.bottomRight];
        if (corners.any((p) => _inside(ring, p))) return false;
      }
    }
    return true;
  }
}

bool _inside(List<Offset> ring, Offset p) {
  var inside = false;
  for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    final a = ring[i], b = ring[j];
    if ((a.dy > p.dy) != (b.dy > p.dy) && p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) {
      inside = !inside;
    }
  }
  return inside;
}
