import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

enum VtGeometry { unknown, point, line, polygon }

/// One feature of a vector tile, in tile units (0..[VtLayer.extent]).
class VtFeature {
  VtFeature(this.geometry, this.tags, this.parts) : bounds = _boundsOf(parts);

  final VtGeometry geometry;
  final Map<String, Object> tags;

  /// Lines, or polygon rings (without the repeated closing point).
  final List<List<Offset>> parts;
  final Rect bounds;

  static Rect _boundsOf(List<List<Offset>> parts) {
    var l = double.infinity, t = double.infinity;
    var r = double.negativeInfinity, b = double.negativeInfinity;
    for (final part in parts) {
      for (final p in part) {
        if (p.dx < l) l = p.dx;
        if (p.dx > r) r = p.dx;
        if (p.dy < t) t = p.dy;
        if (p.dy > b) b = p.dy;
      }
    }
    return l > r ? Rect.zero : Rect.fromLTRB(l, t, r, b);
  }
}

class VtLayer {
  VtLayer(this.name, this.extent, this.features);
  final String name;
  final int extent;
  final List<VtFeature> features;
}

/// Decodes the parts of a Mapbox Vector Tile (v2) the game map needs.
Map<String, VtLayer> decodeVectorTile(Uint8List bytes) {
  final out = <String, VtLayer>{};
  final r = _Reader(bytes);
  while (r.hasMore) {
    final (field, wire) = r.key();
    if (field == 3 && wire == 2) {
      final layer = _layer(r.message());
      out[layer.name] = layer;
    } else {
      r.skip(wire);
    }
  }
  return out;
}

VtLayer _layer(_Reader r) {
  var name = '';
  var extent = 4096;
  final keys = <String>[];
  final values = <Object>[];
  final raw = <_Reader>[];
  while (r.hasMore) {
    final (field, wire) = r.key();
    switch (field) {
      case 1:
        name = r.string();
      case 2:
        raw.add(r.message());
      case 3:
        keys.add(r.string());
      case 4:
        values.add(_value(r.message()));
      case 5:
        extent = r.varint();
      default:
        r.skip(wire);
    }
  }
  return VtLayer(name, extent, [for (final f in raw) _feature(f, keys, values)]);
}

Object _value(_Reader r) {
  Object value = '';
  while (r.hasMore) {
    final (field, wire) = r.key();
    switch (field) {
      case 1:
        value = r.string();
      case 2:
        value = r.float32();
      case 3:
        value = r.float64();
      case 4 || 5:
        value = r.varint();
      case 6:
        value = _zigzag(r.varint());
      case 7:
        value = r.varint() != 0;
      default:
        r.skip(wire);
    }
  }
  return value;
}

VtFeature _feature(_Reader r, List<String> keys, List<Object> values) {
  final tags = <String, Object>{};
  var type = VtGeometry.unknown;
  var parts = <List<Offset>>[];
  while (r.hasMore) {
    final (field, wire) = r.key();
    switch (field) {
      case 2:
        final m = r.message();
        while (m.hasMore) {
          final k = m.varint();
          final v = m.varint();
          if (k < keys.length && v < values.length) tags[keys[k]] = values[v];
        }
      case 3:
        final t = r.varint();
        type = t < VtGeometry.values.length ? VtGeometry.values[t] : VtGeometry.unknown;
      case 4:
        parts = _geometry(r.message());
      default:
        r.skip(wire);
    }
  }
  return VtFeature(type, tags, parts);
}

List<List<Offset>> _geometry(_Reader r) {
  final parts = <List<Offset>>[];
  var x = 0, y = 0;
  while (r.hasMore) {
    final command = r.varint();
    final id = command & 7;
    if (id == 7) continue; // ClosePath: rings are closed implicitly.
    for (var i = command >> 3; i > 0; i--) {
      x += _zigzag(r.varint());
      y += _zigzag(r.varint());
      final p = Offset(x.toDouble(), y.toDouble());
      if (id == 1 || parts.isEmpty) {
        parts.add([p]);
      } else {
        parts.last.add(p);
      }
    }
  }
  return parts;
}

int _zigzag(int n) => n.isOdd ? -((n + 1) ~/ 2) : n ~/ 2;

class _Reader {
  _Reader(this._b)
      : _d = ByteData.sublistView(_b),
        _end = _b.length;

  final Uint8List _b;
  final ByteData _d;
  final int _end;
  int _i = 0;

  bool get hasMore => _i < _end;

  /// Multiplies instead of shifting, so it also works in the web build.
  int varint() {
    var result = 0;
    var scale = 1;
    while (true) {
      final byte = _b[_i++];
      result += (byte & 0x7f) * scale;
      if (byte < 0x80) return result;
      scale *= 128;
    }
  }

  (int, int) key() {
    final k = varint();
    return (k >> 3, k & 7);
  }

  Uint8List _bytes() {
    final n = varint();
    final out = Uint8List.sublistView(_b, _i, _i + n);
    _i += n;
    return out;
  }

  _Reader message() => _Reader(_bytes());
  String string() => utf8.decode(_bytes(), allowMalformed: true);

  double float32() {
    final v = _d.getFloat32(_i, Endian.little);
    _i += 4;
    return v;
  }

  double float64() {
    final v = _d.getFloat64(_i, Endian.little);
    _i += 8;
    return v;
  }

  void skip(int wire) {
    switch (wire) {
      case 0:
        varint();
      case 1:
        _i += 8;
      case 2:
        _bytes();
      case 5:
        _i += 4;
      default:
        throw FormatException('Unsupported wire type $wire');
    }
  }
}
