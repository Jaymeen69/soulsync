import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Intimate Luminescence Typography Scale:
/// - Editorial Headings: Newsreader (romantic, intimate serif)
/// - Interface & Body: Plus Jakarta Sans (clean geometric sans-serif)
/// Omits fixed colors so Light & Dark themes inherit accessible foreground colors.
abstract final class AppTypography {
  static TextStyle get displayLarge => GoogleFonts.newsreader(
        fontSize: 36,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.4,
        height: 1.2,
      );

  static TextStyle get displayMedium => GoogleFonts.newsreader(
        fontSize: 30,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.25,
        height: 1.22,
      );

  static TextStyle get headlineLarge => GoogleFonts.newsreader(
        fontSize: 28,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.15,
        height: 1.25,
      );

  static TextStyle get headlineMedium => GoogleFonts.newsreader(
        fontSize: 22,
        fontWeight: FontWeight.w500,
        height: 1.28,
      );

  static TextStyle get headlineSmall => GoogleFonts.newsreader(
        fontSize: 19,
        fontWeight: FontWeight.w500,
        height: 1.3,
      );

  static TextStyle get titleLarge => GoogleFonts.plusJakartaSans(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.1,
      );

  static TextStyle get titleMedium => GoogleFonts.plusJakartaSans(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
      );

  static TextStyle get bodyLarge => GoogleFonts.plusJakartaSans(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.45,
      );

  static TextStyle get bodyMedium => GoogleFonts.plusJakartaSans(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.45,
      );

  static TextStyle get bodySmall => GoogleFonts.plusJakartaSans(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.35,
      );

  static TextStyle get labelLarge => GoogleFonts.plusJakartaSans(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.3,
      );

  static TextStyle get labelMedium => GoogleFonts.plusJakartaSans(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.35,
      );

  static TextStyle get caption => GoogleFonts.plusJakartaSans(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.3,
      );
}
