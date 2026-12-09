import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../live/live_game.dart';
import '../../live/live_models.dart';
import '../../theme.dart';
import '../../widgets/circle_back_button.dart';
import 'live_widgets.dart';

/// One question, live: the clock, the four answers, and who has locked in.
/// Nobody sees anyone's pick until time's up.
class QuestionView extends StatelessWidget {
  const QuestionView({super.key, required this.game, required this.onLeave});

  final LiveGame game;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final question = game.question!;
    final room = game.room!;
    final pick = game.myPick;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Row(
            children: [
              CircleBackButton(onTap: onLeave),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Question ${question.number} of ${question.total}',
                      style: appFont(14, weight: 600),
                    ),
                    Text(
                      room.categoryName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: appFont(12, weight: 500, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              _Clock(
                key: ValueKey(question.number),
                endsAt: game.questionEndsAt!,
                limit: question.timeLimit,
                full: Duration(seconds: room.secondsPerQuestion),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: _Clock(
            key: ValueKey('bar-${question.number}'),
            endsAt: game.questionEndsAt!,
            limit: question.timeLimit,
            full: Duration(seconds: room.secondsPerQuestion),
            bar: true,
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
                decoration: BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: AppColors.ink, width: 2),
                  boxShadow: const [
                    BoxShadow(color: AppColors.ink, offset: Offset(4, 4)),
                  ],
                ),
                child: Text(
                  question.text,
                  style: appFont(17, weight: 600, height: 1.35),
                ),
              ),
              const SizedBox(height: 18),
              for (var i = 0; i < question.options.length; i++) ...[
                _LiveAnswer(
                  index: i,
                  text: question.options[i],
                  picked: pick == i,
                  dimmed: pick != null && pick != i,
                  onTap: pick == null ? () => game.answer(i) : null,
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
          child: _WhoAnswered(game: game),
        ),
      ],
    );
  }
}

/// Seconds left in a ring, plus a slim bar under the header that drains.
class _Clock extends StatefulWidget {
  const _Clock({
    super.key,
    required this.endsAt,
    required this.limit,
    required this.full,
    this.bar = false,
  });

  final DateTime endsAt;

  /// Draw as a slim draining bar instead of the ring.
  final bool bar;

  /// Time this device was given; shorter than [full] after a rejoin.
  final Duration limit;
  final Duration full;

  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.full,
  );

  @override
  void initState() {
    super.initState();
    final left = widget.endsAt.difference(DateTime.now());
    final fullMs = widget.full.inMilliseconds;
    _controller.value = fullMs == 0
        ? 1
        : (1 - left.inMilliseconds / fullMs).clamp(0.0, 1.0);
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final fraction = 1 - _controller.value;
        final seconds = (fraction * widget.full.inMilliseconds / 1000).ceil();
        final urgent = seconds <= 5;
        if (widget.bar) {
          return ExcludeSemantics(
            child: Container(
              width: double.infinity,
              height: 8,
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: AppColors.ink, width: 1.5),
              ),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: fraction,
                child: Container(
                  decoration: BoxDecoration(
                    color: urgent ? AppColors.danger : AppColors.green,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
            ),
          );
        }
        return Semantics(
          label: '$seconds seconds left',
          excludeSemantics: true,
          child: SizedBox(
            width: 50,
            height: 50,
            child: CustomPaint(
              painter: _RingPainter(
                fraction: fraction,
                color: urgent ? AppColors.danger : AppColors.green,
              ),
              child: Center(
                child: Text(
                  '$seconds',
                  style: funFont(
                    18,
                    weight: 600,
                    color: urgent ? AppColors.danger : AppColors.ink,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.fraction, required this.color});

  final double fraction;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 3;
    canvas.drawCircle(center, radius + 2, Paint()..color = AppColors.card);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius - 1.5),
      -math.pi / 2,
      math.pi * 2 * fraction,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      center,
      radius + 2,
      Paint()
        ..color = AppColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction || old.color != color;
}

class _LiveAnswer extends StatelessWidget {
  const _LiveAnswer({
    required this.index,
    required this.text,
    required this.picked,
    required this.dimmed,
    required this.onTap,
  });

  final int index;
  final String text;
  final bool picked;
  final bool dimmed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final letter = String.fromCharCode(65 + index);
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: picked,
      label: '$letter: $text${picked ? ', locked in' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.mediumImpact();
                onTap!();
              },
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: dimmed ? 0.45 : 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
            transform: Matrix4.translationValues(
              picked ? 3 : 0,
              picked ? 3 : 0,
              0,
            ),
            decoration: BoxDecoration(
              color: picked ? AppColors.cream : AppColors.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.ink, width: picked ? 2.5 : 2),
              boxShadow: [
                BoxShadow(
                  color: AppColors.ink,
                  offset: picked ? const Offset(1, 1) : const Offset(4, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                AnswerLetter(index),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: appFont(14.5, weight: 500, height: 1.3),
                  ),
                ),
                if (picked) ...[
                  const SizedBox(width: 8),
                  const Tag('LOCKED IN'),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Waiting for 2 more…" with a check on each player who has answered.
class _WhoAnswered extends StatelessWidget {
  const _WhoAnswered({required this.game});

  final LiveGame game;

  @override
  Widget build(BuildContext context) {
    final players = game.room!.players.where((p) => p.connected).toList();
    final answered = players
        .where((p) => game.answered.contains(p.userId))
        .length;
    final waiting = math.max(0, players.length - answered);

    return LiveCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  waiting == 0
                      ? 'Everyone has answered'
                      : 'Waiting for $waiting more…',
                  style: appFont(13.5, weight: 600),
                ),
              ),
              Text(
                '$answered of ${players.length} answered',
                style: appFont(12, weight: 500, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in players)
                _AnsweredAvatar(
                  player: p,
                  done: game.answered.contains(p.userId),
                  isYou: p.userId == game.myId,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            "Faster right answers score more. Nobody sees picks until time's up.",
            style: appFont(
              11.5,
              weight: 500,
              color: AppColors.muted,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

class _AnsweredAvatar extends StatelessWidget {
  const _AnsweredAvatar({
    required this.player,
    required this.done,
    required this.isYou,
  });

  final RoomPlayer player;
  final bool done;
  final bool isYou;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${player.displayName}${done ? ' answered' : ' still thinking'}',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          PlayerAvatar(
            userId: player.userId,
            name: player.displayName,
            size: 30,
            isYou: isYou,
            dimmed: !done,
          ),
          if (done)
            Positioned(
              right: -3,
              bottom: -3,
              child: Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: AppColors.green,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.ink, width: 1.5),
                ),
                child: const Icon(
                  Icons.check_rounded,
                  size: 11,
                  color: AppColors.ink,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
