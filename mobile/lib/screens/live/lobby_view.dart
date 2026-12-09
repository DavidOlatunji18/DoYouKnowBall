import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../live/live_game.dart';
import '../../live/live_models.dart';
import '../../sports.dart';
import '../../theme.dart';
import '../../widgets/category_picker.dart';
import '../../widgets/chunky_button.dart';
import '../../widgets/circle_back_button.dart';
import 'live_widgets.dart';

/// The room before a game: the code to share, the category, who's in, and (for
/// the host) Start, Change and remove buttons.
class LobbyView extends StatelessWidget {
  const LobbyView({super.key, required this.game, required this.onLeave});

  final LiveGame game;
  final VoidCallback onLeave;

  Future<void> _changeCategory(BuildContext context) async {
    final category = await pickCategory(context, title: 'Change category');
    if (category != null) await game.changeCategory(category.id);
  }

  Future<void> _kick(BuildContext context, RoomPlayer player) async {
    final remove = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.ink.withValues(alpha: 0.4),
      builder: (context) => _KickSheet(name: player.displayName),
    );
    if (remove == true) await game.kick(player.userId);
  }

  @override
  Widget build(BuildContext context) {
    final room = game.room!;
    final isHost = game.isHost;
    final host = room.players
        .where((p) => p.userId == room.hostUserId)
        .firstOrNull;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            children: [
              Row(
                children: [
                  CircleBackButton(onTap: onLeave),
                  const SizedBox(width: 14),
                  Text('Game room', style: appFont(17, weight: 600)),
                ],
              ),
              const SizedBox(height: 20),
              _CodeCard(code: room.code),
              const SizedBox(height: 16),
              _CategoryCard(
                room: room,
                onChange: isHost ? () => _changeCategory(context) : null,
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Text('Players', style: appFont(15, weight: 600)),
                  const Spacer(),
                  Text(
                    '${room.players.length} of ${room.maxPlayers}',
                    style: appFont(12.5, weight: 500, color: AppColors.muted),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              for (final player in room.players) ...[
                _PlayerRow(
                  player: player,
                  isHost: player.userId == room.hostUserId,
                  isYou: player.userId == game.myId,
                  removeSlot: isHost,
                  onRemove: isHost && player.userId != game.myId
                      ? () => _kick(context, player)
                      : null,
                ),
                const SizedBox(height: 8),
              ],
              if (room.players.length < LiveRoom.minPlayers)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Waiting for friends to join…',
                    textAlign: TextAlign.center,
                    style: appFont(13, weight: 500, color: AppColors.muted),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: isHost
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ChunkyButton(
                      label: 'Start game',
                      onPressed: room.canStart ? game.start : null,
                    ),
                    if (!room.canStart) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Needs at least ${LiveRoom.minPlayers} players',
                        textAlign: TextAlign.center,
                        style: appFont(12, weight: 500, color: AppColors.muted),
                      ),
                    ],
                  ],
                )
              : Text(
                  'Waiting for ${host?.displayName ?? 'the host'} to start…',
                  textAlign: TextAlign.center,
                  style: appFont(13.5, weight: 500, color: AppColors.muted),
                ),
        ),
      ],
    );
  }
}

class _CodeCard extends StatelessWidget {
  const _CodeCard({required this.code});

  final String code;

  void _share(BuildContext context) {
    final box = context.findRenderObject() as RenderBox?;
    SharePlus.instance.share(
      ShareParams(
        text:
            "Think you know ball? Join my game on Do You Know Ball? with code $code",
        subject: 'Do You Know Ball? challenge',
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  void _copy(BuildContext context) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Code copied',
          style: appFont(13.5, weight: 500, color: AppColors.card),
        ),
        backgroundColor: AppColors.ink,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LiveCard(
      color: AppColors.cream,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        children: [
          Text(
            'ROOM CODE',
            style: appFont(
              11,
              weight: 600,
              color: AppColors.muted,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 6),
          Semantics(
            label: 'Room code ${code.split('').join(' ')}',
            excludeSemantics: true,
            child: GestureDetector(
              onTap: () => _copy(context),
              child: Text(
                code,
                style: funFont(36, weight: 600, letterSpacing: 6),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Builder(
            builder: (context) => ChunkyButton(
              label: 'Share invite',
              height: 46,
              onPressed: () => _share(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.room, required this.onChange});

  final LiveRoom room;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    final style = SportStyle.of(room.sportName);
    return LiveCard(
      child: Row(
        children: [
          Image.asset(style.asset, width: 36, height: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  style.label,
                  style: appFont(12, weight: 500, color: AppColors.muted),
                ),
                Text(room.categoryName, style: appFont(15, weight: 600)),
                Text(
                  '${room.questionCount} questions · ${room.secondsPerQuestion}s each',
                  style: appFont(12, weight: 500, color: AppColors.muted),
                ),
              ],
            ),
          ),
          if (onChange != null)
            SizedBox(
              width: 92,
              child: ChunkyButton(
                label: 'Change',
                height: 40,
                onPressed: onChange,
              ),
            ),
        ],
      ),
    );
  }
}

class _PlayerRow extends StatelessWidget {
  const _PlayerRow({
    required this.player,
    required this.isHost,
    required this.isYou,
    required this.removeSlot,
    required this.onRemove,
  });

  final RoomPlayer player;
  final bool isHost;
  final bool isYou;

  /// The host sees a remove button on every row but their own; their row
  /// keeps the same space so the levels line up.
  final bool removeSlot;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: isYou ? youRowColor : AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.ink, width: 2),
      ),
      child: Row(
        children: [
          PlayerAvatar(
            userId: player.userId,
            name: player.displayName,
            isYou: isYou,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    player.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: appFont(14, weight: isYou ? 600 : 500),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Lv ${player.level}',
                  style: appFont(12, weight: 500, color: AppColors.muted),
                ),
                if (isYou) ...[const SizedBox(width: 8), const YouPill()],
                if (isHost) ...[const SizedBox(width: 6), const Tag('HOST')],
              ],
            ),
          ),
          if (onRemove != null)
            IconButton(
              tooltip: 'Remove ${player.displayName}',
              onPressed: onRemove,
              icon: const Icon(
                Icons.close_rounded,
                size: 20,
                color: AppColors.danger,
              ),
            )
          else
            SizedBox(width: removeSlot ? 48 : 8),
        ],
      ),
    );
  }
}

class _KickSheet extends StatelessWidget {
  const _KickSheet({required this.name});

  final String name;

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
          Text('Remove $name?', style: appFont(20, weight: 600)),
          const SizedBox(height: 6),
          Text(
            "They won't be able to rejoin this room.",
            style: appFont(
              14,
              weight: 500,
              color: AppColors.muted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          ChunkyButton(
            label: 'Remove',
            color: AppColors.danger,
            textColor: AppColors.card,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 12),
          ChunkyButton(
            label: 'Cancel',
            color: AppColors.card,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }
}
