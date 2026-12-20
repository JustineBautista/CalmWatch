import 'package:flutter/material.dart';
import '../models/models.dart';

/// Design tokens pulled from the CalmWatch mockups.
class AppColors {
  AppColors._();

  static const primary = Color(0xFF5B6EF5);
  static const primaryDark = Color(0xFF4A5CE0);
  static const primarySoft = Color(0xFFF1F2FC);
  static const background = Color(0xFFF4F5FA);
  static const card = Colors.white;
  static const textPrimary = Color(0xFF1A1B25);
  static const textSecondary = Color(0xFF8A8D98);
  static const divider = Color(0xFFE7E8F0);

  // Semantic status colors — use these instead of ad hoc hex values so
  // "success", "warning" and "danger" read consistently everywhere.
  static const danger = Color(0xFFEF4444);
  static const dangerSoft = Color(0xFFFCE3E3);
  static const dangerText = Color(0xFF991B1B);
  static const warning = Color(0xFFF97316);
  static const warningSoft = Color(0xFFFCEEE3);
  static const warningText = Color(0xFF9A3412);
  static const success = Color(0xFF22C55E);
  static const successSoft = Color(0xFFE6F9EF);
  static const successText = Color(0xFF15803D);
  static const info = Color(0xFFEAB308);
  static const infoSoft = Color(0xFFFCF3D6);
  static const infoText = Color(0xFF92400E);

  static const heartBg = Color(0xFFFCE7EC);
  static const heartIcon = Color(0xFFEF6E8E);
  static const hrvBg = Color(0xFFE9EAFC);
  static const hrvIcon = Color(0xFF5B6EF5);
  static const gsrBg = Color(0xFFFCEEE3);
  static const gsrIcon = Color(0xFFEA9A4A);
  static const motionBg = Color(0xFFE9EAFC);
  static const motionIcon = Color(0xFF5B6EF5);
}

/// Spacing scale — use multiples of this instead of magic numbers so
/// padding/gaps stay consistent across screens.
class AppSpacing {
  AppSpacing._();
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
  static const xxxl = 32.0;
}

/// Corner-radius scale, matched to the mockups' rounded, friendly look.
class AppRadius {
  AppRadius._();
  static const sm = 10.0;
  static const md = 14.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static BorderRadius radiusSm = BorderRadius.circular(sm);
  static BorderRadius radiusMd = BorderRadius.circular(md);
  static BorderRadius radiusLg = BorderRadius.circular(lg);
  static BorderRadius radiusXl = BorderRadius.circular(xl);
}

/// Consistent, branded snackbars — success/error/info all read the same
/// way everywhere instead of every screen rolling its own SnackBar.
class AppSnackbar {
  AppSnackbar._();

  static void _show(
    BuildContext context, {
    required String message,
    required Color background,
    required IconData icon,
  }) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: background,
          shape: RoundedRectangleBorder(borderRadius: AppRadius.radiusMd),
          margin: const EdgeInsets.all(AppSpacing.lg),
          content: Row(
            children: [
              Icon(icon, color: Colors.white, size: 18),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(message, style: const TextStyle(color: Colors.white, fontSize: 13)),
              ),
            ],
          ),
        ),
      );
  }

  static void success(BuildContext context, String message) =>
      _show(context, message: message, background: AppColors.success, icon: Icons.check_circle_outline);

  static void error(BuildContext context, String message) =>
      _show(context, message: message, background: AppColors.danger, icon: Icons.error_outline);

  static void info(BuildContext context, String message) =>
      _show(context, message: message, background: AppColors.textPrimary, icon: Icons.info_outline);
}

class AppTheme {
  AppTheme._();

  static ThemeData get light {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        error: AppColors.danger,
        surface: AppColors.background,
      ),
      fontFamily: 'Roboto',
      splashFactory: InkSparkle.splashFactory,
      // Subtle fade+slide instead of the platform default — makes
      // every push/pop across the app feel a touch more considered.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _FadeThroughTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      textTheme: const TextTheme(
        headlineSmall: TextStyle(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
        titleLarge: TextStyle(fontWeight: FontWeight.w700, color: AppColors.textPrimary, fontSize: 20),
        titleMedium: TextStyle(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
        titleSmall: TextStyle(fontWeight: FontWeight.w600, color: AppColors.textPrimary, fontSize: 14),
        bodyMedium: TextStyle(color: AppColors.textPrimary),
        bodySmall: TextStyle(color: AppColors.textSecondary),
        labelSmall: TextStyle(
          color: AppColors.textSecondary,
          fontWeight: FontWeight.w600,
          fontSize: 12,
          letterSpacing: 0.6,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w700,
          fontSize: 18,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.radiusXl),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.divider, thickness: 1, space: 1),
      iconTheme: const IconThemeData(color: AppColors.textPrimary),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.4),
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.radiusMd),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          minimumSize: const Size.fromHeight(52),
          side: const BorderSide(color: AppColors.divider),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.radiusMd),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44), // accessible tap target
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: AppColors.primary.withValues(alpha: 0.12),
        indicatorShape: RoundedRectangleBorder(borderRadius: AppRadius.radiusLg),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.primary : AppColors.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: selected ? AppColors.primary : AppColors.textSecondary,
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.radiusMd),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: AppRadius.radiusMd,
          borderSide: const BorderSide(color: AppColors.divider),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.radiusMd,
          borderSide: const BorderSide(color: AppColors.divider),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.radiusMd,
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadius.radiusMd,
          borderSide: const BorderSide(color: AppColors.danger),
        ),
      ),
    );
  }

  static BoxDecoration cardDecoration({Color? color}) => BoxDecoration(
        color: color ?? AppColors.card,
        borderRadius: AppRadius.radiusXl,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      );
}

/// Android's default Material page transition is a blunt slide-up.
/// This is a lighter fade+scale that reads calmer — fitting for an app
/// built around reducing sensory overload.
class _FadeThroughTransitionsBuilder extends PageTransitionsBuilder {
  const _FadeThroughTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOut);
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.98, end: 1.0).animate(curved),
        child: child,
      ),
    );
  }
}

/// Visual identity for each stress state: a calm-to-alarm gradient, an icon
/// (instead of emoji, which render differently on every phone) and a short
/// headline for the dashboard hero card.
extension StressStateVisuals on StressState {
  List<Color> get heroGradient {
    switch (this) {
      case StressState.calm:
        return const [Color(0xFF3DD6A0), Color(0xFF1FA985)];
      case StressState.mild:
        return const [Color(0xFFF2B233), Color(0xFFD98A0B)];
      case StressState.elevated:
        return const [Color(0xFFFB923C), Color(0xFFE2571A)];
      case StressState.overwhelmed:
        return const [Color(0xFFF87171), Color(0xFFD62B2B)];
    }
  }

  IconData get icon {
    switch (this) {
      case StressState.calm:
        return Icons.spa_rounded;
      case StressState.mild:
        return Icons.waves_rounded;
      case StressState.elevated:
        return Icons.priority_high_rounded;
      case StressState.overwhelmed:
        return Icons.warning_amber_rounded;
    }
  }

  String get headline {
    switch (this) {
      case StressState.calm:
        return 'All calm';
      case StressState.mild:
        return 'A little tense';
      case StressState.elevated:
        return 'Needs support';
      case StressState.overwhelmed:
        return 'Needs help now';
    }
  }

  /// Text colour that stays readable on top of [heroGradient].
  Color get onHero => Colors.white;
}
