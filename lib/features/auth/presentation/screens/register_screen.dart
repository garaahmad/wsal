import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../shared/models/user_role.dart';
import '../providers/auth_controller.dart';
import '../utils/auth_validators.dart';

/// Registration screen supporting full validation, password visibility, and
/// non-privileged role request selection (authoritatively verified by backend).
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  UserRole _requestedRole = UserRole.beneficiary;

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    ref.read(authControllerProvider.notifier).clearError();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    await ref.read(authControllerProvider.notifier).register(
          fullName: _fullNameController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text,
          requestedRole: _requestedRole,
          phone: _phoneController.text.trim().isEmpty
              ? null
              : _phoneController.text.trim(),
        );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final authState = ref.watch(authControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.createAccount),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: authState.isSubmitting
              ? null
              : () => context.go(RouteNames.login),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsetsDirectional.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    l10n.registerTitle,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.registerSubtitle,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (authState.errorMessage != null) ...<Widget>[
                    Container(
                      key: const Key('register_error_banner'),
                      padding: const EdgeInsetsDirectional.all(14),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            Icons.error_outline_rounded,
                            color: theme.colorScheme.onErrorContainer,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              authState.errorMessage!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onErrorContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  AppCard(
                    padding: const EdgeInsetsDirectional.all(20),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          AppTextField(
                            key: const Key('register_name_field'),
                            controller: _fullNameController,
                            label: l10n.fullNameLabel,
                            hintText: l10n.fullNameHint,
                            prefixIcon: Icons.person_outline_rounded,
                            textInputAction: TextInputAction.next,
                            autofillHints: const <String>[AutofillHints.name],
                            enabled: !authState.isSubmitting,
                            validator: (value) =>
                                AuthValidators.validateFullName(value, l10n),
                          ),
                          const SizedBox(height: 16),
                          AppTextField(
                            key: const Key('register_email_field'),
                            controller: _emailController,
                            label: l10n.emailLabel,
                            hintText: l10n.emailHint,
                            prefixIcon: Icons.email_outlined,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autofillHints: const <String>[AutofillHints.email],
                            enabled: !authState.isSubmitting,
                            validator: (value) =>
                                AuthValidators.validateEmail(value, l10n),
                          ),
                          const SizedBox(height: 16),
                          AppTextField(
                            key: const Key('register_phone_field'),
                            controller: _phoneController,
                            label: l10n.phoneLabel,
                            hintText: l10n.phoneHint,
                            prefixIcon: Icons.phone_outlined,
                            keyboardType: TextInputType.phone,
                            textInputAction: TextInputAction.next,
                            autofillHints: const <String>[
                              AutofillHints.telephoneNumber,
                            ],
                            enabled: !authState.isSubmitting,
                            validator: (value) =>
                                AuthValidators.validateOptionalPhone(
                              value,
                              l10n,
                            ),
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<UserRole>(
                            key: const Key('register_role_dropdown'),
                            initialValue: _requestedRole,
                            decoration: InputDecoration(
                              labelText: l10n.requestedRoleLabel,
                              prefixIcon: const Icon(Icons.badge_outlined),
                              helperText: l10n.roleVerificationHint,
                              helperMaxLines: 2,
                            ),
                            items: UserRole.selfRegistrableRoles
                                .map(
                                  (role) => DropdownMenuItem<UserRole>(
                                    value: role,
                                    child: Text(l10n.roleLabel(role)),
                                  ),
                                )
                                .toList(growable: false),
                            onChanged: authState.isSubmitting
                                ? null
                                : (role) {
                                    if (role != null) {
                                      setState(() => _requestedRole = role);
                                    }
                                  },
                          ),
                          const SizedBox(height: 16),
                          AppTextField(
                            key: const Key('register_password_field'),
                            visibilityToggleKey:
                                const Key('register_password_visibility'),
                            controller: _passwordController,
                            label: l10n.passwordLabel,
                            hintText: l10n.passwordHint,
                            prefixIcon: Icons.lock_outline_rounded,
                            isPassword: true,
                            textInputAction: TextInputAction.next,
                            autofillHints: const <String>[
                              AutofillHints.newPassword,
                            ],
                            enabled: !authState.isSubmitting,
                            validator: (value) =>
                                AuthValidators.validateRegistrationPassword(
                              value,
                              l10n,
                            ),
                          ),
                          const SizedBox(height: 16),
                          AppTextField(
                            key: const Key('register_confirm_password_field'),
                            visibilityToggleKey: const Key(
                              'register_confirm_password_visibility',
                            ),
                            controller: _confirmPasswordController,
                            label: l10n.confirmPasswordLabel,
                            hintText: l10n.confirmPasswordHint,
                            prefixIcon: Icons.lock_reset_outlined,
                            isPassword: true,
                            textInputAction: TextInputAction.done,
                            enabled: !authState.isSubmitting,
                            onFieldSubmitted: (_) => _submit(),
                            validator: (value) =>
                                AuthValidators.validateConfirmPassword(
                              value,
                              _passwordController.text,
                              l10n,
                            ),
                          ),
                          const SizedBox(height: 24),
                          AppButton(
                            key: const Key('register_submit_button'),
                            label: l10n.createAccount,
                            isLoading: authState.isSubmitting,
                            onPressed: _submit,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text(
                        l10n.haveAccountPrompt,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      TextButton(
                        key: const Key('register_go_to_login'),
                        onPressed: authState.isSubmitting
                            ? null
                            : () {
                                ref
                                    .read(authControllerProvider.notifier)
                                    .clearError();
                                context.go(RouteNames.login);
                              },
                        child: Text(l10n.signIn),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
