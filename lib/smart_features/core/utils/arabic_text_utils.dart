import 'package:flutter/widgets.dart';

/// Utilities for bilingual Palestinian Arabic / English handling and PII safety.
abstract final class ArabicTextUtils {
  static final RegExp _arabicScriptRegex = RegExp(r'[\u0600-\u06FF]');

  /// Returns `true` when [text] contains Arabic script characters.
  static bool containsArabic(String text) => _arabicScriptRegex.hasMatch(text);

  /// Detects primary language code (`ar-PS` for Arabic/Palestinian Arabic, `en` otherwise).
  static String detectLanguageCode(String text) {
    if (text.trim().isEmpty) return 'en';
    final arabicMatches = _arabicScriptRegex.allMatches(text).length;
    final latinMatches = RegExp(r'[A-Za-z]').allMatches(text).length;
    if (arabicMatches > 0 && arabicMatches >= latinMatches) {
      return 'ar-PS';
    }
    return 'en';
  }

  /// Resolves [TextDirection] for bilingual input fields and preview cards.
  static TextDirection detectTextDirection(String text) {
    return detectLanguageCode(text) == 'ar-PS'
        ? TextDirection.rtl
        : TextDirection.ltr;
  }

  /// Patterns that indicate sensitive PII which MUST NEVER be embedded inside QR codes.
  static final List<RegExp> _prohibitedPiiPatterns = <RegExp>[
    // Palestinian / Israeli 9-digit national ID numbers
    RegExp(r'\b\d{9}\b'),
    // Phone numbers (international or local Palestinian 059/056/05x formats)
    RegExp(r'(?:\+970|\+972|00970|00972|05[0-9])[\s\-]?\d{3}[\s\-]?\d{4}'),
    // Email addresses
    RegExp(r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}'),
    // Explicit JSON/key-value PII field labels
    RegExp(
      r'\b(national_id|id_number|phone|mobile|full_name|first_name|last_name|address|dob|date_of_birth|medical|diagnosis|passport)\b',
      caseSensitive: false,
    ),
  ];

  /// Returns `true` if [payload] appears to leak sensitive personal information.
  static bool containsSensitivePii(String payload) {
    for (final pattern in _prohibitedPiiPatterns) {
      if (pattern.hasMatch(payload)) {
        return true;
      }
    }
    return false;
  }
}
