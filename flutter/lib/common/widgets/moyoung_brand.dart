import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// MO YOUNG (魔样) brand tokens and logo widgets for the local desk fork.
class MoYoungBrand {
  MoYoungBrand._();

  static const String productName = 'MO YOUNG';
  static const String productNameZh = '魔样';
  static const String productTagline = '魔样远控';

  /// Portal accent (hexagon blue from admin reference) — not purple.
  static const Color primary = Color(0xFF2F7BFF);
  static const Color primaryDark = Color(0xFF1B5FD1);
  static const Color ink = Color(0xFF141414);
  static const Color muted = Color(0xFF6B7280);
  static const Color surface = Color(0xFFF5F7FB);
  static const Color card = Color(0xFFFFFFFF);
  static const Color stroke = Color(0xFFE6EAF2);
  static const Color success = Color(0xFF1FA97A);
  static const Color danger = Color(0xFFE04F5F);

  static const double radius = 16;
  static const double radiusSm = 12;

  static BoxDecoration cardDecoration(BuildContext context, {Color? color}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return BoxDecoration(
      color: color ??
          (isDark ? Theme.of(context).cardColor : card),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : stroke,
      ),
      boxShadow: isDark
          ? null
          : [
              BoxShadow(
                color: const Color(0xFF1B2B4B).withValues(alpha: 0.06),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
    );
  }

  static TextStyle titleStyle(BuildContext context) => TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.2,
        color: Theme.of(context).textTheme.titleLarge?.color ?? ink,
      );

  static TextStyle labelStyle(BuildContext context) => TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: (Theme.of(context).textTheme.bodyMedium?.color ?? muted)
            .withValues(alpha: 0.75),
      );
}

class MoYoungMark extends StatelessWidget {
  final double size;
  const MoYoungMark({super.key, this.size = 36});

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/moyoung_mark.svg',
      width: size,
      height: size * 1.12,
      fit: BoxFit.contain,
      colorFilter: ColorFilter.mode(
        Theme.of(context).brightness == Brightness.dark
            ? Colors.white
            : MoYoungBrand.ink,
        BlendMode.srcIn,
      ),
      placeholderBuilder: (_) => Image.asset(
        'assets/moyoung_mark.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
      ),
    );
  }
}

class MoYoungLogoHeader extends StatelessWidget {
  final bool compact;
  const MoYoungLogoHeader({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, compact ? 8 : 16, 16, compact ? 4 : 10),
      child: Column(
        children: [
          MoYoungMark(size: compact ? 24 : 40),
          SizedBox(height: compact ? 6 : 10),
          Text(
            MoYoungBrand.productName,
            style: TextStyle(
              fontSize: compact ? 15 : 20,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.4,
              color: isDark ? Colors.white : MoYoungBrand.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            MoYoungBrand.productNameZh,
            style: TextStyle(
              fontSize: compact ? 12 : 13,
              fontWeight: FontWeight.w500,
              color: MoYoungBrand.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class MoYoungSectionCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  final EdgeInsetsGeometry? margin;
  final List<Widget>? trailing;

  const MoYoungSectionCard({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.margin,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin ?? const EdgeInsets.fromLTRB(16, 8, 16, 8),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: MoYoungBrand.cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: MoYoungBrand.titleStyle(context)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(subtitle!, style: MoYoungBrand.labelStyle(context)),
                    ],
                  ],
                ),
              ),
              ...?trailing,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
