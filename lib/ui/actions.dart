import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/appimage_entry.dart';
import '../services/errors.dart';
import '../state/app_state.dart';
import 'snack.dart';

String errorMessageOf(Object error) {
  if (error is AppManagerException) return error.message;
  return error.toString();
}

Future<void> showErrorDialog(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  if (!context.mounted) return;
  final ColorScheme scheme = Theme.of(context).colorScheme;
  await showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        icon: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(color: scheme.errorContainer, shape: BoxShape.circle),
          child: Icon(Icons.priority_high_rounded, color: scheme.onErrorContainer, size: 28),
        ),
        title: Text(title),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SelectableText(message, style: Theme.of(dialogContext).textTheme.bodyMedium),
        ),
        actions: <Widget>[
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('知道了'),
          ),
        ],
      );
    },
  );
}

Future<void> launchEntryAction(BuildContext context, AppState state, String id) async {
  final String name = state.entryById(id)?.name ?? '应用';
  try {
    await state.launch(id);
    if (!context.mounted) return;
    showAppSnack(context, '已启动 $name');
  } catch (e) {
    if (!context.mounted) return;
    showAppSnack(context, errorMessageOf(e), error: true);
  }
}

Future<void> fixPermissionsAction(
  BuildContext context,
  AppState state,
  String id, {
  bool launchAfter = false,
}) async {
  final String name = state.entryById(id)?.name ?? '应用';
  try {
    await state.fixPermissions(id);
    if (launchAfter) {
      await state.launch(id);
      if (!context.mounted) return;
      showAppSnack(context, '已修复权限并启动 $name');
    } else {
      if (!context.mounted) return;
      showAppSnack(context, '已为 $name 添加执行权限');
    }
  } catch (e) {
    if (!context.mounted) return;
    showAppSnack(context, errorMessageOf(e), error: true);
  }
}

Future<void> toggleFavoriteAction(BuildContext context, AppState state, String id) async {
  final String name = state.entryById(id)?.name ?? '应用';
  try {
    final bool nowFavorite = await state.toggleFavorite(id);
    if (!context.mounted) return;
    showAppSnack(context, nowFavorite ? '已收藏 $name' : '已取消收藏 $name', duration: const Duration(seconds: 2));
  } catch (e) {
    if (!context.mounted) return;
    showAppSnack(context, errorMessageOf(e), error: true);
  }
}

Future<void> integrateAction(BuildContext context, AppState state, String id) async {
  final String name = state.entryById(id)?.name ?? '应用';
  try {
    await state.integrate(id);
    if (!context.mounted) return;
    showAppSnack(context, '已将 $name 添加到系统应用菜单');
  } catch (e) {
    if (!context.mounted) return;
    showAppSnack(context, errorMessageOf(e), error: true);
  }
}

Future<void> removeIntegrationAction(BuildContext context, AppState state, String id) async {
  final String name = state.entryById(id)?.name ?? '应用';
  try {
    await state.removeIntegration(id);
    if (!context.mounted) return;
    showAppSnack(context, '已将 $name 从系统应用菜单移除');
  } catch (e) {
    if (!context.mounted) return;
    showAppSnack(context, errorMessageOf(e), error: true);
  }
}

Future<void> revealAction(BuildContext context, AppState state, String id) async {
  try {
    await state.revealInFileManager(id);
  } catch (e) {
    if (!context.mounted) return;
    showAppSnack(context, errorMessageOf(e), error: true);
  }
}

Future<void> copyPathAction(BuildContext context, String path, {String label = '路径'}) async {
  try {
    await Clipboard.setData(ClipboardData(text: path));
    if (!context.mounted) return;
    showAppSnack(context, '$label已复制到剪贴板', duration: const Duration(seconds: 2));
  } catch (_) {
    if (!context.mounted) return;
    showAppSnack(context, '复制失败', error: true);
  }
}

Future<void> hideEntryAction(BuildContext context, AppState state, String id) async {
  final String name = state.entryById(id)?.name ?? '应用';
  try {
    await state.hideEntry(id);
    if (!context.mounted) return;
    showAppSnack(context, '已从列表隐藏 $name，可在设置中恢复');
  } catch (e) {
    if (!context.mounted) return;
    showAppSnack(context, errorMessageOf(e), error: true);
  }
}

Future<void> trashEntryAction(BuildContext context, AppState state, String id) async {
  final entry = state.entryById(id);
  if (entry == null) return;
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => _TrashConfirmDialog(entry: entry),
  );
  if (confirmed != true) return;
  try {
    await state.trashEntry(id);
    if (!context.mounted) return;
    showAppSnack(context, '已将 ${entry.name} 移至回收站');
  } catch (e) {
    if (!context.mounted) return;
    await showErrorDialog(context, title: '无法移至回收站', message: errorMessageOf(e));
  }
}

Future<void> checkUpdateAction(BuildContext context, AppState state, String id) async {
  final snapshot = await state.checkUpdate(id);
  if (!context.mounted || snapshot == null) return;
  if (snapshot.isAvailable) {
    final entry = state.entryById(id);
    final String version = entry?.updateVersionLabel ?? '新版本';
    showAppSnack(context, '发现新版本 $version');
  } else if (snapshot.isUpToDate) {
    showAppSnack(context, '当前已是最新版本');
  } else if (snapshot.isError) {
    showAppSnack(context, snapshot.error ?? '检查更新失败', error: true, duration: const Duration(seconds: 5));
  }
}

Future<void> installUpdateAction(BuildContext context, AppState state, String id) async {
  final entry = state.entryById(id);
  final String name = entry?.name ?? '应用';
  final String? version = entry?.update?.latestVersion;
  try {
    await state.installUpdate(id);
    if (!context.mounted) return;
    // 更新后应用图标可能已变化，清理图片缓存让新图标立即生效。
    PaintingBinding.instance.imageCache.clear();
    showAppSnack(context, version == null ? '已更新 $name' : '已将 $name 更新到 $version');
  } catch (e) {
    if (!context.mounted) return;
    await showErrorDialog(context, title: '更新失败', message: errorMessageOf(e));
  }
}

class _TrashConfirmDialog extends StatelessWidget {
  const _TrashConfirmDialog({required this.entry});
  final AppImageEntry entry;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      icon: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(color: scheme.errorContainer, shape: BoxShape.circle),
        child: Icon(Icons.delete_outline_rounded, color: scheme.onErrorContainer, size: 28),
      ),
      title: const Text('移至回收站？'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('“${entry.name}”的文件将被移入系统回收站。'),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                entry.path,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontFamily: 'DejaVu Sans Mono',
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              entry.integrated ? '它也会从系统应用菜单中移除。' : '此操作不会永久删除文件，可从回收站恢复。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          icon: const Icon(Icons.delete_outline_rounded, size: 18),
          label: const Text('移至回收站'),
        ),
      ],
    );
  }
}
