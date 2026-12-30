import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../game/game_state.dart';
import '../game/geo.dart';
import '../game/quests.dart';
import '../l10n.dart';
import 'theme.dart';

/// Stores and army, always visible at the top.
class ResourceBar extends StatelessWidget {
  const ResourceBar(this.game, {super.key});
  final GameState game;

  @override
  Widget build(BuildContext context) {
    final e = game.economy;
    final r = game.rates;
    final net = r.food - r.upkeep;
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      color: GameColors.wood,
      ink: GameColors.cream,
      child: Row(children: [
        _item('food', e.food.floor(), tr('Food', '糧食'),
            note: net == 0 ? null : '${net > 0 ? '+' : ''}${net.toStringAsFixed(0)}/h', bad: net < 0),
        _item('garrison', e.garrison, tr('Garrison', '守軍')),
        _item('soldier', e.escort, tr('Escort', '護衛')),
        _item('parts', e.parts, tr('Parts', '素材')),
      ]),
    );
  }

  Widget _item(String sprite, int value, String label, {String? note, bool bad = false}) => Expanded(
        child: Semantics(
          label: '$label $value',
          excludeSemantics: true,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Sprite(sprite, size: 30),
            const SizedBox(width: 4),
            Flexible(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('$value', style: const TextStyle(fontSize: 17, height: 1.1, fontWeight: FontWeight.w900)),
                Text(
                  note ?? label,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: note == null
                        ? const Color(0xFFCBB98C)
                        : bad
                            ? const Color(0xFFF08C78)
                            : const Color(0xFFB9CF7E),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      );
}

/// Where to go for a quest, if it's about a place.
LatLng? questTarget(GameState g, Quest q) {
  final p = g.position;
  if (p == null || q.isDone(g)) return null;
  LatLng? nearest(Iterable<LatLng> points) {
    LatLng? best;
    for (final c in points) {
      if (best == null || metersBetween(p, c) < metersBetween(p, best)) best = c;
    }
    return best;
  }

  return switch (q) {
    // Beginners are sent to the weakest monster, not the closest.
    Quest.hunt => nearest([
        for (final m in g.monsters)
          if (m.kind.power <= g.monsters.map((m) => m.kind.power).reduce((a, b) => a < b ? a : b)) m.position,
      ]),
    Quest.chests => nearest(g.chests.map((c) => c.position)),
    Quest.tavern => nearest(g.bonusPoints.where(g.bonusReady).map((b) => b.position)),
    _ => null,
  };
}

/// The current goal: what to do, how far along, which way, and the reward.
class QuestCard extends StatelessWidget {
  const QuestCard({super.key, required this.game, required this.quest, required this.onClaim});
  final GameState game;
  final Quest quest;
  final VoidCallback onClaim;

  @override
  Widget build(BuildContext context) {
    final done = quest.isDone(game);
    final target = questTarget(game, quest);
    final p = game.position;
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: done ? const Color(0xFFF0D48A) : GameColors.cream,
      child: Row(children: [
        Sprite(done ? 'trophy' : 'quest', size: 40),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(done ? tr('Done: ${quest.title}', '完成:${quest.title}') : quest.title,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            if (quest.goal > 1 && !done) ...[
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: (quest.progress(game) / quest.goal).clamp(0, 1),
                  minHeight: 8,
                  color: GameColors.green,
                  backgroundColor: GameColors.parchment,
                ),
              ),
            ],
            const SizedBox(height: 2),
            LootRow(rewardLoot(quest.reward), size: 20),
          ]),
        ),
        if (done)
          ChunkyButton(label: tr('Claim', '領取'), onPressed: onClaim, color: GameColors.green, edge: GameColors.greenEdge, foreground: Colors.white)
        else if (target != null && p != null)
          Column(mainAxisSize: MainAxisSize.min, children: [
            Transform.rotate(
              angle: bearingBetween(p, target),
              child: const Icon(Icons.navigation, color: GameColors.red, size: 28),
            ),
            Text('${metersBetween(p, target).round()} m', style: const TextStyle(fontWeight: FontWeight.w800)),
          ]),
      ]),
    );
  }
}

List<(String, String)> rewardLoot(Reward r) => [
      if (r.food > 0) ('food', '+${r.food}'),
      if (r.escort > 0) ('soldier', '+${r.escort}'),
      if (r.garrison > 0) ('garrison', '+${r.garrison}'),
      if (r.parts > 0) ('parts', '+${r.parts}'),
    ];

/// A one-line notice under the quest.
class Notice extends StatelessWidget {
  const Notice({super.key, required this.sprite, required this.text, this.color = GameColors.wood});
  final String sprite;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
        decoration: ShapeDecoration(color: color.withValues(alpha: 0.94), shape: gothicFrame),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Sprite(sprite, size: 26),
          const SizedBox(width: 6),
          Flexible(
            child: Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ]),
      );
}
