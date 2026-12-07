import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/indoor_locator.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../../services/indoor_positioning_service.dart';
import '../common/widgets.dart';

class StudentCheckInScreen extends StatefulWidget {
  const StudentCheckInScreen({super.key, required this.course});

  final Course course;

  @override
  State<StudentCheckInScreen> createState() => _StudentCheckInScreenState();
}

class _StudentCheckInScreenState extends State<StudentCheckInScreen> {
  OpenSession? _open;
  HardwareCapabilities? _capabilities;
  IndoorEvaluationResult? _evaluation;
  PresentResult? _result;
  bool _loading = true;
  bool _detecting = false;
  String? _error;
  Timer? _windowMonitorTimer;
  IndoorPositioningService? _positioning;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _positioning = context.read<AppState>().indoorPositioning;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final app = context.read<AppState>();
      final open = await app.repository.openSession(widget.course.id);
      final caps = await app.indoorPositioning.getCapabilities();
      if (!mounted) return;
      setState(() {
        _open = open;
        _capabilities = caps;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _detectAndSubmit() async {
    final open = _open;
    if (open == null || _detecting) return;
    final app = context.read<AppState>();

    if (!app.canCheckIn) {
      await app.ensureDeviceBinding();
      if (!mounted || !app.canCheckIn) return;
    }

    final currentCaps = await app.indoorPositioning.getCapabilities();
    if (!mounted) return;
    setState(() => _capabilities = currentCaps);
    if (currentCaps.locationSupported && !currentCaps.locationPermissionGranted) {
      await app.refreshCapabilitiesSilently();
      return;
    }

    setState(() {
      _detecting = true;
      _error = null;
      _result = null;
      _evaluation = null;
    });

    try {
      final baseProbe = await app.indoorPositioning.captureProbe();
      final bleHit = await app.indoorPositioning.scanTeacherBeacon(
        open.session.bleBeaconId,
      );
      final probe = IndoorProbePayload(
        capturedAt: baseProbe.capturedAt,
        latitude: baseProbe.latitude ?? (app.isDemo ? open.session.anchorLat : null),
        longitude: baseProbe.longitude ?? (app.isDemo ? open.session.anchorLon : null),
        gpsAccuracyM: baseProbe.gpsAccuracyM ?? (app.isDemo ? 10.0 : null),
        isMockLocation: baseProbe.isMockLocation,
        pressureHpa: baseProbe.pressureHpa,
        connectedBssid: baseProbe.connectedBssid,
        connectedSsid: baseProbe.connectedSsid,
        connectedRssi: baseProbe.connectedRssi,
        wifiSamples: baseProbe.wifiSamples,
        bleRssi: (bleHit?['ble_rssi'] as num?)?.toInt(),
        bleBeaconId: bleHit?['ble_beacon_id']?.toString() ??
            open.session.bleBeaconId,
        limitationNote: baseProbe.limitationNote,
      );
      final room = open.room;
      Building? building;
      List<Room> siblingRooms = const [];
      List<RoomAccessPoint> floorAps = const [];
      final fingerprintsByRoom = <String, List<RoomWifiFingerprint>>{};

      if (room != null && !open.session.isZoneSession) {
        final bldgs = await app.repository.buildings();
        building = bldgs.cast<Building?>().firstWhere(
          (b) => b?.id == room.buildingId,
          orElse: () => null,
        );
        siblingRooms = await app.repository.rooms(
          buildingId: room.buildingId,
          floorId: room.floorId,
        );
        floorAps = await app.repository.roomAccessPoints(room.floorId);
        for (final sibling in siblingRooms) {
          fingerprintsByRoom[sibling.id] = await app.repository.roomFingerprints(
            sibling.id,
          );
        }
      }

      final evaluation = (open.session.isZoneSession || room == null)
          ? IndoorEvaluationResult(
              presenceState: DevicePresenceState.uncertain,
              positioningMethod: 'zone_fusion',
              confidenceScore: 0.0,
              explanation:
                  'Raw GPS, Wi-Fi, and BLE signals sent to server for teacher-zone verification.',
              signalSummary: {
                if (probe.bleRssi != null) 'ble_rssi': probe.bleRssi,
                if (probe.limitationNote.isNotEmpty)
                  'limitation_note': probe.limitationNote,
              },
            )
          : IndoorLocator.evaluate(
              targetRoom: room,
              building: building,
              siblingRoomsOnFloor: siblingRooms,
              floorAccessPoints: floorAps,
              floorFingerprintsByRoom: fingerprintsByRoom,
              probe: probe,
              config: app.indoorConfig,
            );

      final submitResult = await app.submitRoomCheckIn(
        session: open.session,
        targetRoom: room,
        probe: probe,
        evaluation: evaluation,
      );

      if (!mounted) return;
      setState(() {
        _evaluation = evaluation;
        _result = submitResult;
        _detecting = false;
      });
      if (submitResult.presenceState != DevicePresenceState.detected &&
          (open.session.endsAt == null ||
              DateTime.now().isBefore(open.session.endsAt!))) {
        _ensureWindowMonitor();
      } else {
        _windowMonitorTimer?.cancel();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _detecting = false;
      });
    }
  }

  void _ensureWindowMonitor() {
    _windowMonitorTimer?.cancel();
    _windowMonitorTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) {
        final open = _open;
        final app = context.read<AppState>();
        if (!mounted ||
            open == null ||
            !app.hasLocationConsent ||
            app.isLocationPermissionRevoked ||
            _detecting ||
            _result?.presenceState == DevicePresenceState.detected) {
          _windowMonitorTimer?.cancel();
          return;
        }
        if (open.session.endsAt != null &&
            DateTime.now().isAfter(open.session.endsAt!)) {
          _windowMonitorTimer?.cancel();
          return;
        }
        _detectAndSubmit();
      },
    );
  }

  @override
  void dispose() {
    _windowMonitorTimer?.cancel();
    _positioning?.stopDetection();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final language = app.language;
    final session = _open?.session;
    final room = _open?.room;
    final isDetectingLive = _detecting || app.indoorPositioning.isDetecting;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.course.code),
        actions: const [AppMenu()],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          if (isDetectingLive) ...[
            InfoBanner(
              message: L10n.t('detecting_location', language),
              icon: Icons.radar_rounded,
              color: AppColors.primary,
            ),
            const SizedBox(height: 12),
          ],
          SectionCard(
            title: widget.course.title,
            subtitle: room != null
                ? '${room.buildingName} · ${room.floorName} · Room ${room.code}'
                : '${widget.course.schedule} · Room ${widget.course.room}',
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : _open == null
                ? const EmptyState(
                    icon: Icons.event_busy_outlined,
                    message: 'No active attendance session for this course.',
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.meeting_room_outlined,
                            color: AppColors.present,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Live since ${Fmt.time(session!.startsAt)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          StatusPill(
                            status: AttendanceStatus.present,
                            label: L10n.t('active_session', language),
                          ),
                        ],
                      ),
                      if (room != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Room dimensions: ${room.widthM}m × ${room.lengthM}m × ${room.heightM}m · Mode: ${room.positioningMode}',
                          style: context.textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
          ),
          if (_capabilities != null &&
              _capabilities!.limitationReason.isNotEmpty) ...[
            const SizedBox(height: 12),
            InfoBanner(
              message: 'Hardware note: ${_capabilities!.limitationReason}',
              icon: Icons.perm_device_information_rounded,
              color: AppColors.unknown,
            ),
          ],
          const SizedBox(height: 14),
          if (_error != null) ...[
            InfoBanner(
              message: _error!,
              icon: Icons.error_outline_rounded,
              color: AppColors.absent,
            ),
            const SizedBox(height: 14),
          ],
          if (_result != null) ...[
            _ResultCard(result: _result!, evaluation: _evaluation),
            const SizedBox(height: 14),
          ],
          if (app.deviceBindingState == DeviceBindingState.pendingApproval) ...[
            InfoBanner(
              message: L10n.t('device_pending_banner', language),
              icon: Icons.phonelink_lock_rounded,
              color: context.tokens.unknown,
            ),
            const SizedBox(height: 12),
          ] else if (app.deviceBindingState == DeviceBindingState.failed) ...[
            InfoBanner(
              message: L10n.t('device_binding_failed', language),
              icon: Icons.phonelink_erase_rounded,
              color: context.tokens.absent,
              action: TextButton(
                onPressed: () => app.ensureDeviceBinding(),
                child: Text(L10n.t('retry', language)),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (app.isLocationPermissionRevoked ||
              (_capabilities != null &&
                  _capabilities!.locationSupported &&
                  !_capabilities!.locationPermissionGranted)) ...[
            InfoBanner(
              message: L10n.t('location_permission_off', language),
              icon: Icons.location_off_rounded,
              color: context.tokens.absent,
              action: TextButton(
                onPressed: () => app.indoorPositioning.openAppPermissionSettings(),
                child: Text(L10n.t('open_settings', language)),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_open != null) ...[
            const SizedBox(height: 8),
            Center(
              child: GestureDetector(
                onTap: (isDetectingLive ||
                        !app.canCheckIn ||
                        app.isLocationPermissionRevoked ||
                        (_capabilities != null &&
                            _capabilities!.locationSupported &&
                            !_capabilities!.locationPermissionGranted))
                    ? null
                    : _detectAndSubmit,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 280),
                  width: isDetectingLive ? 196 : 176,
                  height: isDetectingLive ? 196 : 176,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: _result?.presenceState == DevicePresenceState.detected
                          ? [AppColors.present, AppColors.primary]
                          : context.tokens.heroGradient,
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: context.tokens.cardShadow,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (isDetectingLive)
                        const SizedBox(
                          width: 40,
                          height: 40,
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            color: Colors.white,
                          ),
                        )
                      else
                        Icon(
                          _result?.presenceState == DevicePresenceState.detected
                              ? Icons.verified_rounded
                              : Icons.touch_app_rounded,
                          size: 46,
                          color: Colors.white,
                        ),
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Text(
                          isDetectingLive
                              ? L10n.t('loading', language)
                              : L10n.t('give_attendance', language),
                          textAlign: TextAlign.center,
                          style: context.textTheme.titleMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              isDetectingLive
                  ? L10n.t('detecting_location', language)
                  : (_result != null
                        ? _result!.message
                        : 'Tap Give Attendance to verify your presence inside the teacher zone.'),
              textAlign: TextAlign.center,
              style: context.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 16),
          const InfoBanner(
            message:
                'Attendance is finalized by your teacher after reviewing verified room presence. '
                'Location is checked only when you start detection.',
            icon: Icons.privacy_tip_outlined,
          ),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result, this.evaluation});

  final PresentResult result;
  final IndoorEvaluationResult? evaluation;

  @override
  Widget build(BuildContext context) {
    final color = result.queued
        ? AppColors.accent
        : result.presenceState == DevicePresenceState.detected
        ? AppColors.present
        : result.presenceState == DevicePresenceState.uncertain
        ? AppColors.unknown
        : AppColors.absent;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PresencePill(state: result.presenceState),
              const SizedBox(width: 8),
              Text(
                '${result.positioningMethod} · ${(result.confidenceScore * 100).round()}%',
                style: context.textTheme.bodySmall,
              ),
              const Spacer(),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Done'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            result.message,
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
          if (evaluation != null && evaluation!.explanation.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              evaluation!.explanation,
              style: context.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}
