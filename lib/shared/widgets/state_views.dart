import 'package:material_ui/material_ui.dart';

import '../../core/errors/error_mapper.dart';
import '../../core/widgets/widgets.dart';

/// Thin adapters delegating directly to Core's Material 3 [AppLoadingIndicator],
/// [AppErrorState], and [AppEmptyState] components.
class LoadingStateView extends StatelessWidget {
  const LoadingStateView({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return AppLoadingIndicator(label: message);
  }
}

class ErrorStateView extends StatelessWidget {
  const ErrorStateView({
    super.key,
    required this.error,
    required this.onRetry,
  });

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final mapped = ErrorMapper.fromObject(error);
    return AppErrorState(message: mapped.message, onRetry: onRetry);
  }
}

class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final resolvedSubtitle = subtitle ?? '';
    if (action == null) {
      return AppEmptyState(
        icon: icon,
        title: title,
        subtitle: resolvedSubtitle,
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppEmptyState(
          icon: icon,
          title: title,
          subtitle: resolvedSubtitle,
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: action!,
        ),
      ],
    );
  }
}
