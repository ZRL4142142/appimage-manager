import 'package:material_ui/material_ui.dart';

/// 小号元数据胶囊。
class MetaPill extends StatelessWidget {
  const MetaPill({super.key, required this.label, this.icon, this.tone = PillTone.neutral});

  final String label;
  final IconData? icon;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    late final Color background;
    late final Color foreground;
    switch (tone) {
      case PillTone.neutral:
        background = scheme.surfaceContainerHigh.withValues(alpha: isDark ? 0.85 : 0.7);
        foreground = scheme.onSurfaceVariant;
      case PillTone.primary:
        background = scheme.primaryContainer.withValues(alpha: isDark ? 0.75 : 0.9);
        foreground = scheme.onPrimaryContainer;
      case PillTone.secondary:
        background = scheme.secondaryContainer.withValues(alpha: isDark ? 0.8 : 0.95);
        foreground = scheme.onSecondaryContainer;
      case PillTone.tertiary:
        background = scheme.tertiaryContainer.withValues(alpha: isDark ? 0.82 : 0.95);
        foreground = scheme.onTertiaryContainer;
      case PillTone.error:
        background = scheme.errorContainer.withValues(alpha: isDark ? 0.82 : 0.95);
        foreground = scheme.onErrorContainer;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4.5),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 13, color: foreground),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.1,
              fontWeight: FontWeight.w700,
              color: foreground,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}

enum PillTone { neutral, primary, secondary, tertiary, error }

/// 侧栏 / 筛选条使用的小计数徽标。
class CountBadge extends StatelessWidget {
  const CountBadge({super.key, required this.count, this.highlight = false});

  final int count;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color bg = highlight ? scheme.primary : scheme.surfaceContainerHighest.withValues(alpha: 0.8);
    final Color fg = highlight ? scheme.onPrimary : scheme.onSurfaceVariant;
    return Container(
      constraints: const BoxConstraints(minWidth: 24),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(
        '$count',
        style: TextStyle(fontSize: 11.5, height: 1.1, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}
