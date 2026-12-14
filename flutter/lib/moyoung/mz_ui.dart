import 'package:flutter/material.dart';

import 'mz_theme.dart';

/// The product mark: two overlapping screens linked by a signal line.
/// Drawn in code so it stays crisp at every size and always contrasts.
class MzMark extends StatelessWidget {
  final double size;
  const MzMark({super.key, this.size = 34});

  @override
  Widget build(BuildContext context) {
    final p = MzPalette.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: p.brandGradient,
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [
          BoxShadow(
            color: p.primary.withValues(alpha: 0.35),
            blurRadius: size * 0.5,
            offset: Offset(0, size * 0.16),
          ),
        ],
      ),
      child: CustomPaint(painter: _MzMarkPainter()),
    );
  }
}

class _MzMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.085
      ..strokeCap = StrokeCap.round;
    final fill = Paint()..color = Colors.white;

    // Back screen (outline).
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.16, w * 0.2, w * 0.44, w * 0.32),
        Radius.circular(w * 0.06),
      ),
      paint,
    );
    // Front screen (filled).
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.4, w * 0.46, w * 0.44, w * 0.32),
        Radius.circular(w * 0.06),
      ),
      fill,
    );
    // Signal dot between them.
    canvas.drawCircle(Offset(w * 0.36, w * 0.6), w * 0.065, fill);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class MzWordmark extends StatelessWidget {
  final bool onDark;
  final bool compact;
  const MzWordmark({super.key, this.onDark = false, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final titleColor = onDark ? Colors.white : MzPalette.of(context).ink;
    final subColor = onDark
        ? Colors.white.withValues(alpha: 0.62)
        : MzPalette.of(context).muted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'MO YOUNG',
          style: TextStyle(
            fontSize: compact ? 14 : 17,
            height: 1.1,
            fontWeight: FontWeight.w800,
            letterSpacing: compact ? 1.6 : 2.4,
            color: titleColor,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          compact ? '魔样远控' : '魔样远控 · MoYoung Desk',
          style: TextStyle(
            fontSize: compact ? 10 : 11.5,
            height: 1.2,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.6,
            color: subColor,
          ),
        ),
      ],
    );
  }
}

/// Surface used by every panel in the app.
class MzCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final bool glow;
  final Gradient? gradient;
  final Color? color;
  final double radius;

  const MzCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.margin,
    this.glow = false,
    this.gradient,
    this.color,
    this.radius = MzSize.rLg,
  });

  @override
  Widget build(BuildContext context) {
    final p = MzPalette.of(context);
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? p.surface) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: p.hairline),
        boxShadow: [p.cardShadow, if (glow) p.glowShadow],
      ),
      child: child,
    );
  }
}

class MzSectionTitle extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> trailing;
  const MzSectionTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing = const [],
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: MzType.h2(context)),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(subtitle!, style: MzType.small(context)),
              ],
            ],
          ),
        ),
        ...trailing,
      ],
    );
  }
}

/// Primary action: brand gradient, soft glow, press feedback.
class MzPrimaryButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool loading;
  final bool expand;
  final double height;

  const MzPrimaryButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.loading = false,
    this.expand = false,
    this.height = 46,
  });

  @override
  State<MzPrimaryButton> createState() => _MzPrimaryButtonState();
}

class _MzPrimaryButtonState extends State<MzPrimaryButton> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final p = MzPalette.of(context);
    final enabled = widget.onTap != null && !widget.loading;
    final body = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      height: widget.height,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        gradient: enabled ? p.brandGradient : null,
        color: enabled ? null : p.surfaceSoft,
        borderRadius: BorderRadius.circular(MzSize.rSm),
        boxShadow: enabled && _hover
            ? [
                BoxShadow(
                  color: p.primary.withValues(alpha: 0.40),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                )
              ]
            : null,
      ),
      child: widget.loading
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(
                  enabled ? Colors.white : p.muted,
                ),
              ),
            )
          : Row(
              mainAxisSize:
                  widget.expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon,
                      size: 17,
                      color: enabled ? Colors.white : p.muted),
                  const SizedBox(width: 8),
                ],
                Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                    color: enabled ? Colors.white : p.muted,
                  ),
                ),
              ],
            ),
    );

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() {
        _hover = false;
        _down = false;
      }),
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTapCancel: enabled ? () => setState(() => _down = false) : null,
        onTap: enabled ? widget.onTap : null,
        child: AnimatedScale(
          scale: _down ? 0.985 : 1,
          duration: const Duration(milliseconds: 90),
          child: widget.expand
              ? SizedBox(width: double.infinity, child: body)
              : body,
        ),
      ),
    );
  }
}

/// Quiet secondary action with a hairline border.
class MzGhostButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool expand;
  final double height;
  final bool danger;

  const MzGhostButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.expand = false,
    this.height = 42,
    this.danger = false,
  });

  @override
  State<MzGhostButton> createState() => _MzGhostButtonState();
}

class _MzGhostButtonState extends State<MzGhostButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = MzPalette.of(context);
    final accent = widget.danger ? p.danger : p.primary;
    final enabled = widget.onTap != null;
    final body = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      height: widget.height,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: _hover
            ? accent.withValues(alpha: 0.08)
            : (widget.danger ? Colors.transparent : p.surface),
        borderRadius: BorderRadius.circular(MzSize.rSm),
        border: Border.all(
          color: _hover ? accent.withValues(alpha: 0.55) : p.stroke,
        ),
      ),
      child: Row(
        mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.icon != null) ...[
            Icon(widget.icon,
                size: 16, color: enabled ? accent : p.muted),
            const SizedBox(width: 7),
          ],
          Text(
            widget.label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: enabled ? (widget.danger ? accent : p.ink) : p.muted,
            ),
          ),
        ],
      ),
    );
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: enabled ? widget.onTap : null,
        child: widget.expand
            ? SizedBox(width: double.infinity, child: body)
            : body,
      ),
    );
  }
}

/// Status pill: coloured dot + label.
class MzPill extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  final bool dense;

  const MzPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: dense ? 8 : 10, vertical: dense ? 4 : 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null)
            Icon(icon, size: dense ? 11 : 12, color: color)
          else
            Container(
              width: dense ? 5 : 6,
              height: dense ? 5 : 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: dense ? 10.5 : 11.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Text input with an optional leading icon and trailing action.
class MzField extends StatelessWidget {
  final TextEditingController? controller;
  final String? hint;
  final IconData? icon;
  final Widget? suffix;
  final bool obscure;
  final bool readOnly;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final TextStyle? style;
  final bool autofocus;

  const MzField({
    super.key,
    this.controller,
    this.hint,
    this.icon,
    this.suffix,
    this.obscure = false,
    this.readOnly = false,
    this.keyboardType,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.style,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = MzPalette.of(context);
    return TextField(
      controller: controller,
      focusNode: focusNode,
      obscureText: obscure,
      readOnly: readOnly,
      autofocus: autofocus,
      keyboardType: keyboardType,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      cursorColor: p.primary,
      style: style ??
          TextStyle(
              fontSize: 14, fontWeight: FontWeight.w500, color: p.ink),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: icon == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(left: 6, right: 2),
                child: Icon(icon, size: 18, color: p.muted),
              ),
        prefixIconConstraints: const BoxConstraints(minWidth: 34),
        suffixIcon: suffix == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(right: 6),
                child: suffix,
              ),
        suffixIconConstraints: const BoxConstraints(minWidth: 34),
      ),
    );
  }
}

/// Dart's `TextInputFormatter` is not re-exported here to keep this file free
/// of `flutter/services` imports at the call site.
typedef TextInputFormatterLike = dynamic;

/// Hover-aware icon button used in card corners.
class MzIconAction extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color? color;
  final double size;

  const MzIconAction({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onTap,
    this.color,
    this.size = 30,
  });

  @override
  State<MzIconAction> createState() => _MzIconActionState();
}

class _MzIconActionState extends State<MzIconAction> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = MzPalette.of(context);
    final accent = widget.color ?? p.primary;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color:
                  _hover ? accent.withValues(alpha: 0.12) : Colors.transparent,
              borderRadius: BorderRadius.circular(MzSize.rXs),
            ),
            child: Icon(widget.icon,
                size: 16, color: _hover ? accent : p.muted),
          ),
        ),
      ),
    );
  }
}

/// Left rail navigation item.
class MzRailItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const MzRailItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<MzRailItem> createState() => _MzRailItemState();
}

class _MzRailItemState extends State<MzRailItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.selected;
    return Tooltip(
      message: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: active
                      ? const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF3F7BFF), Color(0xFF12B5F0)],
                        )
                      : null,
                  color: active
                      ? null
                      : (_hover
                          ? Colors.white.withValues(alpha: 0.10)
                          : Colors.transparent),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: active
                      ? [
                          const BoxShadow(
                            color: Color(0x882F62FF),
                            blurRadius: 16,
                            offset: Offset(0, 6),
                          )
                        ]
                      : null,
                ),
                child: Icon(
                  widget.icon,
                  size: 20,
                  color: active
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.68),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.1,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.58),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small round avatar with the user's initial.
class MzAvatar extends StatelessWidget {
  final String name;
  final double size;
  const MzAvatar({super.key, required this.name, this.size = 34});

  @override
  Widget build(BuildContext context) {
    final p = MzPalette.of(context);
    final initial = name.trim().isEmpty
        ? 'M'
        : name.trim().substring(0, 1).toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: p.brandGradient,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: p.primary.withValues(alpha: 0.32),
            blurRadius: 14,
            offset: const Offset(0, 5),
          )
        ],
      ),
      child: Text(
        initial,
        style: TextStyle(
          fontSize: size * 0.42,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// Empty state placeholder with an icon.
class MzEmpty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? hint;
  const MzEmpty({
    super.key,
    required this.icon,
    required this.title,
    this.hint,
  });

  @override
  Widget build(BuildContext context) {
    final p = MzPalette.of(context);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: p.surfaceSoft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, size: 20, color: p.muted),
        ),
        const SizedBox(height: 10),
        Text(title, style: MzType.small(context)),
        if (hint != null) ...[
          const SizedBox(height: 2),
          Text(hint!, style: MzType.small(context).copyWith(fontSize: 11)),
        ],
      ],
    );
  }
}

/// Soft radial glow used behind hero areas (login left panel, home header).
class MzGlow extends StatelessWidget {
  final Color color;
  final double size;
  const MzGlow({super.key, required this.color, this.size = 320});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withValues(alpha: 0.34), color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}
