import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../live/live_game.dart';
import '../../live/live_models.dart';
import '../../theme.dart';
import 'live_widgets.dart';

/// After each question: were you right, how the room answered, and the
/// standings so far, then a short countdown to the next question.
class StandingsView extends StatelessWidget {
  const StandingsView({super.key, required this.game});

  final LiveGame game;

  @override
  Widget build(BuildContext context) {
    final result = game.result!;
    final question = game.question;
    final me = result.standings.where((s) => s.userId == game.myId).firstOrNull;
    final answer = question == null
        ? null
        : question.options[result.correctIndex];

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
            children: [
              Text(
                'Question ${result.number} of ${result.total}',
                style: appFont(13, weight: 500, color: AppColors.muted),
              ),
              const SizedBox(height: 10),
              _Banner(me: me, answer: answer, took: game.myAnswerAfter),
              const SizedBox(height: 16),
              _RoomPicks(result: result, options: question?.options),
              const SizedBox(height: 20),
              Text('Standings', style: appFont(15, weight: 600)),
              const SizedBox(height: 10),
              for (final s in result.standings) ...[
                _StandingRow(standing: s, isYou: s.userId == game.myId),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: _NextIn(
            key: ValueKey(result.number),
            duration: result.nextIn,
            label: result.isLast ? 'Final results in' : 'Next question in',
          ),
        ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.me, required this.answer, required this.took});

  final LiveStanding? me;
  final String? answer;
  final Duration? took;

  @override
  Widget build(BuildContext context) {
    final answered = me?.selectedIndex != null;
    final correct = me?.correct ?? false;
    final title = correct
        ? 'Correct! +${me!.gained}'
        : answered
        ? 'Not quite'
        : "Time's up";
    final seconds = took == null
        ? null
        : (took!.inMilliseconds / 1000).toStringAsFixed(1);
    final detail = [
      if (answer != null) correct ? answer! : 'Answer: $answer',
      if (correct && seconds != null) 'you answered in ${seconds}s',
    ].join(' · ');

    return Semantics(
      liveRegion: true,
      child: LiveCard(
        color: correct ? AppColors.green : AppColors.dangerSoft,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            Icon(
              correct ? Icons.check_circle_rounded : Icons.cancel_rounded,
              color: AppColors.ink,
              size: 26,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: funFont(20, weight: 600)),
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      style: appFont(12.5, weight: 500, height: 1.3),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A bar per answer showing how many players picked it, with a check on the
/// right one.
class _RoomPicks extends StatelessWidget {
  const _RoomPicks({required this.result, required this.options});

  final QuestionResult result;
  final List<String>? options;

  @override
  Widget build(BuildContext context) {
    final most = math.max(1, result.picks.fold<int>(0, math.max));
    return LiveCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('How the room answered', style: appFont(13.5, weight: 600)),
          const SizedBox(height: 12),
          for (var i = 0; i < result.picks.length; i++) ...[
            Semantics(
              label:
                  '${String.fromCharCode(65 + i)}${options == null ? '' : ', ${options![i]}'}: '
                  '${result.picks[i]} picked${i == result.correctIndex ? ', correct answer' : ''}',
              excludeSemantics: true,
              child: Row(
                children: [
                  AnswerLetter(i, size: 24, dimmed: i != result.correctIndex),
                  const SizedBox(width: 10),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) => Align(
                        alignment: Alignment.centerLeft,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(
                            begin: MediaQuery.disableAnimationsOf(context)
                                ? 1
                                : 0,
                            end: 1,
                          ),
                          duration: const Duration(milliseconds: 500),
                          curve: Curves.easeOutCubic,
                          builder: (context, t, _) => Container(
                            height: 14,
                            width: math.max(
                              6,
                              box.maxWidth * t * result.picks[i] / most,
                            ),
                            decoration: BoxDecoration(
                              color: i == result.correctIndex
                                  ? AppColors.green
                                  : AppColors.background,
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(
                                color: AppColors.ink,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 18,
                    child: Text(
                      '${result.picks[i]}',
                      textAlign: TextAlign.end,
                      style: appFont(13, weight: 600),
                    ),
                  ),
                  SizedBox(
                    width: 22,
                    child: i == result.correctIndex
                        ? const Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: AppColors.correctMark,
                          )
                        : null,
                  ),
                ],
              ),
            ),
            if (i < result.picks.length - 1) const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _StandingRow extends StatelessWidget {
  const _StandingRow({required this.standing, required this.isYou});

  final LiveStanding standing;
  final bool isYou;

  @override
  Widget build(BuildContext context) {
    final s = standing;
    final move = s.movement;

    return Semantics(
      label:
          '${ordinal(s.rank)}, ${isYou ? 'you' : s.displayName}, ${s.points} points'
          '${s.gained > 0 ? ', plus ${s.gained}' : ''}'
          '${move > 0
              ? ', up $move'
              : move < 0
              ? ', down ${-move}'
              : ''}',
      excludeSemantics: true,
      child: Container(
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
            SizedBox(
              width: 40,
              child: s.gained > 0
                  ? Text(
                      '+${s.gained}',
                      textAlign: TextAlign.end,
                      style: appFont(
                        12,
                        weight: 600,
                        color: AppColors.correctMark,
                      ),
                    )
                  : null,
            ),
            SizedBox(
              width: 44,
              child: Text(
                '${s.points}',
                textAlign: TextAlign.end,
                style: appFont(14, weight: 600),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 16,
              child: move > 0
                  ? const Icon(
                      Icons.arrow_drop_up_rounded,
                      color: AppColors.correctMark,
                      size: 22,
                    )
                  : move < 0
                  ? const Icon(
                      Icons.arrow_drop_down_rounded,
                      color: AppColors.danger,
                      size: 22,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// "Next question in 4…" with a bar that drains.
class _NextIn extends StatefulWidget {
  const _NextIn({super.key, required this.duration, required this.label});

  final Duration duration;
  final String label;

  @override
  State<_NextIn> createState() => _NextInState();
}

class _NextInState extends State<_NextIn> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..forward();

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
        final left = 1 - _controller.value;
        final seconds = (left * widget.duration.inMilliseconds / 1000).ceil();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${widget.label} ${math.max(seconds, 1)}…',
              textAlign: TextAlign.center,
              style: appFont(13, weight: 500, color: AppColors.muted),
            ),
            const SizedBox(height: 8),
            ExcludeSemantics(
              child: Container(
                height: 6,
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: AppColors.ink, width: 1.5),
                ),
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: left,
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.ink,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
