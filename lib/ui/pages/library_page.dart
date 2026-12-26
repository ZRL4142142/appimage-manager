import 'package:material_ui/material_ui.dart';

import '../../models/appimage_entry.dart';
import '../../state/app_state.dart';
import '../../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_list_tile.dart';
import '../widgets/empty_state.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({
    super.key,
    required this.state,
    required this.onOpenEntry,
    required this.onImport,
  });

  final AppState state;
  final ValueChanged<String> onOpenEntry;
  final VoidCallback onImport;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  late final TextEditingController _searchController;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.state.query);
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void didUpdateWidget(covariant LibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_searchController.text != widget.state.query) {
      _searchController.value = TextEditingValue(
        text: widget.state.query,
        selection: TextSelection.collapsed(offset: widget.state.query.length),
      );
    }
  }

  void _onSearchChanged() {
    if (widget.state.query != _searchController.text) {
      widget.state.setQuery(_searchController.text);
    }
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = widget.state;
    final LibrarySection section = state.section;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildHeader(context, state),
        if (state.scanError != null) _ErrorBanner(message: state.scanError!, onRetry: () => state.scan()),
        if (state.importProgress != null) _ImportBanner(progress: state.importProgress!),
        _ActiveUpdateBanner(state: state),
        if (section == LibrarySection.all) _FilterBar(state: state),
        _Toolbar(
          state: state,
          searchController: _searchController,
          onClearSearch: () => _searchController.clear(),
        ),
        Expanded(child: _buildContent(context, state)),
      ],
    );
  }

  Widget _buildHeader(BuildContext context, AppState state) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final LibrarySection section = state.section;
    final String title = switch (section) {
      LibrarySection.all => '全部应用',
      LibrarySection.favorites => '收藏',
      LibrarySection.integrated => '已集成',
      LibrarySection.updates => '可更新',
      LibrarySection.attention => '需修复',
      LibrarySection.settings => '设置',
    };
    final String subtitle = switch (section) {
      LibrarySection.all => state.entries.isEmpty
          ? '管理、启动并集成你的 AppImage 应用'
          : '共 ${state.entries.length} 个应用 · ${state.countForSection(LibrarySection.integrated)} 个已集成 · 占用 ${formatBytes(state.totalSizeBytes)}',
      LibrarySection.favorites => '常驻手边的应用，随时一键启动',
      LibrarySection.integrated => '已出现在系统应用菜单中的 AppImage',
      LibrarySection.updates => '检查更新源、校验摘要并安全替换旧版本',
      LibrarySection.attention => '缺少执行权限的 AppImage，修复后即可启动',
      LibrarySection.settings => '',
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 22, 28, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, height: 1.15),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant, height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton.filledTonal(
                      tooltip: '重新扫描应用文件夹',
                      onPressed: state.scanning ? null : () => state.scan(),
                      icon: state.scanning
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.refresh_rounded, size: 21),
                    ),
                    if (section == LibrarySection.updates) ...<Widget>[
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        onPressed: state.checkingAll ? null : () => state.checkAllUpdates(),
                        icon: state.checkingAll
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.sync_rounded, size: 19),
                        label: Text(state.checkingAll ? '检查中…' : '检查全部更新'),
                      ),
                    ],
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: state.isImporting ? null : widget.onImport,
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: const Text('添加 AppImage'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (state.scanning && state.entries.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: <Widget>[
                  SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2, color: scheme.primary)),
                  const SizedBox(width: 8),
                  Text(
                    state.scanProgress ?? '正在扫描 AppImage…',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context, AppState state) {
    final List<AppImageEntry> entries = state.visibleEntries;
    if (state.scanning && state.entries.isEmpty && state.query.trim().isEmpty) {
      return _LoadingState(message: state.scanProgress ?? '正在扫描 AppImage…');
    }
    if (entries.isEmpty) {
      return _buildEmptyState(context, state);
    }
    if (state.isListView) {
      return Scrollbar(
        controller: _scrollController,
        child: ListView.separated(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(28, 10, 28, 28),
          itemCount: entries.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (BuildContext context, int index) {
            final AppImageEntry entry = entries[index];
            return AppListTile(
              key: ValueKey<String>('list-${entry.id}-${entry.modifiedAt.millisecondsSinceEpoch}'),
              entry: entry,
              state: state,
              onOpen: () => widget.onOpenEntry(entry.id),
            );
          },
        ),
      );
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double usable = constraints.maxWidth - 56;
        final int columns = (usable / 360).floor().clamp(1, 4);
        return Scrollbar(
          controller: _scrollController,
          child: CustomScrollView(
            controller: _scrollController,
            slivers: <Widget>[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(28, 10, 28, 28),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisExtent: 242,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (BuildContext context, int index) {
                      final AppImageEntry entry = entries[index];
                      return AppCard(
                        key: ValueKey<String>('card-${entry.id}-${entry.modifiedAt.millisecondsSinceEpoch}'),
                        entry: entry,
                        state: state,
                        onOpen: () => widget.onOpenEntry(entry.id),
                      );
                    },
                    childCount: entries.length,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEmptyState(BuildContext context, AppState state) {
    final bool hasQuery = state.query.trim().isNotEmpty || state.filter != LibraryFilter.all;
    final bool hasAny = state.entries.isNotEmpty;
    switch (state.section) {
      case LibrarySection.all:
        if (!hasAny) {
          return EmptyState(
            icon: Icons.widgets_rounded,
            title: '应用库还是空的',
            message: '添加一个 AppImage，或让管理器扫描已有文件夹。管理器只读取元数据，扫描时不会执行任何 AppImage。',
            actions: <Widget>[
              FilledButton.icon(
                onPressed: widget.onImport,
                icon: const Icon(Icons.add_rounded, size: 19),
                label: const Text('添加 AppImage'),
              ),
              OutlinedButton.icon(
                onPressed: () => state.setSection(LibrarySection.settings),
                icon: const Icon(Icons.folder_open_rounded, size: 18),
                label: const Text('扫描文件夹设置'),
              ),
            ],
          );
        }
        if (hasQuery) {
          return EmptyState(
            icon: Icons.search_off_rounded,
            title: '没有符合条件的应用',
            message: '没有找到匹配“${state.query.trim()}”的应用。试试更换关键词，或清除筛选条件。',
            tone: EmptyTone.secondary,
            actions: <Widget>[
              OutlinedButton.icon(
                onPressed: state.clearQueryAndFilter,
                icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
                label: const Text('清除搜索与筛选'),
              ),
            ],
          );
        }
      case LibrarySection.favorites:
        return EmptyState(
          icon: Icons.star_outline_rounded,
          title: '还没有收藏',
          message: '点击应用卡片上的星标，把常用 AppImage 固定在这里，随时快速启动。',
          tone: EmptyTone.tertiary,
          actions: <Widget>[
            FilledButton.tonalIcon(
              onPressed: () => state.setSection(LibrarySection.all),
              icon: const Icon(Icons.grid_view_rounded, size: 18),
              label: const Text('浏览全部应用'),
            ),
          ],
        );
      case LibrarySection.integrated:
        return EmptyState(
          icon: Icons.add_to_home_screen_rounded,
          title: '还没有集成到应用菜单',
          message: '将 AppImage 添加到系统应用菜单后，无需打开管理器也可从启动器直接运行。管理器只会写入用户级目录，不需要管理员权限。',
          actions: <Widget>[
            FilledButton.tonalIcon(
              onPressed: () => state.setSection(LibrarySection.all),
              icon: const Icon(Icons.grid_view_rounded, size: 18),
              label: const Text('去选择应用'),
            ),
          ],
        );
      case LibrarySection.updates:
        final bool hasSources = state.entries.any((AppImageEntry e) => e.hasUpdateSource);
        return EmptyState(
          icon: Icons.system_update_alt_rounded,
          title: hasSources ? '暂无可用更新' : '还没有配置更新源',
          message: hasSources
              ? '已配置更新源的应用目前都是最新版本。可以立即再次检查，或稍后由管理器自动检查。'
              : '更新由管理器自行实现：读取 JSON 清单、zsync 或 GitHub Releases 信息，下载后校验摘要并原子替换。在应用详情中配置更新源后，可用更新会显示在这里。',
          tone: EmptyTone.tertiary,
          actions: <Widget>[
            if (hasSources)
              FilledButton.tonalIcon(
                onPressed: state.checkingAll ? null : () => state.checkAllUpdates(),
                icon: const Icon(Icons.sync_rounded, size: 18),
                label: const Text('检查全部更新'),
              ),
            if (hasSources)
              OutlinedButton.icon(
                onPressed: () => state.setSection(LibrarySection.all),
                icon: const Icon(Icons.grid_view_rounded, size: 18),
                label: const Text('浏览全部应用'),
              )
            else
              FilledButton.tonalIcon(
                onPressed: () => state.setSection(LibrarySection.all),
                icon: const Icon(Icons.grid_view_rounded, size: 18),
                label: const Text('去应用详情配置'),
              ),
          ],
        );
      case LibrarySection.attention:
        return const EmptyState(
          icon: Icons.task_alt_rounded,
          title: '一切正常',
          message: '没有被标记为需要修复的 AppImage。所有可执行文件都具备执行权限，可以正常启动。',
          tone: EmptyTone.secondary,
        );
      case LibrarySection.settings:
        return const SizedBox.shrink();
    }
    return const SizedBox.shrink();
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final List<(LibraryFilter, String)> options = <(LibraryFilter, String)>[
      (LibraryFilter.all, '全部'),
      (LibraryFilter.integrated, '已集成'),
      (LibraryFilter.notIntegrated, '未集成'),
      (LibraryFilter.attention, '需修复'),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 16, 28, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          for (final (LibraryFilter filter, String label) in options)
            _FilterChip(
              label: label,
              count: state.countForFilter(filter),
              selected: state.filter == filter,
              onTap: () => state.setFilter(filter),
            ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.count, required this.selected, required this.onTap});
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color background = selected ? scheme.secondaryContainer : scheme.surfaceContainerLowest;
    final Color foreground = selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;
    final Color countBackground = selected
        ? scheme.onSecondaryContainer.withValues(alpha: 0.12)
        : scheme.surfaceContainerHighest.withValues(alpha: 0.8);
    return Material(
      color: background,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? Colors.transparent : scheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 7, 8, 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: foreground,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 7),
              Container(
                constraints: const BoxConstraints(minWidth: 22),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: countBackground, borderRadius: BorderRadius.circular(20)),
                child: Text(
                  '$count',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, height: 1.15, color: foreground),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({required this.state, required this.searchController, required this.onClearSearch});
  final AppState state;
  final TextEditingController searchController;
  final VoidCallback onClearSearch;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 14, 28, 2),
      child: Row(
        children: <Widget>[
          Expanded(
            child: SizedBox(
              height: 48,
              child: TextField(
                controller: searchController,
                textInputAction: TextInputAction.search,
                style: theme.textTheme.bodyMedium?.copyWith(fontSize: 14),
                decoration: InputDecoration(
                  hintText: '搜索名称、分类或路径…',
                  prefixIcon: const Icon(Icons.search_rounded, size: 21),
                  suffixIcon: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: searchController,
                    builder: (BuildContext context, TextEditingValue value, Widget? _) {
                      if (value.text.isEmpty) return const SizedBox.shrink();
                      return IconButton(
                        tooltip: '清除搜索',
                        onPressed: onClearSearch,
                        icon: const Icon(Icons.close_rounded, size: 18),
                      );
                    },
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          PopupMenuButton<LibrarySortMode>(
            tooltip: '排序方式',
            position: PopupMenuPosition.under,
            offset: const Offset(0, 6),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            onSelected: state.setSortMode,
            itemBuilder: (BuildContext context) => <PopupMenuEntry<LibrarySortMode>>[
              for (final (LibrarySortMode mode, String label, IconData icon) in <(LibrarySortMode, String, IconData)>[
                (LibrarySortMode.name, '按名称排序', Icons.sort_by_alpha_rounded),
                (LibrarySortMode.modified, '按修改时间排序', Icons.schedule_rounded),
                (LibrarySortMode.size, '按文件大小排序', Icons.sd_storage_rounded),
                (LibrarySortMode.lastLaunched, '按最近启动排序', Icons.history_rounded),
              ])
                PopupMenuItem<LibrarySortMode>(
                  value: mode,
                  height: 42,
                  child: Row(
                    children: <Widget>[
                      Icon(icon, size: 18, color: state.sortMode == mode ? scheme.primary : scheme.onSurfaceVariant),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            color: state.sortMode == mode ? scheme.primary : scheme.onSurface,
                            fontWeight: state.sortMode == mode ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                      if (state.sortMode == mode) Icon(Icons.check_rounded, size: 18, color: scheme.primary),
                    ],
                  ),
                ),
            ],
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.65)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.swap_vert_rounded, size: 19, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 7),
                  Text(switch (state.sortMode) {
                    LibrarySortMode.name => '名称',
                    LibrarySortMode.modified => '最近修改',
                    LibrarySortMode.size => '大小',
                    LibrarySortMode.lastLaunched => '最近启动',
                  }, style: theme.textTheme.labelLarge?.copyWith(fontSize: 13.5)),
                  const SizedBox(width: 2),
                  Icon(Icons.arrow_drop_down_rounded, size: 21, color: scheme.onSurfaceVariant),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            height: 48,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.65)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _ViewToggleButton(
                  tooltip: '网格视图',
                  icon: Icons.grid_view_rounded,
                  selected: !state.isListView,
                  onTap: () => state.setViewMode('grid'),
                ),
                _ViewToggleButton(
                  tooltip: '列表视图',
                  icon: Icons.view_agenda_outlined,
                  selected: state.isListView,
                  onTap: () => state.setViewMode('list'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ViewToggleButton extends StatelessWidget {
  const _ViewToggleButton({required this.tooltip, required this.icon, required this.selected, required this.onTap});
  final String tooltip;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: selected ? scheme.secondaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(13),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(
              icon,
              size: 20,
              color: selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(width: 30, height: 30, child: CircularProgressIndicator(strokeWidth: 3, color: scheme.primary)),
          const SizedBox(height: 16),
          Text(message, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _ImportBanner extends StatelessWidget {
  const _ImportBanner({required this.progress});
  final ImportProgress progress;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(28, 14, 28, 0),
      padding: const EdgeInsets.fromLTRB(14, 11, 16, 12),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.upload_file_rounded, size: 18, color: scheme.onPrimaryContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '正在导入 ${progress.fileName}（${progress.index}/${progress.total}）',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(color: scheme.onPrimaryContainer),
                ),
              ),
              Text(
                '${formatBytes(progress.copiedBytes)} / ${formatBytes(progress.totalBytes)}',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onPrimaryContainer),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: progress.fraction,
              minHeight: 5,
              color: scheme.primary,
              backgroundColor: scheme.onPrimaryContainer.withValues(alpha: 0.15),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActiveUpdateBanner extends StatelessWidget {
  const _ActiveUpdateBanner({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    String? id;
    UpdateRuntimeState? runtime;
    for (final entry in state.entries) {
      final value = state.runtimeFor(entry.id);
      if (value != null && (value.phase == UpdatePhase.downloading || value.phase == UpdatePhase.installing)) {
        id = entry.id;
        runtime = value;
        break;
      }
    }
    if (id == null || runtime == null) return const SizedBox.shrink();
    final entry = state.entryById(id);
    if (entry == null) return const SizedBox.shrink();
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final int? percent = runtime.progress == null ? null : (runtime.progress! * 100).round();
    return Container(
      margin: const EdgeInsets.fromLTRB(28, 14, 28, 0),
      padding: const EdgeInsets.fromLTRB(14, 11, 16, 12),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.system_update_alt_rounded, size: 18, color: scheme.onTertiaryContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  runtime.phase == UpdatePhase.installing ? '正在替换 ${entry.name}…' : '正在下载并校验 ${entry.name} 的更新…',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(color: scheme.onTertiaryContainer),
                ),
              ),
              if (percent != null)
                Text('$percent%', style: theme.textTheme.labelMedium?.copyWith(color: scheme.onTertiaryContainer)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: runtime.phase == UpdatePhase.installing ? 1 : runtime.progress,
              minHeight: 5,
              color: scheme.tertiary,
              backgroundColor: scheme.onTertiaryContainer.withValues(alpha: 0.15),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(28, 14, 28, 0),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.error_outline_rounded, size: 18, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: TextStyle(color: scheme.onErrorContainer, fontSize: 13)),
          ),
          TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}
