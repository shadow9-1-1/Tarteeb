import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_motion.dart';
import 'app_tokens.dart';

abstract final class AppTheme {
  static const action = Color(0xff6035e9);
  static const focus = Color(0xff5831d7);
  static const sky = Color(0xffb7a3ff);
  static const ink = Color(0xff252531);
  static const parchment = Color(0xfff9f8fe);
  static const charcoal = Color(0xff292637);

  static final light = _build(Brightness.light);
  static final dark = _build(Brightness.dark);

  static ColorScheme _palette(bool dark) {
    final link = dark ? sky : action;
    final text = dark ? Colors.white : ink;
    final canvas = dark ? const Color(0xff171521) : parchment;
    final card = dark ? charcoal : Colors.white;
    final selection = dark ? const Color(0xff443278) : const Color(0xffeee9ff);
    final muted = dark ? const Color(0xffd3cee8) : const Color(0xff65617a);
    final edge = dark ? const Color(0xff464158) : const Color(0xffeae7f4);
    return ColorScheme(
      brightness: dark ? Brightness.dark : Brightness.light,
      primary: link,
      onPrimary: dark ? Colors.black : Colors.white,
      primaryContainer: selection,
      onPrimaryContainer: text,
      secondary: link,
      onSecondary: dark ? Colors.black : Colors.white,
      secondaryContainer: selection,
      onSecondaryContainer: text,
      tertiary: link,
      onTertiary: dark ? Colors.black : Colors.white,
      tertiaryContainer: card,
      onTertiaryContainer: text,
      error: dark ? const Color(0xffff9994) : const Color(0xffb42318),
      onError: dark ? ink : Colors.white,
      errorContainer: dark ? const Color(0xff482222) : const Color(0xffffeeec),
      onErrorContainer: dark
          ? const Color(0xffffcfcc)
          : const Color(0xff84190f),
      surface: canvas,
      onSurface: text,
      onSurfaceVariant: muted,
      surfaceContainerLowest: dark ? Colors.black : Colors.white,
      surfaceContainerLow: card,
      surfaceContainer: card,
      surfaceContainerHigh: card,
      surfaceContainerHighest: dark
          ? const Color(0xff353047)
          : const Color(0xffeeeaf7),
      surfaceDim: canvas,
      surfaceBright: card,
      surfaceTint: Colors.transparent,
      outline: dark ? const Color(0xff98989f) : const Color(0xff818187),
      outlineVariant: edge,
      inverseSurface: dark ? parchment : ink,
      onInverseSurface: dark ? ink : Colors.white,
      inversePrimary: dark ? action : sky,
    );
  }

  static TextTheme _type(TextTheme base) {
    TextStyle style(double size, double height, {bool strong = false}) =>
        TextStyle(
          fontSize: size,
          height: height,
          fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
          letterSpacing: size >= 21
              ? -size * .025
              : size > 12
              ? -.22
              : 0,
        );
    return base.merge(
      TextTheme(
        displayLarge: style(56, 1.07, strong: true),
        displayMedium: style(40, 1.1, strong: true),
        displaySmall: style(34, 1.16, strong: true),
        headlineLarge: style(34, 1.18, strong: true),
        headlineMedium: style(30, 1.2, strong: true),
        headlineSmall: style(26, 1.22, strong: true),
        titleLarge: style(21, 1.24, strong: true),
        titleMedium: style(17, 1.3, strong: true),
        titleSmall: style(14, 1.35, strong: true),
        bodyLarge: style(17, 1.47),
        bodyMedium: style(14, 1.43),
        bodySmall: style(12, 1.4),
        labelLarge: style(14, 1.35, strong: true),
        labelMedium: style(12, 1.35, strong: true),
        labelSmall: style(11, 1.35),
      ),
    );
  }

  static Widget _press(
    BuildContext context,
    Set<WidgetState> states,
    Widget? child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child!;
    return AnimatedScale(
      scale: states.contains(WidgetState.pressed) ? .95 : 1,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOut,
      child: child,
    );
  }

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final c = _palette(dark);
    final apple =
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: c,
      fontFamily: apple ? null : 'Inter',
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );
    final t = _type(base.textTheme);
    final line = BorderSide(color: c.outlineVariant);
    final rounded = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
    );
    final input = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: line,
    );
    final button = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(48, 44)),
      elevation: const WidgetStatePropertyAll(0),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 18, vertical: 11),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      iconSize: const WidgetStatePropertyAll(19),
      textStyle: WidgetStatePropertyAll(t.labelLarge),
      backgroundBuilder: _press,
      side: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? BorderSide(width: 2, color: dark ? sky : focus)
            : BorderSide.none,
      ),
    );
    final filled = button.copyWith(
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled) ? null : action,
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled) ? null : Colors.white,
      ),
      textStyle: WidgetStatePropertyAll(t.titleMedium),
    );
    Color navColor(Set<WidgetState> states) =>
        states.contains(WidgetState.disabled)
        ? c.outline
        : states.contains(WidgetState.selected)
        ? c.primary
        : c.onSurfaceVariant;
    return base.copyWith(
      textTheme: t,
      scaffoldBackgroundColor: c.surface,
      dividerTheme: DividerThemeData(
        color: c.outlineVariant,
        thickness: .7,
        space: 24,
      ),
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: const AppPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarThemeData(
        backgroundColor: c.surface,
        foregroundColor: c.onSurface,
        titleTextStyle: t.titleLarge!.copyWith(color: c.onSurface),
        toolbarHeight: 52,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        actionsIconTheme: IconThemeData(color: c.onSurface, size: 23),
      ),
      cardTheme: CardThemeData(
        color: c.surfaceContainerLow,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        margin: const EdgeInsets.symmetric(vertical: 4),
        shape: rounded,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        iconColor: c.primary,
        textColor: c.onSurface,
        titleTextStyle: t.bodyLarge,
        subtitleTextStyle: t.bodyMedium!.copyWith(color: c.onSurfaceVariant),
        horizontalTitleGap: 12,
        shape: rounded,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.surfaceContainer,
        indicatorColor: Colors.transparent,
        height: 68,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => t.labelMedium!.copyWith(color: navColor(s)),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: navColor(s), size: 25),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(style: filled),
      elevatedButtonTheme: ElevatedButtonThemeData(style: filled),
      textButtonTheme: TextButtonThemeData(
        style: button.copyWith(
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: button.copyWith(
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              color: states.contains(WidgetState.disabled)
                  ? c.outlineVariant
                  : c.primary,
              width: states.contains(WidgetState.focused) ? 2 : 1,
            ),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          backgroundBuilder: _press,
          minimumSize: const WidgetStatePropertyAll(Size.square(48)),
        ),
      ),
      checkboxTheme: const CheckboxThemeData(shape: CircleBorder()),
      chipTheme: ChipThemeData(
        backgroundColor: c.primaryContainer,
        selectedColor: c.primary.withValues(alpha: .22),
        side: BorderSide.none,
        labelStyle: t.labelLarge!.copyWith(color: c.onPrimaryContainer),
        checkmarkColor: c.primary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: c.surfaceContainerLow,
        hintStyle: t.bodyMedium!.copyWith(color: c.onSurfaceVariant),
        labelStyle: t.bodyMedium!.copyWith(color: c.onSurfaceVariant),
        contentPadding: const EdgeInsets.all(16),
        border: input,
        enabledBorder: input,
        focusedBorder: input.copyWith(
          borderSide: BorderSide(color: dark ? sky : focus, width: 2),
        ),
        errorBorder: input.copyWith(borderSide: BorderSide(color: c.error)),
        focusedErrorBorder: input.copyWith(
          borderSide: BorderSide(color: c.error, width: 2),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surfaceContainerHigh,
        elevation: 0,
        shape: rounded,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.surfaceContainerHigh,
        elevation: 0,
        shape: rounded.copyWith(side: line),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surfaceContainerHigh,
        elevation: 0,
        modalElevation: 0,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.inverseSurface,
        actionTextColor: c.inversePrimary,
        elevation: 0,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.primary,
        linearTrackColor: c.outlineVariant,
        borderRadius: BorderRadius.circular(8),
      ),
    );
  }
}
