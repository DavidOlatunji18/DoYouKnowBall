import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../live/live_game.dart';
import '../theme.dart';
import '../widgets/chunky_button.dart';
import 'live/lobby_view.dart';
import 'live/podium_view.dart';
import 'live/question_view.dart';
import 'live/standings_view.dart';

/// A live head-to-head room, full screen. Shows whichever part of the game the
/// server says is happening: the lobby, a question, the standings after it, or
/// the final podium.
class LiveRoomScreen extends StatefulWidget {
  const LiveRoomScreen({super.key});

  @override
  State<LiveRoomScreen> createState() => _LiveRoomScreenState();
}

class _LiveRoomScreenState extends State<LiveRoomScreen> {
  late final LiveGame _game = context.read<LiveGame>();
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _game.addListener(_onChange);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onChange());
  }

  @override
  void dispose() {
    _game.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    final error = _game.error;
    if (error != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              error,
              style: appFont(13.5, weight: 500, color: AppColors.card),
            ),
            backgroundColor: AppColors.ink,
            behavior: SnackBarBehavior.floating,
          ),
        );
      _game.clearError();
    }
    if (_game.phase == LivePhase.idle && !_closing) {
      _closing = true;
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/challenge');
      }
    }
  }

  /// Leaving the lobby is harmless; leaving mid-game asks first.
  Future<void> _confirmLeave() async {
    final midGame =
        _game.phase == LivePhase.starting ||
        _game.phase == LivePhase.question ||
        _game.phase == LivePhase.reveal;
    if (midGame) {
      final leave = await showModalBottomSheet<bool>(
        context: context,
        backgroundColor: Colors.transparent,
        barrierColor: AppColors.ink.withValues(alpha: 0.4),
        builder: (context) => const _LeaveSheet(),
      );
      if (leave != true) return;
    }
    await _game.leave();
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<LiveGame>();

    final Widget body = switch (game.phase) {
      LivePhase.idle => const SizedBox.shrink(),
      LivePhase.lobby => LobbyView(game: game, onLeave: _confirmLeave),
      LivePhase.starting => _GetReady(game: game),
      LivePhase.question => QuestionView(game: game, onLeave: _confirmLeave),
      LivePhase.reveal => StandingsView(game: game),
      LivePhase.gameOver => PodiumView(game: game, onLeave: _confirmLeave),
      LivePhase.ended => _Ended(game: game),
    };

    return PopScope(
      canPop: game.phase == LivePhase.idle,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (game.phase == LivePhase.ended) {
          game.leave();
        } else {
          _confirmLeave();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: KeyedSubtree(
              key: ValueKey('${game.phase}-${game.question?.number}'),
              child: body,
            ),
          ),
        ),
      ),
    );
  }
}

/// Between the host pressing Start and the first question.
class _GetReady extends StatelessWidget {
  const _GetReady({required this.game});

  final LiveGame game;

  @override
  Widget build(BuildContext context) {
    final room = game.room!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${room.sportName} · ${room.categoryName}',
              textAlign: TextAlign.center,
              style: appFont(13, weight: 500, color: AppColors.muted),
            ),
            const SizedBox(height: 10),
            Text('Get ready…', style: funFont(30, weight: 600)),
            const SizedBox(height: 8),
            Text(
              '${room.questionCount} questions · ${room.secondsPerQuestion}s each',
              style: appFont(13, weight: 500, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Removed by the host, the room closed, or the connection dropped.
class _Ended extends StatelessWidget {
  const _Ended({required this.game});

  final LiveGame game;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.meeting_room_outlined,
              size: 40,
              color: AppColors.muted,
            ),
            const SizedBox(height: 14),
            Text(
              game.endedMessage ?? 'This game has ended.',
              textAlign: TextAlign.center,
              style: appFont(
                15,
                weight: 500,
                color: AppColors.muted,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: 220,
              child: ChunkyButton(
                label: 'Back to Challenge',
                onPressed: game.leave,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LeaveSheet extends StatelessWidget {
  const _LeaveSheet();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        24,
        20,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: AppColors.ink, width: 2)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Leave this game?', style: appFont(20, weight: 600)),
          const SizedBox(height: 6),
          Text(
            "You can't come back in, and this game won't count for you.",
            style: appFont(
              14,
              weight: 500,
              color: AppColors.muted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          ChunkyButton(
            label: 'Leave game',
            color: AppColors.danger,
            textColor: AppColors.card,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 12),
          ChunkyButton(
            label: 'Keep playing',
            color: AppColors.card,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }
}
