import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../services/app_environment.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../actions.dart';
import '../snack.dart';
import '../widgets/app_logo.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.state});

  final AppState state;

  Future<void> _pickScanFolder(BuildContext context) async {
    try {
      final String? dir = await getDirectoryPath(confirmButtonText: '选择文件夹');
      if (dir == null || !context.mounted) return;
      await state.addScanDir(dir);
      if (!context.mounted) return;
      showAppSnack(context, '已添加扫描文件夹并重新扫描');
    } catch (e) {
      if (!context.mounted) return;
      showAppSnack(context, errorMessageOf(e), error: true);
    }
  }

  Future<void> _changeLibraryDir(BuildContext context) async {
    try {
      final String? dir = await getDirectoryPath(confirmButtonText: '选择新的应用库');
      if (dir == null || !context.mounted) return;
      final String normalized = p.normalize(p.absolute(dir));
      if (normalized == p.normalize(p.absolute(state.config.libraryDir))) return;
      final bool? confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) {
          final ColorScheme scheme = Theme.of(dialogContext).colorScheme;
          return AlertDialog(
            icon: Icon(Icons.folder_open_rounded, color: scheme.primary, size: 30),
            title: const Text('更改应用库文件夹？'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text('之后导入的 AppImage 会被复制到新的应用库：'),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      normalized,
                      style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(fontFamily: 'DejaVu Sans Mono'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '旧库中的文件不会被移动或删除；如果它们不再位于扫描目录中，将不再显示在管理器里。',
                    style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('取消')),
              FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('更改并重新扫描')),
            ],
          );
        },
      );
      if (confirmed != true || !context.mounted) return;
      await state.setLibraryDir(normalized);
      if (!context.mounted) return;
      showAppSnack(context, '应用库已更改');
    } catch (e) {
      if (!context.mounted) return;
      showAppSnack(context, errorMessageOf(e), error: true);
    }
  }

  Future<void> _openFolder(BuildContext context, String path) async {
    try {
      await state.openWithSystem(path);
    } catch (e) {
      if (!context.mounted) return;
      showAppSnack(context, errorMessageOf(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 22, 28, 36),
      children: <Widget>[
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('设置', style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, height: 1.15)),
              const SizedBox(height: 5),
              Text(
                '个性化外观，管理扫描目录、应用菜单集成与更新器',
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 22),
              _buildAppearance(context),
              const SizedBox(height: 16),
              _buildLibraryAndIntegration(context),
              const SizedBox(height: 16),
              _buildScanFolders(context),
              const SizedBox(height: 16),
              _buildUpdates(context),
              const SizedBox(height: 16),
              _buildSecurity(context),
              const SizedBox(height: 16),
              _buildAbout(context),
              const SizedBox(height: 18),
              Center(
                child: Text(
                  'AppImage 管家 1.0.0 · MIT 许可证 · 基于 Flutter 与 Material 3 构建',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant.withValues(alpha: 0.8)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAppearance(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String mode = state.config.themeMode;
    return _SettingsCard(
      icon: Icons.palette_outlined,
      title: '外观',
      subtitle: 'Material 3 主题与动态取色',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('主题模式', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text('浅色、深色或跟随系统外观', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SegmentedButton<String>(
                segments: const <ButtonSegment<String>>[
                  ButtonSegment<String>(value: 'light', icon: Icon(Icons.light_mode_outlined, size: 17), label: Text('浅色')),
                  ButtonSegment<String>(value: 'dark', icon: Icon(Icons.dark_mode_outlined, size: 17), label: Text('深色')),
                  ButtonSegment<String>(value: 'system', icon: Icon(Icons.brightness_auto_rounded, size: 17), label: Text('跟随系统')),
                ],
                selected: <String>{mode},
                showSelectedIcon: false,
                onSelectionChanged: (Set<String> selection) => state.setThemeMode(selection.first),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(color: scheme.outlineVariant.withValues(alpha: 0.45)),
          const SizedBox(height: 14),
          Text('主题色', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(
            '选择种子颜色，Material 3 会为你生成一整套明暗配色。',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 16,
            runSpacing: 12,
            children: <Widget>[
              for (final SeedPalette palette in seedPalettes)
                _SeedSwatch(
                  palette: palette,
                  selected: state.config.seedColor == palette.color.toARGB32(),
                  onTap: () => state.setSeedColor(palette.color.toARGB32()),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLibraryAndIntegration(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return _SettingsCard(
      icon: Icons.folder_special_outlined,
      title: '应用库与集成',
      subtitle: '导入位置与系统应用菜单',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('应用库文件夹', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(
            '导入的 AppImage 会被复制到这里并自动获得执行权限；应用库始终会被扫描。',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: <Widget>[
                Icon(Icons.folder_outlined, size: 19, color: scheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Tooltip(
                    message: state.config.libraryDir,
                    child: Text(
                      state.config.libraryDir,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'DejaVu Sans Mono', fontSize: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: () => _changeLibraryDir(context),
                  icon: const Icon(Icons.folder_open_rounded, size: 17),
                  label: const Text('更改…'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Divider(color: scheme.outlineVariant.withValues(alpha: 0.45)),
          _SwitchRow(
            title: '导入后自动添加到应用菜单',
            subtitle: '在 ~/.local/share/applications 写入用户级 .desktop 文件，不触碰系统目录，也不需要管理员权限。',
            value: state.config.autoIntegrate,
            onChanged: state.setAutoIntegrate,
          ),
        ],
      ),
    );
  }

  Widget _buildScanFolders(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<String> dirs = state.config.extraScanDirs;
    return _SettingsCard(
      icon: Icons.travel_explore_rounded,
      title: '扫描目录',
      subtitle: '自动发现已有的 AppImage',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '管理器会递归查找 .AppImage 文件（最多 4 层，跳过隐藏目录、符号链接与常见缓存目录）。',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
          ),
          const SizedBox(height: 12),
          if (dirs.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                '还没有额外扫描目录。可以添加 Downloads、AppImages 或其他存放 AppImage 的文件夹。',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
              ),
            )
          else
            for (int i = 0; i < dirs.length; i++) ...<Widget>[
              _ScanDirRow(
                dir: dirs[i],
                count: state.entries.where((e) => pathIsSameOrInside(e.path, dirs[i])).length,
                exists: Directory(dirs[i]).existsSync(),
                onRemove: () async {
                  await state.removeScanDir(dirs[i]);
                  if (context.mounted) showAppSnack(context, '已移除扫描文件夹');
                },
              ),
              if (i != dirs.length - 1)
                Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.4)),
            ],
          if (state.config.ignoredPaths.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Divider(color: scheme.outlineVariant.withValues(alpha: 0.45)),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Icon(Icons.visibility_off_outlined, size: 19, color: scheme.onSurfaceVariant),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('已隐藏 ${state.config.ignoredPaths.length} 个条目', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text('“仅从列表隐藏”不会删除文件，恢复后会重新出现在列表中。', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () async {
                    await state.restoreHidden();
                    if (context.mounted) showAppSnack(context, '已恢复所有隐藏的条目');
                  },
                  child: const Text('全部恢复'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _pickScanFolder(context),
            icon: const Icon(Icons.create_new_folder_outlined, size: 18),
            label: const Text('添加文件夹'),
          ),
        ],
      ),
    );
  }

  Widget _buildUpdates(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return _SettingsCard(
      icon: Icons.system_update_alt_rounded,
      title: '更新',
      subtitle: '由管理器实现的检查、校验与替换流程',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '管理器自行实现更新：读取 JSON 清单、AppImage 内置 zsync / GitHub Releases 信息，计算本地摘要，下载到同目录临时文件，校验摘要与大小后原子替换。AppImage 格式本身不带自动更新。',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.55),
          ),
          const SizedBox(height: 6),
          _SwitchRow(
            title: '自动检查更新',
            subtitle: '启动后检查已配置更新源的应用；6 小时内不重复检查。',
            value: state.config.autoCheckUpdates,
            onChanged: state.setAutoCheckUpdates,
          ),
          Divider(color: scheme.outlineVariant.withValues(alpha: 0.4)),
          _SwitchRow(
            title: '自动安装可用更新',
            subtitle: '仅当下载通过摘要与文件大小校验后才会替换；任何校验失败都会保留旧版本。',
            value: state.config.autoInstallUpdates,
            onChanged: state.setAutoInstallUpdates,
          ),
          Divider(color: scheme.outlineVariant.withValues(alpha: 0.4)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              OutlinedButton.icon(
                onPressed: state.checkingAll ? null : () => state.checkAllUpdates(),
                icon: state.checkingAll
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.sync_rounded, size: 18),
                label: Text(state.checkingAll ? '正在检查…' : '立即检查全部更新'),
              ),
              Text(
                '只接受 HTTPS 更新源',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.tertiaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.verified_user_outlined, size: 18, color: scheme.onTertiaryContainer),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'JSON 更新清单强制要求 SHA-256；内置 zsync / GitHub Releases 源使用其控制文件提供的 SHA-1 与文件长度进行校验。',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onTertiaryContainer, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecurity(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return _SettingsCard(
      icon: Icons.shield_outlined,
      title: '安全边界',
      subtitle: '管理器如何约束自身行为',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const _SecurityBullet(
            icon: Icons.person_outline_rounded,
            text: '以当前用户身份运行，从不调用 sudo / pkexec 提权；只写入用户级配置、缓存、~/.local/share/applications 与应用库目录。',
          ),
          const _SecurityBullet(
            icon: Icons.visibility_off_outlined,
            text: '扫描与解析阶段从不执行 AppImage：ELF 仅做只读头部解析，内置图标与描述由受信任的 unsquashfs 以只读方式读取，并限制超时与输出大小。',
          ),
          const _SecurityBullet(
            icon: Icons.code_off_rounded,
            text: '应用菜单集成不采用 AppImage 内的 Exec 命令，Exec 永远只引用 AppImage 自身路径；desktop 字段经过清理与转义，图标只从受校验的缓存复制。',
          ),
          const _SecurityBullet(
            icon: Icons.gpp_maybe_outlined,
            text: '更新只接受 HTTPS，逐跳校验重定向，拒绝内嵌凭据与未校验摘要；下载文件先写入同目录临时文件，校验失败不会改动原文件。',
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.errorContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.warning_amber_rounded, size: 18, color: scheme.onErrorContainer),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'AppImage 的沙箱隔离弱于 Flatpak，运行后的权限取决于应用本身。管理器只能保护自身的操作边界，请只添加来源可信的 AppImage。',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onErrorContainer, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAbout(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool hasUnsquashfs = state.env.hasUnsquashfs();
    return _SettingsCard(
      icon: Icons.info_outline_rounded,
      title: '关于与诊断',
      subtitle: '版本、工具与目录',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const AppLogo(size: 50),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('AppImage 管家', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text('版本 1.0.0 · Flutter + Material 3', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '专注于 Linux 桌面体验的 AppImage 管理器：发现、启动、集成并安全地更新你的 AppImage 应用。',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.55),
          ),
          const SizedBox(height: 14),
          _DiagRow(
            label: 'unsquashfs',
            ok: hasUnsquashfs,
            text: hasUnsquashfs
                ? '可用 · 可读取 AppImage 内置图标、名称与描述'
                : '未找到 · 安装 squashfs-tools 后可解析内置图标与描述',
          ),
          _DiagRow(
            label: '更新下载器',
            ok: true,
            text: 'HTTPS · 摘要校验 · 临时文件 · 原子替换',
          ),
          _DiagRow(
            label: '应用菜单目录',
            ok: true,
            text: state.env.applicationsDir,
            mono: true,
          ),
          _DiagRow(
            label: '配置目录',
            ok: true,
            text: state.env.configDir,
            mono: true,
            isLast: true,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              OutlinedButton.icon(
                onPressed: () => _openFolder(context, state.env.configDir),
                icon: const Icon(Icons.settings_outlined, size: 18),
                label: const Text('打开配置文件夹'),
              ),
              OutlinedButton.icon(
                onPressed: () => _openFolder(context, state.config.libraryDir),
                icon: const Icon(Icons.folder_open_rounded, size: 18),
                label: const Text('打开应用库'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.icon, required this.title, this.subtitle, required this.child});
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isDark = theme.brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.48)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.14 : 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer.withValues(alpha: isDark ? 0.75 : 0.9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 20, color: scheme.onPrimaryContainer),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    if (subtitle != null)
                      Text(subtitle!, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _SeedSwatch extends StatefulWidget {
  const _SeedSwatch({required this.palette, required this.selected, required this.onTap});
  final SeedPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SeedSwatch> createState() => _SeedSwatchState();
}

class _SeedSwatchState extends State<_SeedSwatch> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Tooltip(
      message: widget.palette.name,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: widget.onTap,
        onHover: (bool value) => setState(() => _hovered = value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 46,
                height: 46,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: widget.selected ? scheme.primary : Colors.transparent,
                    width: 2.5,
                  ),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: widget.palette.color,
                    shape: BoxShape.circle,
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: widget.palette.color.withValues(alpha: _hovered ? 0.42 : 0.24),
                        blurRadius: _hovered ? 12 : 7,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: widget.selected ? const Icon(Icons.check_rounded, size: 20, color: Colors.white) : null,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                widget.palette.name,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12,
                  fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
                  color: widget.selected ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.title, required this.subtitle, required this.value, required this.onChanged});
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(subtitle, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.5)),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _ScanDirRow extends StatelessWidget {
  const _ScanDirRow({required this.dir, required this.count, required this.exists, required this.onRemove});
  final String dir;
  final int count;
  final bool exists;
  final Future<void> Function() onRemove;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              exists ? Icons.folder_open_rounded : Icons.folder_off_outlined,
              size: 19,
              color: exists ? scheme.onSurfaceVariant : scheme.error,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Tooltip(
                  message: dir,
                  child: Text(
                    dir,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600, fontSize: 13.5),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  exists ? (count > 0 ? '发现 $count 个 AppImage' : '暂未发现 AppImage') : '文件夹不存在，扫描时会被跳过',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: exists ? scheme.onSurfaceVariant : scheme.error,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: '移除扫描目录',
            onPressed: onRemove,
            icon: Icon(Icons.close_rounded, size: 19, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _SecurityBullet extends StatelessWidget {
  const _SecurityBullet({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 1.5),
            child: Icon(icon, size: 18, color: scheme.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.6)),
          ),
        ],
      ),
    );
  }
}

class _DiagRow extends StatelessWidget {
  const _DiagRow({required this.label, required this.ok, required this.text, this.mono = false, this.isLast = false});
  final String label;
  final bool ok;
  final String text;
  final bool mono;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      padding: EdgeInsets.only(top: 8, bottom: isLast ? 4 : 8),
      decoration: isLast
          ? null
          : BoxDecoration(
              border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.32))),
            ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
              size: 17,
              color: ok ? scheme.primary : scheme.error,
            ),
          ),
          const SizedBox(width: 9),
          SizedBox(
            width: 104,
            child: Text(label, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, fontSize: 12.5)),
          ),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: ok ? scheme.onSurface : scheme.error,
                fontSize: 12.5,
                height: 1.5,
                fontFamily: mono ? 'DejaVu Sans Mono' : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
