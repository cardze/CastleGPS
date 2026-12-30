import '../l10n.dart';
import 'castle.dart';
import 'game_state.dart';

/// What finishing a quest pays out.
class Reward {
  const Reward({this.food = 0, this.escort = 0, this.garrison = 0, this.parts = 0});
  final int food;
  final int escort;
  final int garrison;
  final int parts;
}

/// Goals that lead a new player through the game, in the order they're shown.
enum Quest {
  hunt(Reward(food: 10, escort: 1)),
  castle(Reward(food: 10)),
  wall(Reward(escort: 2, garrison: 2)),
  chests(Reward(food: 15)),
  tavern(Reward(parts: 2)),
  siege(Reward(garrison: 3)),
  fortify(Reward(food: 30)),
  army(Reward(escort: 3)),
  walk(Reward(food: 40, parts: 3));

  const Quest(this.reward);
  final Reward reward;

  String get title => switch (this) {
        hunt => tr('Defeat a monster', '打倒一隻怪物'),
        castle => tr('Raise your first castle', '建立第一座城堡'),
        wall => tr('Walk a wall around it', '繞城堡走一圈,築起城牆'),
        chests => tr('Open 3 treasure chests', '打開 3 個寶箱'),
        tavern => tr('Visit a tavern', '走進一家酒館'),
        siege => tr('Hold off a siege', '守住一次攻城'),
        fortify => tr('Fortify your walls', '強化一次城牆'),
        army => tr('Own a farm and a barracks', '同時擁有農田和軍營'),
        walk => tr('Walk 3 km', '累積走 3 公里'),
      };

  double get goal => switch (this) { chests => 3, walk => 3000, _ => 1 };

  double progress(GameState g) => switch (this) {
        hunt => g.stats.huntsWon.toDouble(),
        castle => g.castles.isEmpty ? 0 : 1,
        wall => g.castles.any((c) => c.hasWall) ? 1 : 0,
        chests => g.stats.chestsOpened.toDouble(),
        tavern => g.bonusCollectedAt.isEmpty ? 0 : 1,
        siege => g.stats.siegesHeld.toDouble(),
        fortify => g.stats.fortified.toDouble(),
        army => RegionType.values.every((t) => g.liveCastles.any((c) => c.type == t)) ? 1 : 0,
        walk => g.stats.metersWalked,
      };

  bool isDone(GameState g) => progress(g) >= goal;

  /// Whether it can be done here and now, so it never blocks the next one.
  bool isAvailable(GameState g) => switch (this) {
        tavern => isDone(g) || g.bonusPoints.isNotEmpty,
        siege || fortify => isDone(g) || g.liveCastles.isNotEmpty,
        _ => true,
      };
}

/// Lifetime counts that quests look at.
class Stats {
  int huntsWon = 0;
  int chestsOpened = 0;
  int siegesHeld = 0;
  int fortified = 0;
  double metersWalked = 0;

  Map<String, dynamic> toJson() => {
        'huntsWon': huntsWon,
        'chestsOpened': chestsOpened,
        'siegesHeld': siegesHeld,
        'fortified': fortified,
        'metersWalked': metersWalked,
      };

  void read(Map<String, dynamic> json) {
    huntsWon = json['huntsWon'] as int? ?? 0;
    chestsOpened = json['chestsOpened'] as int? ?? 0;
    siegesHeld = json['siegesHeld'] as int? ?? 0;
    fortified = json['fortified'] as int? ?? 0;
    metersWalked = (json['metersWalked'] as num?)?.toDouble() ?? 0;
  }
}
