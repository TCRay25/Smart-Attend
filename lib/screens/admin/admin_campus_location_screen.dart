import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';
import 'admin_map_picker_screen.dart';

class AdminCampusLocationScreen extends StatefulWidget {
  const AdminCampusLocationScreen({super.key});

  @override
  State<AdminCampusLocationScreen> createState() =>
      _AdminCampusLocationScreenState();
}

class _AdminCampusLocationScreenState extends State<AdminCampusLocationScreen> {
  List<Building> _buildings = [];
  Building? _selected;
  bool _loading = true;
  bool _saving = false;
  bool _mapsConfigured = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final app = context.read<AppState>();
      final results = await Future.wait([
        app.repository.buildings(),
        app.indoorPositioning.isGoogleMapsConfigured(),
      ]);
      final buildings = results[0] as List<Building>;
      final mapsConfigured = results[1] as bool;
      Building? selected = _selected;
      if (selected != null) {
        selected = buildings.cast<Building?>().firstWhere(
          (b) => b?.id == selected!.id,
          orElse: () => buildings.isNotEmpty ? buildings.first : null,
        );
      } else if (buildings.isNotEmpty) {
        selected = buildings.first;
      }
      if (!mounted) return;
      setState(() {
        _buildings = buildings;
        _selected = selected;
        _mapsConfigured = mapsConfigured;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _chooseLocation(Building building) async {
    final picked = await Navigator.of(context).push<PickedBuildingLocation>(
      MaterialPageRoute(
        builder: (_) => AdminMapPickerScreen(
          initialLatitude: building.latitude,
          initialLongitude: building.longitude,
          initialRadiusM: building.geofenceRadiusM,
          initialAddress: building.address,
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _saving = true);
    try {
      final saved = await context.read<AppState>().repository.saveBuilding(
        id: building.id,
        name: building.name,
        code: building.code,
        latitude: picked.latitude,
        longitude: picked.longitude,
        geofenceRadiusM: picked.geofenceRadiusM,
        address: picked.address,
        placeId: picked.placeId,
      );
      _selected = saved;
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved campus location for ${saved.code} · ${saved.name}.'),
        ),
      );
    } catch (e) {
      if (mounted) await showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addOrEditBuilding([Building? existing]) async {
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    var lat = existing?.latitude ?? 23.0183;
    var lon = existing?.longitude ?? 89.8324;
    var radius = existing?.geofenceRadiusM ?? 120.0;
    var address = existing?.address ?? '';
    var placeId = existing?.placeId ?? '';

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setInner) => AlertDialog(
          title: Text(existing == null ? 'Add Building' : 'Edit Building'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: codeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Building Code (e.g. AB1)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Building Name (e.g. Academic Building 1)',
                  ),
                ),
                const SizedBox(height: 12),
                InfoBanner(
                  message:
                      'Coordinates: ${lat.toStringAsFixed(6)}, ${lon.toStringAsFixed(6)}'
                      '${address.isEmpty ? '' : '\n$address'}',
                  icon: Icons.place_outlined,
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await Navigator.of(context)
                        .push<PickedBuildingLocation>(
                          MaterialPageRoute(
                            builder: (_) => AdminMapPickerScreen(
                              initialLatitude: lat,
                              initialLongitude: lon,
                              initialRadiusM: radius,
                              initialAddress: address,
                            ),
                          ),
                        );
                    if (picked != null) {
                      setInner(() {
                        lat = picked.latitude;
                        lon = picked.longitude;
                        radius = picked.geofenceRadiusM;
                        address = picked.address;
                        placeId = picked.placeId;
                      });
                    }
                  },
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Choose Location'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (codeCtrl.text.trim().isEmpty ||
                    nameCtrl.text.trim().isEmpty) {
                  return;
                }
                Navigator.pop(context, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      final saved = await context.read<AppState>().repository.saveBuilding(
        id: existing?.id,
        name: nameCtrl.text.trim(),
        code: codeCtrl.text.trim(),
        latitude: lat,
        longitude: lon,
        geofenceRadiusM: radius,
        address: address,
        placeId: placeId,
      );
      _selected = saved;
      await _load();
    } catch (e) {
      if (mounted) await showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Campus & Building Location'),
        actions: [
          IconButton(
            tooltip: 'Add Building',
            onPressed: _saving ? null : () => _addOrEditBuilding(),
            icon: const Icon(Icons.add_business_outlined),
          ),
        ],
      ),
      body: _loading
          ? const LoadingView()
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 32),
                children: [
                  if (_error != null) ...[
                    InfoBanner(
                      message: _error!,
                      icon: Icons.error_outline_rounded,
                      color: AppColors.absent,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (!_mapsConfigured) ...[
                    const InfoBanner(
                      message:
                          'Google Maps Android SDK key (MAPS_API_KEY) is not configured in android/local.properties. '
                          'Add MAPS_API_KEY=your_key in android/local.properties, enable Maps SDK for Android + Billing '
                          'in Google Cloud Console, and set GOOGLE_MAPS_SERVER_KEY in Supabase secrets for place search.',
                      icon: Icons.warning_amber_rounded,
                      color: AppColors.unknown,
                    ),
                    const SizedBox(height: 12),
                  ],
                  SectionCard(
                    title: 'Saved Campus Buildings',
                    subtitle:
                        'Select a building to view or update its Google Maps coordinates.',
                    trailing: TextButton.icon(
                      onPressed: _saving ? null : () => _addOrEditBuilding(),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('New'),
                    ),
                    child: _buildings.isEmpty
                        ? const EmptyState(
                            icon: Icons.apartment_rounded,
                            message:
                                'No buildings configured yet. Tap New to add one.',
                          )
                        : Column(
                            children: _buildings.map((b) {
                              final isSel = selected?.id == b.id;
                              return ListTile(
                                dense: true,
                                selected: isSel,
                                selectedTileColor: AppColors.primarySoft,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                leading: Icon(
                                  Icons.apartment_rounded,
                                  color: isSel
                                      ? AppColors.primary
                                      : AppColors.muted,
                                ),
                                title: Text(
                                  '${b.code} · ${b.name}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  b.address.isNotEmpty
                                      ? b.address
                                      : '${b.latitude.toStringAsFixed(5)}, ${b.longitude.toStringAsFixed(5)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                trailing: IconButton(
                                  tooltip: 'Edit Building Info',
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                  ),
                                  onPressed: () => _addOrEditBuilding(b),
                                ),
                                onTap: () => setState(() => _selected = b),
                              );
                            }).toList(),
                          ),
                  ),
                  if (selected != null) ...[
                    const SizedBox(height: 14),
                    SectionCard(
                      title: '${selected.code} · ${selected.name}',
                      subtitle: 'Saved Campus & Building Location',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _LocationRow(
                            icon: Icons.place_outlined,
                            label: 'Place / Address',
                            value: selected.address.isNotEmpty
                                ? selected.address
                                : 'No address saved yet',
                          ),
                          const SizedBox(height: 8),
                          _LocationRow(
                            icon: Icons.my_location_rounded,
                            label: 'Latitude / Longitude',
                            value:
                                '${selected.latitude.toStringAsFixed(6)}, ${selected.longitude.toStringAsFixed(6)}',
                          ),
                          const SizedBox(height: 8),
                          _LocationRow(
                            icon: Icons.radar_rounded,
                            label: 'Campus Perimeter Radius',
                            value: '${selected.geofenceRadiusM.round()} m',
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: _saving
                                      ? null
                                      : () => _chooseLocation(selected),
                                  icon: _saving
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(Icons.map_rounded),
                                  label: Text(
                                    selected.address.isNotEmpty
                                        ? 'Edit / Replace Location'
                                        : 'Choose Location',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _LocationRow extends StatelessWidget {
  const _LocationRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
