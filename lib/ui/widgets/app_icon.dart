import 'dart:io';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/appimage_entry.dart';
import '../../utils/category_utils.dart';

IconData glyphIcon(AppGlyph glyph) {
  return switch (glyph) {
    AppGlyph.game => Icons.sports_esports_rounded,
    AppGlyph.graphics => Icons.palette_rounded,
    AppGlyph.development => Icons.code_rounded,
    AppGlyph.network => Icons.language_rounded,
    AppGlyph.media => Icons.play_circle_fill_rounded,
    AppGlyph.office => Icons.description_rounded,
    AppGlyph.system => Icons.settings_suggest_rounded,
    AppGlyph.utility => Icons.construction_rounded,
    AppGlyph.education => Icons.school_rounded,
    AppGlyph.science => Icons.science_rounded,
    AppGlyph.other => Icons.widgets_rounded,
  };
}

/// 应用图标：优先展示从 AppImage 提取的图标，否则使用按分类着色的默认图标。
class AppIcon extends StatelessWidget {
  const AppIcon({super.key, required this.entry, this.size = 56});

  final AppImageEntry entry;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final double radius = size * 0.28;
    final String? iconPath = entry.iconPath;
    if (iconPath != null) {
      final file = File(iconPath);
      if (file.existsSync()) {
        final Widget image = iconPath.toLowerCase().endsWith('.svg')
            ? SvgPicture.file(
                file,
                width: size * 0.82,
                height: size * 0.82,
                fit: BoxFit.contain,
                placeholderBuilder: (_) => _fallback(scheme),
              )
            : Image.file(
                file,
                width: size * 0.86,
                height: size * 0.86,
                fit: BoxFit.contain,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => _fallback(scheme),
              );
        return ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(radius),
            ),
            child: image,
          ),
        );
      }
    }
    return _fallback(scheme);
  }

  Widget _fallback(ColorScheme scheme) {
    final AppGlyph glyph = glyphForCategories(entry.categories);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[scheme.primaryContainer, scheme.tertiaryContainer],
        ),
      ),
      child: Icon(glyphIcon(glyph), size: size * 0.48, color: scheme.onPrimaryContainer),
    );
  }
}
