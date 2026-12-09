import 'package:flutter/material.dart';

import '../theme.dart';

/// A winner's name in gold with a shimmer sweeping across it. Holds still when
/// the device asks for reduced motion.
class GoldName extends StatefulWidget {
  const GoldName(this.name, {super.key, this.style, this.textAlign});

  final String name;

  /// Size and weight; the color is replaced by the gold.
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  State<GoldName> createState() => _GoldNameState();
}

class _GoldNameState extends State<GoldName>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  static const _gold = [
    Color(0xFFA87400),
    Color(0xFFE0A800),
    Color(0xFFFFE680),
    Color(0xFFE0A800),
    Color(0xFFA87400),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Text(
      widget.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: widget.textAlign,
      style: (widget.style ?? appFont(14, weight: 600)).copyWith(
        color: Colors.white,
      ),
    );
    return AnimatedBuilder(
      animation: _controller,
      child: text,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) {
          // Slide a wide gold gradient across the name.
          final shift = (1 - _controller.value * 2.2) * bounds.width;
          return const LinearGradient(colors: _gold).createShader(
            Rect.fromLTWH(
              shift - bounds.width,
              0,
              bounds.width * 3,
              bounds.height,
            ),
          );
        },
        child: child,
      ),
    );
  }
}
