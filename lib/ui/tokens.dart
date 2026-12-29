import 'package:flutter/material.dart';

import '../game/bonus.dart';
import '../game/castle.dart';
import '../game/combat.dart';
import '../l10n.dart';
import 'theme.dart';

/// A character standing on the map, with a shadow under its feet.
class Standee extends StatelessWidget {
  const Standee(this.sprite, {super.key, required this.size, this.faded = false});
  final String sprite;
  final double size;
  final bool faded;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size * 1.06,
        child: Stack(alignment: Alignment.bottomCenter, children: [
          Container(
            width: size * 0.8,
            height: size * 0.24,
            decoration: const BoxDecoration(
              color: Color(0x55402A10),
              borderRadius: BorderRadius.all(Radius.elliptical(100, 30)),
            ),
          ),
          Padding(padding: EdgeInsets.only(bottom: size * 0.06), child: Sprite(sprite, size: size, faded: faded)),
        ]),
      );
}

class MonsterToken extends StatelessWidget {
  const MonsterToken({super.key, required this.kind, this.odds, this.attacking = false});
  final MonsterKind kind;

  /// Chance to beat it, which colors the power badge.
  final double? odds;
  final bool attacking;

  static double sizeOf(MonsterKind k) => 44 + (k.power / 100 * 34);

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '${kind.label} ${kind.power.round()}',
        excludeSemantics: true,
        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
          Standee(monsterSprite(kind), size: sizeOf(kind)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
            decoration: BoxDecoration(
              color: attacking ? GameColors.red : oddsColor(odds ?? 1),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: Text('⚔ ${kind.power.round()}',
                style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.2, fontWeight: FontWeight.w900)),
          ),
        ]),
      );
}

class CastleToken extends StatelessWidget {
  const CastleToken({super.key, required this.castle, required this.ruin});
  final Castle castle;
  final bool ruin;

  @override
  Widget build(BuildContext context) {
    if (!castle.hasWall) return const Align(alignment: Alignment.bottomCenter, child: Standee('camp', size: 58));
    return Semantics(
      button: true,
      label: castle.type.label,
      excludeSemantics: true,
      child: Stack(alignment: Alignment.bottomCenter, children: [
        Standee(ruin ? 'ruin' : 'castle', size: ruin ? 64 : 88),
        if (!ruin)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: GameColors.cream,
                shape: BoxShape.circle,
                border: Border.all(color: regionColor(castle.type), width: 3),
              ),
              child: Sprite(regionSprite(castle.type), size: 22),
            ),
          ),
      ]),
    );
  }
}

class TavernToken extends StatelessWidget {
  const TavernToken({super.key, required this.place, required this.ready, required this.named});
  final BonusPoint place;
  final bool ready;

  /// Only nearby taverns show their name, to keep the map calm.
  final bool named;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tr('Tavern ${place.name}', '酒館 ${place.name}'),
        excludeSemantics: true,
        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
          Standee('tavern', size: ready ? 40 : 30, faded: !ready),
          if (named) OutlinedLabel(place.name, size: 12),
        ]),
      );
}

/// Gently hops, to say "tap me".
class Hop extends StatefulWidget {
  const Hop({super.key, required this.active, required this.child});
  final bool active;
  final Widget child;

  @override
  State<Hop> createState() => _HopState();
}

class _HopState extends State<Hop> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(Hop old) {
    super.didUpdateWidget(old);
    if (widget.active == _c.isAnimating) return;
    widget.active ? _c.repeat(reverse: true) : _c.animateTo(0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, child) =>
              Transform.translate(offset: Offset(0, -8 * Curves.easeOut.transform(_c.value)), child: child),
          child: widget.child,
        ),
      );
}
