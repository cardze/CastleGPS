import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game/combat.dart';
import '../game/game_state.dart';
import '../l10n.dart';
import 'theme.dart';

/// The fight screen: size up the monster, then watch the clash and the result.
Future<void> showBattle(BuildContext context, GameState game, WildMonster monster) => showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: const Color(0xCC2A1A10),
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.all(16),
        child: _Battle(game: game, monster: monster),
      ),
    );

class _Battle extends StatefulWidget {
  const _Battle({required this.game, required this.monster});
  final GameState game;
  final WildMonster monster;

  @override
  State<_Battle> createState() => _BattleState();
}

class _BattleState extends State<_Battle> with SingleTickerProviderStateMixin {
  static const _blows = 3;
  late final _clash = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));
  late final int _escort = widget.game.economy.escort;
  late final double _odds = huntOdds(widget.monster.kind, _escort, widget.game.combatRules);
  HuntOutcome? _outcome;

  @override
  void dispose() {
    _clash.dispose();
    super.dispose();
  }

  Future<void> _fight() async {
    await _clash.forward().orCancel.catchError((_) {});
    if (!mounted) return;
    final outcome = widget.game.hunt(widget.monster);
    // Walked out of range meanwhile: the map explains it.
    if (outcome == null) return Navigator.pop(context);
    setState(() => _outcome = outcome);
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.monster.kind;
    final outcome = _outcome;
    final rules = widget.game.combatRules;
    final power = rules.heroPower + _escort * rules.escortPower;
    return Panel(
      padding: const EdgeInsets.all(16),
      child: AnimatedBuilder(
        animation: _clash,
        builder: (context, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              outcome == null
                  ? kind.label
                  : outcome.won
                      ? tr('${kind.label} defeated!', '打倒${kind.label}!')
                      : tr('Retreat!', '撤退!'),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
            _arena(kind),
            const SizedBox(height: 12),
            if (outcome == null) ...[
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(tr('You ${power.round()}', '我方 ${power.round()}'),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                Text('${kind.label} ${kind.power.round()}',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: _odds,
                  minHeight: 14,
                  color: oddsColor(_odds),
                  backgroundColor: GameColors.parchment,
                ),
              ),
              const SizedBox(height: 4),
              Text(tr('Chance to win: ${(_odds * 100).round()}%', '勝算 ${(_odds * 100).round()}%'),
                  style: TextStyle(fontWeight: FontWeight.w800, color: oddsColor(_odds))),
              if (_odds < 0.5) Text(tr('Bring more escorts to raise it.', '多帶幾名護衛可以提高勝算。')),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: ChunkyButton(
                    label: tr('Leave', '離開'),
                    color: GameColors.cream,
                    edge: GameColors.woodLight,
                    onPressed: _clash.isAnimating ? null : () => Navigator.pop(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ChunkyButton(
                    label: tr('Fight!', '開戰!'),
                    sprite: 'swords',
                    color: GameColors.red,
                    edge: GameColors.redEdge,
                    foreground: Colors.white,
                    onPressed: _clash.isAnimating ? null : _fight,
                  ),
                ),
              ]),
            ] else ...[
              if (outcome.won)
                LootRow([('parts', '+${outcome.partsGained}')], size: 44)
              else
                Text(tr('It was too strong this time.', '這次牠太強了,下次多帶點人。')),
              if (outcome.escortsLost > 0)
                Text(tr('Escorts lost: ${outcome.escortsLost}', '損失護衛:${outcome.escortsLost} 名')),
              const SizedBox(height: 16),
              ChunkyButton(
                label: outcome.won ? tr('Collect', '收下戰利品') : 'OK',
                expand: true,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _arena(MonsterKind kind) {
    final t = _clash.value * _blows;
    final running = _clash.isAnimating;
    // Both sides lunge to the middle once per blow and shake on impact.
    final lunge = running ? math.sin((t % 1) * math.pi) : 0.0;
    final hit = running && lunge > 0.85;
    final shake = hit ? math.sin(t * 90) * 4 : 0.0;
    final outcome = _outcome;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: CustomPaint(
        painter: const _Dusk(),
        child: SizedBox(
          height: 230,
        child: Transform.translate(
          offset: Offset(shake, 0),
          child: Stack(alignment: Alignment.center, children: [
            Align(
              alignment: Alignment(-0.9 + lunge * 0.55, 0.8),
              child: SizedBox(
                width: 160,
                height: 150,
                child: Stack(alignment: Alignment.bottomCenter, children: [
                  for (var i = 0; i < math.min(4, _escort); i++)
                    Positioned(left: i * 34, bottom: i.isEven ? 62 : 50, child: const Sprite('soldier', size: 58)),
                  Sprite('hero', size: 112, faded: outcome != null && !outcome.won),
                ]),
              ),
            ),
            Align(
              alignment: Alignment(0.9 - lunge * 0.55, 0.8),
              child: Transform.rotate(
                angle: outcome?.won ?? false ? 1.4 : 0,
                child: Sprite(monsterSprite(kind),
                    size: 112 + math.min(40, kind.power / 2.5), faded: outcome?.won ?? false),
              ),
            ),
            if (hit) const Sprite('impact', size: 120),
            if (outcome != null)
              Align(alignment: Alignment.topCenter, child: Sprite(outcome.won ? 'trophy' : 'skull', size: 84)),
          ]),
        ),
        ),
      ),
    );
  }
}

/// The field the fight happens on: a red dusk, a ruined abbey and dark hills.
class _Dusk extends CustomPainter {
  const _Dusk();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final all = Offset.zero & size;
    canvas.drawRect(
        all,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0, 0.4, 0.72],
            colors: [Color(0xFF26233D), Color(0xFF7C3B45), Color(0xFFE0A25A)],
          ).createShader(all));
    canvas.drawCircle(Offset(w * 0.5, h * 0.42), h * 0.2, Paint()..color = const Color(0xFFF6D9A0));

    void hill(double x, double top, double rx, Color color) => canvas.drawOval(
        Rect.fromCenter(center: Offset(w * x, h * (top + 0.5)), width: w * rx, height: h), Paint()..color = color);
    hill(0.1, 0.5, 1.1, const Color(0xFF6B3A40));
    hill(0.95, 0.48, 1, const Color(0xFF5B3440));

    // Abbey: two towers, a gable and lancet windows against the sun.
    final stone = Paint()..color = const Color(0xFF33202B);
    void tower(double x, double top, double tw) {
      canvas.drawRect(Rect.fromLTRB(w * x, h * top, w * (x + tw), h * 0.7), stone);
      canvas.drawPath(
          Path()
            ..moveTo(w * (x - 0.008), h * top)
            ..lineTo(w * (x + tw / 2), h * (top - 0.2))
            ..lineTo(w * (x + tw + 0.008), h * top)
            ..close(),
          stone);
    }

    tower(0.4, 0.34, 0.05);
    tower(0.55, 0.34, 0.05);
    tower(0.68, 0.46, 0.03);
    canvas.drawPath(
        Path()
          ..moveTo(w * 0.44, h * 0.7)
          ..lineTo(w * 0.44, h * 0.44)
          ..lineTo(w * 0.5, h * 0.3)
          ..lineTo(w * 0.56, h * 0.44)
          ..lineTo(w * 0.71, h * 0.5)
          ..lineTo(w * 0.71, h * 0.7)
          ..close(),
        stone);
    final light = Paint()..color = const Color(0xFFF2C06A);
    canvas.drawCircle(Offset(w * 0.5, h * 0.45), h * 0.035, light);
    for (final x in const [0.425, 0.575, 0.625, 0.66]) {
      final c = Offset(w * x, h * 0.54);
      canvas.drawPath(
          Path()
            ..moveTo(c.dx - w * 0.008, c.dy + h * 0.05)
            ..lineTo(c.dx - w * 0.008, c.dy)
            ..lineTo(c.dx, c.dy - h * 0.035)
            ..lineTo(c.dx + w * 0.008, c.dy)
            ..lineTo(c.dx + w * 0.008, c.dy + h * 0.05)
            ..close(),
          light);
    }
    hill(0.5, 0.64, 2.6, const Color(0xFF4A3A2C));
    hill(0.5, 0.8, 3, const Color(0xFF33281F));
  }

  @override
  bool shouldRepaint(_Dusk old) => false;
}
