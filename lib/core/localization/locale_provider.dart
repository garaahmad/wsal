import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/providers/app_providers.dart';
import '../constants/app_constants.dart';
import 'app_localizations.dart';

/// Persisted locale controller supporting English (LTR) and Arabic (RTL).
class LocaleNotifier extends Notifier<Locale> {
  @override
  Locale build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final savedCode = prefs.getString(AppConstants.localeCodeKey);
    if (savedCode == 'ar') {
      return const Locale('ar');
    }
    return const Locale('en');
  }

  Future<void> setLocale(Locale locale) async {
    final isSupported = AppLocalizations.supportedLocales.any(
      (item) => item.languageCode == locale.languageCode,
    );
    if (!isSupported || state.languageCode == locale.languageCode) {
      return;
    }
    state = Locale(locale.languageCode);
    await ref
        .read(sharedPreferencesProvider)
        .setString(AppConstants.localeCodeKey, locale.languageCode);
  }

  Future<void> toggleLocale() {
    final next = state.languageCode == 'ar'
        ? const Locale('en')
        : const Locale('ar');
    return setLocale(next);
  }
}

final localeProvider = NotifierProvider<LocaleNotifier, Locale>(
  LocaleNotifier.new,
);
