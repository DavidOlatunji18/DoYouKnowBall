import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../live/live_connection.dart';
import '../live/live_game.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/category_picker.dart';
import '../widgets/chunky_button.dart';
import '../widgets/error_banner.dart';
import '../widgets/marker_headline.dart';

/// Challenge tab: start a live room and invite friends, or join one with the
/// code a friend shared.
class ChallengeScreen extends StatefulWidget {
  const ChallengeScreen({super.key});

  static const codeLength = 6;

  @override
  State<ChallengeScreen> createState() => _ChallengeScreenState();
}

class _ChallengeScreenState extends State<ChallengeScreen> {
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  bool _creating = false;
  bool _joining = false;
  String? _error;
  int _errorCount = 0;

  @override
  void initState() {
    super.initState();
    _code.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  bool get _busy => _creating || _joining;

  Future<void> _create() async {
    final category = await pickCategory(
      context,
      title: 'What are you playing?',
    );
    if (category == null || !mounted) return;
    setState(() => _creating = true);
    await _enter(() => context.read<LiveGame>().createRoom(category.id));
    if (mounted) setState(() => _creating = false);
  }

  Future<void> _join() async {
    if (_code.text.length < ChallengeScreen.codeLength) return;
    _codeFocus.unfocus();
    setState(() => _joining = true);
    await _enter(() => context.read<LiveGame>().joinRoom(_code.text));
    if (mounted) setState(() => _joining = false);
  }

  Future<void> _enter(Future<void> Function() action) async {
    setState(() => _error = null);
    try {
      await action();
      if (!mounted) return;
      _code.clear();
      context.push('/live');
    } on LiveError catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _errorCount++;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final codeComplete = _code.text.length == ChallengeScreen.codeLength;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
          children: [
            const BrandHeader(),
            const SizedBox(height: 22),
            const MarkerHeadline(lead: 'Challenge your', marked: 'friends.'),
            const SizedBox(height: 10),
            Text(
              'Play live, head to head. Same 10 questions, 15 seconds each. '
              'Faster right answers score more.',
              style: appFont(13.5, weight: 500, color: AppColors.muted),
            ),
            const SizedBox(height: 22),
            if (_error != null) ...[
              ErrorBanner(message: _error!, shakeKey: _errorCount),
              const SizedBox(height: 16),
            ],
            _Panel(
              title: 'Create a room',
              body: 'Pick a category, then share the code. 2 to 8 players.',
              child: ChunkyButton(
                label: 'Create room',
                loading: _creating,
                onPressed: _busy ? null : _create,
              ),
            ),
            const SizedBox(height: 16),
            _Panel(
              title: 'Join with a code',
              body: 'Got a code from a friend? Type it in.',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CodeInput(
                    controller: _code,
                    focusNode: _codeFocus,
                    length: ChallengeScreen.codeLength,
                    onSubmitted: _join,
                  ),
                  const SizedBox(height: 14),
                  ChunkyButton(
                    label: 'Join room',
                    color: AppColors.card,
                    loading: _joining,
                    onPressed: codeComplete && !_busy ? _join : null,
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

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.body, required this.child});

  final String title;
  final String body;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.ink, width: 2),
        boxShadow: const [
          BoxShadow(color: AppColors.ink, offset: Offset(4, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: appFont(16, weight: 600)),
          const SizedBox(height: 4),
          Text(body, style: appFont(13, weight: 500, color: AppColors.muted)),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

/// A room code typed into one box per character. A single hidden text field
/// does the typing, so pasting a whole code and backspacing both just work.
class CodeInput extends StatelessWidget {
  const CodeInput({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.length,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final int length;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final text = controller.text;

    return Semantics(
      label: 'Room code',
      child: Stack(
        children: [
          ListenableBuilder(
            listenable: focusNode,
            builder: (context, _) => Row(
              children: [
                for (var i = 0; i < length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: _CodeBox(
                      char: i < text.length ? text[i] : '',
                      active:
                          focusNode.hasFocus &&
                          (i == text.length ||
                              (i == length - 1 && text.length == length)),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              child: TextField(
                key: const Key('room-code'),
                controller: controller,
                focusNode: focusNode,
                maxLength: length,
                autocorrect: false,
                enableSuggestions: false,
                showCursor: false,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.go,
                onSubmitted: (_) => onSubmitted?.call(),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                  _UpperCase(),
                ],
                decoration: const InputDecoration(
                  counterText: '',
                  border: InputBorder.none,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CodeBox extends StatelessWidget {
  const _CodeBox({required this.char, required this.active});

  final String char;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      height: 52,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: char.isEmpty ? AppColors.background : AppColors.cream,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: active ? AppColors.correctMark : AppColors.ink,
          width: active ? 2.5 : 2,
        ),
      ),
      child: Text(char, style: funFont(22, weight: 600)),
    );
  }
}

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}
