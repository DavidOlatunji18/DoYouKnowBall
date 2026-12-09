import 'package:flutter/material.dart';

import '../../live/live_game.dart';
import '../../live/live_models.dart';
import '../../theme.dart';
import '../../widgets/chunky_button.dart';
import '../../widgets/confetti.dart';
import '../../widgets/gold_name.dart';
import 'live_widgets.dart';

/// The end of the game: the top three on a podium (winner crowned, in gold),
/// everyone else below, and how you did.
class PodiumView extends StatelessWidget {
  const PodiumView({super.key, required this.game, required this.onLeave});

  final LiveGame game;
  final VoidCallback onLeave;

  static const _silver = Color(0xFFD9D7E4);
  static const _gold = Color(0xFFFFC83D);
  static const _bronze = Color(0xFFF2B48C);

  @override
  Widget build(BuildContext context) {
    final over = game.gameOver!;
    final standings = over.standings;
    final top = standings.take(3).toList();
    final rest = standings.skip(3).toList();
    final me = standings.where((s) => s.userId == game.myId).firstOrNull;
    final iWon = me != null && me.rank == 1;

    return Stack(
      children: [
        Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                children: [
                  Text(
                    'Final results',
                    textAlign: TextAlign.center,
                    style: funFont(24, weight: 600),
                  ),
                  if (game.room != null)
                    Text(
                      game.room!.categoryName,
                      textAlign: TextAlign.center,
                      style: appFont(12.5, weight: 500, color: AppColors.muted),
                    ),
                  const SizedBox(height: 20),
                  _Podium(
                    top: top,
                    myId: game.myId,
                    colors: const [_gold, _silver, _bronze],
                  ),
                  if (rest.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    for (final s in rest) ...[
                      _RestRow(standing: s, isYou: s.userId == game.myId),
                      const SizedBox(height: 8),
                    ],
                  ],
                  if (me != null) ...[
                    const SizedBox(height: 16),
                    _Summary(me: me, over: over),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: Row(
                children: [
                  Expanded(
                    child: ChunkyButton(
                      label: 'Leave',
                      color: AppColors.card,
                      onPressed: onLeave,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ChunkyButton(
                      label: 'Rematch',
                      onPressed: game.backToLobby,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (iWon)
          const Positioned.fill(child: IgnorePointer(child: Confetti())),
      ],
    );
  }
}

/// 2nd, 1st, 3rd from left to right, 1st tallest.
class _Podium extends StatelessWidget {
  const _Podium({required this.top, required this.myId, required this.colors});

  final List<FinalStanding> top;
  final int? myId;
  final List<Color> colors;

  static const _heights = [118.0, 88.0, 66.0];

  @override
  Widget build(BuildContext context) {
    // Seats in visual order: 2nd, 1st, 3rd.
    final order = [1, 0, 2].where((i) => i < top.length).toList();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final i in order)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: _Step(
                standing: top[i],
                place: i,
                height: _heights[i],
                color: colors[i],
                isYou: top[i].userId == myId,
              ),
            ),
          ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.standing,
    required this.place,
    required this.height,
    required this.color,
    required this.isYou,
  });

  final FinalStanding standing;

  /// 0 for the top seat.
  final int place;
  final double height;
  final Color color;
  final bool isYou;

  @override
  Widget build(BuildContext context) {
    final s = standing;
    final winner = place == 0;
    final nameStyle = appFont(winner ? 15 : 13, weight: winner ? 700 : 600);

    return Semantics(
      label:
          '${ordinal(s.rank)}, ${isYou ? 'you, ' : ''}${s.displayName}, ${s.points} points',
      excludeSemantics: true,
      child: Column(
        children: [
          if (winner) ...[const Crown(width: 38), const SizedBox(height: 4)],
          PlayerAvatar(
            userId: s.userId,
            name: s.displayName,
            size: winner ? 54 : 44,
            isYou: isYou,
            doubleRing: true,
          ),
          const SizedBox(height: 6),
          if (isYou) ...[const YouPill(), const SizedBox(height: 3)],
          winner
              ? GoldName(
                  s.displayName,
                  style: nameStyle,
                  textAlign: TextAlign.center,
                )
              : Text(
                  s.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: nameStyle,
                ),
          Text(
            '${s.points} pts',
            style: appFont(11.5, weight: 500, color: AppColors.muted),
          ),
          const SizedBox(height: 8),
          Container(
            height: height,
            alignment: Alignment.topCenter,
            padding: const EdgeInsets.only(top: 10),
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
              border: Border.all(color: AppColors.ink, width: 2),
              boxShadow: const [
                BoxShadow(color: AppColors.ink, offset: Offset(4, 0)),
              ],
            ),
            child: Text('${s.rank}', style: funFont(26, weight: 600)),
          ),
        ],
      ),
    );
  }
}

class _RestRow extends StatelessWidget {
  const _RestRow({required this.standing, required this.isYou});

  final FinalStanding standing;
  final bool isYou;

  @override
  Widget build(BuildContext context) {
    final s = standing;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: isYou ? youRowColor : AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.ink, width: isYou ? 2.5 : 2),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text('${s.rank}', style: funFont(16, weight: 600)),
          ),
          PlayerAvatar(
            userId: s.userId,
            name: s.displayName,
            size: 30,
            isYou: isYou,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    s.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: appFont(14, weight: isYou ? 700 : 500),
                  ),
                ),
                if (isYou) ...[const SizedBox(width: 6), const YouPill()],
              ],
            ),
          ),
          Text('${s.points} pts', style: appFont(13.5, weight: 600)),
        ],
      ),
    );
  }
}

/// "You finished 2nd of 5", your score, the gap to 1st, and XP earned.
class _Summary extends StatelessWidget {
  const _Summary({required this.me, required this.over});

  final FinalStanding me;
  final GameOver over;

  @override
  Widget build(BuildContext context) {
    final first = over.standings.first;
    final tiedFirst =
        me.rank == 1 && over.standings.where((s) => s.rank == 1).length > 1;
    final runnerUp = over.standings.where((s) => s.rank > 1).firstOrNull;

    final headline = me.rank == 1
        ? (tiedFirst ? 'You tied for 1st!' : 'You won!')
        : 'You finished ${ordinal(me.rank)} of ${over.standings.length}';
    final gap = me.rank == 1
        ? (runnerUp == null || tiedFirst
              ? null
              : '${me.points - runnerUp.points} pts ahead of 2nd')
        : '${first.points - me.points} pts behind 1st';

    return LiveCard(
      color: AppColors.cream,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(headline, style: appFont(15, weight: 600)),
                const SizedBox(height: 2),
                Text(
                  ['${me.correct} of ${over.total} correct', ?gap].join(' · '),
                  style: appFont(12.5, weight: 500, color: AppColors.muted),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.green,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.ink, width: 2),
            ),
            child: Text('+${me.xpEarned} XP', style: appFont(13, weight: 700)),
          ),
        ],
      ),
    );
  }
}
