import 'package:material_ui/material_ui.dart';

/// 统一的空状态展示：柔和的 Material 3 图形 + 说明 + 操作按钮。
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actions = const <Widget>[],
    this.tone = EmptyTone.primary,
  });

  final IconData icon;
  final String title;
  final String message;
  final List<Widget> actions;
  final EmptyTone tone;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<Color> gradient = switch (tone) {
      EmptyTone.primary => <Color>[scheme.primaryContainer, scheme.tertiaryContainer],
      EmptyTone.secondary => <Color>[scheme.secondaryContainer, scheme.primaryContainer],
      EmptyTone.tertiary => <Color>[scheme.tertiaryContainer, scheme.primaryContainer],
    };
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 470),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(
                width: 132,
                height: 132,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    Container(
                      width: 132,
                      height: 132,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLowest.withValues(alpha: 0.65),
                        shape: BoxShape.circle,
                        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.35)),
                      ),
                    ),
                    Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: gradient,
                        ),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: scheme.primary.withValues(alpha: 0.18),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Icon(icon, size: 44, color: scheme.onPrimaryContainer),
                    ),
                    Positioned(
                      top: 16,
                      right: 18,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLowest,
                          shape: BoxShape.circle,
                          boxShadow: <BoxShadow>[
                            BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 6, offset: const Offset(0, 2)),
                          ],
                        ),
                        child: Icon(Icons.auto_awesome_rounded, size: 11, color: scheme.tertiary),
                      ),
                    ),
                    Positioned(
                      bottom: 16,
                      left: 22,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: scheme.tertiaryContainer,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant, height: 1.65),
              ),
              if (actions.isNotEmpty) ...<Widget>[
                const SizedBox(height: 22),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: actions,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

enum EmptyTone { primary, secondary, tertiary }
