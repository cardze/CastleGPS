import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../game/geo.dart';
import 'mvt.dart';
import 'storybook_painter.dart';
import 'village.dart';

/// Loads OpenStreetMap data as vector tiles from OpenFreeMap (free, no key)
/// and draws it as a storybook kingdom instead of a street map.
class StorybookTiles extends TileProvider {
  StorybookTiles({http.Client? client, this.onStreets}) : _client = client ?? http.Client();

  static const _url = 'https://tiles.openfreemap.org/planet/latest';

  /// Pixels per 256-point tile side, times 256.
  static const double pixels = 512;

  final http.Client _client;

  /// Called when street data for a new area arrives.
  final VoidCallback? onStreets;

  final Map<(int, int), Future<Map<String, VtLayer>>> _pending = {};
  final Map<(int, int), Map<String, VtLayer>> _loaded = {};
  static const _maxParents = 12;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _StorybookImage(this, coordinates.z, coordinates.x, coordinates.y);

  Future<Map<String, VtLayer>> _parent(int x, int y) => _pending[(x, y)] ??= _fetch(x, y);

  Future<Map<String, VtLayer>> _fetch(int x, int y) async {
    try {
      final response = await _client.get(
        Uri.parse('$_url/$sourceZoom/$x/$y.pbf'),
        headers: {if (!kIsWeb) 'User-Agent': 'CastleGPS prototype (com.castlegps.castlegps)'},
      ).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) throw Exception('Map tile returned ${response.statusCode}');
      final layers = await compute(prepareTile, (response.bodyBytes, y));
      _loaded[(x, y)] = layers;
      if (_loaded.length > _maxParents) {
        final oldest = _loaded.keys.first;
        _loaded.remove(oldest);
        _pending.remove(oldest);
      }
      onStreets?.call();
      return layers;
    } catch (_) {
      _pending.remove((x, y)); // so a later tile tries again
      rethrow;
    }
  }

  Future<ui.Image> _render(int z, int x, int y) async {
    final shift = z - sourceZoom;
    final layers = await _parent(x >> shift, y >> shift);
    final recorder = ui.PictureRecorder();
    paintStorybookTile(ui.Canvas(recorder), layers: layers, z: z, x: x, y: y, size: pixels);
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(pixels.toInt(), pixels.toInt());
    } finally {
      picture.dispose();
    }
  }

  /// Loads the street data around [p].
  Future<void> loadAround(LatLng p) {
    final (tx, ty) = _toTile(p);
    return _parent(tx.floor(), ty.floor());
  }

  /// The nearest point on a walkable street within [maxMeters] of [p], so
  /// things to walk to don't end up inside houses or on motorways.
  LatLng? snapToStreet(LatLng p, {double maxMeters = 120}) {
    final (tx, ty) = _toTile(p);
    final layer = _loaded[(tx.floor(), ty.floor())]?['transportation'];
    if (layer == null) return null;
    final e = layer.extent.toDouble();
    final at = Offset((tx - tx.floor()) * e, (ty - ty.floor()) * e);
    Offset? best;
    var bestDistance = double.infinity;
    for (final f in layer.features) {
      if (f.geometry != VtGeometry.line || !_walkable.contains(f.tags['class'])) continue;
      if (f.tags['brunnel'] == 'tunnel' || f.tags['access'] == 'no') continue;
      if (!f.bounds.inflate(bestDistance.isFinite ? bestDistance : e).contains(at)) continue;
      for (final part in f.parts) {
        for (var i = 1; i < part.length; i++) {
          final q = closestOnSegment(at, part[i - 1], part[i]);
          final d = (q - at).distance;
          if (d < bestDistance) {
            best = q;
            bestDistance = d;
          }
        }
      }
    }
    if (best == null) return null;
    final snapped = _fromTile(tx.floor() + best.dx / e, ty.floor() + best.dy / e);
    return metersBetween(p, snapped) <= maxMeters ? snapped : null;
  }

  static const _walkable = {'path', 'minor', 'tertiary'};

  static (double, double) _toTile(LatLng p) {
    const n = 1 << sourceZoom;
    final lat = p.latitude * math.pi / 180;
    return (
      (p.longitude + 180) / 360 * n,
      (1 - math.log(math.tan(lat) + 1 / math.cos(lat)) / math.pi) / 2 * n,
    );
  }

  static LatLng _fromTile(double x, double y) {
    const n = 1 << sourceZoom;
    final a = math.pi * (1 - 2 * y / n);
    return LatLng(math.atan((math.exp(a) - math.exp(-a)) / 2) * 180 / math.pi, x / n * 360 - 180);
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }
}

@immutable
class _StorybookImage extends ImageProvider<_StorybookImage> {
  const _StorybookImage(this.tiles, this.z, this.x, this.y);
  final StorybookTiles tiles;
  final int z, x, y;

  @override
  Future<_StorybookImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_StorybookImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(_load());

  Future<ImageInfo> _load() async {
    try {
      return ImageInfo(image: await tiles._render(z, x, y));
    } catch (_) {
      // Don't keep the failure cached, so the tile loads once back online.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is _StorybookImage && other.tiles == tiles && other.z == z && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(tiles, z, x, y);
}
