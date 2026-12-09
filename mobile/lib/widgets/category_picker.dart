import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../sports.dart';
import '../theme.dart';
import 'load_view.dart';

/// Lets the player pick a sport, then one of its categories. Returns the
/// category, or null if they closed the sheet.
Future<SportCategory?> pickCategory(BuildContext context, {String? title}) =>
    showModalBottomSheet<SportCategory>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.ink.withValues(alpha: 0.4),
      builder: (context) => _CategoryPicker(title: title ?? 'Pick a category'),
    );

class _CategoryPicker extends StatefulWidget {
  const _CategoryPicker({required this.title});

  final String title;

  @override
  State<_CategoryPicker> createState() => _CategoryPickerState();
}

class _CategoryPickerState extends State<_CategoryPicker> {
  Sport? _sport;

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    final sport = _sport;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.75,
      ),
      padding: EdgeInsets.fromLTRB(
        18,
        18,
        18,
        16 + MediaQuery.paddingOf(context).bottom,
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
          Row(
            children: [
              if (sport != null)
                IconButton(
                  tooltip: 'Back to sports',
                  onPressed: () => setState(() => _sport = null),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              Expanded(
                child: Text(
                  sport == null
                      ? widget.title
                      : SportStyle.of(sport.name).label,
                  style: appFont(18, weight: 600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Flexible(
            child: sport == null
                ? LoadView<List<Sport>>(
                    load: api.sports,
                    builder: (context, sports) => _List(
                      children: [
                        for (final s in sports)
                          _Row(
                            leading: Image.asset(
                              SportStyle.of(s.name).asset,
                              width: 28,
                              height: 28,
                            ),
                            label: SportStyle.of(s.name).label,
                            onTap: () => setState(() => _sport = s),
                          ),
                      ],
                    ),
                  )
                : LoadView<List<SportCategory>>(
                    key: ValueKey(sport.id),
                    load: () => api.categories(sport.id),
                    builder: (context, categories) => _List(
                      children: [
                        for (final c in categories)
                          _Row(
                            label: c.name,
                            onTap: () => Navigator.of(context).pop(c),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _List extends StatelessWidget {
  const _List({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView.separated(
    shrinkWrap: true,
    itemCount: children.length,
    separatorBuilder: (_, _) => const SizedBox(height: 8),
    itemBuilder: (_, i) => children[i],
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.onTap, this.leading});

  final String label;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.ink, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(child: Text(label, style: appFont(14.5, weight: 500))),
              const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
