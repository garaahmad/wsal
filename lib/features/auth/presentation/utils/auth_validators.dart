import '../../../../core/constants/app_constants.dart';
import '../../../../core/localization/app_localizations.dart';

/// Pure form field validators for authentication flows.
abstract final class AuthValidators {
  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$',
  );
  static final RegExp _uppercaseRegex = RegExp(r'[A-Z]');
  static final RegExp _lowercaseRegex = RegExp(r'[a-z]');
  static final RegExp _digitRegex = RegExp(r'[0-9]');
  static final RegExp _phoneRegex = RegExp(r'^\+?[0-9\s\-()]{7,20}$');

  static String? validateEmail(String? value, AppLocalizations l10n) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return l10n.validationEmailRequired;
    }
    if (!_emailRegex.hasMatch(trimmed)) {
      return l10n.validationEmailInvalid;
    }
    return null;
  }

  static String? validateLoginPassword(String? value, AppLocalizations l10n) {
    if (value == null || value.isEmpty) {
      return l10n.validationPasswordRequired;
    }
    return null;
  }

  static String? validateRegistrationPassword(
    String? value,
    AppLocalizations l10n,
  ) {
    if (value == null || value.isEmpty) {
      return l10n.validationPasswordRequired;
    }
    if (value.length < AppConstants.minPasswordLength) {
      return l10n.validationPasswordTooShort;
    }
    if (!_uppercaseRegex.hasMatch(value) ||
        !_lowercaseRegex.hasMatch(value) ||
        !_digitRegex.hasMatch(value)) {
      return l10n.validationPasswordComplexity;
    }
    return null;
  }

  static String? validateConfirmPassword(
    String? value,
    String password,
    AppLocalizations l10n,
  ) {
    if (value == null || value.isEmpty) {
      return l10n.validationConfirmPasswordRequired;
    }
    if (value != password) {
      return l10n.validationPasswordsDoNotMatch;
    }
    return null;
  }

  static String? validateFullName(String? value, AppLocalizations l10n) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return l10n.validationFullNameRequired;
    }
    if (trimmed.length < AppConstants.minNameLength) {
      return l10n.validationFullNameTooShort;
    }
    return null;
  }

  static String? validateOptionalPhone(String? value, AppLocalizations l10n) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }
    if (!_phoneRegex.hasMatch(trimmed)) {
      return l10n.validationPhoneInvalid;
    }
    return null;
  }
}
