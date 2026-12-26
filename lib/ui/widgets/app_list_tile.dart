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

class AppListTile extends StatefulWidget {
  const AppListTile({
    super.key,
    required this.entry,
    required this.state,
    required this.onOpen,
  });

  final AppImageEntry entry;
  final AppState state;
  final VoidCallback onOpen;

  @override
  State<AppListTile> createState() => _AppListTileState();
}

class _AppListTileState extends State<AppListTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isDark = theme.brightness == Brightness.dark;
    final AppImageEntry entry = widget.entry;
    final AppState state = widget.state;
    final runtime = state.runtimeFor(entry.id);
    final Color background = Color.alphaBlend(
      scheme.primary.withValues(alpha: _hovered ? (isDark ? 0.08 : 0.035) : 0),
      scheme.surfaceContainerLowest,
    );
    final String metaLine = <String>[
      entrySubtitle(entry.categories, entry.version),
      formatBytes(entry.sizeBytes),
      entry.arch,
    ].join('  ·  ');

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _hovered
                ? scheme.primary.withValues(alpha: isDark ? 0.55 : 0.32)
                : scheme.outlineVariant.withValues(alpha: 0.48),
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            hoverColor: Colors.transparent,
            splashColor: scheme.primary.withValues(alpha: 0.06),
            onTap: widget.onOpen,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final bool showPill = constraints.maxWidth >= 660;
                  final bool showFolder = constraints.maxWidth >= 600;
                  return Row(
                    children: <Widget>[
                      AppIcon(entry: entry, size: 52),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Flexible(
                                  child: Text(
                                    entry.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, height: 1.25),
                                  ),
                                ),
                                if (entry.favorite) ...<Widget>[
                                  const SizedBox(width: 6),
                                  const Icon(Icons.star_rounded, size: 16, color: Color(0xFFF0A500)),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              metaLine,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w500),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              (entry.comment?.trim().isNotEmpty ?? false) ? entry.comment! : entry.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant.withValues(alpha: 0.9), fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      if (showPill) ...<Widget>[
                        const SizedBox(width: 10),
                        if (entry.needsAttention)
                          const MetaPill(label: '无执行权限', icon: Icons.error_outline_rounded, tone: PillTone.error)
                        else if (runtime != null && runtime.phase != UpdatePhase.checking)
                          MetaPill(
                            label: runtime.progress == null ? '更新中' : '更新中 ${(runtime.progress! * 100).round()}%',
                            icon: Icons.system_update_alt_rounded,
                            tone: PillTone.tertiary,
                          )
                        else if (entry.hasUpdate)
                          const MetaPill(label: '可更新', icon: Icons.new_releases_rounded, tone: PillTone.tertiary)
                        else if (entry.integrated)
                          const MetaPill(label: '已集成', icon: Icons.check_circle_rounded, tone: PillTone.secondary),
                      ],
                      const SizedBox(width: 12),
                      LaunchButton(entry: entry, state: state),
                      if (entry.hasUpdate) ...<Widget>[
                        const SizedBox(width: 8),
                        UpdateButton(entry: entry, state: state),
                      ],
                      if (showFolder)
                        IconButton(
                          tooltip: '在文件管理器中显示',
                          visualDensity: VisualDensity.compact,
                          iconSize: 20,
                          onPressed: () => revealAction(context, state, entry.id),
                          icon: Icon(Icons.folder_open_rounded, color: scheme.onSurfaceVariant),
                        ),
                      PopupMenuButton<EntryMenuAction>(
                        tooltip: '更多操作',
                        iconSize: 21,
                        icon: Icon(Icons.more_horiz_rounded, color: scheme.onSurfaceVariant),
                        onSelected: (EntryMenuAction action) => handleEntryMenuAction(context, state, entry.id, action),
                        itemBuilder: (BuildContext context) => buildEntryMenuItems(context, state, entry),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
