import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:castlegps/game/bonus.dart';
import 'package:castlegps/game/combat.dart';
import 'package:castlegps/game/game_state.dart';
import 'package:castlegps/game/geo.dart';
import 'package:castlegps/game/quests.dart';
import 'package:castlegps/map/mvt.dart';
import 'package:castlegps/map/storybook_painter.dart';
import 'package:castlegps/map/storybook_tiles.dart';
import 'package:castlegps/map/village.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

const center = LatLng(24.1446, 120.6845);

List<int> field(int number, List<int> bytes) => [number << 3 | 2, bytes.length, ...bytes];

/// A tile with one east-west street across the middle.
Uint8List streetTile() => Uint8List.fromList(field(3, [
      ...field(1, utf8.encode('transportation')),
      ...field(2, [
        ...field(2, [0, 0]),
        0x18, 2, // line
        // MoveTo (0,2048), LineTo (+4095,0), zigzag varints.
        ...field(4, [9, 0, 0x80, 0x20, 10, 0xfe, 0x3f, 0]),
      ]),
      ...field(3, utf8.encode('class')),
      ...field(4, field(1, utf8.encode('minor'))),
      0x28, 0x80, 0x20, // extent 4096
      0x78, 2, // version
    ]));

void main() {
  test('decodes layers, tags and geometry of a vector tile', () {
    final layer = decodeVectorTile(streetTile())['transportation']!;
    expect(layer.extent, 4096);
    final f = layer.features.single;
    expect(f.geometry, VtGeometry.line);
    expect(f.tags['class'], 'minor');
    expect(f.parts.single, const [Offset(0, 2048), Offset(4095, 2048)]);
  });

  test('spawns snap onto the nearest street, but only within reach', () async {
    final tiles = StorybookTiles(client: MockClient((_) async => http.Response.bytes(streetTile(), 200)));
    expect(tiles.snapToStreet(center), isNull); // nothing loaded yet
    await tiles.loadAround(center);
    final snapped = tiles.snapToStreet(center, maxMeters: 3000)!;
    expect(snapped.longitude, closeTo(center.longitude, 1e-6));
    expect(tiles.snapToStreet(offsetBy(snapped, 200, 0)), isNull);
    expect(metersBetween(tiles.snapToStreet(offsetBy(snapped, 50, 0))!, snapped), lessThan(1));
  });

  test('a multipolygon splits into buildings that keep their holes', () {
    List<Offset> square(double x, double size) =>
        [Offset(x, 0), Offset(x + size, 0), Offset(x + size, size), Offset(x, size)];
    final parts = splitPolygons([square(0, 10), square(2, 3).reversed.toList(), square(50, 10)]);
    expect(parts.map((p) => p.length), [2, 1]);
  });

  test('house numbers without a building get a house beside the street', () {
    VtFeature number(double x, double y) => VtFeature(VtGeometry.point, const {}, [
          [Offset(x, y)],
        ]);
    final layers = decodeVectorTile(streetTile());
    layers['building'] = VtLayer('building', 4096, [
      VtFeature(VtGeometry.polygon, const {}, const [
        [Offset(2900, 1950), Offset(3100, 1950), Offset(3100, 2040), Offset(2900, 2040)],
      ]),
    ]);
    layers['housenumber'] = VtLayer('housenumber', 4096, [
      number(1000, 2045), // almost on the street
      number(1002, 2045), // same spot
      number(3000, 2000), // already a building
    ]);
    addVillage(layers, tileY: 7058);
    final house = layers[villageLayer]!.features.single;
    expect(house.bounds.bottom, lessThan(2048));
    expect(house.bounds.center.dx, closeTo(1000, 1));
  });

  test('a beginner starts next to a weak monster they can beat alone', () {
    final game = GameState(random: math.Random(3));
    game.onPosition(center);
    final first = game.monsters.first;
    expect(metersBetween(center, first.position), lessThan(75));
    expect(huntOdds(first.kind, 0, game.combatRules), greaterThan(0.95));
    expect(game.currentQuest, Quest.hunt);
  });

  test('walking up to a chest opens it and another one appears', () {
    final game = GameState(chestCount: 1);
    game.onPosition(center);
    final before = (game.economy.food, game.economy.parts);
    game.onPosition(game.chests.single.position);
    expect(game.stats.chestsOpened, 1);
    expect((game.economy.food, game.economy.parts), isNot(before));
    game.onPosition(center);
    expect(game.chests.length, 1);
  });

  test('a finished quest pays out once and survives a restart', () async {
    final storage = MemoryStorage();
    final game = GameState(storage: storage, chestCount: 0);
    expect(game.claimQuest(Quest.hunt), isFalse);
    game.stats.huntsWon = 1;
    expect(game.claimQuest(Quest.hunt), isTrue);
    expect(game.economy.escort, 1);
    expect(game.claimQuest(Quest.hunt), isFalse);
    expect(game.currentQuest, Quest.castle);
    await Future<void>.delayed(Duration.zero);

    final loaded = GameState(storage: storage);
    await loaded.load();
    expect(loaded.stats.huntsWon, 1);
    expect(loaded.claimedQuests, {Quest.hunt});
  });

  test('crowded taverns are thinned out the same way every time', () {
    final game = GameState();
    BonusPoint at(String id, double meters) =>
        BonusPoint(id: id, name: id, position: offsetBy(center, meters, 0));
    game.setBonusPoints([at('c', 200), at('b', 20), at('a', 0)]);
    expect(game.bonusPoints.map((b) => b.id), ['a', 'c']);
  });
}

class MemoryStorage implements GameStorage {
  String? data;
  @override
  Future<String?> load() async => data;
  @override
  Future<void> save(String json) async => data = json;
}
