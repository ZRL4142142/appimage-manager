import 'package:material_ui/material_ui.dart';

import '../../models/appimage_entry.dart';
import '../../state/app_state.dart';
import '../../utils/category_utils.dart';
import '../../utils/formatters.dart';
import '../actions.dart';
import 'app_icon.dart';
import 'entry_buttons.dart';
import 'entry_menu.dart';
import 'status_pill.dart';

class AppCard extends StatefulWidget {
  const AppCard({
    super.key,
    required this.entry,
    required this.state,
    required this.onOpen,
  });

  final AppImageEntry entry;
  final AppState state;
  final VoidCallback onOpen;

  @override
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isDark = theme.brightness == Brightness.dark;
    final AppImageEntry entry = widget.entry;
    final AppState state = widget.state;
    final runtime = state.runtimeFor(entry.id);
    final String subtitle = entrySubtitle(entry.categories, entry.version);
    final String description = (entry.comment?.trim().isNotEmpty ?? false) ? entry.comment! : entry.fileName;

    final Color background = Color.alphaBlend(
      scheme.primary.withValues(alpha: _hovered ? (isDark ? 0.08 : 0.035) : 0),
      scheme.surfaceContainerLowest,
    );

    final List<Widget> pills = <Widget>[
      MetaPill(label: entry.arch, icon: Icons.memory_rounded),
      MetaPill(label: formatBytes(entry.sizeBytes), icon: Icons.sd_storage_rounded),
      if (entry.needsAttention)
        const MetaPill(label: '无执行权限', icon: Icons.error_outline_rounded, tone: PillTone.error)
      else if (runtime != null && runtime.phase != UpdatePhase.checking)
        MetaPill(
          label: runtime.progress == null ? '更新中' : '更新中 ${(runtime.progress! * 100).round()}%',
          icon: Icons.system_update_alt_rounded,
          tone: PillTone.tertiary,
        )
      else if (runtime != null && runtime.phase == UpdatePhase.checking)
        const MetaPill(label: '检查更新中', icon: Icons.sync_rounded)
      else if (entry.hasUpdate)
        const MetaPill(label: '可更新', icon: Icons.new_releases_rounded, tone: PillTone.tertiary)
      else if (entry.integrated)
        const MetaPill(label: '已集成', icon: Icons.check_circle_rounded, tone: PillTone.secondary),
    ];

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: _hovered
                ? scheme.primary.withValues(alpha: isDark ? 0.55 : 0.32)
                : scheme.outlineVariant.withValues(alpha: 0.48),
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? (_hovered ? 0.28 : 0.14) : (_hovered ? 0.09 : 0.045)),
              blurRadius: _hovered ? 22 : 12,
              offset: Offset(0, _hovered ? 10 : 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            hoverColor: Colors.transparent,
            splashColor: scheme.primary.withValues(alpha: 0.06),
            highlightColor: scheme.primary.withValues(alpha: 0.03),
            onTap: widget.onOpen,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 17, 14, 15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      AppIcon(entry: entry, size: 54),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                entry.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, height: 1.25),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      IconButton(
                        tooltip: entry.favorite ? '取消收藏' : '收藏',
                        visualDensity: VisualDensity.compact,
                        iconSize: 21,
                        padding: const EdgeInsets.all(6),
                        constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                        onPressed: () => toggleFavoriteAction(context, state, entry.id),
                        icon: Icon(
                          entry.favorite ? Icons.star_rounded : Icons.star_outline_rounded,
                          color: entry.favorite ? const Color(0xFFF0A500) : scheme.onSurfaceVariant.withValues(alpha: 0.75),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 11),
                  SizedBox(
                    height: 37,
                    child: Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.45,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Wrap(spacing: 6, runSpacing: 6, children: pills),
                  const SizedBox(height: 11),
                  Row(
                    children: <Widget>[
                      LaunchButton(entry: entry, state: state),
                      if (entry.hasUpdate) ...<Widget>[
                        const SizedBox(width: 8),
                        UpdateButton(entry: entry, state: state),
                      ],
                      const Spacer(),
                      IconButton(
                        tooltip: '在文件管理器中显示',
                        visualDensity: VisualDensity.compact,
                        iconSize: 20,
                        onPressed: () => revealAction(context, state, entry.id),
                        icon: Icon(Icons.folder_open_rounded, color: scheme.onSurfaceVariant),
                      ),
                      PopupMenuButton<EntryMenuAction>(
                        tooltip: '更多操作',
                        padding: EdgeInsets.zero,
                        iconSize: 21,
                        icon: Icon(Icons.more_horiz_rounded, color: scheme.onSurfaceVariant),
                        onSelected: (EntryMenuAction action) => handleEntryMenuAction(context, state, entry.id, action),
                        itemBuilder: (BuildContext context) => buildEntryMenuItems(context, state, entry),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
