import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/rank_badges.dart';

/// Light green behind the player's own row.
const youRowColor = Color(0xFFE6FFF2);

/// A player's round badge: their initial on a color picked from their id, so
/// everyone keeps the same color all game.
class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({
    super.key,
    required this.userId,
    required this.name,
    this.size = 34,
    this.isYou = false,
    this.doubleRing = false,
    this.dimmed = false,
  });

  final int userId;
  final String name;
  final double size;

  /// Adds a green ring so the player can find themselves.
  final bool isYou;

  /// A thicker double green ring when it's you, for the podium.
  final bool doubleRing;
  final bool dimmed;

  static const _colors = [
    Color(0xFFFFD60A),
    Color(0xFF3A86FF),
    Color(0xFFFF8A3D),
    Color(0xFFFF5FA2),
    Color(0xFFB794F6),
    Color(0xFF4FD1C5),
    Color(0xFFF6AD55),
    Color(0xFF9AE6B4),
  ];

  static Color colorFor(int userId) => _colors[userId % _colors.length];

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty
        ? '?'
        : name.trim().characters.first.toUpperCase();
    Widget avatar = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colorFor(userId).withValues(alpha: dimmed ? 0.45 : 1),
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.ink, width: 2),
      ),
      child: Text(initial, style: funFont(size * 0.42, weight: 600)),
    );
    // Everyone gets the ring's space (see-through unless it's you), so names
    // and columns line up from row to row.
    avatar = Container(
      padding: EdgeInsets.all(doubleRing ? 2 : 2.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isYou ? AppColors.green : Colors.transparent,
          width: 2.5,
        ),
      ),
      child: avatar,
    );
    if (doubleRing) {
      avatar = Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: isYou ? AppColors.correctMark : Colors.transparent,
            width: 2,
          ),
        ),
        child: avatar,
      );
    }
    return ExcludeSemantics(child: avatar);
  }
}

/// The black "YOU" pill with green text.
class YouPill extends StatelessWidget {
  const YouPill({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        'YOU',
        style: appFont(
          9.5,
          weight: 700,
          color: AppColors.green,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

/// A small outlined tag, e.g. "HOST".
class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, this.color = AppColors.green});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.ink, width: 1.5),
      ),
      child: Text(label, style: appFont(9.5, weight: 700, letterSpacing: 0.6)),
    );
  }
}

/// A plain white card in the sticker style, not tappable.
class LiveCard extends StatelessWidget {
  const LiveCard({
    super.key,
    required this.child,
    this.color = AppColors.card,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.ink, width: 2),
        boxShadow: const [
          BoxShadow(color: AppColors.ink, offset: Offset(4, 4)),
        ],
      ),
      child: child,
    );
  }
}

/// The A-D letter on its color, as on the answer buttons.
class AnswerLetter extends StatelessWidget {
  const AnswerLetter(
    this.index, {
    super.key,
    this.size = 30,
    this.dimmed = false,
  });

  final int index;
  final double size;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.answerLetters[index].withValues(
          alpha: dimmed ? 0.4 : 1,
        ),
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: AppColors.ink, width: 2),
      ),
      child: Text(
        String.fromCharCode(65 + index),
        style: appFont(size * 0.46, weight: 700),
      ),
    );
  }
}

/// 1st, 2nd, 3rd, 4th...
String ordinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

/// A gold crown with a shine sweeping across it, for the winner.
class Crown extends StatelessWidget {
  const Crown({super.key, this.width = 40});

  final double width;

  @override
  Widget build(BuildContext context) {
    final size = Size(width, width * 0.72);
    return ExcludeSemantics(
      child: Sheen(
        clipper: _CrownClipper(),
        child: CustomPaint(size: size, painter: _CrownPainter()),
      ),
    );
  }
}

Path _crownPath(Size s) {
  final w = s.width;
  final h = s.height;
  return Path()
    ..moveTo(w * 0.06, h * 0.30)
    ..lineTo(w * 0.30, h * 0.55)
    ..lineTo(w * 0.50, h * 0.08)
    ..lineTo(w * 0.70, h * 0.55)
    ..lineTo(w * 0.94, h * 0.30)
    ..lineTo(w * 0.84, h * 0.92)
    ..lineTo(w * 0.16, h * 0.92)
    ..close();
}

class _CrownClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => _crownPath(size);

  @override
  bool shouldReclip(_CrownClipper oldClipper) => false;
}

class _CrownPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = _crownPath(size);
    canvas.drawPath(path, Paint()..color = const Color(0xFFFFC83D));
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    final jewel = Paint()..color = AppColors.ink;
    final r = size.width * 0.045;
    canvas.drawCircle(Offset(size.width * 0.06, size.height * 0.30), r, jewel);
    canvas.drawCircle(Offset(size.width * 0.50, size.height * 0.08), r, jewel);
    canvas.drawCircle(Offset(size.width * 0.94, size.height * 0.30), r, jewel);
  }

  @override
  bool shouldRepaint(_CrownPainter oldDelegate) => false;
}
