import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/contracts/smart_providers.dart';
import '../models/operational_location.dart';

/// Interactive operational map displaying authorized shelters, service points,
/// humanitarian organizations, and service availability.
///
/// Includes an offline-friendly list mode so field staff with degraded tile
/// connectivity can still browse operational coordinates and service status.
class OperationalMapScreen extends ConsumerStatefulWidget {
  const OperationalMapScreen({
    super.key,
    this.enableNetworkTiles = true,
  });

  /// Can be disabled in tests or strict offline environments to avoid network tile requests.
  final bool enableNetworkTiles;

  @override
  ConsumerState<OperationalMapScreen> createState() =>
      _OperationalMapScreenState();
}

class _OperationalMapScreenState extends ConsumerState<OperationalMapScreen> {
  static const LatLng _defaultCenter = LatLng(31.5017, 34.4668);

  List<OperationalLocation> _locations = const <OperationalLocation>[];
  OperationalLocationType? _selectedType;
  bool _onlyOpenServices = false;
  bool _showListView = false;
  bool _loading = true;
  String? _error;
  OperationalLocation? _selectedLocation;

  @override
  void initState() {
    super.initState();
    _loadLocations();
  }

  Future<void> _loadLocations() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(operationalMapRepositoryProvider);
      final items = await repo.fetchAuthorizedLocations();
      if (!mounted) return;
      setState(() {
        _locations = items;
        _selectedLocation = items.isNotEmpty ? items.first : null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load operational locations: $error';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = _locations.where((loc) {
      if (_selectedType != null && loc.type != _selectedType) return false;
      if (_onlyOpenServices &&
          loc.availability != ServiceAvailabilityStatus.open) {
        return false;
      }
      return true;
    }).toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Operational Service Map'),
        actions: [
          IconButton(
            key: const Key('map_toggle_view_button'),
            tooltip: _showListView ? 'Switch to Map' : 'Switch to List',
            onPressed: () => setState(() => _showListView = !_showListView),
            icon: Icon(_showListView ? Icons.map_outlined : Icons.list_alt),
          ),
          IconButton(
            onPressed: _loadLocations,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(
              'Showing authorized public shelters, service points, and humanitarian offices only. Private addresses are excluded.',
              style: theme.textTheme.bodySmall,
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('All'),
                  selected: _selectedType == null,
                  onSelected: (_) => setState(() => _selectedType = null),
                ),
                const SizedBox(width: 6),
                for (final type in OperationalLocationType.values) ...[
                  FilterChip(
                    label: Text(type.displayLabel),
                    selected: _selectedType == type,
                    onSelected: (_) => setState(() => _selectedType = type),
                  ),
                  const SizedBox(width: 6),
                ],
                FilterChip(
                  label: const Text('Open Now'),
                  selected: _onlyOpenServices,
                  onSelected: (v) => setState(() => _onlyOpenServices = v),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(child: Text(_error!))
                : filtered.isEmpty
                ? const Center(
                    child: Text('No authorized operational locations match filters.'),
                  )
                : _showListView
                ? _buildLocationList(filtered)
                : _buildMapView(filtered),
          ),
          if (!_showListView && _selectedLocation != null)
            _buildSelectedDetailBar(theme, _selectedLocation!),
        ],
      ),
    );
  }

  Widget _buildMapView(List<OperationalLocation> locations) {
    final center = locations.isNotEmpty
        ? locations.first.coordinates
        : _defaultCenter;

    return FlutterMap(
      options: MapOptions(
        initialCenter: center,
        initialZoom: 12.5,
      ),
      children: [
        if (widget.enableNetworkTiles)
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.accessbridge.mobile',
          ),
        MarkerLayer(
          markers: locations
              .map(
                (loc) => Marker(
                  point: loc.coordinates,
                  width: 44,
                  height: 44,
                  child: GestureDetector(
                    key: Key('map_marker_${loc.id}'),
                    onTap: () => setState(() => _selectedLocation = loc),
                    child: Tooltip(
                      message: '${loc.name} (${loc.availability.displayLabel})',
                      child: CircleAvatar(
                        backgroundColor: _colorForAvailability(
                          loc.availability,
                        ),
                        child: Icon(
                          _iconForType(loc.type),
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
              )
              .toList(growable: false),
        ),
      ],
    );
  }

  Widget _buildLocationList(List<OperationalLocation> locations) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: locations.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final loc = locations[index];
        return Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: _colorForAvailability(loc.availability),
              child: Icon(_iconForType(loc.type), color: Colors.white),
            ),
            title: Text(loc.name),
            subtitle: Text(
              '${loc.type.displayLabel} • ${loc.availability.displayLabel}'
              '${loc.servicesOffered.isNotEmpty ? "\nServices: ${loc.servicesOffered.join(', ')}" : ""}',
            ),
            isThreeLine: loc.servicesOffered.isNotEmpty,
            onTap: () => setState(() {
              _selectedLocation = loc;
              _showListView = false;
            }),
          ),
        );
      },
    );
  }

  Widget _buildSelectedDetailBar(
    ThemeData theme,
    OperationalLocation location,
  ) {
    return Container(
      key: const Key('map_selected_detail_bar'),
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(_iconForType(location.type), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  location.name,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              Chip(
                label: Text(location.availability.displayLabel),
                side: BorderSide(
                  color: _colorForAvailability(location.availability),
                ),
              ),
            ],
          ),
          if (location.organizationName != null)
            Text(
              'Operated by: ${location.organizationName}',
              style: theme.textTheme.bodySmall,
            ),
          if (location.servicesOffered.isNotEmpty)
            Text(
              'Services: ${location.servicesOffered.join(', ')}',
              style: theme.textTheme.bodySmall,
            ),
          if (location.operatingHours != null)
            Text(
              'Hours: ${location.operatingHours}',
              style: theme.textTheme.bodySmall,
            ),
        ],
      ),
    );
  }

  IconData _iconForType(OperationalLocationType type) {
    return switch (type) {
      OperationalLocationType.shelter => Icons.night_shelter_outlined,
      OperationalLocationType.servicePoint => Icons.local_hospital_outlined,
      OperationalLocationType.humanitarianOrganization => Icons.business_outlined,
    };
  }

  Color _colorForAvailability(ServiceAvailabilityStatus status) {
    return switch (status) {
      ServiceAvailabilityStatus.open => const Color(0xFF0E7C66),
      ServiceAvailabilityStatus.limited => Colors.orange.shade700,
      ServiceAvailabilityStatus.full => Colors.deepOrange,
      ServiceAvailabilityStatus.temporarilyClosed => Colors.blueGrey,
    };
  }
}
