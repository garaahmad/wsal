import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/error_mapper.dart';
import '../../../shared/data/access_bridge_repository.dart';
import '../../../shared/models/feature_models.dart';
import '../../../shared/widgets/demo_mode_banner.dart';
import '../../../shared/widgets/state_views.dart';
import '../../shared/feature_providers.dart';
import '../../shared/localization/feature_strings.dart';

/// Feature 2: Beneficiary Registration
///
/// Covers family information, dynamic household members, shelter selection,
/// optional contact information where available, initial needs selection,
/// and granular informed consent management.
class BeneficiaryRegistrationScreen extends ConsumerStatefulWidget {
  const BeneficiaryRegistrationScreen({super.key});

  @override
  ConsumerState<BeneficiaryRegistrationScreen> createState() =>
      _BeneficiaryRegistrationScreenState();
}

class _BeneficiaryRegistrationScreenState
    extends ConsumerState<BeneficiaryRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _headNameController = TextEditingController();
  final _familyNameController = TextEditingController();
  final _docIdController = TextEditingController();
  final _phoneController = TextEditingController();
  final _altContactController = TextEditingController();
  final _notesController = TextEditingController();

  String? _selectedShelterId;
  bool _hasContactInfo = true;
  final List<HouseholdMember> _members = [];
  final Set<NeedCategory> _selectedNeeds = {NeedCategory.food};

  bool _dataStorageConsent = false;
  bool _partnerSharingConsent = false;
  bool _medicalReferralConsent = false;
  bool _contactPermission = false;

  bool _isSubmitting = false;
  BeneficiaryProfile? _registeredProfile;
  bool _wasDemoResult = false;

  @override
  void dispose() {
    _headNameController.dispose();
    _familyNameController.dispose();
    _docIdController.dispose();
    _phoneController.dispose();
    _altContactController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _showAddMemberDialog() async {
    final added = await showDialog<HouseholdMember>(
      context: context,
      builder: (_) => const _AddHouseholdMemberDialog(),
    );

    if (added != null && mounted) {
      setState(() => _members.add(added));
    }
  }

  Future<void> _submitRegistration(List<ShelterInfo> shelters) async {
    final s = context.s;
    if (_formKey.currentState?.validate() != true) return;
    if (_selectedShelterId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.tr('Please select a shelter.', 'يرجى اختيار مركز الإيواء.'),
          ),
        ),
      );
      return;
    }
    if (_selectedNeeds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.tr(
              'Please select at least one need category.',
              'يرجى اختيار فئة احتياج واحدة على الأقل.',
            ),
          ),
        ),
      );
      return;
    }
    if (!_dataStorageConsent) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.tr(
              'Informed consent for secure data storage is required to register.',
              'الموافقة المستنيرة على حفظ البيانات بأمان مطلوبة لإتمام التسجيل.',
            ),
          ),
        ),
      );
      return;
    }

    final shelter = shelters.firstWhere((e) => e.id == _selectedShelterId);
    setState(() => _isSubmitting = true);

    try {
      final result = await ref
          .read(accessBridgeRepositoryProvider)
          .registerBeneficiary(
            BeneficiaryRegistrationPayload(
              headOfHouseholdName: _headNameController.text.trim(),
              familyName: _familyNameController.text.trim(),
              nationalOrTempId: _docIdController.text.trim(),
              shelterId: shelter.id,
              shelterName: shelter.name,
              hasContactInfo: _hasContactInfo,
              phone: _hasContactInfo ? _phoneController.text.trim() : null,
              alternativeContact: _hasContactInfo
                  ? _altContactController.text.trim()
                  : null,
              householdMembers: List<HouseholdMember>.unmodifiable(_members),
              selectedNeeds: _selectedNeeds.toList(growable: false),
              consent: ConsentPreferences(
                dataStorageConsent: _dataStorageConsent,
                partnerSharingConsent: _partnerSharingConsent,
                medicalReferralConsent: _medicalReferralConsent,
                contactPermission: _contactPermission,
                consentedAt: DateTime.now(),
              ),
              specialNotes: _notesController.text.trim().isEmpty
                  ? null
                  : _notesController.text.trim(),
            ),
          );

      ref.invalidate(beneficiaryDashboardProvider);
      ref.invalidate(needsListProvider);
      ref.invalidate(shelterManagerDashboardProvider);

      if (mounted) {
        setState(() {
          _registeredProfile = result.data;
          _wasDemoResult = result.isDemoFallback;
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ErrorMapper.fromObject(error).message)),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final sheltersAsync = ref.watch(sheltersProvider);

    if (_registeredProfile != null) {
      final profile = _registeredProfile!;
      return Scaffold(
        appBar: AppBar(
          title: Text(s.tr('Registration Confirmed', 'تم تأكيد التسجيل')),
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            DemoModeBanner(visible: _wasDemoResult),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(
                      Icons.verified_rounded,
                      size: 56,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      s.tr(
                        'Beneficiary Registered Successfully',
                        'تم تسجيل المستفيد والأسرة بنجاح',
                      ),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Text(
                            s.tr(
                              'Unique Beneficiary Reference Number',
                              'الرقم المرجعي الفريد للمستفيد',
                            ),
                            style: theme.textTheme.labelMedium,
                          ),
                          const SizedBox(height: 4),
                          SelectableText(
                            profile.referenceNumber,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    ListTile(
                      leading: const Icon(Icons.family_restroom_outlined),
                      title: Text(profile.fullName),
                      subtitle: Text(
                        '${profile.familyName} • ${profile.householdSize} ${s.tr('members', 'أفراد')}',
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.home_work_outlined),
                      title: Text(profile.shelterName),
                      subtitle: Text(
                        profile.phone ??
                            s.tr(
                              'No personal phone recorded',
                              'لم يتم تسجيل رقم هاتف شخصي',
                            ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => context.push('/qr/my-code'),
                            icon: const Icon(Icons.qr_code_2_rounded),
                            label: Text(s.tr('View QR', 'عرض QR')),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => context.go('/dashboard/beneficiary'),
                            icon: const Icon(Icons.dashboard_outlined),
                            label: Text(s.dashboard),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Beneficiary Registration', 'تسجيل مستفيد وأسرة')),
      ),
      body: sheltersAsync.when(
        loading: () => const LoadingStateView(),
        error: (err, _) => ErrorStateView(
          error: err,
          onRetry: () => ref.invalidate(sheltersProvider),
        ),
        data: (sheltersResult) {
          final shelters = sheltersResult.data;
          _selectedShelterId ??= shelters.isNotEmpty ? shelters.first.id : null;

          return Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                DemoModeBanner(visible: sheltersResult.isDemoFallback),

                // 1. Family Information
                _SectionCard(
                  icon: Icons.badge_outlined,
                  title: s.tr('1. Family Information', '١. معلومات الأسرة'),
                  child: Column(
                    children: [
                      TextFormField(
                        key: const Key('reg_head_name'),
                        controller: _headNameController,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: s.tr(
                            'Head of Household Full Name *',
                            'الاسم الكامل لرب/ربة الأسرة *',
                          ),
                        ),
                        validator: (v) => (v == null || v.trim().length < 2)
                            ? s.requiredField
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('reg_family_name'),
                        controller: _familyNameController,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: s.tr('Family Name *', 'اسم العائلة *'),
                        ),
                        validator: (v) => (v == null || v.trim().length < 2)
                            ? s.requiredField
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('reg_doc_id'),
                        controller: _docIdController,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: s.tr(
                            'National / Displacement / Temporary ID (optional)',
                            'رقم الهوية أو الوثيقة المؤقتة (اختياري)',
                          ),
                          helperText: s.tr(
                            'If documents were lost, leave blank — shelter desk can verify.',
                            'في حال فقدان الوثائق اتركه فارغاً ليتم التوثيق عبر مركز الإيواء.',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // 2. Household Members
                _SectionCard(
                  icon: Icons.groups_outlined,
                  title: s.tr(
                    '2. Household Members (${_members.length + 1} total)',
                    '٢. أفراد الأسرة (الإجمالي ${_members.length + 1})',
                  ),
                  trailing: FilledButton.tonalIcon(
                    key: const Key('reg_add_member_btn'),
                    onPressed: _showAddMemberDialog,
                    icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                    label: Text(s.tr('Add', 'إضافة')),
                  ),
                  child: _members.isEmpty
                      ? Text(
                          s.tr(
                            'Add spouses, children, elderly relatives, or dependents living in the household.',
                            'أضف الزوج/الزوجة أو الأطفال أو كبار السن أو المعالين ضمن الأسرة.',
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      : Column(
                          children: _members.asMap().entries.map((entry) {
                            final idx = entry.key;
                            final m = entry.value;
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                child: Text('${m.age}'),
                              ),
                              title: Text(m.fullName),
                              subtitle: Text(
                                '${m.relationship} • ${m.gender}'
                                '${m.hasDisabilityOrAccessibilityNeed ? ' • ${s.tr('Accessibility need', 'احتياج إتاحة')}' : ''}',
                              ),
                              trailing: IconButton(
                                tooltip: s.tr('Remove member', 'حذف فرد'),
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () =>
                                    setState(() => _members.removeAt(idx)),
                              ),
                            );
                          }).toList(),
                        ),
                ),

                const SizedBox(height: 14),

                // 3. Shelter Selection
                _SectionCard(
                  icon: Icons.home_work_outlined,
                  title: s.tr('3. Shelter Selection', '٣. اختيار مركز الإيواء'),
                  child: DropdownButtonFormField<String>(
                    key: const Key('reg_shelter_dropdown'),
                    initialValue: _selectedShelterId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: s.tr(
                        'Assigned / Current Shelter *',
                        'مركز الإيواء الحالي أو المخصص *',
                      ),
                    ),
                    items: shelters
                        .map(
                          (shelter) => DropdownMenuItem<String>(
                            value: shelter.id,
                            child: Text(
                              '${shelter.name} (${shelter.registeredFamiliesCount}/${shelter.capacityFamilies})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _selectedShelterId = v),
                  ),
                ),

                const SizedBox(height: 14),

                // 4. Contact Information Where Available
                _SectionCard(
                  icon: Icons.contact_phone_outlined,
                  title: s.tr(
                    '4. Contact Information (Where Available)',
                    '٤. معلومات التواصل (إن وجدت)',
                  ),
                  child: Column(
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _hasContactInfo,
                        onChanged: (v) => setState(() => _hasContactInfo = v),
                        title: Text(
                          s.tr(
                            'Household has an active phone or contact point',
                            'تتوفر وسيلة تواصل أو رقم هاتف للأسرة',
                          ),
                        ),
                        subtitle: Text(
                          s.tr(
                            'Turn off if phone/SIM is unavailable — shelter desk contact will be used.',
                            'أغلق هذا الخيار إن لم يتوفر هاتف — سيتم التواصل عبر مكتب مركز الإيواء.',
                          ),
                        ),
                      ),
                      if (_hasContactInfo) ...[
                        const SizedBox(height: 8),
                        TextFormField(
                          key: const Key('reg_phone'),
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          decoration: InputDecoration(
                            labelText: s.tr('Phone Number', 'رقم الهاتف'),
                            hintText: '+970 59 XXX XXXX',
                          ),
                          validator: (v) {
                            if (!_hasContactInfo) return null;
                            if (v == null || v.trim().length < 7) {
                              return s.tr(
                                'Enter a valid phone number or disable contact info',
                                'أدخل رقم هاتف صحيح أو أوقف خيار التواصل',
                              );
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _altContactController,
                          decoration: InputDecoration(
                            labelText: s.tr(
                              'Alternative / Neighbor / Shelter Desk Contact (optional)',
                              'وسيلة تواصل بديلة / مكتب المركز (اختياري)',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // 5. Initial Needs Selection
                _SectionCard(
                  icon: Icons.checklist_rounded,
                  title: s.tr('5. Initial Needs Selection', '٥. تحديد الاحتياجات الأساسية'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: NeedCategory.values.map((category) {
                          final selected = _selectedNeeds.contains(category);
                          return FilterChip(
                            selected: selected,
                            label: Text(s.tr(category.labelEn, category.labelAr)),
                            onSelected: (value) {
                              setState(() {
                                if (value) {
                                  _selectedNeeds.add(category);
                                } else {
                                  _selectedNeeds.remove(category);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _notesController,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: s.tr(
                            'Additional family or accessibility notes (optional)',
                            'ملاحظات إضافية حول الأسرة أو الإتاحة (اختياري)',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // 6. Consent Management
                _SectionCard(
                  icon: Icons.verified_user_outlined,
                  title: s.tr('6. Informed Consent Management', '٦. إدارة الموافقة المستنيرة'),
                  child: Column(
                    children: [
                      CheckboxListTile(
                        key: const Key('reg_consent_storage'),
                        contentPadding: EdgeInsets.zero,
                        value: _dataStorageConsent,
                        onChanged: (v) =>
                            setState(() => _dataStorageConsent = v ?? false),
                        title: Text(
                          s.tr(
                            'Secure humanitarian data storage (Required) *',
                            'حفظ البيانات الإنسانية بشكل آمن ومشفر (مطلوب) *',
                          ),
                        ),
                        subtitle: Text(
                          s.tr(
                            'Used strictly to coordinate aid and avoid duplicate deliveries.',
                            'تُستخدم فقط لتنسيق المساعدات ومنع الازدواجية.',
                          ),
                        ),
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _partnerSharingConsent,
                        onChanged: (v) =>
                            setState(() => _partnerSharingConsent = v ?? false),
                        title: Text(
                          s.tr(
                            'Share non-sensitive need summary with verified NGOs',
                            'مشاركة ملخص الاحتياجات مع المنظمات المعتمدة',
                          ),
                        ),
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _medicalReferralConsent,
                        onChanged: (v) => setState(
                          () => _medicalReferralConsent = v ?? false,
                        ),
                        title: Text(
                          s.tr(
                            'Consent to medical & psychosocial referrals',
                            'الموافقة على الإحالات الطبية والدعم النفسي',
                          ),
                        ),
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _contactPermission,
                        onChanged: (v) =>
                            setState(() => _contactPermission = v ?? false),
                        title: Text(
                          s.tr(
                            'Permission to notify me about aid distributions & opportunities',
                            'السماح بالتواصل لإبلاغي بتوزيعات المساعدات والفرص',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                FilledButton.icon(
                  key: const Key('reg_submit_btn'),
                  onPressed:
                      _isSubmitting ? null : () => _submitRegistration(shelters),
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.how_to_reg_rounded),
                  label: Text(
                    s.tr('Complete Beneficiary Registration', 'إتمام تسجيل المستفيد'),
                  ),
                ),
                const SizedBox(height: 28),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.child,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: theme.colorScheme.primary, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _AddHouseholdMemberDialog extends StatefulWidget {
  const _AddHouseholdMemberDialog();

  @override
  State<_AddHouseholdMemberDialog> createState() =>
      _AddHouseholdMemberDialogState();
}

class _AddHouseholdMemberDialogState extends State<_AddHouseholdMemberDialog> {
  final _dialogFormKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _relationCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String _gender = 'Female';
  bool _hasAccessibilityNeed = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _relationCtrl.dispose();
    _ageCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return AlertDialog(
      title: Text(s.tr('Add Household Member', 'إضافة فرد من الأسرة')),
      content: SingleChildScrollView(
        child: Form(
          key: _dialogFormKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const Key('member_name_field'),
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: s.tr('Full Name', 'الاسم الكامل'),
                ),
                validator: (v) =>
                    (v == null || v.trim().length < 2) ? s.requiredField : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('member_relation_field'),
                controller: _relationCtrl,
                decoration: InputDecoration(
                  labelText: s.tr(
                    'Relationship (e.g., Spouse, Child, Parent)',
                    'صلة القرابة (زوج/ة، ابن/ابنة، والد/ة)',
                  ),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? s.requiredField : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key('member_age_field'),
                      controller: _ageCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: s.tr('Age', 'العمر'),
                      ),
                      validator: (v) {
                        final parsed = int.tryParse(v?.trim() ?? '');
                        if (parsed == null || parsed < 0 || parsed > 120) {
                          return s.tr('Valid age', 'عمر صحيح');
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _gender,
                      decoration: InputDecoration(
                        labelText: s.tr('Gender', 'الجنس'),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'Female',
                          child: Text(s.tr('Female', 'أنثى')),
                        ),
                        DropdownMenuItem(
                          value: 'Male',
                          child: Text(s.tr('Male', 'ذكر')),
                        ),
                        DropdownMenuItem(
                          value: 'Other',
                          child: Text(
                            s.tr('Prefer not to say', 'يفضل عدم الذكر'),
                          ),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _gender = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _hasAccessibilityNeed,
                onChanged: (v) =>
                    setState(() => _hasAccessibilityNeed = v ?? false),
                title: Text(
                  s.tr(
                    'Has disability / accessibility or medical support need',
                    'لديه إعاقة أو احتياج إتاحة أو دعم طبي',
                  ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              TextFormField(
                controller: _notesCtrl,
                decoration: InputDecoration(
                  labelText: s.tr('Notes (optional)', 'ملاحظات (اختياري)'),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        FilledButton(
          key: const Key('member_confirm_add_btn'),
          onPressed: () {
            if (_dialogFormKey.currentState?.validate() != true) return;
            Navigator.of(context).pop(
              HouseholdMember(
                id: 'hm-${DateTime.now().microsecondsSinceEpoch}',
                fullName: _nameCtrl.text.trim(),
                relationship: _relationCtrl.text.trim(),
                age: int.parse(_ageCtrl.text.trim()),
                gender: _gender,
                hasDisabilityOrAccessibilityNeed: _hasAccessibilityNeed,
                notes: _notesCtrl.text.trim().isEmpty
                    ? null
                    : _notesCtrl.text.trim(),
              ),
            );
          },
          child: Text(s.tr('Add Member', 'إضافة')),
        ),
      ],
    );
  }
}
