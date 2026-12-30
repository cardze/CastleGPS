import 'dart:math' as math;
import 'dart:ui';

import 'mvt.dart';
import 'village.dart';

/// Colors of the map: ink and washes on vellum, shared with the rest of the game's look.
abstract final class MapColors {
  static const grass = Color(0xFFDCCCA0);
  static const grassLight = Color(0xFFE6D9B4);
  static const tuft = Color(0xFF9C8F5E);
  static const park = Color(0xFFB5B174);
  static const forest = Color(0xFF8F955A);
  static const water = Color(0xFF7FA3AE);
  static const shore = Color(0xFFF0E4C2);
  static const wave = Color(0xFF48646F);
  static const road = Color(0xFFF3E9CB);
  static const roadEdge = Color(0xFF8E7650);
  static const highway = Color(0xFFE0BE76);
  static const highwayEdge = Color(0xFF7A5526);
  static const outline = Color(0xFF2A1D16);
  static const roofs = [
    Color(0xFF55657D),
    Color(0xFF55657D),
    Color(0xFF465469),
    Color(0xFF6C7480),
    Color(0xFF9A4438),
    Color(0xFF86603F),
  ];
}

/// Width in meters and rank of each road class. Higher ranks draw on top.
const _roads = <String, (double, int)>{
  'path': (2.5, 0),
  'track': (3, 0),
  'service': (4.5, 1),
  'minor': (8, 2),
  'tertiary': (11, 3),
  'secondary': (15, 4),
  'primary': (18, 5),
  'trunk': (20, 6),
  'motorway': (22, 7),
};

/// Width in meters of a road class, or null for things that aren't roads.
double? roadWidth(Object? roadClass) => _roads[roadClass]?.$1;

/// Zoom of the vector tiles everything is drawn from.
const int sourceZoom = 14;

/// Draws one [size]-pixel map tile from its zoom-14 parent [layers].
///
/// Everything random is seeded by position in the parent, so neighboring tiles
/// draw the same tree or roof where they meet.
void paintStorybookTile(
  Canvas canvas, {
  required Map<String, VtLayer> layers,
  required int z,
  required int x,
  required int y,
  required double size,
}) {
  _TilePainter(canvas, layers, z, x, y, size).paint();
}

/// Plain meadow, shown while map data is missing.
void paintEmptyTile(Canvas canvas, double size) =>
    canvas.drawRect(Offset.zero & Size.square(size), Paint()..color = MapColors.grass);

class _TilePainter {
  _TilePainter(this.canvas, this.layers, this.z, this.x, this.y, this.size) {
    final factor = 1 << (z - sourceZoom);
    scale = size * factor / 4096;
    origin = Offset((x % factor) * size, (y % factor) * size);
    // Meters per pixel from the tile's latitude.
    final n = math.pi * (1 - 2 * (y + 0.5) / (1 << z));
    final lat = math.atan((math.exp(n) - math.exp(-n)) / 2);
    pxPerMeter = size * (1 << z) / (40075016.7 * math.cos(lat));
    // Things just outside still reach in: roofs, shadows, tree crowns.
    view = (Offset.zero & Size.square(size)).inflate(26 * pxPerMeter);
  }

  final Canvas canvas;
  final Map<String, VtLayer> layers;
  final int z, x, y;
  final double size;
  late final double scale;
  late final Offset origin;
  late final double pxPerMeter;
  late final Rect view;

  double m(double meters) => meters * pxPerMeter;

  Offset _pt(Offset p, double k) => p * (scale * k) - origin;

  Iterable<VtFeature> _visible(String layer) sync* {
    final l = layers[layer];
    if (l == null) return;
    final k = 4096 / l.extent;
    for (final f in l.features) {
      final b = Rect.fromPoints(_pt(f.bounds.topLeft, k), _pt(f.bounds.bottomRight, k));
      // Not Rect.overlaps: straight north-south roads have zero width.
      if (b.left <= view.right && b.right >= view.left && b.top <= view.bottom && b.bottom >= view.top) {
        yield f;
      }
    }
  }

  List<List<Offset>> _parts(String layer, VtFeature f) {
    final k = 4096 / layers[layer]!.extent;
    return [
      for (final part in f.parts) [for (final p in part) _pt(p, k)],
    ];
  }

  Path _path(List<List<Offset>> parts, {required bool close}) {
    final path = Path()..fillType = PathFillType.evenOdd;
    for (final p in parts) {
      if (p.length > 1) path.addPolygon(p, close);
    }
    return path;
  }

  void paint() {
    canvas.save();
    canvas.clipRect(Offset.zero & Size.square(size));
    paintEmptyTile(canvas, size);
    _meadow();

    final parks = <Path>[];
    final woods = <Path>[];
    for (final f in _visible('landcover')) {
      if (f.geometry != VtGeometry.polygon) continue;
      final path = _path(_parts('landcover', f), close: true);
      switch (f.tags['class']) {
        case 'wood':
          woods.add(path);
        case 'grass':
          parks.add(path);
        case 'sand':
          canvas.drawPath(path, Paint()..color = MapColors.shore);
      }
    }
    for (final f in _visible('park')) {
      if (f.geometry == VtGeometry.polygon) parks.add(_path(_parts('park', f), close: true));
    }
    for (final p in parks) {
      canvas.drawPath(p, Paint()..color = MapColors.park);
    }
    for (final p in woods) {
      canvas.drawPath(p, Paint()..color = MapColors.forest);
    }

    final water = [
      for (final f in _visible('water'))
        if (f.geometry == VtGeometry.polygon) _path(_parts('water', f), close: true),
    ];
    _water(water);
    final roads = _roadLines();
    _drawRoads(roads);

    final houses = _houses();
    final trees = _trees(parks, woods, water, roads, houses);
    // Farther (higher up) things first, so nearer ones overlap them.
    final standing = <(double, VoidCallback)>[
      for (final h in houses) (h.bounds.bottom, () => _drawHouse(h)),
      for (final t in trees) (t.at.dy, () => _drawTree(t)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    for (final (_, draw) in standing) {
      draw();
    }
    canvas.restore();
  }

  /// Calls [visit] for jittered points of a grid fixed to the parent tile.
  void _scatter(double meters, int salt, void Function(Offset at, math.Random rng) visit) {
    final cell = m(meters);
    final area = view.shift(origin);
    for (var gy = (area.top / cell).floor(); gy * cell < area.bottom; gy++) {
      for (var gx = (area.left / cell).floor(); gx * cell < area.right; gx++) {
        final rng = math.Random((gx * 73856093 ^ gy * 19349663 ^ salt * 83492791) & 0x3fffffff);
        visit(Offset((gx + rng.nextDouble()) * cell, (gy + rng.nextDouble()) * cell) - origin, rng);
      }
    }
  }

  void _meadow() {
    final light = Paint()..color = MapColors.grassLight;
    _scatter(38, 1, (p, rng) {
      canvas.drawOval(
          Rect.fromCenter(center: p, width: m(16 + rng.nextDouble() * 22), height: m(8 + rng.nextDouble() * 10)),
          light);
    });
    final tuft = Paint()
      ..color = MapColors.tuft
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = m(0.7);
    const petals = [Color(0xFFF7F0DA), Color(0xFFB8862F), Color(0xFF9A4438)];
    _scatter(17, 2, (p, rng) {
      if (rng.nextDouble() < 0.7) {
        for (final dx in const [-1.4, 0.0, 1.4]) {
          canvas.drawLine(p, p + Offset(m(dx), -m(dx == 0 ? 2.8 : 2)), tuft);
        }
      } else {
        canvas.drawCircle(p, m(0.9), Paint()..color = petals[rng.nextInt(petals.length)]);
      }
    });
  }

  void _water(List<Path> water) {
    for (final w in water) {
      canvas.drawPath(
          w,
          Paint()
            ..color = MapColors.shore
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = m(5));
    }
    for (final w in water) {
      canvas.drawPath(w, Paint()..color = MapColors.water);
    }
    final wave = Paint()
      ..color = MapColors.wave
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = m(0.9);
    if (water.isEmpty) return;
    _scatter(15, 3, (p, _) {
      final r = m(2.2);
      if (!water.any((w) => w.contains(p - Offset(r * 2, 0)) && w.contains(p + Offset(r * 2, 0)))) return;
      canvas.drawPath(
          Path()
            ..moveTo(p.dx - r * 2, p.dy)
            ..quadraticBezierTo(p.dx - r, p.dy - r, p.dx, p.dy)
            ..quadraticBezierTo(p.dx + r, p.dy - r, p.dx + r * 2, p.dy),
          wave);
    });
  }

  List<_Road> _roadLines() {
    final out = <_Road>[];
    for (final f in _visible('transportation')) {
      if (f.geometry != VtGeometry.line || f.tags['brunnel'] == 'tunnel') continue;
      final cls = f.tags['class'];
      final parts = _parts('transportation', f);
      if (cls == 'rail') {
        out.add(_Road(parts, _path(parts, close: false), m(5), -1));
      } else if (_roads[cls] case (final width, final rank)) {
        // Streets stay walkable-looking when zoomed out.
        out.add(_Road(parts, _path(parts, close: false), math.max(m(width), size / 256 * 2), rank));
      }
    }
    return out..sort((a, b) => a.rank.compareTo(b.rank));
  }

  void _drawRoads(List<_Road> roads) {
    Paint stroke(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width;
    for (final r in roads) {
      if (r.rank == 0) {
        canvas.drawPath(r.path, stroke(MapColors.road.withValues(alpha: 0.75), r.width));
      } else if (r.rank == -1) {
        canvas.drawPath(r.path, stroke(const Color(0xFFB79A78), r.width));
        canvas.drawPath(r.path, stroke(const Color(0xFF7D5F47), r.width * 0.3));
      } else {
        canvas.drawPath(r.path, stroke(r.isHighway ? MapColors.highwayEdge : MapColors.roadEdge, r.width + m(2.2)));
      }
    }
    // Fills go after all the edges, so crossings join up.
    for (final r in roads) {
      if (r.rank > 0) canvas.drawPath(r.path, stroke(r.isHighway ? MapColors.highway : MapColors.road, r.width));
    }
  }

  List<_House> _houses() {
    final out = <_House>[];
    for (final layer in const ['building', villageLayer]) {
      for (final f in _visible(layer)) {
        if (f.geometry != VtGeometry.polygon) continue;
        final height = (f.tags['render_height'] as num?)?.toDouble() ?? 5;
        final parts = _parts(layer, f);
        final ring = _simplify(parts.first);
        if (ring.length < 3) continue;
        // Seeded by the source position, which is the same in every tile.
        final corner = f.parts.first.first;
        final seed = corner.dx.toInt() * 31 + corner.dy.toInt() * 17;
        out.add(_House(
          ring: ring,
          parts: parts,
          // Towers are squashed: they only need to read as taller.
          lift: m(3 + math.min(9, math.sqrt(math.max(0, height)) * 1.3)),
          roof: MapColors.roofs[math.Random(seed & 0x3fffffff).nextInt(MapColors.roofs.length)],
        ));
      }
    }
    return out;
  }

  /// Drops points that barely change the outline, for calmer roofs.
  List<Offset> _simplify(List<Offset> ring) {
    final out = <Offset>[];
    for (var i = 0; i < ring.length; i++) {
      final a = out.isEmpty ? ring.last : out.last;
      final b = ring[i];
      final c = ring[(i + 1) % ring.length];
      final ab = b - a, ac = c - a;
      if (ac.distance == 0) continue;
      if ((ab.dx * ac.dy - ab.dy * ac.dx).abs() / ac.distance > m(0.8)) out.add(b);
    }
    return out;
  }

  void _drawHouse(_House h) {
    final ring = h.ring;
    final up = Offset(0, -h.lift);
    final top = [for (final p in ring) p + up];
    canvas.drawPath(Path()..addPolygon([for (final p in ring) p + Offset(m(3), m(1.5))], true),
        Paint()..color = const Color(0x33402A10));
    final wall = Paint()..color = const Color(0xFFDDD2B8);
    final wallDark = Paint()..color = const Color(0xFFAFA38A);
    final line = Paint()
      ..color = MapColors.outline
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = m(0.7);
    for (var i = 0; i < ring.length; i++) {
      final j = (i + 1) % ring.length;
      final side = Path()..addPolygon([ring[i], ring[j], top[j], top[i]], true);
      canvas.drawPath(side, (ring[j].dx - ring[i].dx).abs() > (ring[j].dy - ring[i].dy).abs() ? wall : wallDark);
      canvas.drawPath(side, line);
    }
    final roof = Path()..addPolygon(top, true);
    final b = h.bounds;
    if (ring.length <= 6 && b.longestSide < m(38)) {
      // Pitched roof: every edge rises to a middle point, lit from the top left.
      final peak = top.reduce((a, c) => a + c) / top.length.toDouble() -
          Offset(0, math.min(m(9), b.shortestSide * 0.5));
      for (var i = 0; i < top.length; i++) {
        final p = top[i], q = top[(i + 1) % top.length];
        final mid = (p + q) / 2 - peak;
        final d = mid.distance == 0 ? 0.0 : (mid.dx + mid.dy) / mid.distance / math.sqrt2;
        final color = Color.lerp(h.roof, d > 0 ? const Color(0xFF15100E) : const Color(0xFFF1E6CC), d.abs() * 0.34)!;
        final face = Path()..addPolygon([p, q, peak], true);
        canvas.drawPath(face, Paint()..color = color);
        canvas.drawPath(face, line);
      }
    } else {
      // Big buildings become stone keeps with a colored inner roof.
      final whole = Path()..fillType = PathFillType.evenOdd;
      for (final part in h.parts) {
        whole.addPolygon([for (final p in part) p + up], true);
      }
      canvas.drawPath(whole, Paint()..color = h.roof);
      canvas.save();
      canvas.clipPath(whole);
      canvas.drawPath(
          roof,
          Paint()
            ..color = const Color(0xFFCDC1A6)
            ..style = PaintingStyle.stroke
            ..strokeWidth = m(5));
      canvas.restore();
      canvas.drawPath(whole, line);
      if (b.longestSide > m(45)) _turrets(top, line);
    }
  }

  /// Pointed slate turrets on the corners of big buildings.
  void _turrets(List<Offset> top, Paint line) {
    final placed = <Offset>[];
    for (final p in [...top]..sort((a, b) => a.dy.compareTo(b.dy))) {
      if (placed.any((q) => (q - p).distance < m(26))) continue;
      placed.add(p);
      if (placed.length > 4) break;
      final w = m(3);
      final body = Rect.fromLTRB(p.dx - w, p.dy - m(4), p.dx + w, p.dy + m(4));
      canvas.drawRect(body, Paint()..color = const Color(0xFFDDD2B8));
      canvas.drawRect(Rect.fromLTRB(p.dx, body.top, body.right, body.bottom), Paint()..color = const Color(0xFFAFA38A));
      canvas.drawRect(body, line);
      final tip = Offset(p.dx, body.top - m(10));
      final roof = Path()..addPolygon([body.topLeft - Offset(m(1), 0), tip, body.topRight + Offset(m(1), 0)], true);
      canvas.drawPath(roof, Paint()..color = const Color(0xFF465469));
      canvas.drawPath(roof, line);
    }
  }

  List<_Tree> _trees(
      List<Path> parks, List<Path> woods, List<Path> water, List<_Road> roads, List<_House> houses) {
    final out = <_Tree>[];
    void plant(double spacing, int salt, bool Function(Offset, math.Random) wanted) {
      _scatter(spacing, salt, (p, rng) {
        final r = 2.6 + rng.nextDouble() * 1.8;
        final pine = rng.nextDouble() < 0.75;
        if (!wanted(p, rng)) return;
        if (water.any((w) => w.contains(p))) return;
        if (roads.any((road) => road.near(p, m(r)))) return;
        if (houses.any((h) => h.bounds.inflate(m(r)).contains(p))) return;
        out.add(_Tree(p, m(r), pine));
      });
    }

    plant(9, 4, (p, _) => woods.any((w) => w.contains(p)));
    plant(13, 5, (p, rng) => rng.nextDouble() < 0.7 && parks.any((k) => k.contains(p)) && !woods.any((w) => w.contains(p)));
    plant(24, 6, (p, rng) => rng.nextDouble() < 0.6);
    return out;
  }

  void _drawTree(_Tree t) {
    final p = t.at;
    final r = t.radius;
    canvas.drawOval(Rect.fromCenter(center: p + Offset(r * 0.3, 0), width: r * 2.2, height: r),
        Paint()..color = const Color(0x33402A10));
    canvas.drawRect(Rect.fromLTWH(p.dx - r * 0.18, p.dy - r * 0.9, r * 0.36, r * 0.9),
        Paint()..color = const Color(0xFF4D3828));
    final line = Paint()
      ..color = const Color(0xFF2A2A18)
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = m(0.6);
    if (t.pine) {
      final path = Path()
        ..moveTo(p.dx, p.dy - r * 4.2)
        ..lineTo(p.dx + r * 0.8, p.dy - r * 0.6)
        ..lineTo(p.dx - r * 0.8, p.dy - r * 0.6)
        ..close();
      canvas.drawPath(path, Paint()..color = const Color(0xFF5F6B40));
      canvas.drawPath(path, line);
    } else {
      final c = p - Offset(0, r * 1.7);
      canvas.drawCircle(c, r, Paint()..color = const Color(0xFF8A8A4C));
      canvas.drawCircle(c, r, line);
      canvas.drawCircle(c - Offset(r * 0.3, r * 0.35), r * 0.4, Paint()..color = const Color(0xFFB3AE6C));
    }
  }
}

class _Road {
  _Road(this.parts, this.path, this.width, this.rank) : bounds = path.getBounds();
  final List<List<Offset>> parts;
  final Path path;
  final double width;
  final int rank;
  final Rect bounds;

  bool get isHighway => rank >= 4;

  bool near(Offset p, double margin) {
    final reach = width / 2 + margin;
    if (!bounds.inflate(reach).contains(p)) return false;
    for (final part in parts) {
      for (var i = 1; i < part.length; i++) {
        if ((p - closestOnSegment(p, part[i - 1], part[i])).distance < reach) return true;
      }
    }
    return false;
  }
}

/// Splits a multipolygon into polygons, each an outline followed by its holes.
/// Outlines and holes wind in opposite directions in a vector tile.
List<List<List<Offset>>> splitPolygons(List<List<Offset>> rings) {
  final out = <List<List<Offset>>>[];
  for (final ring in rings) {
    if (ring.length < 3) continue;
    var area = 0.0;
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      area += ring[j].dx * ring[i].dy - ring[i].dx * ring[j].dy;
    }
    if (area > 0 || out.isEmpty) {
      out.add([ring]);
    } else {
      out.last.add(ring);
    }
  }
  return out;
}

/// The point on segment [a]-[b] closest to [p].
Offset closestOnSegment(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final len2 = ab.distanceSquared;
  if (len2 == 0) return a;
  final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2).clamp(0.0, 1.0);
  return a + ab * t;
}

class _House {
  _House({required this.ring, required this.parts, required this.lift, required this.roof})
      : bounds = (Path()..addPolygon(ring, true)).getBounds();
  final List<Offset> ring;
  final List<List<Offset>> parts;
  final double lift;
  final Color roof;
  final Rect bounds;
}

class _Tree {
  _Tree(this.at, this.radius, this.pine);
  final Offset at;
  final double radius;
  final bool pine;
}
