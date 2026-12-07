import 'package:material_ui/material_ui.dart';

final appThemeMode = ValueNotifier<ThemeMode>(ThemeMode.light);

class _AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const _AppPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // Neue Seite: kurzes Einblenden und weiches Hereingleiten von rechts.
    final enter = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutQuart,
      reverseCurve: Curves.easeInCubic,
    );
    final fade = CurvedAnimation(
      parent: animation,
      curve: const Interval(0, .6, curve: Curves.easeOut),
      reverseCurve: const Interval(.4, 1, curve: Curves.easeIn),
    );
    // Darunterliegende Seite: gleitet leicht nach links (Parallaxe), statt
    // stehen zu bleiben. Das lässt den Wechsel zusammenhängend wirken.
    final exit = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Curves.easeOutQuart,
      reverseCurve: Curves.easeInCubic,
    );
    return SlideTransition(
      position: Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(-0.06, 0),
      ).animate(exit),
      child: FadeTransition(
        opacity: fade,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.08, 0),
            end: Offset.zero,
          ).animate(enter),
          child: child,
        ),
      ),
    );
  }
}

/// Farben des Redesigns „Warm & editorial“.
///
/// Die bisherigen Namen bleiben bestehen, damit alle Seiten automatisch die
/// neue Palette übernehmen.
class AppColors {
  /// Hauptfarbe: tiefes Salbeigrün für Buttons, Auswahl und Links.
  static const sage = Color(0xFF2F5D46);

  /// Zweitfarbe: Ziegel/Terrakotta für kleine Labels und Hervorhebungen.
  static const terracotta = Color(0xFFA4552A);

  /// Papier: Seitenhintergrund im hellen Modus.
  static const lightBackground = Color(0xFFF5EFE3);

  /// Karte: etwas hellere Fläche auf dem Papier.
  static const card = Color(0xFFFBF7EF);

  /// Tinte: Text und dunkle Flächen.
  static const lightText = Color(0xFF1F2A24);
  static const muted = Color(0xFF5E665F);

  /// Feine Linien und Kartenränder.
  static const line = Color(0xFFE2D8C4);
  static const softGreen = Color(0xFFE6EADB);
  static const cream = Color(0xFFEFE6D3);

  static const darkBackground = Color(0xFF14130F);
  static const darkSurface = Color(0xFF1F1D18);
  static const darkLine = Color(0xFF3A372F);
  static const darkText = Color(0xFFEFE9DD);
}

class AppTheme {
  static const cardRadius = 24.0;
  static const controlRadius = 16.0;
  // Eine Schrift für alles: Überschriften unterscheiden sich über Größe,
  // Gewicht und engeren Zeichenabstand.
  static const displayFont = 'HankenGrotesk';
  static const bodyFont = 'HankenGrotesk';
  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final background = dark
        ? AppColors.darkBackground
        : AppColors.lightBackground;
    final ink = dark ? AppColors.darkText : AppColors.lightText;
    final line = dark ? AppColors.darkLine : AppColors.line;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.sage,
          brightness: brightness,
        ).copyWith(
          primary: dark ? const Color(0xFFA9CDB5) : AppColors.sage,
          onPrimary: dark ? AppColors.darkBackground : AppColors.card,
          secondary: dark ? const Color(0xFFE0A47E) : AppColors.terracotta,
          onSecondary: dark ? AppColors.darkBackground : Colors.white,
          surface: dark ? AppColors.darkSurface : AppColors.card,
          onSurface: ink,
          onSurfaceVariant: dark ? const Color(0xFFBDB6A8) : AppColors.muted,
          outline: dark ? const Color(0xFF6B665B) : const Color(0xFFB9AD95),
          outlineVariant: line,
          primaryContainer: dark ? const Color(0xFF26342B) : AppColors.softGreen,
          onPrimaryContainer: dark ? const Color(0xFFCFE5D6) : AppColors.sage,
          surfaceContainerLowest: dark ? AppColors.darkBackground : Colors.white,
          surfaceContainerLow: dark ? const Color(0xFF1A1914) : AppColors.card,
          surfaceContainer: dark ? AppColors.darkSurface : AppColors.cream,
          surfaceContainerHigh: dark ? const Color(0xFF282520) : AppColors.cream,
          surfaceContainerHighest: dark
              ? const Color(0xFF302D27)
              : const Color(0xFFE8DDC8),
          inverseSurface: dark ? AppColors.darkText : AppColors.lightText,
          onInverseSurface: dark ? AppColors.darkBackground : AppColors.card,
        );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: bodyFont,
    );
    final text = base.textTheme.apply(
      bodyColor: ink,
      displayColor: ink,
      fontFamily: bodyFont,
    );
    TextStyle? display(TextStyle? style, {double? size, double? spacing}) =>
        style?.copyWith(
          fontFamily: displayFont,
          fontSize: size,
          fontWeight: FontWeight.w600,
          letterSpacing: spacing,
          color: ink,
        );
    const pill = StadiumBorder();
    // Schriftgröße bewusst wie labelLarge (14): größere Button-Texte lassen
    // Abschnittsaktionen bei 320 px und 1,6-facher Schrift überlaufen.
    final buttonText = text.labelLarge?.copyWith(
      fontFamily: bodyFont,
      fontWeight: FontWeight.w600,
    );
    return base.copyWith(
      scaffoldBackgroundColor: background,
      canvasColor: background,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _AppPageTransitionsBuilder(),
          TargetPlatform.iOS: _AppPageTransitionsBuilder(),
          TargetPlatform.macOS: _AppPageTransitionsBuilder(),
          TargetPlatform.windows: _AppPageTransitionsBuilder(),
          TargetPlatform.linux: _AppPageTransitionsBuilder(),
        },
      ),
      textTheme: text.copyWith(
        displayLarge: display(text.displayLarge, spacing: -1.2),
        displayMedium: display(text.displayMedium, spacing: -1),
        displaySmall: display(text.displaySmall, spacing: -0.8),
        headlineLarge: display(text.headlineLarge, spacing: -0.8),
        headlineMedium: display(
          text.headlineMedium,
          size: 28,
          spacing: -0.6,
        ),
        headlineSmall: display(text.headlineSmall, spacing: -0.4),
        titleLarge: display(text.titleLarge, size: 20, spacing: -0.2),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        titleSmall: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        bodyMedium: text.bodyMedium?.copyWith(height: 1.5),
        labelSmall: text.labelSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: display(text.titleLarge, size: 21, spacing: -0.2),
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: line),
        ),
        margin: const EdgeInsets.only(bottom: 14),
        clipBehavior: Clip.antiAlias,
      ),
      // Weich gefüllte Felder ohne harten Rahmen; Fokus in Salbeigrün.
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        floatingLabelStyle: WidgetStateTextStyle.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.error)
                ? scheme.error
                : states.contains(WidgetState.focused)
                ? scheme.primary
                : scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixStyle: TextStyle(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: line.withValues(alpha: .6)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: scheme.error, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: pill,
          textStyle: buttonText,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(48, 48),
          elevation: 0,
          shape: pill,
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          foregroundColor: scheme.primary,
          side: BorderSide(color: scheme.outline.withValues(alpha: .6)),
          shape: pill,
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: scheme.primary,
          shape: pill,
          textStyle: buttonText,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 0,
        highlightElevation: 0,
        shape: pill,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.transparent,
        selectedColor: ink,
        checkmarkColor: background,
        side: BorderSide(color: scheme.outline.withValues(alpha: .6)),
        shape: pill,
        labelStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w500),
        secondaryLabelStyle: text.labelLarge?.copyWith(
          fontWeight: FontWeight.w500,
          color: background,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          shape: pill,
          side: BorderSide(color: line),
          selectedBackgroundColor: scheme.primaryContainer,
          selectedForegroundColor: scheme.onPrimaryContainer,
        ),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        shape: const Border(),
        collapsedShape: const Border(),
        iconColor: scheme.primary,
        collapsedIconColor: scheme.onSurfaceVariant,
        textColor: ink,
        collapsedTextColor: ink,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.primary,
        titleTextStyle: text.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        subtitleTextStyle: text.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      // Dialoge: warme Kartenfläche ohne Material-Tönung, große Rundung,
      // Titel in Serif, Aktionen mit Luft. Gilt für alle AlertDialogs.
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shadowColor: Colors.black.withValues(alpha: dark ? .5 : .18),
        barrierColor: (dark ? Colors.black : AppColors.lightText).withValues(
          alpha: dark ? .6 : .38,
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        titleTextStyle: display(text.headlineSmall, size: 23, spacing: -0.3)
            ?.copyWith(height: 1.2),
        contentTextStyle: text.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
          fontSize: 15,
          height: 1.5,
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: line),
        ),
      ),
      // Menüs (PopupMenuButton, Kontextmenüs) und Dropdown-Listen.
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: dark ? .5 : .14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: line),
        ),
        textStyle: text.bodyLarge?.copyWith(color: ink, fontSize: 15),
        labelTextStyle: WidgetStatePropertyAll(
          text.bodyLarge?.copyWith(color: ink, fontSize: 15),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(scheme.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(8),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: line),
            ),
          ),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(scheme.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: line),
            ),
          ),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: line),
        ),
        headerBackgroundColor: scheme.primaryContainer,
        headerForegroundColor: scheme.onPrimaryContainer,
        headerHeadlineStyle: display(text.headlineMedium, size: 28),
        weekdayStyle: text.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
        dayShape: const WidgetStatePropertyAll(CircleBorder()),
        todayBorder: BorderSide(color: scheme.secondary),
        todayForegroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : scheme.secondary,
        ),
        dividerColor: line,
        cancelButtonStyle: TextButton.styleFrom(
          foregroundColor: scheme.onSurfaceVariant,
          shape: pill,
        ),
        confirmButtonStyle: TextButton.styleFrom(
          foregroundColor: scheme.primary,
          shape: pill,
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: line),
        ),
        dialBackgroundColor: scheme.primaryContainer,
        hourMinuteShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(controlRadius),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: text.bodySmall?.copyWith(
          color: scheme.onInverseSurface,
          fontSize: 13,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        waitDuration: const Duration(milliseconds: 500),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : scheme.outline,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.surfaceContainerHighest,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.transparent
              : line,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        side: BorderSide(color: scheme.outline, width: 1.5),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.outline,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: scheme.primary,
        inactiveTrackColor: line,
        thumbColor: scheme.primary,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: ink,
        unselectedLabelColor: scheme.onSurfaceVariant,
        indicatorColor: scheme.primary,
        dividerColor: line,
        labelStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        unselectedLabelStyle: text.titleSmall,
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: scheme.secondary,
        textColor: scheme.onSecondary,
      ),
      // Helle, schwebende Meldungen im Kartenstil statt schwarzer Leiste.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.surface,
        elevation: 6,
        contentTextStyle: text.bodyMedium?.copyWith(
          color: ink,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: scheme.primary,
        closeIconColor: scheme.onSurfaceVariant,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: line),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primaryContainer,
        elevation: 0,
        height: 80,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        modalBackgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        showDragHandle: true,
        dragHandleColor: scheme.outline.withValues(alpha: .5),
        dragHandleSize: const Size(40, 4),
        modalBarrierColor: (dark ? Colors.black : AppColors.lightText)
            .withValues(alpha: dark ? .6 : .38),
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          side: BorderSide(color: line),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: line,
        circularTrackColor: Colors.transparent,
      ),
      dividerTheme: DividerThemeData(color: line, space: 24),
    );
  }
}
