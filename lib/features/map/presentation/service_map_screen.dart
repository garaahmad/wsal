import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../shared/models/feature_models.dart';
import '../../../shared/widgets/demo_mode_banner.dart';
import '../../../shared/widgets/state_views.dart';
import '../../shared/feature_providers.dart';
import '../../shared/localization/feature_strings.dart';

/// Feature 13: Privacy-Safe Service Map
///
/// - Displays ONLY shelters and authorized service facilities via OpenStreetMap (`flutter_map`).
/// - Filters by service category and shows accessible location details.
/// - NEVER collects, renders, or exposes precise beneficiary locations.
class ServiceMapScreen extends ConsumerStatefulWidget {
  const ServiceMapScreen({super.key, this.enableTileLayer = true});

  /// Can disable network tile fetching during deterministic widget tests.
  final bool enableTileLayer;

  @override
  ConsumerState<ServiceMapScreen> createState() => _ServiceMapScreenState();
}

class _ServiceMapScreenState extends ConsumerState<ServiceMapScreen> {
  MapLocationType? _selectedCategory;
  bool _listMode = false;

  Color _colorForType(MapLocationType type) {
    return switch (type) {
      MapLocationType.shelter => const Color(0xFF0D6E6E),
      MapLocationType.healthcare => const Color(0xFFC62828),
      MapLocationType.education => const Color(0xFF1565C0),
      MapLocationType.legal => const Color(0xFF6A1B9A),
      MapLocationType.psychological => const Color(0xFF2E7D32),
      MapLocationType.accessibility => const Color(0xFFD97706),
      MapLocationType.humanitarian => const Color(0xFF00838F),
    };
  }

  IconData _iconForType(MapLocationType type) {
    return switch (type) {
      MapLocationType.shelter => Icons.home_work_rounded,
      MapLocationType.healthcare => Icons.local_hospital_rounded,
      MapLocationType.education => Icons.school_rounded,
      MapLocationType.legal => Icons.balance_rounded,
      MapLocationType.psychological => Icons.psychology_alt_rounded,
      MapLocationType.accessibility => Icons.accessible_forward_rounded,
      MapLocationType.humanitarian => Icons.volunteer_activism_rounded,
    };
  }

  void _showLocationDetails(AuthorizedMapLocation loc) {
    final s = context.s;
    final theme = Theme.of(context);
    final color = _colorForType(loc.type);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: color.withValues(alpha: 0.15),
                  foregroundColor: color,
                  child: Icon(_iconForType(loc.type)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        loc.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        s.tr(loc.type.labelEn, loc.type.labelAr),
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.location_on_outlined),
              title: Text(loc.districtLabel),
              subtitle: Text(loc.operatingHours),
            ),
            if (loc.capacityNote != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.groups_outlined),
                title: Text(s.tr('Capacity', 'السعة الاستيعابية')),
                subtitle: Text(loc.capacityNote!),
              ),
            if (loc.accessibilityNote != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.accessible_forward_rounded),
                title: Text(s.tr('Accessibility', 'الإتاحة')),
                subtitle: Text(loc.accessibilityNote!),
              ),
            const SizedBox(height: 8),
            Text(
              s.tr('Available Services', 'الخدمات المتوفرة'),
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: loc.servicesOffered
                  .map((service) => Chip(label: Text(service)))
                  .toList(),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                if (loc.contactPhone != null) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final uri = Uri(scheme: 'tel', path: loc.contactPhone);
                        launchUrl(uri);
                      },
                      icon: const Icon(Icons.call_outlined, size: 18),
                      label: Text(s.tr('Call Desk', 'اتصال')),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      final uri = Uri.parse(
                        'https://www.openstreetmap.org/?mlat=${loc.latitude}&mlon=${loc.longitude}#map=16/${loc.latitude}/${loc.longitude}',
                      );
                      launchUrl(uri, mode: LaunchMode.externalApplication);
                    },
                    icon: const Icon(Icons.directions_outlined, size: 18),
                    label: Text(s.tr('Directions', 'الاتجاهات')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final locationsAsync = ref.watch(mapLocationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Shelters & Service Map', 'خريطة المراكز والخدمات')),
        actions: [
          IconButton(
            key: const Key('map_toggle_view_btn'),
            tooltip: _listMode
                ? s.tr('Map View', 'عرض الخريطة')
                : s.tr('List View', 'عرض القائمة'),
            onPressed: () => setState(() => _listMode = !_listMode),
            icon: Icon(
              _listMode ? Icons.map_outlined : Icons.format_list_bulleted_rounded,
            ),
          ),
        ],
      ),
      body: locationsAsync.when(
        loading: () => const LoadingStateView(),
        error: (err, _) => ErrorStateView(
          error: err,
          onRetry: () => ref.invalidate(mapLocationsProvider),
        ),
        data: (result) {
          // Enforce privacy invariant: ONLY authorized public facilities & shelters.
          final authorizedOnly = result.data
              .where((loc) => loc.isAuthorizedFacility)
              .toList(growable: false);
          final filtered = _selectedCategory == null
              ? authorizedOnly
              : authorizedOnly
                    .where((loc) => loc.type == _selectedCategory)
                    .toList(growable: false);

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Column(
                  children: [
                    DemoModeBanner(visible: result.isDemoFallback),
                    // Privacy guarantee bar
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer.withValues(
                          alpha: 0.45,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.shield_outlined,
                            size: 18,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              s.tr(
                                'Privacy Protected: Only shelters and authorized service facilities are shown. Beneficiary locations are never displayed.',
                                'الخصوصية محمية: تعرض الخريطة مراكز الإيواء والخدمات المعتمدة فقط، ولا تعرض مواقع المستفيدين أبداً.',
                              ),
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 42,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          ChoiceChip(
                            selected: _selectedCategory == null,
                            label: Text(s.all),
                            onSelected: (_) =>
                                setState(() => _selectedCategory = null),
                          ),
                          const SizedBox(width: 8),
                          ...MapLocationType.values.map(
                            (type) => Padding(
                              padding: const EdgeInsetsDirectional.only(end: 8),
                              child: ChoiceChip(
                                avatar: Icon(
                                  _iconForType(type),
                                  size: 16,
                                  color: _colorForType(type),
                                ),
                                selected: _selectedCategory == type,
                                label: Text(s.tr(type.labelEn, type.labelAr)),
                                onSelected: (_) =>
                                    setState(() => _selectedCategory = type),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _listMode
                    ? ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (ctx, i) {
                          final loc = filtered[i];
                          final color = _colorForType(loc.type);
                          return Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: color.withValues(alpha: 0.14),
                                foregroundColor: color,
                                child: Icon(_iconForType(loc.type)),
                              ),
                              title: Text(
                                loc.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                '${s.tr(loc.type.labelEn, loc.type.labelAr)} • ${loc.operatingHours}',
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () => _showLocationDetails(loc),
                            ),
                          );
                        },
                      )
                    : FlutterMap(
                        options: MapOptions(
                          initialCenter: filtered.isNotEmpty
                              ? LatLng(
                                  filtered.first.latitude,
                                  filtered.first.longitude,
                                )
                              : const LatLng(31.9038, 35.2034),
                          initialZoom: 13.5,
                        ),
                        children: [
                          if (widget.enableTileLayer)
                            TileLayer(
                              urlTemplate:
                                  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: 'org.accessbridge.wsal',
                            ),
                          MarkerLayer(
                            markers: filtered.map((loc) {
                              final color = _colorForType(loc.type);
                              return Marker(
                                point: LatLng(loc.latitude, loc.longitude),
                                width: 48,
                                height: 48,
                                child: Semantics(
                                  button: true,
                                  label: loc.name,
                                  child: GestureDetector(
                                    key: Key('map_marker_${loc.id}'),
                                    onTap: () => _showLocationDetails(loc),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: color,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 2.5,
                                        ),
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Colors.black26,
                                            blurRadius: 4,
                                          ),
                                        ],
                                      ),
                                      child: Icon(
                                        _iconForType(loc.type),
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
