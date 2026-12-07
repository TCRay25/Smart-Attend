import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

class PickedBuildingLocation {
  const PickedBuildingLocation({
    required this.latitude,
    required this.longitude,
    required this.geofenceRadiusM,
    this.address = '',
    this.placeId = '',
  });

  final double latitude;
  final double longitude;
  final double geofenceRadiusM;
  final String address;
  final String placeId;
}

class AdminMapPickerScreen extends StatefulWidget {
  const AdminMapPickerScreen({
    super.key,
    this.initialLatitude = 23.0183,
    this.initialLongitude = 89.8324,
    this.initialRadiusM = 120,
    this.initialAddress = '',
  });

  final double initialLatitude;
  final double initialLongitude;
  final double initialRadiusM;
  final String initialAddress;

  @override
  State<AdminMapPickerScreen> createState() => _AdminMapPickerScreenState();
}

class _AdminMapPickerScreenState extends State<AdminMapPickerScreen> {
  final _searchCtrl = TextEditingController();
  late final TextEditingController _latCtrl;
  late final TextEditingController _lonCtrl;
  late double _lat;
  late double _lon;
  late double _radiusM;
  String _address = '';
  String _placeId = '';
  bool _checkingKey = true;
  bool _mapsConfigured = false;
  bool _searching = false;
  List<PlaceSearchResult> _results = const [];
  String? _searchError;
  GoogleMapController? _mapController;

  @override
  void initState() {
    super.initState();
    _lat = widget.initialLatitude;
    _lon = widget.initialLongitude;
    _radiusM = widget.initialRadiusM;
    _address = widget.initialAddress;
    _latCtrl = TextEditingController(text: _lat.toStringAsFixed(6));
    _lonCtrl = TextEditingController(text: _lon.toStringAsFixed(6));
    _checkMapsKey();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _latCtrl.dispose();
    _lonCtrl.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _checkMapsKey() async {
    final configured = await context
        .read<AppState>()
        .indoorPositioning
        .isGoogleMapsConfigured();
    if (!mounted) return;
    setState(() {
      _mapsConfigured = configured;
      _checkingKey = false;
    });
  }

  void _setCoords(double lat, double lon, {String? address, String? placeId}) {
    setState(() {
      _lat = lat;
      _lon = lon;
      _latCtrl.text = lat.toStringAsFixed(6);
      _lonCtrl.text = lon.toStringAsFixed(6);
      if (address != null) _address = address;
      if (placeId != null) _placeId = placeId;
    });
    _mapController?.animateCamera(
      CameraUpdate.newLatLng(LatLng(lat, lon)),
    );
  }

  Future<void> _searchPlaces() async {
    final query = _searchCtrl.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _searching = true;
      _searchError = null;
      _results = const [];
    });
    try {
      final results = await context.read<AppState>().repository.searchPlaces(
        query,
      );
      if (!mounted) return;
      setState(() {
        _results = results;
        _searching = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _searchError = error.toString();
      });
    }
  }

  Future<void> _useDeviceGps() async {
    final pos = context.read<AppState>().indoorPositioning;
    await pos.requestPermissions();
    final probe = await pos.captureProbe();
    if (!mounted) return;
    if (probe.latitude != null && probe.longitude != null) {
      _setCoords(probe.latitude!, probe.longitude!);
      try {
        final addr = await context.read<AppState>().repository.reverseGeocode(
          probe.latitude!,
          probe.longitude!,
        );
        if (mounted && addr.isNotEmpty) {
          setState(() => _address = addr);
        }
      } catch (_) {}
    } else {
      await showError(
        context,
        'Could not obtain device coordinates (${probe.limitationNote}).',
      );
    }
  }

  void _confirm() {
    final parsedLat = double.tryParse(_latCtrl.text.trim());
    final parsedLon = double.tryParse(_lonCtrl.text.trim());
    if (parsedLat == null ||
        parsedLon == null ||
        parsedLat < -90 ||
        parsedLat > 90 ||
        parsedLon < -180 ||
        parsedLon > 180) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter valid latitude (-90..90) and longitude (-180..180).'),
        ),
      );
      return;
    }
    Navigator.pop(
      context,
      PickedBuildingLocation(
        latitude: parsedLat,
        longitude: parsedLon,
        geofenceRadiusM: _radiusM,
        address: _address,
        placeId: _placeId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Set Campus / Building Location'),
        actions: [
          TextButton.icon(
            onPressed: _confirm,
            icon: const Icon(Icons.check_rounded),
            label: const Text('Confirm'),
          ),
        ],
      ),
      body: _checkingKey
          ? const LoadingView()
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _searchCtrl,
                              textInputAction: TextInputAction.search,
                              onSubmitted: (_) => _searchPlaces(),
                              decoration: InputDecoration(
                                hintText: 'Search campus, building, or address',
                                prefixIcon: const Icon(Icons.search_rounded),
                                suffixIcon: _searching
                                    ? const Padding(
                                        padding: EdgeInsets.all(12),
                                        child: SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                      )
                                    : IconButton(
                                        icon: const Icon(Icons.arrow_forward_rounded),
                                        onPressed: _searchPlaces,
                                      ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: 'Use Device GPS',
                            onPressed: _useDeviceGps,
                            icon: const Icon(Icons.my_location_rounded),
                          ),
                        ],
                      ),
                      if (_searchError != null) ...[
                        const SizedBox(height: 8),
                        InfoBanner(
                          message: _searchError!,
                          icon: Icons.info_outline_rounded,
                          color: AppColors.unknown,
                        ),
                      ],
                      if (_results.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(top: 8),
                          constraints: const BoxConstraints(maxHeight: 170),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: _results.length,
                            separatorBuilder: (_, _) => const Divider(height: 1),
                            itemBuilder: (context, i) {
                              final r = _results[i];
                              return ListTile(
                                dense: true,
                                leading: const Icon(Icons.place_outlined),
                                title: Text(
                                  r.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  r.address,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onTap: () {
                                  _setCoords(
                                    r.latitude,
                                    r.longitude,
                                    address: r.address,
                                    placeId: r.placeId,
                                  );
                                  setState(() => _results = const []);
                                },
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: _mapsConfigured
                      ? Stack(
                          children: [
                            GoogleMap(
                              initialCameraPosition: CameraPosition(
                                target: LatLng(_lat, _lon),
                                zoom: 17.5,
                              ),
                              myLocationEnabled: true,
                              myLocationButtonEnabled: true,
                              onMapCreated: (ctrl) => _mapController = ctrl,
                              onTap: (pos) async {
                                _setCoords(pos.latitude, pos.longitude);
                                try {
                                  final addr = await context
                                      .read<AppState>()
                                      .repository
                                      .reverseGeocode(
                                        pos.latitude,
                                        pos.longitude,
                                      );
                                  if (mounted && addr.isNotEmpty) {
                                    setState(() => _address = addr);
                                  }
                                } catch (_) {}
                              },
                              markers: {
                                Marker(
                                  markerId: const MarkerId('building_pin'),
                                  position: LatLng(_lat, _lon),
                                  draggable: true,
                                  onDragEnd: (pos) async {
                                    _setCoords(pos.latitude, pos.longitude);
                                    try {
                                      final addr = await context
                                          .read<AppState>()
                                          .repository
                                          .reverseGeocode(
                                            pos.latitude,
                                            pos.longitude,
                                          );
                                      if (mounted && addr.isNotEmpty) {
                                        setState(() => _address = addr);
                                      }
                                    } catch (_) {}
                                  },
                                ),
                              },
                              circles: {
                                Circle(
                                  circleId: const CircleId('geofence'),
                                  center: LatLng(_lat, _lon),
                                  radius: _radiusM,
                                  fillColor: AppColors.primary.withValues(
                                    alpha: 0.14,
                                  ),
                                  strokeColor: AppColors.primary,
                                  strokeWidth: 2,
                                ),
                              },
                            ),
                          ],
                        )
                      : SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                          child: Column(
                            children: [
                              const InfoBanner(
                                message:
                                    'Google Maps API key is not configured for Android yet. '
                                    'No fake map is shown. Add MAPS_API_KEY in android/local.properties '
                                    'and enable Maps SDK for Android + Billing in Google Cloud Console '
                                    'to render the live interactive map. You can still set exact GPS coordinates below.',
                                icon: Icons.map_outlined,
                                color: AppColors.unknown,
                              ),
                              const SizedBox(height: 14),
                              SectionCard(
                                title: 'Exact Campus / Building Coordinates',
                                subtitle:
                                    'Used for coarse building perimeter validation only (rooms use the indoor floor plan).',
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: _latCtrl,
                                            keyboardType: TextInputType.number,
                                            decoration: const InputDecoration(
                                              labelText: 'Latitude',
                                            ),
                                            onChanged: (v) {
                                              final parsed = double.tryParse(v);
                                              if (parsed != null) {
                                                setState(() => _lat = parsed);
                                              }
                                            },
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: TextField(
                                            controller: _lonCtrl,
                                            keyboardType: TextInputType.number,
                                            decoration: const InputDecoration(
                                              labelText: 'Longitude',
                                            ),
                                            onChanged: (v) {
                                              final parsed = double.tryParse(v);
                                              if (parsed != null) {
                                                setState(() => _lon = parsed);
                                              }
                                            },
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: AppColors.border)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_address.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            _address,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      Row(
                        children: [
                          Text(
                            'Coords: ${_lat.toStringAsFixed(5)}, ${_lon.toStringAsFixed(5)}',
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            'Radius: ${_radiusM.round()}m',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: _radiusM.clamp(30, 300),
                        min: 30,
                        max: 300,
                        divisions: 27,
                        onChanged: (v) => setState(() => _radiusM = v),
                      ),
                      FilledButton.icon(
                        onPressed: _confirm,
                        icon: const Icon(Icons.check_circle_outline_rounded),
                        label: const Text('Save Selected Location'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
