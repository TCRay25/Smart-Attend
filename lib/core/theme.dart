import 'package:flutter/material.dart';

import '../models/domain.dart';

/// Shared spacing tokens used across all screens.
class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;

  static const EdgeInsets page = EdgeInsets.all(lg);
  static const EdgeInsets card = EdgeInsets.all(lg);
  static const EdgeInsets cardCompact = EdgeInsets.all(md);
  static const EdgeInsets section = EdgeInsets.symmetric(
    horizontal: lg,
    vertical: md,
  );
  static const EdgeInsets pill = EdgeInsets.symmetric(
    horizontal: 10,
    vertical: 5,
  );
}

/// Shared border radii — 16px rounded cards as the core visual signature.
class AppRadius {
  static const double sm = 10;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double pill = 999;

  static final BorderRadius smAll = BorderRadius.circular(sm);
  static final BorderRadius mdAll = BorderRadius.circular(md);
  static final BorderRadius lgAll = BorderRadius.circular(lg);
  static final BorderRadius xlAll = BorderRadius.circular(xl);
}

/// Core Deep Emerald Green & Crisp White palette.
class AppColors {
  static const primary = Color(0xFF0F6A4A);
  static const primaryDark = Color(0xFF08422E);
  static const primaryLight = Color(0xFF22A073);
  static const primarySoft = Color(0xFFE8F5EE);
  static const adminNavy = Color(0xFF0B2F23);
  static const adminNavyDark = Color(0xFF061C15);
  static const accent = Color(0xFF0D9488);
  static const surface = Color(0xFFF5F8F6);
  static const card = Color(0xFFFFFFFF);
  static const border = Color(0xFFE0EAE4);
  static const ink = Color(0xFF10221B);
  static const muted = Color(0xFF5A6F66);

  static const present = Color(0xFF0E8A57);
  static const presentSoft = Color(0xFFE6F7EF);
  static const absent = Color(0xFFD9383A);
  static const absentSoft = Color(0xFFFEEEEE);
  static const unknown = Color(0xFFD47B0A);
  static const unknownSoft = Color(0xFFFFF6E6);
  static const calendarPresent = Color(0xFF1E6BFF);
  static const calendarAbsent = Color(0xFFDC2626);
  static const statusApproved = Color(0xFF0E8A57);
  static const statusApprovedSoft = Color(0xFFE6F7EF);
  static const statusPending = Color(0xFFD47B0A);
  static const statusPendingSoft = Color(0xFFFFF6E6);
  static const statusSuspended = Color(0xFFD9383A);
  static const statusSuspendedSoft = Color(0xFFFEEEEE);

  // Dark mode base tones
  static const darkSurface = Color(0xFF0A1410);
  static const darkCard = Color(0xFF111F1A);
  static const darkElevated = Color(0xFF172922);
  static const darkBorder = Color(0xFF233A31);
  static const darkInk = Color(0xFFEAF4EF);
  static const darkMuted = Color(0xFF93AEA2);
  static const darkPrimary = Color(0xFF34C48B);
  static const darkPrimarySoft = Color(0xFF16362A);
  static const darkPresentSoft = Color(0xFF133326);
  static const darkAbsentSoft = Color(0xFF36191A);
  static const darkUnknownSoft = Color(0xFF362812);
}

/// Lightweight UI-only ThemeMode controller (supports System, Light, Dark).
class AppThemeController {
  static final ValueNotifier<ThemeMode> mode = ValueNotifier<ThemeMode>(
    ThemeMode.system,
  );

  static void cycle(BuildContext context) {
    final isCurrentlyDark = Theme.of(context).brightness == Brightness.dark;
    mode.value = isCurrentlyDark ? ThemeMode.light : ThemeMode.dark;
  }
}

/// Semantic tokens that adapt seamlessly between light and dark themes.
class AppThemeTokens extends ThemeExtension<AppThemeTokens> {
  const AppThemeTokens({
    required this.surfaceCard,
    required this.surfaceSubtle,
    required this.border,
    required this.ink,
    required this.muted,
    required this.primarySoft,
    required this.present,
    required this.presentSoft,
    required this.absent,
    required this.absentSoft,
    required this.unknown,
    required this.unknownSoft,
    required this.heroGradient,
    required this.adminHeroGradient,
    required this.cardShadow,
  });

  final Color surfaceCard;
  final Color surfaceSubtle;
  final Color border;
  final Color ink;
  final Color muted;
  final Color primarySoft;
  final Color present;
  final Color presentSoft;
  final Color absent;
  final Color absentSoft;
  final Color unknown;
  final Color unknownSoft;
  final List<Color> heroGradient;
  final List<Color> adminHeroGradient;
  final List<BoxShadow> cardShadow;

  static const light = AppThemeTokens(
    surfaceCard: AppColors.card,
    surfaceSubtle: AppColors.surface,
    border: AppColors.border,
    ink: AppColors.ink,
    muted: AppColors.muted,
    primarySoft: AppColors.primarySoft,
    present: AppColors.present,
    presentSoft: AppColors.presentSoft,
    absent: AppColors.absent,
    absentSoft: AppColors.absentSoft,
    unknown: AppColors.unknown,
    unknownSoft: AppColors.unknownSoft,
    heroGradient: [AppColors.primaryDark, AppColors.primary],
    adminHeroGradient: [AppColors.adminNavyDark, AppColors.adminNavy],
    cardShadow: [
      BoxShadow(
        color: Color(0x0D0A2E20),
        blurRadius: 16,
        offset: Offset(0, 6),
      ),
      BoxShadow(
        color: Color(0x060A2E20),
        blurRadius: 4,
        offset: Offset(0, 1),
      ),
    ],
  );

  static const dark = AppThemeTokens(
    surfaceCard: AppColors.darkCard,
    surfaceSubtle: AppColors.darkElevated,
    border: AppColors.darkBorder,
    ink: AppColors.darkInk,
    muted: AppColors.darkMuted,
    primarySoft: AppColors.darkPrimarySoft,
    present: Color(0xFF34D399),
    presentSoft: AppColors.darkPresentSoft,
    absent: Color(0xFFF87171),
    absentSoft: AppColors.darkAbsentSoft,
    unknown: Color(0xFFFBBF24),
    unknownSoft: AppColors.darkUnknownSoft,
    heroGradient: [Color(0xFF0A3324), Color(0xFF14583F)],
    adminHeroGradient: [Color(0xFF071F17), Color(0xFF10392B)],
    cardShadow: [
      BoxShadow(
        color: Color(0x33000000),
        blurRadius: 14,
        offset: Offset(0, 6),
      ),
    ],
  );

  @override
  AppThemeTokens copyWith({
    Color? surfaceCard,
    Color? surfaceSubtle,
    Color? border,
    Color? ink,
    Color? muted,
    Color? primarySoft,
    Color? present,
    Color? presentSoft,
    Color? absent,
    Color? absentSoft,
    Color? unknown,
    Color? unknownSoft,
    List<Color>? heroGradient,
    List<Color>? adminHeroGradient,
    List<BoxShadow>? cardShadow,
  }) {
    return AppThemeTokens(
      surfaceCard: surfaceCard ?? this.surfaceCard,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      border: border ?? this.border,
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      primarySoft: primarySoft ?? this.primarySoft,
      present: present ?? this.present,
      presentSoft: presentSoft ?? this.presentSoft,
      absent: absent ?? this.absent,
      absentSoft: absentSoft ?? this.absentSoft,
      unknown: unknown ?? this.unknown,
      unknownSoft: unknownSoft ?? this.unknownSoft,
      heroGradient: heroGradient ?? this.heroGradient,
      adminHeroGradient: adminHeroGradient ?? this.adminHeroGradient,
      cardShadow: cardShadow ?? this.cardShadow,
    );
  }

  @override
  AppThemeTokens lerp(ThemeExtension<AppThemeTokens>? other, double t) {
    if (other is! AppThemeTokens) return this;
    return AppThemeTokens(
      surfaceCard: Color.lerp(surfaceCard, other.surfaceCard, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      border: Color.lerp(border, other.border, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t)!,
      present: Color.lerp(present, other.present, t)!,
      presentSoft: Color.lerp(presentSoft, other.presentSoft, t)!,
      absent: Color.lerp(absent, other.absent, t)!,
      absentSoft: Color.lerp(absentSoft, other.absentSoft, t)!,
      unknown: Color.lerp(unknown, other.unknown, t)!,
      unknownSoft: Color.lerp(unknownSoft, other.unknownSoft, t)!,
      heroGradient: t < 0.5 ? heroGradient : other.heroGradient,
      adminHeroGradient: t < 0.5 ? adminHeroGradient : other.adminHeroGradient,
      cardShadow: t < 0.5 ? cardShadow : other.cardShadow,
    );
  }
}

extension AppThemeContext on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get textTheme => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  AppThemeTokens get tokens =>
      Theme.of(this).extension<AppThemeTokens>() ??
      (isDark ? AppThemeTokens.dark : AppThemeTokens.light);
}

class AppTheme {
  static const List<String> _fontFallback = [
    'Poppins',
    'Hind Siliguri',
    'Noto Sans Bengali',
    'Roboto',
  ];

  static TextTheme _buildTextTheme(Color ink, Color muted) {
    return TextTheme(
      headlineMedium: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        height: 1.2,
        color: ink,
        fontFamilyFallback: _fontFallback,
      ),
      headlineSmall: TextStyle(
        fontSize: 21,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.4,
        height: 1.25,
        color: ink,
        fontFamilyFallback: _fontFallback,
      ),
      titleLarge: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        height: 1.3,
        color: ink,
        fontFamilyFallback: _fontFallback,
      ),
      titleMedium: TextStyle(
        fontSize: 15.5,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        height: 1.35,
        color: ink,
        fontFamilyFallback: _fontFallback,
      ),
      titleSmall: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: ink,
        fontFamilyFallback: _fontFallback,
      ),
      bodyLarge: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: ink,
        fontFamilyFallback: _fontFallback,
      ),
      bodyMedium: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: ink,
        fontFamilyFallback: _fontFallback,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: muted,
        fontFamilyFallback: _fontFallback,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
        color: ink,
        fontFamilyFallback: _fontFallback,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: muted,
        fontFamilyFallback: _fontFallback,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: muted,
        fontFamilyFallback: _fontFallback,
      ),
    );
  }

  static ThemeData get light => _buildTheme(Brightness.light);

  static ThemeData get dark => _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final tokens = isDark ? AppThemeTokens.dark : AppThemeTokens.light;
    final primary = isDark ? AppColors.darkPrimary : AppColors.primary;
    final onPrimary = isDark ? const Color(0xFF062318) : Colors.white;
    final scaffoldBg = isDark ? AppColors.darkSurface : AppColors.surface;

    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: brightness,
    ).copyWith(
      primary: primary,
      onPrimary: onPrimary,
      primaryContainer: tokens.primarySoft,
      onPrimaryContainer: isDark ? AppColors.darkInk : AppColors.primaryDark,
      secondary: isDark ? const Color(0xFF2DD4BF) : AppColors.accent,
      onSecondary: isDark ? const Color(0xFF042F2E) : Colors.white,
      surface: tokens.surfaceCard,
      onSurface: tokens.ink,
      surfaceContainerLowest: tokens.surfaceCard,
      surfaceContainerLow: scaffoldBg,
      surfaceContainer: tokens.surfaceSubtle,
      outline: tokens.border,
      outlineVariant: tokens.border,
      error: tokens.absent,
      onError: Colors.white,
    );

    final textTheme = _buildTextTheme(tokens.ink, tokens.muted);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      textTheme: textTheme,
      extensions: [tokens],
      appBarTheme: AppBarTheme(
        backgroundColor: tokens.surfaceCard,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        foregroundColor: tokens.ink,
        elevation: 0,
        toolbarHeight: 58,
        titleSpacing: AppSpacing.lg,
        centerTitle: false,
        shape: Border(
          bottom: BorderSide(color: tokens.border, width: 1),
        ),
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontSize: 17.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: isDark ? 0 : 1.5,
        shadowColor: isDark
            ? Colors.transparent
            : const Color(0x140A2E20),
        color: tokens.surfaceCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.lgAll,
          side: BorderSide(color: tokens.border),
        ),
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surfaceCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.xlAll),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surfaceCard,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: tokens.surfaceCard,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 66,
        indicatorColor: tokens.primarySoft,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? primary : tokens.muted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? primary : tokens.muted,
            size: 22,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppColors.darkElevated : Colors.white,
        labelStyle: TextStyle(color: tokens.muted, fontSize: 14),
        hintStyle: TextStyle(color: tokens.muted.withValues(alpha: 0.75)),
        floatingLabelStyle: TextStyle(
          color: primary,
          fontWeight: FontWeight.w600,
        ),
        errorStyle: TextStyle(color: tokens.absent, fontSize: 12),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: AppRadius.mdAll,
          borderSide: BorderSide(color: tokens.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.mdAll,
          borderSide: BorderSide(color: tokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.mdAll,
          borderSide: BorderSide(color: primary, width: 1.6),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 40),
          foregroundColor: primary,
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? AppColors.darkElevated : AppColors.adminNavy,
        contentTextStyle: TextStyle(
          color: isDark ? AppColors.darkInk : Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          backgroundColor: primary,
          foregroundColor: onPrimary,
          shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14.5,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(46),
          side: BorderSide(color: tokens.border),
          foregroundColor: tokens.ink,
          shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: tokens.surfaceSubtle,
        selectedColor: tokens.primarySoft,
        labelStyle: TextStyle(
          color: tokens.ink,
          fontWeight: FontWeight.w600,
          fontSize: 12.5,
        ),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.smAll),
        side: BorderSide(color: tokens.border),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: primary,
        textColor: tokens.ink,
        subtitleTextStyle: textTheme.bodySmall,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: tokens.surfaceCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.mdAll,
          side: BorderSide(color: tokens.border),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: tokens.border,
        thickness: 1,
      ),
    );
  }
}

Color statusColor(AttendanceStatus? status) {
  switch (status) {
    case AttendanceStatus.present:
      return AppColors.present;
    case AttendanceStatus.absent:
      return AppColors.absent;
    case null:
      return AppColors.muted;
  }
}
