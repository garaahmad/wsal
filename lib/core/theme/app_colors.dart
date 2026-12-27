import 'package:material_ui/material_ui.dart';

import '../../shared/models/user_role.dart';

/// Material 3 color palette for AccessBridge.
///
/// Built around Deep Civic Teal (trust & calm humanitarian clarity),
/// Warm Ochre (human priority accents), and Slate Indigo (institutional depth).
abstract final class AppColors {
  // Brand core
  static const Color primary = Color(0xFF0D6E6E);
  static const Color primaryContainer = Color(0xFFCDECEB);
  static const Color onPrimaryContainer = Color(0xFF063737);

  static const Color secondary = Color(0xFFC96A12);
  static const Color secondaryContainer = Color(0xFFFFE5CC);
  static const Color onSecondaryContainer = Color(0xFF472100);

  static const Color tertiary = Color(0xFF33578E);
  static const Color tertiaryContainer = Color(0xFFD8E5FA);
  static const Color onTertiaryContainer = Color(0xFF10284D);

  // Light surfaces
  static const Color lightBackground = Color(0xFFF6F9F8);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceVariant = Color(0xFFEAF1EF);
  static const Color lightOutline = Color(0xFFCBD8D5);
  static const Color lightTextPrimary = Color(0xFF102022);
  static const Color lightTextSecondary = Color(0xFF4A6064);

  // Dark surfaces
  static const Color darkBackground = Color(0xFF0D1517);
  static const Color darkSurface = Color(0xFF142024);
  static const Color darkSurfaceVariant = Color(0xFF1D2D32);
  static const Color darkOutline = Color(0xFF31474D);
  static const Color darkTextPrimary = Color(0xFFECF3F2);
  static const Color darkTextSecondary = Color(0xFF9EB4B8);

  // Semantic statuses
  static const Color success = Color(0xFF15803D);
  static const Color successContainer = Color(0xFFDCFCE7);
  static const Color warning = Color(0xFFB45309);
  static const Color warningContainer = Color(0xFFFEF3C7);
  static const Color error = Color(0xFFB91C1C);
  static const Color errorContainer = Color(0xFFFEE2E2);
  static const Color info = Color(0xFF0369A1);
  static const Color infoContainer = Color(0xFFE0F2FE);

  static const ColorScheme lightColorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: primary,
    onPrimary: Colors.white,
    primaryContainer: primaryContainer,
    onPrimaryContainer: onPrimaryContainer,
    secondary: secondary,
    onSecondary: Colors.white,
    secondaryContainer: secondaryContainer,
    onSecondaryContainer: onSecondaryContainer,
    tertiary: tertiary,
    onTertiary: Colors.white,
    tertiaryContainer: tertiaryContainer,
    onTertiaryContainer: onTertiaryContainer,
    error: error,
    onError: Colors.white,
    errorContainer: errorContainer,
    onErrorContainer: Color(0xFF5C0A0A),
    surface: lightSurface,
    onSurface: lightTextPrimary,
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: lightBackground,
    surfaceContainer: lightSurfaceVariant,
    surfaceContainerHigh: Color(0xFFE1EBE8),
    surfaceContainerHighest: Color(0xFFD7E4E0),
    onSurfaceVariant: lightTextSecondary,
    outline: lightOutline,
    outlineVariant: Color(0xFFE1EAE8),
    shadow: Color(0x1A0B1F22),
    scrim: Color(0x660B1F22),
    inverseSurface: darkSurface,
    onInverseSurface: darkTextPrimary,
    inversePrimary: Color(0xFF72D6D4),
  );

  static const ColorScheme darkColorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFF58C7C5),
    onPrimary: Color(0xFF003737),
    primaryContainer: Color(0xFF0A4F4F),
    onPrimaryContainer: Color(0xFFCDECEB),
    secondary: Color(0xFFF5A962),
    onSecondary: Color(0xFF472100),
    secondaryContainer: Color(0xFF6B3606),
    onSecondaryContainer: Color(0xFFFFE5CC),
    tertiary: Color(0xFF9BBDF5),
    onTertiary: Color(0xFF0F2A52),
    tertiaryContainer: Color(0xFF1F3E6E),
    onTertiaryContainer: Color(0xFFD8E5FA),
    error: Color(0xFFFCA5A5),
    onError: Color(0xFF5C0A0A),
    errorContainer: Color(0xFF7F1D1D),
    onErrorContainer: Color(0xFFFEE2E2),
    surface: darkSurface,
    onSurface: darkTextPrimary,
    surfaceContainerLowest: Color(0xFF0A1113),
    surfaceContainerLow: darkBackground,
    surfaceContainer: darkSurfaceVariant,
    surfaceContainerHigh: Color(0xFF25383E),
    surfaceContainerHighest: Color(0xFF2E444B),
    onSurfaceVariant: darkTextSecondary,
    outline: darkOutline,
    outlineVariant: Color(0xFF25373C),
    shadow: Colors.black,
    scrim: Color(0x99000000),
    inverseSurface: lightSurface,
    onInverseSurface: lightTextPrimary,
    inversePrimary: primary,
  );

  /// Distinct, accessible accent color for each AccessBridge role.
  static Color roleAccent(UserRole role) {
    return switch (role) {
      UserRole.superAdmin => const Color(0xFF4338CA),
      UserRole.shelterManager => const Color(0xFF0D6E6E),
      UserRole.organizationManager => const Color(0xFF1D4ED8),
      UserRole.fieldWorker => const Color(0xFFC96A12),
      UserRole.beneficiary => const Color(0xFF15803D),
    };
  }
}
