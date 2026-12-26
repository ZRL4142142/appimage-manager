import 'package:material_ui/material_ui.dart';

class SeedPalette {
  const SeedPalette(this.name, this.color);
  final String name;
  final Color color;
}

const List<SeedPalette> seedPalettes = <SeedPalette>[
  SeedPalette('靛蓝', Color(0xFF4355D6)),
  SeedPalette('松石', Color(0xFF007F6D)),
  SeedPalette('紫藤', Color(0xFF7A4FBF)),
  SeedPalette('珊瑚', Color(0xFFC84B3A)),
  SeedPalette('琥珀', Color(0xFF9A6400)),
  SeedPalette('天青', Color(0xFF00658F)),
  SeedPalette('樱粉', Color(0xFFB23F6A)),
  SeedPalette('青柠', Color(0xFF4C6B00)),
];

const String kFontFamily = 'Noto Sans CJK SC';
const List<String> kFontFallback = <String>[
  'Noto Sans CJK SC',
  'Noto Sans SC',
  'Noto Sans',
  'Source Han Sans SC',
  'Droid Sans Fallback',
  'DejaVu Sans',
];

class AppTheme {
  static ThemeData build({required Brightness brightness, required Color seedColor}) {
    final bool isDark = brightness == Brightness.dark;
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
    );
    final ThemeData base = ThemeData(
      brightness: brightness,
      colorScheme: scheme,
      useMaterial3: true,
      fontFamily: kFontFamily,
      fontFamilyFallback: kFontFallback,
      visualDensity: VisualDensity.standard,
    );
    final TextTheme textTheme = base.textTheme.copyWith(
      headlineMedium: base.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.15),
      headlineSmall: base.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
      titleLarge: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.1),
      titleMedium: base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      titleSmall: base.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      bodyLarge: base.textTheme.bodyLarge?.copyWith(height: 1.45),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.45),
      bodySmall: base.textTheme.bodySmall?.copyWith(height: 1.4),
      labelLarge: base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      labelMedium: base.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
    );

    final RoundedRectangleBorder rounded14 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    final RoundedRectangleBorder rounded12 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));

    OutlineInputBorder outline(Color color, {double width = 1}) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: color, width: width),
        );

    return base.copyWith(
      scaffoldBackgroundColor: scheme.surfaceContainerLow,
      textTheme: textTheme,
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLowest,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant.withValues(alpha: 0.55), thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: scheme.surfaceContainerLowest,
        hintStyle: TextStyle(color: scheme.onSurfaceVariant.withValues(alpha: 0.78), fontSize: 14, fontWeight: FontWeight.w400),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: outline(scheme.outlineVariant.withValues(alpha: 0.65)),
        enabledBorder: outline(scheme.outlineVariant.withValues(alpha: 0.65)),
        focusedBorder: outline(scheme.primary, width: 1.8),
        errorBorder: outline(scheme.error),
        focusedErrorBorder: outline(scheme.error, width: 1.8),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: rounded14,
          textStyle: const TextStyle(fontFamily: kFontFamily, fontFamilyFallback: kFontFallback, fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: rounded14,
          side: BorderSide(color: scheme.outlineVariant),
          textStyle: const TextStyle(fontFamily: kFontFamily, fontFamilyFallback: kFontFallback, fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: rounded12,
          textStyle: const TextStyle(fontFamily: kFontFamily, fontFamilyFallback: kFontFallback, fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          shape: rounded12,
          highlightColor: scheme.primary.withValues(alpha: 0.08),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll<OutlinedBorder>(rounded12),
          padding: const WidgetStatePropertyAll<EdgeInsets>(EdgeInsets.symmetric(horizontal: 12)),
          textStyle: const WidgetStatePropertyAll<TextStyle>(
            TextStyle(fontFamily: kFontFamily, fontFamilyFallback: kFontFallback, fontSize: 13, fontWeight: FontWeight.w600),
          ),
          visualDensity: VisualDensity.compact,
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: rounded12,
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
        labelStyle: const TextStyle(fontFamily: kFontFamily, fontFamilyFallback: kFontFallback, fontSize: 13, fontWeight: FontWeight.w600),
        secondaryLabelStyle: const TextStyle(fontFamily: kFontFamily, fontFamilyFallback: kFontFallback, fontSize: 13, fontWeight: FontWeight.w600),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        titleTextStyle: textTheme.titleLarge?.copyWith(color: scheme.onSurface),
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: textTheme.labelLarge?.copyWith(color: scheme.onSurface, fontWeight: FontWeight.w500),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll<Color>(scheme.surfaceContainerHigh),
          surfaceTintColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
          elevation: const WidgetStatePropertyAll<double>(4),
          shape: WidgetStatePropertyAll<OutlinedBorder>(RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: scheme.onInverseSurface, fontWeight: FontWeight.w500),
        actionTextColor: scheme.inversePrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        elevation: 4,
        insetPadding: const EdgeInsets.all(16),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 450),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: scheme.inverseSurface, borderRadius: BorderRadius.circular(8)),
        textStyle: TextStyle(color: scheme.onInverseSurface, fontSize: 12, fontFamily: kFontFamily, fontFamilyFallback: kFontFallback),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll<double>(8),
        radius: const Radius.circular(8),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.dragged)) return scheme.onSurfaceVariant.withValues(alpha: 0.7);
          if (states.contains(WidgetState.hovered)) return scheme.onSurfaceVariant.withValues(alpha: 0.55);
          return scheme.onSurfaceVariant.withValues(alpha: 0.32);
        }),
        crossAxisMargin: 2,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.secondaryContainer,
        elevation: 0,
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: kFontFamily,
            fontFamilyFallback: kFontFallback,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
          );
        }),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary, linearTrackColor: scheme.surfaceContainerHighest),
      listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16)),
      visualDensity: VisualDensity.standard,
      splashFactory: isDark ? InkRipple.splashFactory : InkSparkle.splashFactory,
    );
  }
}
