import 'package:flutter/material.dart';

import '../game/castle.dart';
import '../game/combat.dart';

/// The game's look: cream parchment, dark wood outlines, chunky gold buttons.
abstract final class GameColors {
  static const cream = Color(0xFFFFF6DF);
  static const parchment = Color(0xFFF6E3B5);
  static const wood = Color(0xFF5B3A26);
  static const woodLight = Color(0xFF8B6244);
  static const gold = Color(0xFFFFC53D);
  static const goldEdge = Color(0xFFC98313);
  static const green = Color(0xFF6CBF45);
  static const greenEdge = Color(0xFF3F8428);
  static const red = Color(0xFFE5533D);
  static const redEdge = Color(0xFF9E2F20);
  static const blue = Color(0xFF3D9BE0);
  static const blueEdge = Color(0xFF22689E);
}

ThemeData gameTheme() {
  final base = ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: GameColors.goldEdge,
      surface: GameColors.cream,
      onSurface: GameColors.wood,
    ),
    useMaterial3: true,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: GameColors.wood, displayColor: GameColors.wood),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: GameColors.wood,
      contentTextStyle: TextStyle(color: GameColors.cream, fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(14))),
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: GameColors.cream),
  );
}

/// One of the pictures in assets/sprites.
class Sprite extends StatelessWidget {
  const Sprite(this.name, {super.key, this.size = 24, this.faded = false});
  final String name;
  final double size;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      'assets/sprites/$name.webp',
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
    return faded
        ? Opacity(
            opacity: 0.55,
            child: ColorFiltered(
              // A matrix, not a blend: blending would also paint the empty corners.
              colorFilter: const ColorFilter.matrix([
                0.3, 0.6, 0.1, 0, 0, //
                0.3, 0.6, 0.1, 0, 0,
                0.3, 0.6, 0.1, 0, 0,
                0, 0, 0, 1, 0,
              ]),
              child: image,
            ),
          )
        : image;
  }
}

String monsterSprite(MonsterKind k) => switch (k.name) {
      'Goblin' => 'goblin',
      'Wolf pack' => 'wolf',
      'Ogre' => 'ogre',
      _ => 'wyvern',
    };

String regionSprite(RegionType t) => switch (t) {
      RegionType.farming => 'farm',
      RegionType.military => 'swords',
    };

Color regionColor(RegionType t) => switch (t) {
      RegionType.farming => GameColors.green,
      RegionType.military => GameColors.red,
    };

/// Green when a fight is safe, gold when it's a gamble, red when it's not.
Color oddsColor(double odds) => odds >= 0.75
    ? GameColors.green
    : odds >= 0.35
        ? GameColors.goldEdge
        : GameColors.red;

/// A parchment card with a wooden frame.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(12), this.color = GameColors.cream});
  final Widget child;
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: GameColors.wood, width: 2.5),
          boxShadow: const [BoxShadow(color: Color(0x55402A10), offset: Offset(0, 4))],
        ),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: GameColors.wood),
          child: child,
        ),
      );
}

/// A thick button that sinks when pressed.
class ChunkyButton extends StatefulWidget {
  const ChunkyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.sprite,
    this.color = GameColors.gold,
    this.edge = GameColors.goldEdge,
    this.foreground = GameColors.wood,
    this.expand = false,
  });

  final String label;
  final String? sprite;
  final VoidCallback? onPressed;
  final Color color;
  final Color edge;
  final Color foreground;
  final bool expand;

  @override
  State<ChunkyButton> createState() => _ChunkyButtonState();
}

class _ChunkyButtonState extends State<ChunkyButton> {
  bool _down = false;

  void _set(bool v) => setState(() => _down = v);

  @override
  Widget build(BuildContext context) {
    final on = widget.onPressed != null;
    final press = _down && on ? 4.0 : 0.0;
    return Semantics(
      button: true,
      enabled: on,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onPressed,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: on ? (_) => _set(true) : null,
        onTapUp: on ? (_) => _set(false) : null,
        onTapCancel: on ? () => _set(false) : null,
        onTap: widget.onPressed,
        child: Container(
          margin: EdgeInsets.only(top: press, bottom: 5 - press),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          constraints: const BoxConstraints(minHeight: 48),
          decoration: BoxDecoration(
            color: on ? widget.color : const Color(0xFFD9CDB4),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: GameColors.wood, width: 2.5),
            boxShadow: [BoxShadow(color: on ? widget.edge : const Color(0xFF9D917A), offset: Offset(0, 5 - press))],
          ),
          child: Row(
            mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.sprite != null) ...[
                Sprite(widget.sprite!, size: 28, faded: !on),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  widget.label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    color: on ? widget.foreground : const Color(0xFF8C7F68),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small round button for the edge of the screen.
class RoundButton extends StatelessWidget {
  const RoundButton({super.key, required this.icon, required this.tooltip, required this.onPressed, this.active = false});
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: active ? GameColors.gold : GameColors.cream,
          shape: const CircleBorder(side: BorderSide(color: GameColors.wood, width: 2.5)),
          elevation: 3,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: SizedBox.square(dimension: 48, child: Icon(icon, color: GameColors.wood)),
          ),
        ),
      );
}

/// White text with a dark outline, readable on top of the map.
class OutlinedLabel extends StatelessWidget {
  const OutlinedLabel(this.text, {super.key, this.size = 13, this.color = Colors.white});
  final String text;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    TextStyle style(Paint? stroke) => TextStyle(
          fontSize: size,
          height: 1.2,
          fontWeight: FontWeight.w800,
          foreground: stroke,
          color: stroke == null ? color : null,
        );
    Widget line(TextStyle s) =>
        Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: s);
    return Stack(children: [
      ExcludeSemantics(
        child: line(style(Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..strokeJoin = StrokeJoin.round
          ..color = GameColors.wood)),
      ),
      line(style(null)),
    ]);
  }
}

/// A picture, a headline and one button: used for everything worth stopping for.
Future<void> showGameDialog(
  BuildContext context, {
  required String sprite,
  required String title,
  required String body,
  List<(String, String)> loot = const [],
}) =>
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: Panel(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Sprite(sprite, size: 96),
              const SizedBox(height: 8),
              Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text(body, textAlign: TextAlign.center),
              if (loot.isNotEmpty) ...[const SizedBox(height: 12), LootRow(loot)],
              const SizedBox(height: 16),
              ChunkyButton(label: 'OK', onPressed: () => Navigator.pop(context), expand: true),
            ],
          ),
        ),
      ),
    );

/// What was won, as (sprite, amount) pairs.
class LootRow extends StatelessWidget {
  const LootRow(this.loot, {super.key, this.size = 32});
  final List<(String, String)> loot;
  final double size;

  @override
  Widget build(BuildContext context) => Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        children: [
          for (final (sprite, amount) in loot)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Sprite(sprite, size: size),
              const SizedBox(width: 2),
              Text(amount, style: TextStyle(fontSize: size * 0.55, fontWeight: FontWeight.w900)),
            ]),
        ],
      );
}
