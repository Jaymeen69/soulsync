import 'package:flutter/material.dart';

/// SoulSync Intimate Luminescence color tokens & semantic Light/Dark helpers.
/// Privacy note: UI-only constants; zero user data.
abstract final class AppColors {
  // ── Intimate Luminescence Dark Palette (DESIGN.md primary system) ──────────
  static const Color darkBackground = Color(0xFF20013D); // surface / background
  static const Color darkSurfaceLowest = Color(0xFF190033);
  static const Color darkSurfaceLow = Color(0xFF280B45);
  static const Color darkSurface = Color(0xFF2D104A); // surface-container
  static const Color darkSurfaceHigh = Color(0xFF381C55);
  static const Color darkSurfaceHighest = Color(0xFF432760);
  static const Color darkSurfaceVariant = Color(0xFF381C55);
  static const Color darkInputFill = Color(0xFF190033);
  static const Color darkBorder = Color(0xFF534247); // outline-variant
  static const Color darkOutline = Color(0xFFA08B90); // outline
  static const Color darkTextPrimary = Color(0xFFEFDBFF); // on-surface
  static const Color darkTextSecondary = Color(0xFFD8C1C6); // on-surface-variant
  static const Color darkTextHint = Color(0xFFA08B90);

  // Dark Mode Accent Tokens
  static const Color primaryLight = Color(0xFFFFB4CB); // Radiant Rose (#FFB4CB)
  static const Color onPrimaryDark = Color(0xFF5C1333);
  static const Color primaryContainerDark = Color(0xFFF48FB1);
  static const Color secondaryDark = Color(0xFFCEBDFF); // Soft Lavender (#CEBDFF)
  static const Color onSecondaryDark = Color(0xFF381385);
  static const Color secondaryContainerDark = Color(0xFF4F319C);
  static const Color tertiaryDark = Color(0xFFDCC2CA);
  static const Color errorDark = Color(0xFFFFB4AB);
  static const Color onErrorDark = Color(0xFF690005);

  // ── Light Mode Palette (Harmonious Romantic Blush & Plum, WCAG AA) ─────────
  static const Color primary = Color(0xFF964261); // Deep Rose Plum (inverse-primary)
  static const Color primaryDark = Color(0xFF722544);
  static const Color secondaryLight = Color(0xFF4F319C); // Deep Lavender
  static const Color accent = Color(0xFFD03070); // Accessible rose pink
  static const Color accentLight = Color(0xFFF48FB1);
  static const Color accentDark = Color(0xFFAD1457);

  static const Color background = Color(0xFFFAF7FF);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFF3ECFF);
  static const Color borderLight = Color(0xFFE0D1F5);

  static const Color textPrimary = Color(0xFF20013D);
  static const Color textSecondary = Color(0xFF5A446E);
  static const Color textHint = Color(0xFF7A658E);

  // Semantic Status
  static const Color success = Color(0xFF22A055);
  static const Color error = Color(0xFFD92D20);
  static const Color warning = Color(0xFFD97706);
  static const Color info = Color(0xFF2563EB);

  // Gradients (Intimate Luminescence)
  static const LinearGradient luminescentButtonGradient = LinearGradient(
    colors: [Color(0xFFFFB4CB), Color(0xFFCEBDFF)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFF4F319C), Color(0xFF964261)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient lightPrimaryGradient = LinearGradient(
    colors: [Color(0xFF964261), Color(0xFF6C3EBC)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient romanticGradient = LinearGradient(
    colors: [Color(0xFF381C55), Color(0xFF722544), Color(0xFF964261)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient loveGlowGradient = LinearGradient(
    colors: [Color(0xFFF48FB1), Color(0xFFA78BFA)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient softRomanceGradient = LinearGradient(
    colors: [Color(0xFFFFF5F8), Color(0xFFF7F1FF), Color(0xFFF5F8FF)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static const LinearGradient cardGlassGradient = LinearGradient(
    colors: [Color(0xFFFFFFFF), Color(0xFFFDFBFF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient splashGradient = LinearGradient(
    colors: [Color(0xFF190033), Color(0xFF20013D), Color(0xFF381C55)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static const Color romanticRose = Color(0xFFFFB4CB);
  static const Color romanticGlow = Color(0xFFF48FB1);
  static const Color romanticBlush = Color(0xFFFFE4EC);

  // Pulse type colours
  static const Color pulseLove = Color(0xFFFF6B9D);
  static const Color pulseHug = Color(0xFFF59E0B);
  static const Color pulseKiss = Color(0xFFE879F9);
  static const Color pulseMissing = Color(0xFFA78BFA);
  static const Color pulseThinking = Color(0xFF38BDF8);
}

/// Semantic theme color accessors so every screen works seamlessly
/// in both Intimate Luminescence Dark Mode and Light Mode.
extension SoulSyncThemeColors on BuildContext {
  bool get ssIsDark => Theme.of(this).brightness == Brightness.dark;
  Color get ssBg => ssIsDark ? AppColors.darkBackground : AppColors.background;
  Color get ssSurface => ssIsDark ? AppColors.darkSurface : AppColors.surface;
  Color get ssSurfaceLow =>
      ssIsDark ? AppColors.darkSurfaceLow : const Color(0xFFFBF8FF);
  Color get ssSurfaceHigh =>
      ssIsDark ? AppColors.darkSurfaceHigh : const Color(0xFFF3ECFF);
  Color get ssSurfaceVariant =>
      ssIsDark ? AppColors.darkSurfaceVariant : AppColors.surfaceVariant;
  Color get ssInputFill =>
      ssIsDark ? AppColors.darkInputFill : const Color(0xFFF7F2FF);
  Color get ssBorder =>
      ssIsDark ? AppColors.darkBorder : AppColors.borderLight;
  Color get ssTextPrimary =>
      ssIsDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
  Color get ssTextSecondary =>
      ssIsDark ? AppColors.darkTextSecondary : AppColors.textSecondary;
  Color get ssTextHint =>
      ssIsDark ? AppColors.darkTextHint : AppColors.textHint;
  Color get ssPrimary => ssIsDark ? AppColors.primaryLight : AppColors.primary;
  Color get ssOnPrimary =>
      ssIsDark ? AppColors.onPrimaryDark : Colors.white;
  Color get ssSecondary =>
      ssIsDark ? AppColors.secondaryDark : AppColors.secondaryLight;
  Color get ssAccent => ssIsDark ? AppColors.accentLight : AppColors.accent;

  // Semantic Banner Colors (WCAG AA compliant in both Dark & Light modes)
  Color get ssInfoBg =>
      ssIsDark ? const Color(0xFF172554) : const Color(0xFFEFF6FF);
  Color get ssInfoBorder =>
      ssIsDark ? const Color(0xFF3B82F6) : const Color(0xFF93C5FD);
  Color get ssInfoText =>
      ssIsDark ? const Color(0xFFDBEAFE) : const Color(0xFF1E3A8A);
  Color get ssInfoIcon =>
      ssIsDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8);

  Color get ssSuccessBg =>
      ssIsDark ? const Color(0xFF052E16) : const Color(0xFFECFDF5);
  Color get ssSuccessBorder =>
      ssIsDark ? const Color(0xFF10B981) : const Color(0xFF6EE7B7);
  Color get ssSuccessText =>
      ssIsDark ? const Color(0xFFD1FAE5) : const Color(0xFF065F46);
  Color get ssSuccessIcon =>
      ssIsDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857);

  Color get ssWarningBg =>
      ssIsDark ? const Color(0xFF3B2106) : const Color(0xFFFFFBEB);
  Color get ssWarningBorder =>
      ssIsDark ? const Color(0xFFF59E0B) : const Color(0xFFFCD34D);
  Color get ssWarningText =>
      ssIsDark ? const Color(0xFFFEF3C7) : const Color(0xFF92400E);
  Color get ssWarningIcon =>
      ssIsDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309);

  Color get ssErrorBg =>
      ssIsDark ? const Color(0xFF3F1219) : const Color(0xFFFEF2F2);
  Color get ssErrorBorder =>
      ssIsDark ? const Color(0xFFF87171) : const Color(0xFFFCA5A5);
  Color get ssErrorText =>
      ssIsDark ? const Color(0xFFFEE2E2) : const Color(0xFF991B1B);
  Color get ssErrorIcon =>
      ssIsDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);
}
