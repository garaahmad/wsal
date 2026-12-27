import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_constants.dart';

/// Persists non-sensitive onboarding completion state locally.
class OnboardingStorage {
  OnboardingStorage(this._prefs);

  final SharedPreferences _prefs;

  bool isCompleted() {
    return _prefs.getBool(AppConstants.onboardingCompletedKey) ?? false;
  }

  Future<void> setCompleted(bool completed) async {
    await _prefs.setBool(AppConstants.onboardingCompletedKey, completed);
  }
}
