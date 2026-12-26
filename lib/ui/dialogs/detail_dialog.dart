import 'package:material_ui/material_ui.dart';

import '../../models/appimage_entry.dart';
import '../../models/update_models.dart';
import '../../services/update_service.dart';
import '../../state/app_state.dart';
import '../../utils/category_utils.dart';
import '../../utils/formatters.dart';
import '../actions.dart';
import '../widgets/app_icon.dart';
import '../widgets/status_pill.dart';
import 'update_source_dialog.dart';

Future<void> showEntryDetailDialog(BuildContext context, AppState state, String entryId) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) => EntryDetailDialog(state: state, entryId: entryId),
  );
}

class EntryDetailDialog extends StatelessWidget {
  const EntryDetailDialog({super.key, required this.state, required this.entryId});

  final AppState state;
  final String entryId;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (BuildContext context, Widget? _) {
        final AppImageEntry? entry = state.entryById(entryId);
        if (entry == null) {
          return AlertDialog(
            title: const Text('应用已移除'),
            content: const Text('这个 AppImage 已不在管理器中。'),
            actions: <Widget>[
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('关闭'),
              ),
            ],
          );
        }
        return _DetailBody(entry: entry, state: state);
      },
    );
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({required this.entry, required this.state});

  final AppImageEntry entry;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Size screen = MediaQuery.sizeOf(context);
    final String subtitle = entrySubtitle(entry.categories, entry.version);
    final String? warning = entry.metadataWarning;

    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 700, maxHeight: screen.height * 0.9),
        child: Material(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(28),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: <Widget>[
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(26, 24, 26, 26),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.only(right: 34),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          AppIcon(entry: entry, size: 76),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                const SizedBox(height: 2),
                                Text(
                                  entry.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, height: 1.2),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  subtitle,
                                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w500),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: <Widget>[
                                    MetaPill(label: entry.arch, icon: Icons.memory_rounded),
                                    MetaPill(label: formatBytes(entry.sizeBytes), icon: Icons.sd_storage_rounded),
                                    MetaPill(label: entry.appImageType, icon: Icons.inventory_2_outlined),
                                    if (entry.integrated)
                                      const MetaPill(label: '已集成', icon: Icons.check_circle_rounded, tone: PillTone.secondary),
                                    if (entry.needsAttention)
                                      const MetaPill(label: '无执行权限', icon: Icons.error_outline_rounded, tone: PillTone.error),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (entry.comment != null && entry.comment!.trim().isNotEmpty) ...<Widget>[
                      const SizedBox(height: 16),
                      Text(
                        entry.comment!,
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant, height: 1.65),
                      ),
                    ],
                    if (entry.needsAttention) ...<Widget>[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                        decoration: BoxDecoration(
                          color: scheme.errorContainer.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          children: <Widget>[
                            Icon(Icons.lock_open_rounded, size: 20, color: scheme.onErrorContainer),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text('缺少执行权限', style: theme.textTheme.titleSmall?.copyWith(color: scheme.onErrorContainer)),
                                  const SizedBox(height: 2),
                                  Text(
                                    '修复可执行位后即可启动该 AppImage。管理器不会自动赋予权限。',
                                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onErrorContainer, height: 1.45),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: scheme.onErrorContainer,
                                foregroundColor: scheme.errorContainer,
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                              ),
                              onPressed: () => fixPermissionsAction(context, state, entry.id),
                              child: const Text('修复权限'),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (warning != null) ...<Widget>[
                      const SizedBox(height: 12),
                      _WarningBanner(entry: entry, state: state, warning: warning),
                    ],
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: <Widget>[
                        if (entry.needsAttention)
                          FilledButton.icon(
                            onPressed: () => fixPermissionsAction(context, state, entry.id),
                            icon: const Icon(Icons.build_rounded, size: 18),
                            label: const Text('修复权限'),
                          )
                        else
                          FilledButton.icon(
                            onPressed: () => launchEntryAction(context, state, entry.id),
                            icon: const Icon(Icons.play_arrow_rounded, size: 20),
                            label: const Text('启动'),
                          ),
                        FilledButton.tonalIcon(
                          style: entry.integrated
                              ? FilledButton.styleFrom(
                                  backgroundColor: scheme.secondaryContainer,
                                  foregroundColor: scheme.onSecondaryContainer,
                                )
                              : null,
                          onPressed: () => entry.integrated
                              ? removeIntegrationAction(context, state, entry.id)
                              : integrateAction(context, state, entry.id),
                          icon: Icon(
                            entry.integrated ? Icons.remove_circle_outline_rounded : Icons.add_to_home_screen_rounded,
                            size: 18,
                          ),
                          label: Text(entry.integrated ? '从应用菜单移除' : '添加到应用菜单'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => revealAction(context, state, entry.id),
                          icon: const Icon(Icons.folder_open_rounded, size: 18),
                          label: const Text('打开所在文件夹'),
                        ),
                        OutlinedButton.icon(
                          style: entry.favorite
                              ? OutlinedButton.styleFrom(
                                  foregroundColor: scheme.primary,
                                  side: BorderSide(color: scheme.primary.withValues(alpha: 0.5)),
                                )
                              : null,
                          onPressed: () => toggleFavoriteAction(context, state, entry.id),
                          icon: Icon(
                            entry.favorite ? Icons.star_rounded : Icons.star_outline_rounded,
                            size: 18,
                            color: entry.favorite ? const Color(0xFFF0A500) : null,
                          ),
                          label: Text(entry.favorite ? '已收藏' : '收藏'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _InfoCard(entry: entry, state: state),
                    const SizedBox(height: 14),
                    _UpdateCard(entry: entry, state: state),
                  ],
                ),
              ),
              Positioned(
                top: 10,
                right: 10,
                child: IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WarningBanner extends StatelessWidget {
  const _WarningBanner({required this.entry, required this.state, required this.warning});
  final AppImageEntry entry;
  final AppState state;
  final String warning;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool missingTool = warning.contains('缺少 unsquashfs');
    final bool canRescan = !missingTool || state.env.hasUnsquashfs();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(Icons.info_outline_rounded, size: 19, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('元数据提示', style: theme.textTheme.titleSmall?.copyWith(color: scheme.onSurface)),
                const SizedBox(height: 2),
                Text(warning, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.5)),
                if (missingTool) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    state.env.hasUnsquashfs()
                        ? '已检测到 unsquashfs，可以重新解析以提取图标与描述。'
                        : '安装 squashfs-tools 后点击“重新解析”（管理器不会执行 AppImage 本身来读取元数据）。',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
                  ),
                ],
              ],
            ),
          ),
          if (canRescan) ...<Widget>[
            const SizedBox(width: 6),
            TextButton(
              onPressed: () => state.refreshMetadata(entry.id),
              child: const Text('重新解析'),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.entry, required this.state});
  final AppImageEntry entry;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<String> labels = categoryLabels(entry.categories, max: 6);
    final String launchText = entry.lastLaunchedAt != null
        ? '${formatRelative(entry.lastLaunchedAt)} · 共启动 ${entry.launchCount} 次'
        : '尚未通过管理器启动';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.info_outline_rounded, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Text('应用信息', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 10),
          _InfoRow(label: '文件名', child: Text(entry.fileName, maxLines: 2, overflow: TextOverflow.ellipsis, style: _valueStyle(theme))),
          _InfoRow(
            label: '文件路径',
            trailing: IconButton(
              tooltip: '复制路径',
              visualDensity: VisualDensity.compact,
              iconSize: 17,
              onPressed: () => copyPathAction(context, entry.path),
              icon: Icon(Icons.content_copy_rounded, color: scheme.onSurfaceVariant),
            ),
            child: Tooltip(
              message: entry.path,
              child: Text(entry.path, maxLines: 2, overflow: TextOverflow.ellipsis, style: _valueStyle(theme, mono: true, size: 12)),
            ),
          ),
          _InfoRow(
            label: '大小',
            child: Text('${formatBytes(entry.sizeBytes)}（${entry.sizeBytes} 字节）', style: _valueStyle(theme)),
          ),
          _InfoRow(
            label: '架构与类型',
            child: Text('${entry.arch} · ${entry.appImageType}', style: _valueStyle(theme)),
          ),
          _InfoRow(
            label: '版本',
            child: Text(formatVersionLabel(entry.version) ?? '未提供', style: _valueStyle(theme)),
          ),
          _InfoRow(
            label: '分类',
            child: labels.isEmpty
                ? Text('未提供', style: _valueStyle(theme, muted: true))
                : Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[for (final label in labels) MetaPill(label: label)],
                  ),
          ),
          _InfoRow(label: '修改时间', child: Text(formatDateTime(entry.modifiedAt), style: _valueStyle(theme))),
          _InfoRow(
            label: '添加时间',
            child: Text(
              entry.addedAt != null ? formatDateTime(entry.addedAt) : '扫描发现（未通过导入）',
              style: _valueStyle(theme, muted: entry.addedAt == null),
            ),
          ),
          _InfoRow(label: '启动记录', child: Text(launchText, style: _valueStyle(theme, muted: entry.lastLaunchedAt == null))),
          _InfoRow(
            label: '应用菜单',
            child: Text(
              entry.integrated ? '已添加到系统应用菜单' : '未集成（不会出现在系统应用菜单）',
              style: _valueStyle(theme, muted: !entry.integrated),
            ),
          ),
          _InfoRow(
            label: '内置更新信息',
            isLast: true,
            child: Text(
              entry.updateInfo ?? '未检测到（ELF .upd_info / desktop 字段）',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: entry.updateInfo == null ? _valueStyle(theme, muted: true) : _valueStyle(theme, mono: true, size: 12),
            ),
          ),
        ],
      ),
    );
  }

  TextStyle? _valueStyle(ThemeData theme, {bool muted = false, bool mono = false, double? size}) {
    final Color color = muted ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.onSurface;
    return theme.textTheme.bodySmall?.copyWith(
      color: color,
      fontSize: size ?? 13,
      height: 1.5,
      fontWeight: muted ? FontWeight.w400 : FontWeight.w500,
      fontFamily: mono ? 'DejaVu Sans Mono' : null,
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.child, this.trailing, this.isLast = false});
  final String label;
  final Widget child;
  final Widget? trailing;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: EdgeInsets.only(top: 7, bottom: isLast ? 6 : 7),
      decoration: isLast
          ? null
          : BoxDecoration(
              border: Border(
                bottom: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.28)),
              ),
            ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 88,
            child: Padding(
              padding: const EdgeInsets.only(top: 1.5),
              child: Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, fontSize: 12.5),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: child),
          if (trailing != null) ...<Widget>[const SizedBox(width: 4), trailing!],
        ],
      ),
    );
  }
}

class _UpdateCard extends StatelessWidget {
  const _UpdateCard({required this.entry, required this.state});
  final AppImageEntry entry;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final UpdateRuntimeState? runtime = state.runtimeFor(entry.id);
    final UpdateSnapshot? snapshot = entry.update;
    final UpdateSourceSpec? source = resolveUpdateSource(entry);
    final bool busy = runtime != null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.system_update_alt_rounded, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Text('更新', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const Spacer(),
              MetaPill(
                label: entry.updateSourceLabel,
                icon: source == null ? Icons.link_off_rounded : Icons.link_rounded,
                tone: source == null ? PillTone.neutral : PillTone.primary,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '当前版本 ${formatVersionLabel(entry.version) ?? '未知'} · 更新由管理器下载、校验并原子替换',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
          ),
          if (entry.updateFeedUrl != null && entry.updateFeedUrl!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              entry.updateFeedUrl!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'DejaVu Sans Mono',
                fontSize: 11.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (runtime != null)
            _UpdateProgress(runtime: runtime)
          else if (snapshot != null)
            _SnapshotStatus(entry: entry, state: state, snapshot: snapshot)
          else
            Text(
              source == null
                  ? '尚未配置更新源。点击“更新源设置”填写 JSON 清单，或使用 AppImage 内置更新信息。'
                  : '尚未检查更新。点击“检查更新”读取更新源并对比本地文件的摘要。',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.55),
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: busy || source == null ? null : () => checkUpdateAction(context, state, entry.id),
                icon: runtime?.phase == UpdatePhase.checking
                    ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh_rounded, size: 17),
                label: const Text('检查更新'),
              ),
              TextButton.icon(
                onPressed: busy ? null : () => showUpdateSourceDialog(context, state, entry.id),
                icon: const Icon(Icons.tune_rounded, size: 17),
                label: const Text('更新源设置…'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '仅接受 HTTPS 更新源；下载后校验摘要与文件大小，任何校验失败都不会改动原文件。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant.withValues(alpha: 0.85),
              fontSize: 11.5,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _UpdateProgress extends StatelessWidget {
  const _UpdateProgress({required this.runtime});
  final UpdateRuntimeState runtime;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String label = switch (runtime.phase) {
      UpdatePhase.checking => '正在检查更新并计算本地摘要…',
      UpdatePhase.downloading => '正在下载并校验更新文件…',
      UpdatePhase.installing => '校验通过，正在替换原文件…',
    };
    final double? value = switch (runtime.phase) {
      UpdatePhase.checking => null,
      UpdatePhase.downloading => runtime.progress,
      UpdatePhase.installing => 1.0,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(child: Text(label, style: theme.textTheme.labelLarge?.copyWith(color: scheme.primary))),
            if (runtime.phase == UpdatePhase.downloading && runtime.progress != null)
              Text('${(runtime.progress! * 100).round()}%', style: theme.textTheme.labelMedium?.copyWith(color: scheme.primary)),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(value: value, minHeight: 6),
        ),
      ],
    );
  }
}

class _SnapshotStatus extends StatelessWidget {
  const _SnapshotStatus({required this.entry, required this.state, required this.snapshot});
  final AppImageEntry entry;
  final AppState state;
  final UpdateSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    if (snapshot.isAvailable) {
      final String algorithm = (snapshot.digestAlgorithm ?? 'sha256').toUpperCase();
      final String notes = snapshot.notes?.trim() ?? '';
      final String meta = <String>[
        if (snapshot.digest != null) '$algorithm 校验',
        if (snapshot.sizeBytes != null) formatBytes(snapshot.sizeBytes),
        if (snapshot.publishedAt != null && snapshot.publishedAt!.isNotEmpty) snapshot.publishedAt!,
      ].join(' · ');
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: scheme.tertiaryContainer.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.new_releases_rounded, size: 19, color: scheme.onTertiaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '发现新版本 ${entry.updateVersionLabel}',
                    style: theme.textTheme.titleSmall?.copyWith(color: scheme.onTertiaryContainer, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            if (notes.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                notes,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onTertiaryContainer, height: 1.55),
              ),
            ],
            if (meta.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                meta,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onTertiaryContainer.withValues(alpha: 0.82),
                  fontSize: 11.5,
                ),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.tertiary,
                foregroundColor: scheme.onTertiary,
                minimumSize: const Size(0, 40),
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              onPressed: state.runtimeFor(entry.id) == null ? () => installUpdateAction(context, state, entry.id) : null,
              icon: const Icon(Icons.system_update_alt_rounded, size: 18),
              label: Text('安装更新 ${entry.updateVersionLabel}'),
            ),
          ],
        ),
      );
    }
    if (snapshot.isUpToDate) {
      final String remote = formatVersionLabel(snapshot.latestVersion) ?? '';
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.check_circle_rounded, size: 19, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '当前已是最新版本${remote.isEmpty ? '' : '（$remote）'} · ${formatRelative(DateTime.fromMillisecondsSinceEpoch(snapshot.checkedAtMs))}检查',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurface, fontWeight: FontWeight.w500, height: 1.5),
            ),
          ),
        ],
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.error_outline_rounded, size: 18, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('更新检查失败', style: theme.textTheme.labelLarge?.copyWith(color: scheme.onErrorContainer)),
                const SizedBox(height: 2),
                Text(
                  snapshot.error ?? '未知错误',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onErrorContainer, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
