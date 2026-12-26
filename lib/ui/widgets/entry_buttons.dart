import 'package:material_ui/material_ui.dart';

import '../../models/appimage_entry.dart';
import '../../state/app_state.dart';
import '../actions.dart';

ButtonStyle _compactButtonStyle(BuildContext context, {double horizontal = 14}) {
  return ButtonStyle(
    minimumSize: const WidgetStatePropertyAll<Size>(Size(0, 40)),
    padding: WidgetStatePropertyAll<EdgeInsets>(EdgeInsets.symmetric(horizontal: horizontal)),
    visualDensity: VisualDensity.compact,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    textStyle: const WidgetStatePropertyAll<TextStyle>(TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
  );
}

/// 卡片与列表共用的主操作按钮：启动 / 修复权限。
class LaunchButton extends StatelessWidget {
  const LaunchButton({super.key, required this.entry, required this.state});
  final AppImageEntry entry;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final ButtonStyle style = _compactButtonStyle(context);
    if (entry.needsAttention) {
      return FilledButton.tonalIcon(
        style: style,
        onPressed: () => fixPermissionsAction(context, state, entry.id),
        icon: const Icon(Icons.build_rounded, size: 17),
        label: const Text('修复权限'),
      );
    }
    return FilledButton.icon(
      style: style,
      onPressed: () => launchEntryAction(context, state, entry.id),
      icon: const Icon(Icons.play_arrow_rounded, size: 19),
      label: const Text('启动'),
    );
  }
}

/// 有可用更新时显示的「更新」按钮，带实时进度。
class UpdateButton extends StatelessWidget {
  const UpdateButton({super.key, required this.entry, required this.state});
  final AppImageEntry entry;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    if (!entry.hasUpdate) return const SizedBox.shrink();
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final runtime = state.runtimeFor(entry.id);
    final bool busy = runtime != null && (runtime.phase == UpdatePhase.downloading || runtime.phase == UpdatePhase.installing);
    final ButtonStyle style = _compactButtonStyle(context).copyWith(
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return scheme.tertiaryContainer.withValues(alpha: 0.55);
        }
        return scheme.tertiaryContainer;
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return scheme.onTertiaryContainer.withValues(alpha: 0.75);
        return scheme.onTertiaryContainer;
      }),
    );
    if (busy) {
      final int? percent = runtime.progress == null ? null : (runtime.progress! * 100).round();
      return FilledButton.tonalIcon(
        style: style,
        onPressed: null,
        icon: SizedBox(
          width: 15,
          height: 15,
          child: CircularProgressIndicator(strokeWidth: 2, color: scheme.onTertiaryContainer),
        ),
        label: Text(percent == null ? '更新中' : '更新 $percent%'),
      );
    }
    return FilledButton.tonalIcon(
      style: style,
      onPressed: () => installUpdateAction(context, state, entry.id),
      icon: const Icon(Icons.system_update_alt_rounded, size: 17),
      label: const Text('更新'),
    );
  }
}
