import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

class AdminIndoorConfigScreen extends StatefulWidget {
  const AdminIndoorConfigScreen({super.key});

  @override
  State<AdminIndoorConfigScreen> createState() =>
      _AdminIndoorConfigScreenState();
}

class _AdminIndoorConfigScreenState extends State<AdminIndoorConfigScreen> {
  static const _modes = <({String id, String label})>[
    (id: 'auto', label: 'Auto Fusion (Wi-Fi RTT + RSSI + Geofence)'),
    (id: 'wifi_rtt', label: 'Wi-Fi RTT (IEEE 802.11mc)'),
    (id: 'wifi_rssi_fingerprint', label: 'Wi-Fi BSSID / RSSI Fingerprint'),
    (id: 'geofence_barometer', label: 'GPS Perimeter + Barometer'),
  ];

  bool _loading = true;
  bool _saving = false;
  String? _error;

  late int _attendanceThreshold;
  late int _offlineGraceSeconds;
  late String _preferredMode;
  late double _minConfidenceScore;
  late int _rssiMatchToleranceDb;
  late bool _requireBuildingGeofence;
  late bool _allowUncertainForReview;
  late String _calculationRuleText;

  @override
  void initState() {
    super.initState();
    const defaults = IndoorLocationConfig();
    _attendanceThreshold = defaults.attendanceThreshold;
    _offlineGraceSeconds = defaults.offlineGraceSeconds;
    _preferredMode = defaults.preferredMode;
    _minConfidenceScore = defaults.minConfidenceScore;
    _rssiMatchToleranceDb = defaults.rssiMatchToleranceDb;
    _requireBuildingGeofence = defaults.requireBuildingGeofence;
    _allowUncertainForReview = defaults.allowUncertainForReview;
    _calculationRuleText = defaults.calculationRuleText;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final config = await context.read<AppState>().repository.indoorConfig();
      if (!mounted) return;
      setState(() {
        _attendanceThreshold = config.attendanceThreshold;
        _offlineGraceSeconds = config.offlineGraceSeconds;
        _preferredMode = _modes.any((m) => m.id == config.preferredMode)
            ? config.preferredMode
            : 'auto';
        _minConfidenceScore = config.minConfidenceScore.clamp(0.45, 0.95);
        _rssiMatchToleranceDb = config.rssiMatchToleranceDb.clamp(4, 24);
        _requireBuildingGeofence = config.requireBuildingGeofence;
        _allowUncertainForReview = config.allowUncertainForReview;
        _calculationRuleText = config.calculationRuleText;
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

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final app = context.read<AppState>();
      final updated = IndoorLocationConfig(
        attendanceThreshold: _attendanceThreshold,
        offlineGraceSeconds: _offlineGraceSeconds,
        preferredMode: _preferredMode,
        minConfidenceScore: _minConfidenceScore,
        rssiMatchToleranceDb: _rssiMatchToleranceDb,
        requireBuildingGeofence: _requireBuildingGeofence,
        allowUncertainForReview: _allowUncertainForReview,
      );
      await app.repository.updateIndoorConfig(updated);
      await app.refreshIndoorConfig();
      if (!mounted) return;
      setState(() {
        _calculationRuleText = updated.calculationRuleText;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Indoor & attendance rules saved.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<AppState>().language;

    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('indoor_config', lang)),
        actions: [
          IconButton(
            tooltip: L10n.t('retry', lang),
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? const LoadingView()
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_error != null) ...[
                  InfoBanner(
                    icon: Icons.error_outline_rounded,
                    color: AppColors.absent,
                    message: _error!,
                  ),
                  const SizedBox(height: 12),
                ],
                InfoBanner(
                  icon: Icons.calculate_outlined,
                  color: AppColors.primary,
                  message:
                      'Two-status attendance policy: Present and Absent only. $_calculationRuleText',
                ),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'Detection Pipeline',
                  subtitle:
                      'Configure indoor room positioning method and confidence thresholds.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: _preferredMode,
                        decoration: const InputDecoration(
                          labelText: 'Preferred Positioning Mode',
                          prefixIcon: Icon(Icons.wifi_tethering_rounded),
                        ),
                        items: _modes
                            .map(
                              (mode) => DropdownMenuItem(
                                value: mode.id,
                                child: Text(mode.label),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _preferredMode = value);
                          }
                        },
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Minimum Room Confidence',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '${(_minConfidenceScore * 100).round()}%',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: _minConfidenceScore,
                        min: 0.45,
                        max: 0.95,
                        divisions: 10,
                        label: '${(_minConfidenceScore * 100).round()}%',
                        onChanged: (value) =>
                            setState(() => _minConfidenceScore = value),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Wi-Fi RSSI Tolerance (dBm)',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '±$_rssiMatchToleranceDb dBm',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: _rssiMatchToleranceDb.toDouble(),
                        min: 4,
                        max: 24,
                        divisions: 10,
                        label: '±$_rssiMatchToleranceDb dBm',
                        onChanged: (value) => setState(
                          () => _rssiMatchToleranceDb = value.round(),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SectionCard(
                  title: 'Room Verification & Target Score',
                  subtitle:
                      'Control geofence enforcement, outside/unknown visibility, and threshold.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        value: _requireBuildingGeofence,
                        title: const Text(
                          'Require Campus / Building Geofence',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text(
                          'Devices outside the building perimeter stay in Outside / Unknown.',
                        ),
                        onChanged: (v) =>
                            setState(() => _requireBuildingGeofence = v),
                      ),
                      const Divider(height: 16),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        value: _allowUncertainForReview,
                        title: const Text(
                          'Show Outside / Unknown Signals to Teacher',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text(
                          'Displayed strictly in Outside / Unknown; never counted as inside.',
                        ),
                        onChanged: (v) =>
                            setState(() => _allowUncertainForReview = v),
                      ),
                      const Divider(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Minimum Attendance Score Target',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '$_attendanceThreshold%',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.present,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: _attendanceThreshold.toDouble(),
                        min: 50,
                        max: 95,
                        divisions: 9,
                        label: '$_attendanceThreshold%',
                        onChanged: (value) => setState(
                          () => _attendanceThreshold = value.round(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Offline Check-in Grace Window',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '$_offlineGraceSeconds s',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.unknown,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: _offlineGraceSeconds.toDouble(),
                        min: 60,
                        max: 900,
                        divisions: 14,
                        label: '$_offlineGraceSeconds s',
                        onChanged: (value) => setState(
                          () => _offlineGraceSeconds = value.round(),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_rounded),
                  label: Text(L10n.t('save', lang)),
                ),
              ],
            ),
    );
  }
}
