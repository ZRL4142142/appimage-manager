import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../services/native_bridge.dart';
import '../state/app_state.dart';
import 'actions.dart';
import 'dialogs/detail_dialog.dart';
import 'pages/library_page.dart';
import 'pages/settings_page.dart';
import 'snack.dart';
import 'widgets/app_logo.dart';
import 'widgets/status_pill.dart';

class _SectionInfo {
  const _SectionInfo({
    required this.section,
    required this.label,
    required this.shortLabel,
    required this.icon,
    required this.selectedIcon,
  });

  final LibrarySection section;
  final String label;
  final String shortLabel;
  final IconData icon;
  final IconData selectedIcon;
}

const List<_SectionInfo> _sections = <_SectionInfo>[
  _SectionInfo(
    section: LibrarySection.all,
    label: '全部应用',
    shortLabel: '全部',
    icon: Icons.widgets_outlined,
    selectedIcon: Icons.widgets_rounded,
  ),
  _SectionInfo(
    section: LibrarySection.favorites,
    label: '收藏',
    shortLabel: '收藏',
    icon: Icons.star_outline_rounded,
    selectedIcon: Icons.star_rounded,
  ),
  _SectionInfo(
    section: LibrarySection.integrated,
    label: '已集成',
    shortLabel: '集成',
    icon: Icons.add_to_home_screen_outlined,
    selectedIcon: Icons.add_to_home_screen_rounded,
  ),
  _SectionInfo(
    section: LibrarySection.updates,
    label: '可更新',
    shortLabel: '更新',
    icon: Icons.system_update_alt_rounded,
    selectedIcon: Icons.system_update_alt_rounded,
  ),
  _SectionInfo(
    section: LibrarySection.attention,
    label: '需修复',
    shortLabel: '修复',
    icon: Icons.build_outlined,
    selectedIcon: Icons.build_rounded,
  ),
  _SectionInfo(
    section: LibrarySection.settings,
    label: '设置',
    shortLabel: '设置',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings_rounded,
  ),
];

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.state});

  final AppState state;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  StreamSubscription<String>? _messageSub;
  bool _handlingDrop = false;

  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    _messageSub = state.messages.listen(_showMessage);
    NativeBridge.registerFileDropHandler(_onFilesDropped);
  }

  @override
  void didUpdateWidget(covariant HomeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) {
      _messageSub?.cancel();
      _messageSub = widget.state.messages.listen(_showMessage);
      NativeBridge.registerFileDropHandler(_onFilesDropped);
    }
  }

  @override
  void dispose() {
    _messageSub?.cancel();
    super.dispose();
  }

  void _showMessage(String message) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showAppSnack(context, message);
    });
  }

  void _onFilesDropped(List<String> paths) {
    unawaited(_handleDroppedPaths(paths));
  }

  Future<void> _handleDroppedPaths(List<String> paths) async {
    if (_handlingDrop) return;
    _handlingDrop = true;
    try {
      final List<String> dirs = <String>[];
      final List<String> files = <String>[];
      for (final String path in paths) {
        if (FileSystemEntity.typeSync(path, followLinks: false) == FileSystemEntityType.directory) {
          dirs.add(path);
        } else {
          files.add(path);
        }
      }
      final List<String> dirErrors = <String>[];
      for (final String dir in dirs) {
        try {
          await state.addScanDir(dir);
        } catch (e) {
          dirErrors.add(errorMessageOf(e));
        }
      }
      if (!mounted) return;
      if (dirErrors.isNotEmpty) {
        if (files.isNotEmpty) await _importPaths(files);
        if (!mounted) return;
        await showErrorDialog(context, title: '无法添加扫描文件夹', message: dirErrors.join('\n'));
        return;
      }
      if (dirs.isNotEmpty && files.isEmpty) {
        if (!mounted) return;
        showAppSnack(context, dirs.length == 1 ? '已添加扫描文件夹并重新扫描' : '已添加 ${dirs.length} 个扫描文件夹并重新扫描');
        return;
      }
      if (files.isNotEmpty) {
        await _importPaths(files, mentionScanDir: dirs.isNotEmpty);
      }
    } finally {
      _handlingDrop = false;
    }
  }

  Future<void> _pickImport() async {
    try {
      final XTypeGroup group = XTypeGroup(
        label: 'AppImage',
        extensions: <String>['AppImage', 'appimage'],
        mimeTypes: <String>['application/vnd.appimage', 'application/x-iso9660-appimage'],
      );
      final List<XFile> picked = await openFiles(
        acceptedTypeGroups: <XTypeGroup>[group],
        confirmButtonText: '添加',
      );
      if (picked.isEmpty || !mounted) return;
      await _importPaths(picked.map((XFile file) => file.path).toList(growable: false));
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, '无法打开文件选择器：${errorMessageOf(e)}', error: true, duration: const Duration(seconds: 5));
    }
  }

  Future<void> _importPaths(List<String> paths, {bool mentionScanDir = false}) async {
    if (state.isImporting) {
      if (mounted) showAppSnack(context, '正在导入其他应用，请稍候', error: true);
      return;
    }
    try {
      final ImportSummary summary = await state.importPaths(paths);
      if (!mounted) return;
      if (summary.failed.isNotEmpty) {
        await showErrorDialog(
          context,
          title: '部分文件导入失败',
          message: summary.failed.join('\n'),
        );
        return;
      }
      if (summary.importedCount == 0) {
        showAppSnack(context, '仅支持添加 .AppImage 文件', error: true);
        return;
      }
      final List<String> parts = <String>[
        '已导入 ${summary.importedCount} 个应用',
        if (summary.integratedCount > 0) '并集成 ${summary.integratedCount} 个到应用菜单',
        if (summary.skipped.isNotEmpty) '跳过 ${summary.skipped.length} 个非 AppImage 文件',
      ];
      if (mentionScanDir) parts.add('扫描文件夹已添加');
      showAppSnack(context, parts.join('，'));
    } catch (e) {
      if (!mounted) return;
      await showErrorDialog(context, title: '导入失败', message: errorMessageOf(e));
    }
  }

  void _openEntry(String id) {
    showEntryDetailDialog(context, state, id);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool wide = constraints.maxWidth >= 900;
        if (wide) {
          return Scaffold(
            body: Row(
              children: <Widget>[
                SizedBox(width: 258, child: _Sidebar(state: state)),
                VerticalDivider(width: 1, thickness: 1, color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.45)),
                Expanded(child: _buildContent()),
              ],
            ),
          );
        }
        return Scaffold(
          body: Column(
            children: <Widget>[
              Expanded(child: _buildContent()),
              _BottomNavigation(state: state),
            ],
          ),
        );
      },
    );
  }

  Widget _buildContent() {
    if (state.section == LibrarySection.settings) {
      return SettingsPage(state: state);
    }
    return LibraryPage(
      state: state,
      onOpenEntry: _openEntry,
      onImport: _pickImport,
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final _SectionInfo current = _sections.firstWhere(
      (_SectionInfo item) => item.section == state.section,
      orElse: () => _sections.first,
    );
    return ColoredBox(
      color: scheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 18, 18),
            child: Row(
              children: <Widget>[
                const AppLogo(size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'AppImage 管家',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '本地应用管理',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
            child: Column(
              children: <Widget>[
                for (final _SectionInfo info in _sections)
                  if (info.section != LibrarySection.settings)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _SidebarDestination(
                        info: info,
                        selected: state.section == info.section,
                        count: state.countForSection(info.section),
                        onTap: () => state.setSection(info.section),
                      ),
                    ),
              ],
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: scheme.secondaryContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(Icons.shield_outlined, size: 18, color: scheme.onSecondaryContainer),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      '仅以当前用户运行，不提权、不执行扫描到的 AppImage。所有写入限定在用户目录。',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSecondaryContainer,
                        height: 1.45,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: _SidebarDestination(
              info: _sections.last,
              selected: state.section == LibrarySection.settings,
              count: 0,
              onTap: () => state.setSection(LibrarySection.settings),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 16),
            child: Row(
              children: <Widget>[
                Icon(Icons.lock_outline_rounded, size: 13, color: scheme.onSurfaceVariant.withValues(alpha: 0.7)),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    '版本 1.0.0 · 无需 root',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant.withValues(alpha: 0.8)),
                  ),
                ),
                if (state.scanning)
                  const SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 1.8),
                  )
                else
                  Tooltip(
                    message: '当前：${current.label}',
                    child: Icon(Icons.circle, size: 6, color: scheme.primary.withValues(alpha: 0.65)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarDestination extends StatelessWidget {
  const _SidebarDestination({
    required this.info,
    required this.selected,
    required this.count,
    required this.onTap,
  });

  final _SectionInfo info;
  final bool selected;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color fg = selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;
    return Material(
      color: selected ? scheme.secondaryContainer : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: 46,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13),
            child: Row(
              children: <Widget>[
                Icon(selected ? info.selectedIcon : info.icon, size: 21, color: fg),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    info.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: selected ? scheme.onSecondaryContainer : scheme.onSurface,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                if (count > 0)
                  CountBadge(
                    count: count,
                    highlight: info.section == LibrarySection.updates || (info.section == LibrarySection.attention && count > 0),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomNavigation extends StatelessWidget {
  const _BottomNavigation({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final int index = _sections.indexWhere((_SectionInfo item) => item.section == state.section);
    final int selected = index < 0 ? 0 : index;
    return NavigationBar(
      selectedIndex: selected,
      height: 68,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      onDestinationSelected: (int value) {
        state.setSection(_sections[value].section);
      },
      destinations: <Widget>[
        for (final _SectionInfo info in _sections)
          NavigationDestination(
            icon: _navIcon(context, info, info.icon),
            selectedIcon: _navIcon(context, info, info.selectedIcon),
            label: info.shortLabel,
            tooltip: info.label,
          ),
      ],
    );
  }

  Widget _navIcon(BuildContext context, _SectionInfo info, IconData icon) {
    final int count = state.countForSection(info.section);
    final bool showBadge = count > 0 &&
        (info.section == LibrarySection.updates || info.section == LibrarySection.attention);
    if (!showBadge) return Icon(icon);
    return Badge(
      label: Text('$count'),
      child: Icon(icon),
    );
  }
}
