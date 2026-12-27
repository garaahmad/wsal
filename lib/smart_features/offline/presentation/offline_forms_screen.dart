import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/contracts/smart_providers.dart';
import '../models/offline_record.dart';

/// Offline-first mobile forms for Beneficiary Registration, Needs Registration,
/// and Service Requests.
///
/// Every submission is persisted durably in SQLite first with a unique
/// idempotency key so data is never lost when connectivity drops.
class OfflineFormsScreen extends ConsumerStatefulWidget {
  const OfflineFormsScreen({super.key, this.onOpenSyncQueue});

  final VoidCallback? onOpenSyncQueue;

  @override
  ConsumerState<OfflineFormsScreen> createState() => _OfflineFormsScreenState();
}

class _OfflineFormsScreenState extends ConsumerState<OfflineFormsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  // Beneficiary form controllers
  final _beneficiaryFormKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _familySizeController = TextEditingController(text: '4');
  final _shelterCodeController = TextEditingController();
  final _nationalIdLast4Controller = TextEditingController();
  final _phoneController = TextEditingController();
  final _notesController = TextEditingController();

  // Need form controllers
  final _needFormKey = GlobalKey<FormState>();
  final _needBeneficiaryRefController = TextEditingController();
  final _needDescriptionController = TextEditingController();
  final _needQuantityController = TextEditingController(text: '1');
  final _needShelterController = TextEditingController();
  String _needCategory = 'food';
  String _needUrgency = 'high';

  // Service request controllers
  final _serviceFormKey = GlobalKey<FormState>();
  final _serviceBeneficiaryRefController = TextEditingController();
  final _serviceDetailsController = TextEditingController();
  final _serviceLocationController = TextEditingController();
  String _serviceType = 'medical_referral';

  bool _isSaving = false;
  List<OfflineRecord> _recentRecords = const <OfflineRecord>[];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadRecentRecords();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _fullNameController.dispose();
    _familySizeController.dispose();
    _shelterCodeController.dispose();
    _nationalIdLast4Controller.dispose();
    _phoneController.dispose();
    _notesController.dispose();
    _needBeneficiaryRefController.dispose();
    _needDescriptionController.dispose();
    _needQuantityController.dispose();
    _needShelterController.dispose();
    _serviceBeneficiaryRefController.dispose();
    _serviceDetailsController.dispose();
    _serviceLocationController.dispose();
    super.dispose();
  }

  Future<void> _loadRecentRecords() async {
    final store = ref.read(offlineStoreProvider);
    final records = await store.getOfflineRecords();
    if (!mounted) return;
    setState(() {
      _recentRecords = records.take(6).toList(growable: false);
    });
  }

  Future<void> _saveBeneficiary() async {
    if (!(_beneficiaryFormKey.currentState?.validate() ?? false)) return;
    await _runSave(() async {
      final store = ref.read(offlineStoreProvider);
      await store.saveOfflineBeneficiary(
        OfflineBeneficiaryInput(
          fullName: _fullNameController.text,
          familySize: int.tryParse(_familySizeController.text.trim()) ?? 1,
          shelterCode: _shelterCodeController.text,
          nationalIdLast4: _nationalIdLast4Controller.text,
          phoneNumber: _phoneController.text,
          vulnerabilityNotes: _notesController.text,
        ),
      );
      _fullNameController.clear();
      _shelterCodeController.clear();
      _nationalIdLast4Controller.clear();
      _phoneController.clear();
      _notesController.clear();
    }, successMessage: 'Beneficiary saved locally and queued for sync.');
  }

  Future<void> _saveNeed() async {
    if (!(_needFormKey.currentState?.validate() ?? false)) return;
    await _runSave(() async {
      final store = ref.read(offlineStoreProvider);
      await store.saveOfflineNeed(
        OfflineNeedInput(
          beneficiaryReference: _needBeneficiaryRefController.text,
          category: _needCategory,
          description: _needDescriptionController.text,
          quantity: int.tryParse(_needQuantityController.text.trim()) ?? 1,
          urgency: _needUrgency,
          shelterCode: _needShelterController.text,
        ),
      );
      _needBeneficiaryRefController.clear();
      _needDescriptionController.clear();
      _needShelterController.clear();
    }, successMessage: 'Need saved locally and queued for sync.');
  }

  Future<void> _saveServiceRequest() async {
    if (!(_serviceFormKey.currentState?.validate() ?? false)) return;
    await _runSave(() async {
      final store = ref.read(offlineStoreProvider);
      await store.saveOfflineServiceRequest(
        OfflineServiceRequestInput(
          beneficiaryReference: _serviceBeneficiaryRefController.text,
          serviceType: _serviceType,
          details: _serviceDetailsController.text,
          preferredLocationCode: _serviceLocationController.text,
        ),
      );
      _serviceBeneficiaryRefController.clear();
      _serviceDetailsController.clear();
      _serviceLocationController.clear();
    }, successMessage: 'Service request saved locally and queued for sync.');
  }

  Future<void> _runSave(
    Future<void> Function() action, {
    required String successMessage,
  }) async {
    setState(() => _isSaving = true);
    try {
      await action();
      final engine = ref.read(offlineSyncEngineProvider);
      await engine.getDashboardState();
      await _loadRecentRecords();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(successMessage)),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save locally: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Offline Field Forms'),
        actions: [
          if (widget.onOpenSyncQueue != null)
            TextButton.icon(
              onPressed: widget.onOpenSyncQueue,
              icon: const Icon(Icons.sync),
              label: const Text('Sync Queue'),
            ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.family_restroom), text: 'Beneficiary'),
            Tab(icon: Icon(Icons.inventory_2_outlined), text: 'Needs'),
            Tab(icon: Icon(Icons.medical_services_outlined), text: 'Service'),
          ],
        ),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.45),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Icon(
                  Icons.offline_pin_outlined,
                  size: 18,
                  color: theme.colorScheme.onSecondaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'All entries save to encrypted-ready local SQLite with idempotency keys before syncing.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildBeneficiaryTab(),
                _buildNeedTab(),
                _buildServiceRequestTab(),
              ],
            ),
          ),
          if (_recentRecords.isNotEmpty) _buildRecentRecordsFooter(theme),
        ],
      ),
    );
  }

  Widget _buildBeneficiaryTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _beneficiaryFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('offline_beneficiary_name'),
              controller: _fullNameController,
              decoration: const InputDecoration(
                labelText: 'Head of Household Full Name *',
                border: OutlineInputBorder(),
              ),
              validator: (value) =>
                  (value == null || value.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: const Key('offline_beneficiary_family_size'),
                    controller: _familySizeController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Family Size *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      final parsed = int.tryParse(value?.trim() ?? '');
                      if (parsed == null || parsed <= 0) {
                        return 'Enter >= 1';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    key: const Key('offline_beneficiary_shelter_code'),
                    controller: _shelterCodeController,
                    decoration: const InputDecoration(
                      labelText: 'Shelter Code *',
                      hintText: 'SH-GAZA-04',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) =>
                        (value == null || value.trim().isEmpty)
                            ? 'Required'
                            : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _nationalIdLast4Controller,
                    maxLength: 4,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'ID Last 4 Digits',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Contact Phone',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notesController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Vulnerability / Household Notes',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('save_offline_beneficiary_button'),
              onPressed: _isSaving ? null : _saveBeneficiary,
              icon: const Icon(Icons.save_alt),
              label: const Text('Save Beneficiary Offline'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNeedTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _needFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('offline_need_beneficiary_ref'),
              controller: _needBeneficiaryRefController,
              decoration: const InputDecoration(
                labelText: 'Beneficiary Reference / Local ID *',
                border: OutlineInputBorder(),
              ),
              validator: (value) =>
                  (value == null || value.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _needCategory,
                    decoration: const InputDecoration(
                      labelText: 'Need Category',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'food', child: Text('Food')),
                      DropdownMenuItem(value: 'water', child: Text('Water')),
                      DropdownMenuItem(
                        value: 'medical',
                        child: Text('Medical'),
                      ),
                      DropdownMenuItem(
                        value: 'shelter',
                        child: Text('Shelter'),
                      ),
                      DropdownMenuItem(
                        value: 'hygiene',
                        child: Text('Hygiene'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _needCategory = value);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _needUrgency,
                    decoration: const InputDecoration(
                      labelText: 'Urgency',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'low', child: Text('Low')),
                      DropdownMenuItem(value: 'medium', child: Text('Medium')),
                      DropdownMenuItem(value: 'high', child: Text('High')),
                      DropdownMenuItem(
                        value: 'critical',
                        child: Text('Critical'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _needUrgency = value);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _needQuantityController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Quantity *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      final parsed = int.tryParse(value?.trim() ?? '');
                      if (parsed == null || parsed <= 0) return 'Enter >= 1';
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _needShelterController,
                    decoration: const InputDecoration(
                      labelText: 'Shelter Code',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('offline_need_description'),
              controller: _needDescriptionController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Need Details *',
                border: OutlineInputBorder(),
              ),
              validator: (value) =>
                  (value == null || value.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('save_offline_need_button'),
              onPressed: _isSaving ? null : _saveNeed,
              icon: const Icon(Icons.save_alt),
              label: const Text('Register Need Offline'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildServiceRequestTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _serviceFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('offline_service_beneficiary_ref'),
              controller: _serviceBeneficiaryRefController,
              decoration: const InputDecoration(
                labelText: 'Beneficiary Reference *',
                border: OutlineInputBorder(),
              ),
              validator: (value) =>
                  (value == null || value.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _serviceType,
              decoration: const InputDecoration(
                labelText: 'Service Type',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'medical_referral',
                  child: Text('Medical Referral'),
                ),
                DropdownMenuItem(
                  value: 'cash_assistance',
                  child: Text('Cash Assistance Inquiry'),
                ),
                DropdownMenuItem(
                  value: 'protection_support',
                  child: Text('Protection Support'),
                ),
                DropdownMenuItem(
                  value: 'shelter_maintenance',
                  child: Text('Shelter Maintenance'),
                ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _serviceType = value);
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('offline_service_location'),
              controller: _serviceLocationController,
              decoration: const InputDecoration(
                labelText: 'Preferred Operational Service Point Code *',
                hintText: 'SP-NORTH-02',
                border: OutlineInputBorder(),
              ),
              validator: (value) =>
                  (value == null || value.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('offline_service_details'),
              controller: _serviceDetailsController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Request Details *',
                border: OutlineInputBorder(),
              ),
              validator: (value) =>
                  (value == null || value.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('save_offline_service_button'),
              onPressed: _isSaving ? null : _saveServiceRequest,
              icon: const Icon(Icons.save_alt),
              label: const Text('Queue Service Request Offline'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentRecordsFooter(ThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Recent Local Records (${_recentRecords.length})',
            style: theme.textTheme.labelLarge,
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _recentRecords.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final record = _recentRecords[index];
                return Chip(
                  avatar: Icon(_iconForStatus(record.syncStatus), size: 16),
                  label: Text(
                    '${record.recordType.wireValue} • ${record.syncStatus.wireValue}',
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  IconData _iconForStatus(LocalSyncStatus status) {
    return switch (status) {
      LocalSyncStatus.synced => Icons.cloud_done,
      LocalSyncStatus.pending || LocalSyncStatus.syncing => Icons.schedule,
      LocalSyncStatus.failed => Icons.error_outline,
      LocalSyncStatus.conflict => Icons.warning_amber_rounded,
      LocalSyncStatus.duplicateFlagged => Icons.content_copy,
    };
  }
}
