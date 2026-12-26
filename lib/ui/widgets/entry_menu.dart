import 'package:material_ui/material_ui.dart';

import '../../models/appimage_entry.dart';
import '../../state/app_state.dart';
import '../actions.dart';
import '../dialogs/update_source_dialog.dart';

enum EntryMenuAction {
  launch,
  fixPermissions,
  installUpdate,
  checkUpdate,
  updateSource,
  toggleFavorite,
  integrate,
  removeIntegration,
  reveal,
  copyPath,
  hide,
  trash,
}

PopupMenuItem<EntryMenuAction> _item(
  BuildContext context,
  EntryMenuAction value,
  IconData icon,
  String label, {
  Color? color,
}) {
  final ColorScheme scheme = Theme.of(context).colorScheme;
  final Color effective = color ?? scheme.onSurface;
  return PopupMenuItem<EntryMenuAction>(
    value: value,
    height: 42,
    child: Row(
      children: <Widget>[
        Icon(icon, size: 18, color: effective),
        const SizedBox(width: 12),
        Text(label, style: TextStyle(color: effective)),
      ],
    ),
  );
}

List<PopupMenuEntry<EntryMenuAction>> buildEntryMenuItems(
  BuildContext context,
  AppState state,
  AppImageEntry entry,
) {
  final ColorScheme scheme = Theme.of(context).colorScheme;
  final runtime = state.runtimeFor(entry.id);
  return <PopupMenuEntry<EntryMenuAction>>[
    if (entry.needsAttention)
      _item(context, EntryMenuAction.fixPermissions, Icons.build_rounded, '修复执行权限')
    else
      _item(context, EntryMenuAction.launch, Icons.play_arrow_rounded, '启动应用'),
    if (entry.hasUpdate && runtime == null)
      _item(context, EntryMenuAction.installUpdate, Icons.system_update_alt_rounded, '安装更新 ${entry.updateVersionLabel}'),
    _item(context, EntryMenuAction.checkUpdate, Icons.refresh_rounded, '检查更新'),
    _item(context, EntryMenuAction.updateSource, Icons.tune_rounded, '更新源设置…'),
    _item(
      context,
      EntryMenuAction.toggleFavorite,
      entry.favorite ? Icons.star_outline_rounded : Icons.star_rounded,
      entry.favorite ? '取消收藏' : '收藏',
    ),
    if (entry.integrated)
      _item(context, EntryMenuAction.removeIntegration, Icons.remove_circle_outline_rounded, '从应用菜单移除')
    else
      _item(context, EntryMenuAction.integrate, Icons.add_to_home_screen_rounded, '添加到应用菜单'),
    const PopupMenuDivider(height: 8),
    _item(context, EntryMenuAction.reveal, Icons.folder_open_rounded, '在文件管理器中显示'),
    _item(context, EntryMenuAction.copyPath, Icons.content_copy_rounded, '复制文件路径'),
    _item(context, EntryMenuAction.hide, Icons.visibility_off_outlined, '仅从列表隐藏'),
    _item(context, EntryMenuAction.trash, Icons.delete_outline_rounded, '移至回收站…', color: scheme.error),
  ];
}

Future<void> handleEntryMenuAction(
  BuildContext context,
  AppState state,
  String id,
  EntryMenuAction action,
) async {
  switch (action) {
    case EntryMenuAction.launch:
      await launchEntryAction(context, state, id);
    case EntryMenuAction.fixPermissions:
      await fixPermissionsAction(context, state, id);
    case EntryMenuAction.installUpdate:
      await installUpdateAction(context, state, id);
    case EntryMenuAction.checkUpdate:
      await checkUpdateAction(context, state, id);
    case EntryMenuAction.updateSource:
      await showUpdateSourceDialog(context, state, id);
    case EntryMenuAction.toggleFavorite:
      await toggleFavoriteAction(context, state, id);
    case EntryMenuAction.integrate:
      await integrateAction(context, state, id);
    case EntryMenuAction.removeIntegration:
      await removeIntegrationAction(context, state, id);
    case EntryMenuAction.reveal:
      await revealAction(context, state, id);
    case EntryMenuAction.copyPath:
      final entry = state.entryById(id);
      if (entry != null) await copyPathAction(context, entry.path);
    case EntryMenuAction.hide:
      await hideEntryAction(context, state, id);
    case EntryMenuAction.trash:
      await trashEntryAction(context, state, id);
  }
}
