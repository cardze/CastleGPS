import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'game/bonus.dart';
import 'game/castle.dart';
import 'game/combat.dart';
import 'game/game_state.dart';
import 'game/geo.dart';
import 'game/quests.dart';
import 'l10n.dart';
import 'map/storybook_painter.dart';
import 'map/storybook_tiles.dart';
import 'services/location_service.dart';
import 'services/poi_service.dart';
import 'ui/battle.dart';
import 'ui/hud.dart';
import 'ui/region_panel.dart';
import 'ui/theme.dart';
import 'ui/tokens.dart';

void main() {
  runApp(const CastleGpsApp());
}

class CastleGpsApp extends StatelessWidget {
  const CastleGpsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CastleGPS',
      theme: gameTheme(),
      home: const MapScreen(),
    );
  }
}

class PrefsStorage implements GameStorage {
  static const _key = 'castlegps.save';

  @override
  Future<String?> load() async => (await SharedPreferences.getInstance()).getString(_key);

  @override
  Future<void> save(String json) async =>
      (await SharedPreferences.getInstance()).setString(_key, json);
}

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final game = GameState(storage: PrefsStorage());
  final location = LocationService();
  final poi = PoiService();
  late final tiles = StorybookTiles(onStreets: () {
    if (mounted) game.onStreetsLoaded();
  });
  final mapController = MapController();
  StreamSubscription<LatLng>? _positionSub;
  Timer? _tickTimer;
  bool _followPlayer = true;
  bool _mapReady = false;

  /// Debug: long-press the map to move there, for testing without walking.
  bool _simulate = false;

  /// Where restaurants were last loaded around, and whether a load is running.
  LatLng? _poiCenter;
  bool _poiLoading = false;

  @override
  void initState() {
    super.initState();
    game.snapToStreet = tiles.snapToStreet;
    game.addListener(_onGameChanged);
    game.load();
    _startLocation();
    // Fast enough to animate a marching siege monster.
    _tickTimer = Timer.periodic(const Duration(seconds: 2), (_) => game.tick());
  }

  Future<void> _startLocation() async {
    final error = await location.ensurePermission();
    if (error != null) {
      game.message = error;
      game.tick();
      return;
    }
    _positionSub = location.positions().listen((p) {
      if (!_simulate) game.onPosition(p);
    });
  }

  /// Loads restaurants when the player first appears or moves 300 m away.
  Future<void> _maybeLoadRestaurants(LatLng p) async {
    final last = _poiCenter;
    if (_poiLoading || (last != null && metersBetween(last, p) < 300)) return;
    _poiLoading = true;
    _poiCenter = p;
    try {
      game.setBonusPoints(await poi.restaurantsNear(p));
    } catch (_) {
      _poiCenter = last; // try again on the next move
    } finally {
      _poiLoading = false;
    }
  }

  void _onGameChanged() {
    final p = game.position;
    if (p != null) {
      if (_mapReady && _followPlayer) mapController.move(p, mapController.camera.zoom);
      _maybeLoadRestaurants(p);
    }
    final event = game.pendingEvent;
    if (event != null) {
      game.pendingEvent = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _showEvent(event));
    }
    setState(() {});
  }

  void _toast(String sprite, String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        duration: const Duration(seconds: 3),
        content: Row(children: [
          Sprite(sprite, size: 32),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ]),
      ));
  }

  Future<void> _showEvent(GameEvent event) async {
    if (!mounted) return;
    switch (event) {
      case RegionBuiltEvent(:final castle):
        final type = await showRegionTypeChoice(context, game, castle);
        if (type != null) game.setRegionType(castle, type);
      case BonusEvent(:final point, :final food):
        final minutes = game.bonusRules.boostDuration.inMinutes;
        _toast(
            'tavern',
            tr('${point.name}: +${food.round()} food, ${game.bonusRules.boostMultiplier}x production for $minutes min!',
                '${point.name}:糧食 +${food.round()},產量 ${game.bonusRules.boostMultiplier} 倍,持續 $minutes 分鐘!'));
      case ChestEvent(:final food, :final parts):
        final loot = [
          if (food > 0) tr('+$food food', '糧食 +$food'),
          if (parts > 0) tr('+$parts parts', '素材 +$parts'),
        ].join(' · ');
        _toast('chest', tr('Treasure! $loot', '打開寶箱!$loot'));
      case SiegeEvent(:final kind, :final outcome):
        final attack = outcome.attack.round(), defense = outcome.defense.round(), lost = outcome.garrisonLost;
        if (outcome.held) {
          await showGameDialog(
            context,
            sprite: 'garrison',
            title: tr('The wall held!', '守住了!'),
            body: tr('Your defense of $defense stopped the ${kind.label} (attack $attack).',
                    '防禦 $defense 擋下了${kind.label}(攻擊 $attack)。') +
                (lost > 0 ? tr(' Garrison lost: $lost.', '損失守軍 $lost 名。') : ''),
          );
        } else {
          await showGameDialog(
            context,
            sprite: monsterSprite(kind),
            title: tr('The wall was breached!', '城牆被攻破了!'),
            body: tr(
                'The ${kind.label} (attack $attack) broke a defense of $defense. Walk that stretch to rebuild it.',
                '${kind.label}(攻擊 $attack)突破了防禦 $defense。走過那段牆就能重建。'),
            loot: [
              if (lost > 0) ('garrison', '-$lost'),
              if (outcome.foodLost >= 1) ('food', '-${outcome.foodLost.round()}'),
            ],
          );
        }
      case HuntEvent():
        break; // the battle screen shows it
    }
  }

  void _onMonsterTap(WildMonster m) {
    final d = game.distanceTo(m.position);
    if (d == null) return;
    final range = game.combatRules.fightRange;
    if (d <= range) {
      showBattle(context, game, m);
      return;
    }
    final name = m.kind.label;
    _toast(
        monsterSprite(m.kind),
        tr('$name is ${d.round()} m away. Walk within ${range.round()} m to fight.',
            '$name在 ${d.round()} 公尺外,走到 ${range.round()} 公尺內就能開戰。'));
  }

  void _onBonusTap(BonusPoint b) {
    final d = game.distanceTo(b.position);
    final food = game.bonusRules.foodGain.round();
    _toast(
        'tavern',
        game.bonusReady(b)
            ? tr('${b.name}${d == null ? '' : ' (${d.round()} m)'}: walk in for +$food food and faster production.',
                '${b.name}${d == null ? '' : '(${d.round()} 公尺)'}:走進去可得糧食 +$food,產量也會提升。')
            : tr('${b.name}: already visited. Come back later.', '${b.name}:剛來過了,晚點再來。'));
  }

  void _claim(Quest q) {
    if (!game.claimQuest(q)) return;
    showGameDialog(context,
        sprite: 'trophy', title: tr('Quest complete!', '任務完成!'), body: q.title, loot: rewardLoot(q.reward));
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _tickTimer?.cancel();
    game.removeListener(_onGameChanged);
    super.dispose();
  }

  Marker _marker(LatLng at, double w, double h, Widget child, {VoidCallback? onTap, bool standing = true}) => Marker(
        point: at,
        width: w,
        height: h,
        // Characters stand on their spot instead of being centered on it.
        alignment: standing ? Alignment.topCenter : Alignment.center,
        child: onTap == null
            ? IgnorePointer(child: child)
            : GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: child),
      );

  @override
  Widget build(BuildContext context) {
    final now = game.now;
    final p = game.position;
    final siege = game.siege;
    final quest = game.currentQuest;
    final range = game.combatRules.fightRange;
    final odds = {
      for (final k in MonsterKind.all) k: huntOdds(k, game.economy.escort, game.combatRules),
    };

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: mapController,
            options: MapOptions(
              initialCenter: const LatLng(24.1446, 120.6845),
              initialZoom: 17.5,
              minZoom: 15,
              maxZoom: 19,
              backgroundColor: MapColors.grass,
              // Houses and characters stand upright, so north stays up.
              interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
              onMapReady: () => _mapReady = true,
              onPositionChanged: (_, hasGesture) {
                if (hasGesture) _followPlayer = false;
              },
              onLongPress: (_, point) {
                if (_simulate) game.simulateWalkTo(point);
              },
            ),
            children: [
              TileLayer(tileProvider: tiles, maxNativeZoom: 18, panBuffer: 0),
              PolygonLayer(
                polygons: [
                  for (final c in game.castles)
                    if (c.hasWall)
                      Polygon(
                        points: c.ring,
                        color: (c.isRuin(now, game.rules) ? Colors.grey : regionColor(c.type)).withValues(alpha: 0.2),
                      ),
                ],
              ),
              CircleLayer(
                circles: [
                  if (p != null)
                    CircleMarker(
                      point: p,
                      radius: range,
                      useRadiusInMeter: true,
                      color: Colors.white.withValues(alpha: 0.22),
                      borderColor: Colors.white,
                      borderStrokeWidth: 2.5,
                    ),
                  if (game.drawingWall && game.walkedPath.isNotEmpty)
                    CircleMarker(
                      point: game.walkedPath.first,
                      radius: game.rules.closeLoopRadius,
                      useRadiusInMeter: true,
                      color: GameColors.gold.withValues(alpha: 0.3),
                      borderColor: GameColors.goldEdge,
                      borderStrokeWidth: 3,
                    ),
                ],
              ),
              PolylineLayer(
                polylines: [
                  for (final c in game.castles) ...[
                    for (final s in c.wall)
                      Polyline(points: [s.start, s.end], strokeWidth: 13, color: GameColors.wood),
                    for (final s in c.wall)
                      Polyline(
                        points: [s.start, s.end],
                        strokeWidth: 8,
                        color: _wallColor(s.strengthAt(now, game.rules) / game.rules.maxStrength),
                      ),
                  ],
                  if (siege != null)
                    Polyline(
                      points: [siege.positionAt(now, game.combatRules), siege.target],
                      strokeWidth: 5,
                      color: GameColors.red,
                      pattern: StrokePattern.dashed(segments: const [12, 8]),
                    ),
                  if (game.walkedPath.length > 1)
                    Polyline(
                      points: List.of(game.walkedPath),
                      strokeWidth: 8,
                      color: GameColors.gold,
                      borderColor: GameColors.wood,
                      borderStrokeWidth: 2,
                    ),
                ],
              ),
              MarkerLayer(
                markers: [
                  for (final c in game.castles)
                    for (var i = 0; i < c.wall.length; i += 2)
                      _marker(
                          c.wall[i].start,
                          18,
                          18,
                          _tower(c.wall[i].strengthAt(now, game.rules) / game.rules.maxStrength),
                          standing: false),
                  for (final b in game.bonusPoints)
                    _marker(
                      b.position,
                      110,
                      62,
                      TavernToken(
                        place: b,
                        ready: game.bonusReady(b),
                        named: p != null && metersBetween(p, b.position) < 130,
                      ),
                      onTap: () => _onBonusTap(b),
                    ),
                  for (final c in game.chests)
                    _marker(c.position, 36, 38, const Standee('chest', size: 36)),
                  for (final c in game.castles)
                    _marker(c.position, 96, 96, CastleToken(castle: c, ruin: c.isRuin(now, game.rules)),
                        onTap: c.hasWall ? () => _openRegionPanel(c) : null),
                  for (final m in game.monsters)
                    _marker(
                      m.position,
                      90,
                      112,
                      Hop(
                        key: ValueKey(m.id),
                        active: p != null && metersBetween(p, m.position) <= range,
                        child: MonsterToken(kind: m.kind, odds: odds[m.kind]),
                      ),
                      onTap: () => _onMonsterTap(m),
                    ),
                  if (siege != null)
                    _marker(siege.positionAt(now, game.combatRules), 90, 112,
                        MonsterToken(kind: siege.kind, attacking: true)),
                  if (p != null) _marker(p, 74, 80, const Standee('hero', size: 74)),
                ],
              ),
              const RichAttributionWidget(
                alignment: AttributionAlignment.bottomLeft,
                showFlutterMapAttribution: false,
                attributions: [
                  TextSourceAttribution('OpenStreetMap contributors'),
                  TextSourceAttribution('OpenMapTiles'),
                  TextSourceAttribution('OpenFreeMap', prependCopyright: false),
                  TextSourceAttribution('Icons: game-icons.net, CC BY 3.0', prependCopyright: false),
                ],
              ),
            ],
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(children: [
                ResourceBar(game),
                const SizedBox(height: 10),
                if (game.drawingWall)
                  _wallCard()
                else if (quest != null)
                  QuestCard(game: game, quest: quest, onClaim: () => _claim(quest)),
                if (siege != null)
                  Notice(
                    sprite: monsterSprite(siege.kind),
                    color: GameColors.redEdge,
                    text: _siegeText(siege, now),
                  ),
                if (game.boosted)
                  Notice(
                    sprite: 'boost',
                    text: tr(
                        '${game.bonusRules.boostMultiplier}x production, ${game.boostUntil!.difference(now).inMinutes + 1} min left',
                        '產量 ${game.bonusRules.boostMultiplier} 倍,剩 ${game.boostUntil!.difference(now).inMinutes + 1} 分鐘'),
                  ),
                if (game.message != null) Notice(sprite: 'quest', text: game.message!),
                const Spacer(),
                _controls(),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  String _siegeText(Siege s, DateTime now) {
    final left = (s.distance * (1 - s.progress(now, game.combatRules))).round();
    return tr('${s.kind.label} (attack ${s.kind.power.round()}) is $left m from your weakest wall!',
        '${s.kind.label}來襲(攻擊 ${s.kind.power.round()}),離最弱的城牆只剩 $left 公尺!');
  }

  /// Replaces the quest while a wall is being walked.
  Widget _wallCard() {
    final path = game.walkedPath;
    final min = game.rules.minLoopLength;
    final walked = pathLength(path);
    final String text;
    if (path.isEmpty) {
      text = tr('Walk ${GameState.wallStartDistance.round()} m away from the castle to start the wall',
          '先離開城堡 ${GameState.wallStartDistance.round()} 公尺,就會開始築牆');
    } else if (walked < min) {
      text = tr('Walk a loop around the castle', '繞著城堡走一圈');
    } else {
      final back = metersBetween(path.last, path.first).round();
      text = tr('Return to the gold circle to close it ($back m)', '走回金色圓圈就能完成城牆(還有 $back 公尺)');
    }
    return Panel(
      child: Row(children: [
        const Sprite('wall', size: 44),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (walked / min).clamp(0, 1),
                minHeight: 10,
                color: GameColors.gold,
                backgroundColor: GameColors.parchment,
              ),
            ),
            const SizedBox(height: 2),
            Text('${walked.round()} / ${min.round()} m', style: const TextStyle(fontSize: 12)),
          ]),
        ),
      ]),
    );
  }

  Widget _controls() {
    final nearest = game.nearestCastle;
    final p = game.position;
    WildMonster? prey;
    if (p != null) {
      for (final m in game.monsters) {
        if (metersBetween(p, m.position) > game.combatRules.fightRange) continue;
        if (prey == null || metersBetween(p, m.position) < metersBetween(p, prey.position)) prey = m;
      }
    }
    final target = prey;
    final Widget main;
    if (game.drawingWall) {
      main = ChunkyButton(
        label: tr('Cancel wall', '取消築牆'),
        color: GameColors.cream,
        edge: GameColors.woodLight,
        onPressed: game.cancelWall,
      );
    } else if (target != null) {
      main = ChunkyButton(
        label: tr('Fight ${target.kind.label}', '挑戰${target.kind.label}'),
        sprite: 'swords',
        color: GameColors.red,
        edge: GameColors.redEdge,
        foreground: Colors.white,
        onPressed: () => showBattle(context, game, target),
      );
    } else if (nearest != null && nearest.hasWall && game.placeBlockedReason != null) {
      main = ChunkyButton(
          label: tr('My castle', '管理城堡'), sprite: 'castle', onPressed: () => _openRegionPanel(nearest));
    } else {
      main = ChunkyButton(label: tr('Build a castle here', '在這裡建城堡'), sprite: 'castle', onPressed: game.placeCastle);
    }
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
      if (_simulate) ...[
        ActionChip(
            label: const Text('+1 h'),
            tooltip: tr('Skip time forward', '快轉一小時'),
            onPressed: () => game.skipTime(const Duration(hours: 1))),
        if (game.liveCastles.isNotEmpty && game.siege == null)
          ActionChip(label: Text(tr('Siege now', '立刻攻城')), onPressed: game.siegeNow),
        const SizedBox(height: 4),
      ],
      RoundButton(
        icon: Icons.directions_walk,
        tooltip: tr('Simulate: long-press the map to walk there', '模擬走路:長按地圖就會走過去'),
        active: _simulate,
        onPressed: () => setState(() => _simulate = !_simulate),
      ),
      const SizedBox(height: 10),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        const SizedBox(width: 58),
        Expanded(child: Center(child: main)),
        const SizedBox(width: 10),
        RoundButton(
          icon: Icons.my_location,
          tooltip: tr('Center on me', '回到我的位置'),
          onPressed: () {
            _followPlayer = true;
            final p = game.position;
            if (_mapReady && p != null) mapController.move(p, mapController.camera.zoom);
          },
        ),
      ]),
    ]);
  }

  void _openRegionPanel(Castle castle) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => ListenableBuilder(
        listenable: game,
        builder: (context, _) => RegionPanel(
          game: game,
          castle: castle,
          onRedraw: () {
            Navigator.pop(sheetContext);
            game.startWall(castle);
          },
          onAbandon: () async {
            final ok = await showDialog<bool>(
              context: sheetContext,
              builder: (context) => AlertDialog(
                title: Text(tr('Abandon region?', '要放棄這塊領地嗎?')),
                content: Text(tr('This castle and its walls will be removed.', '城堡和城牆都會消失。')),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Keep', '保留'))),
                  TextButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Abandon', '放棄'))),
                ],
              ),
            );
            if (ok == true && sheetContext.mounted) {
              Navigator.pop(sheetContext);
              game.abandonCastle(castle);
            }
          },
        ),
      ),
    );
  }
}

/// Crumbling red, then timber, then pale stone at full strength.
Color _wallColor(double fraction) {
  final f = fraction.clamp(0.0, 1.0);
  if (f <= 0) return const Color(0xFF8F8A82);
  return f < 0.5
      ? Color.lerp(GameColors.red, const Color(0xFFB98A4C), f * 2)!
      : Color.lerp(const Color(0xFFB98A4C), const Color(0xFFE9E1CB), (f - 0.5) * 2)!;
}

Widget _tower(double strength) => DecoratedBox(
      decoration: BoxDecoration(
        color: _wallColor(strength),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: GameColors.wood, width: 3),
      ),
    );
