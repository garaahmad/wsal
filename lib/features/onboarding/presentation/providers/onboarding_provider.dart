import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/providers/app_providers.dart';
import '../../data/onboarding_storage.dart';

final onboardingStorageProvider = Provider<OnboardingStorage>((ref) {
  return OnboardingStorage(ref.watch(sharedPreferencesProvider));
});

/// Tracks whether the user has completed the initial AccessBridge onboarding.
class OnboardingNotifier extends Notifier<bool> {
  @override
  bool build() {
    return ref.watch(onboardingStorageProvider).isCompleted();
  }

  Future<void> completeOnboarding() async {
    state = true;
    await ref.read(onboardingStorageProvider).setCompleted(true);
  }

  Future<void> resetOnboarding() async {
    state = false;
    await ref.read(onboardingStorageProvider).setCompleted(false);
  }
}

final onboardingCompletedProvider =
    NotifierProvider<OnboardingNotifier, bool>(OnboardingNotifier.new);
