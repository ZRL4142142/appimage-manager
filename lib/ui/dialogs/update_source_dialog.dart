import 'package:material_ui/material_ui.dart';

import '../../models/appimage_entry.dart';
import '../../state/app_state.dart';
import '../actions.dart';

Future<void> showUpdateSourceDialog(BuildContext context, AppState state, String entryId) async {
  if (state.entryById(entryId) == null) return;
  final bool? saved = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => _UpdateSourceDialog(state: state, entryId: entryId),
  );
  if (saved == true && context.mounted) {
    await checkUpdateAction(context, state, entryId);
  }
}

class _UpdateSourceDialog extends StatefulWidget {
  const _UpdateSourceDialog({required this.state, required this.entryId});
  final AppState state;
  final String entryId;

  @override
  State<_UpdateSourceDialog> createState() => _UpdateSourceDialogState();
}

class _UpdateSourceDialogState extends State<_UpdateSourceDialog> {
  late final TextEditingController _controller;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final AppImageEntry? entry = widget.state.entryById(widget.entryId);
    _controller = TextEditingController(text: entry?.updateFeedUrl ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save({bool clear = false}) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final String value = clear ? '' : _controller.text.trim();
      await widget.state.setUpdateFeedUrl(widget.entryId, value.isEmpty ? null : value);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = errorMessageOf(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppImageEntry? entry = widget.state.entryById(widget.entryId);
    if (entry == null) return const SizedBox.shrink();
    final bool hasCustom = (entry.updateFeedUrl ?? '').isNotEmpty;
    final String embedded = entry.updateInfo?.trim() ?? '';

    return AlertDialog(
      icon: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(color: scheme.tertiaryContainer, shape: BoxShape.circle),
        child: Icon(Icons.system_update_alt_rounded, color: scheme.onTertiaryContainer, size: 27),
      ),
      title: const Text('更新源设置'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '更新完全由管理器实现：读取更新源 → 对比本地摘要 → 下载到临时文件 → 校验摘要与大小 → 原子替换原文件。AppImage 格式本身不提供自动更新。',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.55),
              ),
              if (embedded.isNotEmpty) ...<Widget>[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Icon(Icons.info_outline_rounded, size: 16, color: scheme.onSurfaceVariant),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '已检测到内置更新信息 · ${entry.updateSourceLabel}',
                              style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        embedded,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'DejaVu Sans Mono',
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              TextField(
                controller: _controller,
                enabled: !_saving,
                maxLines: 2,
                minLines: 1,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: '自定义更新清单 URL（JSON，可选）',
                  hintText: 'https://example.com/app-update.json',
                  helperText: '仅支持 HTTPS；填写后优先于内置更新信息，留空则使用内置信息。',
                  helperMaxLines: 2,
                  errorText: _error,
                  errorMaxLines: 3,
                  prefixIcon: const Icon(Icons.link_rounded),
                ),
              ),
              const SizedBox(height: 16),
              Text('清单格式示例', style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
                ),
                child: SelectableText(
                  '{\n'
                  '  "version": "1.3.0",\n'
                  '  "notes": "更新说明（可选）",\n'
                  '  "assets": {\n'
                  '    "${entry.arch}": {\n'
                  '      "url": "https://example.com/App-1.3.0.AppImage",\n'
                  '      "sha256": "<64 位十六进制 SHA-256>",\n'
                  '      "size": 12345678\n'
                  '    }\n'
                  '  }\n'
                  '}',
                  style: const TextStyle(fontFamily: 'DejaVu Sans Mono', fontSize: 11.5, height: 1.5),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'assets 的键需匹配当前架构（${entry.arch}），支持 aarch64/arm64、x86_64/amd64 等别名。sha256 为必填项，校验不通过时不会替换原文件。',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
              ),
            ],
          ),
        ),
      ),
      actionsOverflowButtonSpacing: 4,
      actions: <Widget>[
        if (hasCustom || _controller.text.trim().isNotEmpty)
          TextButton(
            onPressed: _saving ? null : () => _save(clear: true),
            child: const Text('清除自定义源'),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : () => _save(),
          icon: _saving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.save_rounded, size: 18),
          label: const Text('保存并检查'),
        ),
      ],
    );
  }
}
