import 'package:flutter/material.dart';

import '../game/castle.dart';
import '../game/game_state.dart';
import '../l10n.dart';
import 'theme.dart';

/// Asks what a newly walled region is for.
Future<RegionType?> showRegionTypeChoice(BuildContext context, GameState game, Castle castle) {
  final r = game.economyRules;
  // Effective hectares at today's wall strength.
  final ha = castle.hectares * r.efficiency(castle.wallEfficiency(game.now, game.rules));
  Widget choice(BuildContext context, RegionType t, String makes) => Expanded(
        child: GestureDetector(
          onTap: () => Navigator.pop(context, t),
          child: Semantics(
            button: true,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: ShapeDecoration(
                color: Color.lerp(regionColor(t), GameColors.cream, 0.6),
                shape: BeveledRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: regionColor(t), width: 3),
                ),
              ),
              child: Column(children: [
                Sprite(regionSprite(t), size: 64),
                Text(t.label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                Text(makes, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ),
      );
  return showDialog<RegionType>(
    context: context,
    barrierDismissible: false,
    builder: (context) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Panel(
        padding: const EdgeInsets.all(18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Sprite('castle', size: 96),
          Text(tr('Your castle stands!', '城堡落成!'),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(
            tr('You claimed ${castle.hectares.toStringAsFixed(2)} ha. What is this land for? You can change it later.',
                '你圍下了 ${castle.hectares.toStringAsFixed(2)} 公頃土地。這裡要做什麼?之後可以再改。'),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          Row(children: [
            choice(context, RegionType.farming,
                tr('+${(ha * r.foodPerHectareHour).toStringAsFixed(1)} food/h', '每小時\n糧食 +${(ha * r.foodPerHectareHour).toStringAsFixed(1)}')),
            const SizedBox(width: 12),
            choice(context, RegionType.military,
                tr('+${(ha * r.soldiersPerHectareHour).toStringAsFixed(1)} soldiers/h', '每小時\n士兵 +${(ha * r.soldiersPerHectareHour).toStringAsFixed(1)}')),
          ]),
        ]),
      ),
    ),
  );
}

/// One region's type, plus the shared army and upgrades.
class RegionPanel extends StatelessWidget {
  const RegionPanel({
    super.key,
    required this.game,
    required this.castle,
    required this.onRedraw,
    required this.onAbandon,
  });

  final GameState game;
  final Castle castle;
  final VoidCallback onRedraw;
  final VoidCallback onAbandon;

  @override
  Widget build(BuildContext context) {
    if (!game.castles.contains(castle)) return const SizedBox(height: 120);
    final now = game.now;
    final e = game.economy;
    final out = game.regionOutput(castle, now);
    final wall = castle.wallEfficiency(now, game.rules);
    const strong = TextStyle(fontSize: 16, fontWeight: FontWeight.w800);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Sprite(castle.isRuin(now, game.rules) ? 'ruin' : 'castle', size: 76),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    switch (castle.type) {
                      RegionType.farming =>
                        tr('Makes ${out.food.toStringAsFixed(1)} food/h', '每小時糧食 +${out.food.toStringAsFixed(1)}'),
                      RegionType.military => tr('Trains ${out.soldiers.toStringAsFixed(1)} soldiers/h',
                          '每小時士兵 +${out.soldiers.toStringAsFixed(1)}'),
                    },
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                  Text(tr('${castle.hectares.toStringAsFixed(2)} ha · walls ${(wall * 100).round()}%',
                      '${castle.hectares.toStringAsFixed(2)} 公頃 · 城牆 ${(wall * 100).round()}%')),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: wall,
                      minHeight: 10,
                      color: oddsColor(wall),
                      backgroundColor: GameColors.parchment,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(tr('Walk the walls to strengthen them.', '沿著城牆走就能加固,牆越強產量越高。'),
                      style: const TextStyle(fontSize: 12)),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              for (final t in RegionType.values) ...[
                if (t != RegionType.values.first) const SizedBox(width: 10),
                Expanded(
                  child: ChunkyButton(
                    label: t.label,
                    sprite: regionSprite(t),
                    color: t == castle.type ? Color.lerp(regionColor(t), GameColors.cream, 0.45)! : GameColors.cream,
                    edge: t == castle.type ? regionColor(t) : GameColors.woodLight,
                    onPressed: () => game.setRegionType(castle, t),
                  ),
                ),
              ],
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _troop('garrison', e.garrison, tr('Garrison\ndefends walls', '守軍\n守城牆'), strong)),
              IconButton.filledTonal(
                tooltip: tr('Bring one home', '調一名回守'),
                onPressed: e.escort > 0 ? () => game.reassign(-1) : null,
                icon: const Icon(Icons.arrow_back),
              ),
              const SizedBox(width: 6),
              IconButton.filledTonal(
                tooltip: tr('Send one to escort', '調一名當護衛'),
                onPressed: e.garrison > 0 ? () => game.reassign(1) : null,
                icon: const Icon(Icons.arrow_forward),
              ),
              Expanded(child: _troop('soldier', e.escort, tr('Escort\nhunts with you', '護衛\n陪你打獵'), strong)),
            ]),
            const SizedBox(height: 14),
            ChunkyButton(
              label: tr('Fortify +${game.combatRules.fortifyAmount.round()} (${game.combatRules.fortifyCost} parts)',
                  '強化城牆 +${game.combatRules.fortifyAmount.round()}(素材 ${e.parts}/${game.combatRules.fortifyCost})'),
              sprite: 'wall',
              expand: true,
              onPressed: game.canFortify(castle) ? () => game.fortify(castle) : null,
            ),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              TextButton(onPressed: onRedraw, child: Text(tr('Redraw wall', '重走城牆'))),
              TextButton(
                onPressed: onAbandon,
                child: Text(tr('Abandon', '放棄領地'), style: const TextStyle(color: GameColors.redEdge)),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _troop(String sprite, int n, String label, TextStyle strong) => Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Sprite(sprite, size: 40),
          const SizedBox(width: 4),
          Text('$n', style: strong.copyWith(fontSize: 22)),
        ]),
        Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
      ]);
}
