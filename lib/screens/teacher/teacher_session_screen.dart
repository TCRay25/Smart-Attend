import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/server_clock.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

class TeacherSessionScreen extends StatefulWidget {
  const TeacherSessionScreen({
    super.key,
    required this.course,
    this.initialSession,
    this.initialRoom,
  });

  final Course course;
  final ClassSession? initialSession;
  final Room? initialRoom;

  @override
  State<TeacherSessionScreen> createState() => _TeacherSessionScreenState();
}

class _TeacherSessionScreenState extends State<TeacherSessionScreen>
    with WidgetsBindingObserver {
  ClassSession? _session;
  Room? _selectedRoom;
  LiveRoster? _roster;
  int _rttApCount = 0;
  int _fingerprintCount = 0;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Timer? _pollTimer;
  Timer? _anchorRefreshTimer;
  Timer? _countdownTimer;
  Duration? _remaining;
  bool _endedNotified = false;
  int _windowMinutes = 50;
  DateTime? _customEndTime;
  ZoneSize _zoneSize = ZoneSize.medium;
  bool _bleActive = false;
  String? _captureProgress;
  DateTime? _lastAnchorAt;
  double? _anchorLat;
  double? _anchorLon;
  int _anchorWifiCount = 0;
  ZoneLayout? _zoneLayout;
  List<ZoneDevice> _zoneDevices = const [];
  dynamic _positioning;

  /// Student IDs currently confirmed Present when finalizing a live room session.
  final Set<String> _confirmedPresentIds = {};
  final Set<String> _touchedIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session = widget.initialSession;
    _selectedRoom = widget.initialRoom;
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialize());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _positioning = context.read<AppState>().indoorPositioning;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pollTimer?.cancel();
      _anchorRefreshTimer?.cancel();
      _countdownTimer?.cancel();
    } else if (state == AppLifecycleState.resumed) {
      _handleAppResumed();
    }
  }

  Future<void> _handleAppResumed() async {
    if (!mounted) return;
    final repo = context.read<AppState>().repository;
    await ServerClock.sync(repo.serverTime);
    if (_session != null) {
      await _loadRoster(silent: true);
      if (!mounted) return;
      if (_session?.isOpen == true) {
        _startCountdownTimer();
        _ensurePolling();
        if (_session!.isZoneSession) {
          _startAnchorRefreshTimer();
        }
      }
    } else if (_selectedRoom != null) {
      await _loadRoster(silent: true);
      if (mounted) _ensurePolling();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _anchorRefreshTimer?.cancel();
    _countdownTimer?.cancel();
    _positioning?.stopBleBeacon();
    _setWakelock(false);
    super.dispose();
  }

  Future<void> _setWakelock(bool enable) async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    try {
      if (enable) {
        await WakelockPlus.enable();
      } else {
        await WakelockPlus.disable();
      }
    } catch (_) {
      // Ignore on unsupported platforms.
    }
  }

  Future<void> _initialize() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = context.read<AppState>().repository;
      await ServerClock.sync(repo.serverTime);
      try {
        final layouts = await repo.zoneLayouts();
        if (layouts.isNotEmpty) {
          _zoneLayout = layouts.first;
          _zoneDevices = await repo.zoneDevices(layoutId: _zoneLayout!.id);
        }
      } catch (_) {}
      if (_session?.zoneSize != null) {
        _zoneSize = _session!.zoneSize!;
        _lastAnchorAt = _session!.anchorUpdatedAt;
        _anchorLat = _session!.anchorLat;
        _anchorLon = _session!.anchorLon;
      }
      if (_session != null) {
        await _loadRoster();
        if (_session!.isOpen) {
          _startCountdownTimer();
          _setWakelock(true);
          if (_session!.isZoneSession) {
            _startAnchorRefreshTimer();
          }
        }
      } else if (_selectedRoom != null) {
        await _loadRoster();
        try {
          final aps = await repo.roomAccessPoints(_selectedRoom!.floorId);
          final fps = await repo.roomFingerprints(_selectedRoom!.id);
          _rttApCount = aps.where((a) => a.supportsRtt).length;
          _fingerprintCount = fps.length;
        } catch (_) {}
      } else {
        setState(() => _loading = false);
      }
      _ensurePolling();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _startCountdownTimer() {
    _countdownTimer?.cancel();
    final session = _session;
    if (session == null || !session.isOpen || session.endsAt == null) {
      setState(() => _remaining = null);
      return;
    }
    void tick() {
      if (!mounted) return;
      final endsAt = _session?.endsAt;
      if (endsAt == null || _session?.isOpen != true) {
        _countdownTimer?.cancel();
        return;
      }
      final diff = endsAt.difference(ServerClock.now());
      if (diff <= Duration.zero) {
        _countdownTimer?.cancel();
        setState(() => _remaining = Duration.zero);
        if (!_endedNotified) {
          _endedNotified = true;
          _loadRoster();
        }
      } else {
        setState(() => _remaining = diff);
      }
    }

    tick();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  Future<void> _extendSession(int minutes) async {
    final session = _session;
    if (session == null || !session.isOpen || _busy) return;
    setState(() => _busy = true);
    try {
      final updated = await context.read<AppState>().repository.extendSession(
        sessionId: session.id,
        extraMinutes: minutes,
      );
      if (!mounted) return;
      setState(() {
        _session = updated;
        _endedNotified = false;
        _busy = false;
      });
      _startCountdownTimer();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${L10n.t('session_extended')} (+$minutes min)',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      await showError(context, e);
    }
  }

  String _formatCountdown(Duration d) {
    final totalSecs = d.inSeconds.clamp(0, 86400);
    final mins = (totalSecs ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSecs % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  void _startAnchorRefreshTimer() {
    _anchorRefreshTimer?.cancel();
    // Refresh teacher anchor every 2 minutes while session is open.
    _anchorRefreshTimer = Timer.periodic(
      const Duration(minutes: 2),
      (_) => _refreshAnchor(silent: true),
    );
  }

  Future<Map<String, dynamic>> _captureTeacherAnchor({
    bool showProgress = false,
  }) async {
    final app = context.read<AppState>();
    await app.indoorPositioning.requestPermissions();
    final raw = await app.indoorPositioning.captureZoneAnchor(
      onProgress: showProgress
          ? (msg) {
              if (mounted) setState(() => _captureProgress = msg);
            }
          : null,
    );
    return {
      'lat': raw['lat'] ?? 23.0225,
      'lon': raw['lon'] ?? 89.8266,
      'accuracy': raw['accuracy'] ?? 12.0,
      'latitude': raw['latitude'] ?? 23.0225,
      'longitude': raw['longitude'] ?? 89.8266,
      'gps_accuracy_m': raw['gps_accuracy_m'] ?? 12.0,
      'wifi': raw['wifi'] ?? const [],
      'wifi_samples': raw['wifi_samples'] ?? const [],
      'zone_radius_m': _zoneSize.defaultRadiusM,
      'demo_moving_dots': app.repository.isDemo,
    };
  }

  Future<void> _refreshAnchor({bool silent = false}) async {
    final session = _session;
    if (session == null || !session.isOpen) return;
    try {
      final anchor = await _captureTeacherAnchor();
      if (!mounted) return;
      final updatedAt = await context
          .read<AppState>()
          .repository
          .refreshSessionAnchor(sessionId: session.id, anchor: anchor);
      if (!mounted) return;
      setState(() {
        _lastAnchorAt = updatedAt;
        _anchorLat = (anchor['latitude'] as num?)?.toDouble();
        _anchorLon = (anchor['longitude'] as num?)?.toDouble();
        _anchorWifiCount = (anchor['wifi_samples'] as List? ?? const []).length;
      });
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${L10n.t('anchor_refreshed')} (${Fmt.time(updatedAt)})',
            ),
          ),
        );
      }
    } catch (_) {
      // Keep session running even if a periodic refresh fails.
    }
  }

  Future<void> _showDotActionSheet(RosterEntry entry, bool isOpen) async {
    final isPresent = _confirmedPresentIds.contains(entry.studentId);
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PersonAvatar(name: entry.name, radius: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(entry.name, style: context.textTheme.titleMedium),
                      Text(
                        '${entry.studentCode}'
                        '${entry.computedXM != null && entry.computedYM != null ? ' · (${entry.computedXM!.toStringAsFixed(1)}m, ${entry.computedYM!.toStringAsFixed(1)}m)' : ''}'
                        '${entry.confidenceScore > 0 ? ' · ${(entry.confidenceScore * 100).round()}%' : ''}',
                        style: context.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                PresencePill(state: entry.presenceState),
              ],
            ),
            if (isOpen) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _quickOverride(entry, true);
                      },
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('Mark Present'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _quickOverride(entry, false);
                      },
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: Text(isPresent ? 'Mark Absent' : 'Keep Absent'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _quickOverride(RosterEntry entry, bool markPresent) async {
    final session = _session;
    if (session == null || !session.isOpen) return;
    final target = markPresent
        ? AttendanceStatus.present
        : AttendanceStatus.absent;
    setState(() {
      _touchedIds.add(entry.studentId);
      if (markPresent) {
        _confirmedPresentIds.add(entry.studentId);
      } else {
        _confirmedPresentIds.remove(entry.studentId);
      }
    });
    try {
      await context.read<AppState>().repository.manualMark(
        sessionId: session.id,
        studentId: entry.studentId,
        status: target,
        reason: 'Marked by teacher',
      );
      await _loadRoster(silent: true);
    } catch (e) {
      if (mounted) await showError(context, e);
    }
  }

  void _ensurePolling() {
    _pollTimer?.cancel();
    final isOpen = _session?.isOpen ?? false;
    // Poll every 4 seconds during an open session (or every 6 seconds in room preview).
    _pollTimer = Timer.periodic(
      Duration(seconds: isOpen ? 4 : 6),
      (_) => _loadRoster(silent: true),
    );
  }

  Future<void> _loadRoster({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final repo = context.read<AppState>().repository;
      await ServerClock.sync(repo.serverTime);
      LiveRoster roster;
      if (_session != null) {
        roster = await repo.liveRoster(_session!.id);
        _session = roster.session;
      } else if (_selectedRoom != null) {
        roster = await repo.roomPreviewRoster(
          widget.course.id,
          _selectedRoom!.id,
        );
      } else {
        if (!mounted) return;
        setState(() => _loading = false);
        return;
      }

      if (!mounted) return;
      setState(() {
        _roster = roster;
        _loading = false;
        _syncConfirmedFromRoster(roster);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _syncConfirmedFromRoster(LiveRoster roster) {
    for (final entry in roster.entries) {
      if (_touchedIds.contains(entry.studentId)) continue;
      if (entry.status == AttendanceStatus.present ||
          (entry.status == null && entry.presenceState.isInsideRoom)) {
        _confirmedPresentIds.add(entry.studentId);
      }
    }
  }

  Future<void> _startAttendance() async {
    final lang = context.read<AppState>().language;
    setState(() {
      _busy = true;
      _error = null;
      _captureProgress = L10n.t('capturing_gps_anchor', lang);
    });
    try {
      final app = context.read<AppState>();
      final repo = app.repository;
      final now = DateTime.now();
      final endsAt = (_customEndTime != null && _customEndTime!.isAfter(now))
          ? _customEndTime!
          : now.add(Duration(minutes: _windowMinutes));
      final anchor = await _captureTeacherAnchor(showProgress: true);
      final started = await repo.startZoneSession(
        courseId: widget.course.id,
        zoneSize: _zoneSize,
        anchor: anchor,
        roomId: _selectedRoom?.id,
        startsAt: now,
        endsAt: endsAt,
      );
      final bleStarted = await app.indoorPositioning.startBleBeacon(
        started.bleBeaconId ?? started.id,
      );
      await _setWakelock(true);
      if (!mounted) return;
      setState(() {
        _session = started;
        _bleActive = bleStarted;
        _lastAnchorAt = started.anchorUpdatedAt ?? DateTime.now();
        _anchorLat = started.anchorLat;
        _anchorLon = started.anchorLon;
        _anchorWifiCount = (anchor['wifi_samples'] as List? ?? const []).length;
        _captureProgress = null;
        _busy = false;
      });
      await _loadRoster();
      _ensurePolling();
      _startAnchorRefreshTimer();
      _startCountdownTimer();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _captureProgress = null;
        _busy = false;
      });
      await showError(context, e);
    }
  }

  Future<void> _finalizeAttendance() async {
    final session = _session;
    final roster = _roster;
    if (session == null || roster == null) return;

    final confirmed = _confirmedPresentIds.toList();
    final presentTotal = confirmed.length;
    final absentTotal = (roster.entries.length - presentTotal).clamp(0, 9999);

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Finalize Attendance'),
        content: Text(
          'Confirm two-status attendance for ${widget.course.code}?\n\n'
          'Present: $presentTotal student(s)\n'
          'Absent: $absentTotal student(s)\n\n'
          'The session will be closed and locked after saving.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Finalize'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final finalized = await context
          .read<AppState>()
          .repository
          .finalizeSession(
            sessionId: session.id,
            confirmedStudentIds: confirmed,
          );
      if (!mounted) return;
      _pollTimer?.cancel();
      _anchorRefreshTimer?.cancel();
      await context.read<AppState>().indoorPositioning.stopBleBeacon();
      await _setWakelock(false);
      setState(() {
        _session = finalized;
        _bleActive = false;
        _busy = false;
      });
      await _loadRoster();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Attendance finalized (Present / Absent saved).'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      await showError(context, e);
    }
  }

  Future<void> _openReviewAttendance() async {
    final roster = _roster;
    if (roster == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) {
          final presentCount = _confirmedPresentIds.length;
          final absentCount =
              (roster.entries.length - presentCount).clamp(0, 9999);
          return Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Review Attendance',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _openRollCall();
                      },
                      icon: const Icon(Icons.checklist_rtl_rounded, size: 18),
                      label: const Text('Bulk Roll Call'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Present: $presentCount · Absent: $absentCount · Only Present & Absent are recorded.',
                  style: context.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: roster.entries.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final entry = roster.entries[i];
                      final isPresent =
                          _confirmedPresentIds.contains(entry.studentId);
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: PersonAvatar(name: entry.name, radius: 16),
                        title: Text(
                          entry.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        subtitle: Text(
                          '${entry.studentCode} · ${entry.isInsideSelectedRoom ? 'Inside Room' : entry.isOutsidePerimeter ? 'Outside' : 'Unknown'}',
                          style: context.textTheme.labelSmall,
                        ),
                        trailing: Switch(
                          value: isPresent,
                          activeThumbColor: AppColors.present,
                          onChanged: (checked) {
                            setState(() {
                              _touchedIds.add(entry.studentId);
                              if (checked) {
                                _confirmedPresentIds.add(entry.studentId);
                              } else {
                                _confirmedPresentIds.remove(entry.studentId);
                              }
                            });
                            setSheet(() {});
                          },
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.present,
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    _finalizeAttendance();
                  },
                  icon: const Icon(Icons.verified_rounded, size: 18),
                  label: const Text('Finalize Attendance'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openRollCall() async {
    final session = _session;
    final roster = _roster;
    if (session == null || roster == null) return;

    final result = await showDialog<_RollCallResult>(
      context: context,
      builder: (context) => _RollCallDialog(entries: roster.entries),
    );
    if (result == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await context.read<AppState>().repository.rollCall(
        sessionId: session.id,
        defaultStatus: result.defaultStatus,
        exceptions: result.exceptions,
      );
      for (final entry in roster.entries) {
        final effective =
            result.exceptions[entry.studentId] ?? result.defaultStatus;
        _touchedIds.add(entry.studentId);
        if (effective == AttendanceStatus.present) {
          _confirmedPresentIds.add(entry.studentId);
        } else {
          _confirmedPresentIds.remove(entry.studentId);
        }
      }
      if (!mounted) return;
      setState(() => _busy = false);
      await _loadRoster(silent: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      await showError(context, e);
    }
  }

  Future<void> _pickCustomEndTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        DateTime.now().add(Duration(minutes: _windowMinutes)),
      ),
    );
    if (picked == null || !mounted) return;
    final today = DateTime.now();
    var target = DateTime(
      today.year,
      today.month,
      today.day,
      picked.hour,
      picked.minute,
    );
    if (!target.isAfter(today)) {
      target = target.add(const Duration(days: 1));
    }
    setState(() {
      _customEndTime = target;
      _windowMinutes = target.difference(today).inMinutes.clamp(5, 240);
    });
  }

  String _roomDisplayTitle() {
    if (_selectedRoom != null) return _selectedRoom!.displayLabel;
    if (_session != null && _session!.roomCode.isNotEmpty) {
      final code = _session!.roomCode;
      return code.toLowerCase().startsWith('room') ? code : 'Room $code';
    }
    final raw = widget.course.room;
    return raw.toLowerCase().startsWith('room') ? raw : 'Room $raw';
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<AppState>().language;
    final roster = _roster;
    final session = _session;
    final isPreview = session == null;
    final isOpen = session?.isOpen ?? false;

    final allEntries = roster?.entries ?? const <RosterEntry>[];
    final insideEntries =
        allEntries.where((e) => e.isInsideSelectedRoom).toList();
    final otherRoomEntries =
        allEntries.where((e) => e.isInOtherRoom).toList();
    final outsideEntries =
        allEntries.where((e) => e.isOutsidePerimeter).toList();
    final unknownEntries =
        allEntries.where((e) => e.isUnknownOrOffline).toList();

    final roomSubtitle = _selectedRoom != null
        ? [
            if (_selectedRoom!.name.isNotEmpty) _selectedRoom!.name,
            if (_selectedRoom!.buildingName.isNotEmpty)
              _selectedRoom!.buildingName,
            if (_selectedRoom!.floorName.isNotEmpty) _selectedRoom!.floorName,
          ].join(' · ')
        : '${widget.course.code} · ${widget.course.title}';

    final dimensions = _selectedRoom != null
        ? '${_selectedRoom!.widthM.toStringAsFixed(1)}m × ${_selectedRoom!.lengthM.toStringAsFixed(1)}m × ${_selectedRoom!.heightM.toStringAsFixed(1)}m'
        : '';

    final lastUpdatedText = roster?.lastUpdatedAt != null
        ? 'Updated ${Fmt.time(roster!.lastUpdatedAt!)}'
        : '';

    final aspect = _selectedRoom != null && _selectedRoom!.lengthM > 0
        ? (_selectedRoom!.widthM / _selectedRoom!.lengthM).clamp(0.75, 1.8)
        : 1.45;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.course.code} · ${_roomDisplayTitle()}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            Text(
              widget.course.title,
              style: context.textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: L10n.t('retry', lang),
            onPressed: _busy ? null : () => _loadRoster(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading && roster == null
          ? const LoadingView()
          : RefreshIndicator(
              onRefresh: _loadRoster,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
                children: [
                  if (_error != null) ...[
                    InfoBanner(
                      message: _error!,
                      icon: Icons.error_outline_rounded,
                      color: AppColors.absent,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_selectedRoom != null)
                    RoomBlueprintCard(
                      roomLabel: _roomDisplayTitle(),
                      roomSubtitle: roomSubtitle,
                      dimensionsText: dimensions,
                      insideCount: roster?.insideCount ?? 0,
                      outsideOrUnknownCount: roster?.outsideOrUnknownCount ?? 0,
                      isLive: isOpen,
                      statusLabel: isPreview
                          ? 'Room Selected · Ready to Activate'
                          : (isOpen
                                ? 'Indoor Detection Active'
                                : 'Session Finalized'),
                      lastUpdatedText: lastUpdatedText,
                      aspectRatio: aspect,
                    )
                  else
                    HeroGradientCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                ),
                                child: Text(
                                  isPreview
                                      ? L10n.t('start_class', lang)
                                      : (isOpen
                                            ? L10n.t('teacher_zone_active', lang)
                                            : 'Session Finalized'),
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              if (isOpen)
                                IconButton(
                                  tooltip: 'Refresh Anchor',
                                  onPressed: () => _refreshAnchor(),
                                  icon: const Icon(
                                    Icons.my_location_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            '${widget.course.code} · ${widget.course.title}',
                            style: context.textTheme.titleLarge?.copyWith(
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isPreview
                                ? 'Zone: ${_zoneSize.value.toUpperCase()} (~${_zoneSize.defaultRadiusM.round()}m) · No room selection required'
                                : 'Zone: ${(session.zoneSize ?? _zoneSize).value.toUpperCase()} (~${(session.zoneRadiusM ?? _zoneSize.defaultRadiusM).round()}m)'
                                      '${_bleActive ? ' · ${L10n.t('ble_advertising', lang)}' : ' · GPS + Wi-Fi Anchor'}'
                                      '${_lastAnchorAt != null ? ' · Updated ${Fmt.time(_lastAnchorAt!)}' : ''}',
                            style: context.textTheme.bodySmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                          if (!isPreview &&
                              _anchorLat != null &&
                              _anchorLon != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Anchor: ${_anchorLat!.toStringAsFixed(4)}, ${_anchorLon!.toStringAsFixed(4)} · $_anchorWifiCount Wi-Fi AP(s)',
                              style: context.textTheme.labelSmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.72),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  if (_selectedRoom != null) ...[
                    const SizedBox(height: 10),
                    InfoBanner(
                      message: (_rttApCount >= 3 || _fingerprintCount > 0)
                          ? 'Detection: ${_selectedRoom!.positioningMode} · $_rttApCount RTT AP(s), $_fingerprintCount Wi-Fi fingerprint(s) calibrated.'
                          : 'Room-level calibration missing ($_rttApCount/3 RTT APs, $_fingerprintCount fingerprints). GPS alone cannot separate adjacent classrooms; devices will report Uncertain until Admin calibrates Wi-Fi or RTT APs.',
                      icon: (_rttApCount >= 3 || _fingerprintCount > 0)
                          ? Icons.wifi_tethering_rounded
                          : Icons.info_outline_rounded,
                      color: (_rttApCount >= 3 || _fingerprintCount > 0)
                          ? AppColors.accent
                          : AppColors.unknown,
                    ),
                  ],
                  const SizedBox(height: 14),
                  if (isPreview) ...[
                    SectionCard(
                      title: L10n.t('zone_size', lang),
                      subtitle: L10n.t('ble_permission_explanation', lang),
                      child: Row(
                        children: [
                          for (final option in [
                            (
                              size: ZoneSize.small,
                              title: L10n.t('zone_small', lang),
                              dims: L10n.t('zone_small_dims', lang),
                              icon: Icons.meeting_room_outlined,
                            ),
                            (
                              size: ZoneSize.medium,
                              title: L10n.t('zone_medium', lang),
                              dims: L10n.t('zone_medium_dims', lang),
                              icon: Icons.groups_outlined,
                            ),
                            (
                              size: ZoneSize.large,
                              title: L10n.t('zone_large', lang),
                              dims: L10n.t('zone_large_dims', lang),
                              icon: Icons.stadium_outlined,
                            ),
                          ]) ...[
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  right: option.size == ZoneSize.large ? 0 : 8,
                                ),
                                child: InkWell(
                                  key: Key('zone-card-${option.size.value}'),
                                  borderRadius: AppRadius.mdAll,
                                  onTap: () =>
                                      setState(() => _zoneSize = option.size),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _zoneSize == option.size
                                          ? context.colors.primary.withValues(
                                              alpha: 0.12,
                                            )
                                          : context.tokens.surfaceSubtle,
                                      borderRadius: AppRadius.mdAll,
                                      border: Border.all(
                                        color: _zoneSize == option.size
                                            ? context.colors.primary
                                            : context.tokens.border,
                                        width: _zoneSize == option.size
                                            ? 1.8
                                            : 1,
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        Icon(
                                          option.icon,
                                          size: 22,
                                          color: _zoneSize == option.size
                                              ? context.colors.primary
                                              : context.tokens.muted,
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          option.title,
                                          style: context.textTheme.labelLarge
                                              ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                                color: _zoneSize == option.size
                                                    ? context.colors.primary
                                                    : context.tokens.ink,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          option.dims,
                                          style: context.textTheme.labelSmall
                                              ?.copyWith(
                                                color: context.tokens.muted,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SectionCard(
                      title: 'Attendance Window',
                      subtitle: widget.course.schedule.isNotEmpty
                          ? 'Schedule: ${widget.course.schedule} · Students arriving during the window are updated to Present automatically.'
                          : 'Students arriving during the active window are updated to Present automatically.',
                      trailing: TextButton.icon(
                        onPressed: _pickCustomEndTime,
                        icon: const Icon(Icons.schedule_rounded, size: 16),
                        label: Text(
                          _customEndTime != null
                              ? 'Ends ${Fmt.time(_customEndTime!)}'
                              : 'End Time',
                        ),
                      ),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [15, 30, 50, 60, 90].map((mins) {
                          final selected =
                              _customEndTime == null && _windowMinutes == mins;
                          return ChoiceChip(
                            label: Text('$mins min'),
                            selected: selected,
                            onSelected: (_) => setState(() {
                              _windowMinutes = mins;
                              _customEndTime = null;
                            }),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      key: const Key('start-class-button'),
                      onPressed: _busy ? null : _startAttendance,
                      icon: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.sensors_rounded),
                      label: Text(
                        _busy && _captureProgress != null
                            ? _captureProgress!
                            : L10n.t('start_class', lang),
                      ),
                    ),
                  ] else ...[
                    if (isOpen) ...[
                      InfoBanner(
                        message: L10n.t('keep_screen_open', lang),
                        icon: Icons.screen_lock_portrait_rounded,
                        color: context.colors.primary,
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (isOpen && session.endsAt != null) ...[
                      SectionCard(
                        padding: AppSpacing.cardCompact,
                        child: Row(
                          children: [
                            Icon(
                              (_remaining ?? Duration.zero) > Duration.zero
                                  ? Icons.timer_outlined
                                  : Icons.timer_off_outlined,
                              color: (_remaining ?? Duration.zero) > Duration.zero
                                  ? context.colors.primary
                                  : context.tokens.absent,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (_remaining ?? Duration.zero) > Duration.zero
                                        ? '${L10n.t('time_remaining', lang)}: ${_formatCountdown(_remaining!)}'
                                        : L10n.t('session_ended', lang),
                                    style: context.textTheme.titleSmall?.copyWith(
                                      color: (_remaining ?? Duration.zero) >
                                              Duration.zero
                                          ? context.tokens.ink
                                          : context.tokens.absent,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    'Ends ${Fmt.time(session.endsAt!)}',
                                    style: context.textTheme.labelSmall,
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: _busy ? null : () => _extendSession(5),
                              child: Text(L10n.t('extend_5_min', lang)),
                            ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _extendSession(10),
                              child: Text(L10n.t('extend_10_min', lang)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: _CountBadge(
                            label: L10n.t('present', lang),
                            value: isOpen
                                ? _confirmedPresentIds.length
                                : (roster?.presentCount ?? 0),
                            color: context.tokens.present,
                            bg: context.tokens.presentSoft,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _CountBadge(
                            label: L10n.t('absent', lang),
                            value: isOpen
                                ? ((roster?.entries.length ?? 0) -
                                          _confirmedPresentIds.length)
                                      .clamp(0, 9999)
                                : (roster?.absentCount ?? 0),
                            color: context.tokens.absent,
                            bg: context.tokens.absentSoft,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (roster != null) ...[
                      LiveZoneMapCard(
                        zoneSize: session.zoneSize ?? _zoneSize,
                        layout: _zoneLayout,
                        devices: _zoneDevices,
                        entries: roster.entries,
                        confirmedPresentIds: _confirmedPresentIds,
                        isOpen: isOpen,
                        lang: lang,
                        onTapStudent: (entry) =>
                            _showDotActionSheet(entry, isOpen),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (isOpen)
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _busy ? null : _openReviewAttendance,
                              icon: const Icon(Icons.fact_check_outlined, size: 18),
                              label: const Text(
                                'Review Attendance',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.present,
                              ),
                              onPressed: _busy ? null : _finalizeAttendance,
                              icon: const Icon(Icons.verified_rounded, size: 18),
                              label: Text(
                                L10n.t('finalize_attendance', lang),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      InfoBanner(
                        message:
                            '${L10n.t('session_ended', lang)} · '
                            '${L10n.t('present', lang)}: ${roster?.presentCount ?? 0}, '
                            '${L10n.t('absent', lang)}: ${roster?.absentCount ?? 0} '
                            '(${Fmt.dateTime(session.finalizedAt ?? session.closedAt ?? session.startsAt)})',
                        icon: Icons.lock_outline_rounded,
                        color: AppColors.present,
                      ),
                  ],
                  const SizedBox(height: 20),
                  _SectionHeader(
                    title: 'Inside ${_roomDisplayTitle()}',
                    count: insideEntries.length,
                    color: AppColors.present,
                    subtitle:
                        'Registered devices verified inside room boundaries',
                  ),
                  const SizedBox(height: 8),
                  if (insideEntries.isEmpty)
                    const EmptyState(
                      icon: Icons.sensors_off_rounded,
                      message:
                          'No registered student devices detected inside this room yet.',
                    )
                  else
                    ...insideEntries.map(
                      (entry) => _StudentPresenceTile(
                        entry: entry,
                        isPreview: isPreview,
                        isOpen: isOpen,
                        isConfirmedPresent: _confirmedPresentIds.contains(
                          entry.studentId,
                        ),
                        onToggleConfirmed: isPreview || !isOpen
                            ? null
                            : (checked) => _quickOverride(entry, checked),
                      ),
                    ),
                  const SizedBox(height: 20),
                  _SectionHeader(
                    title: 'Detected in Other Rooms',
                    count: otherRoomEntries.length,
                    color: AppColors.accent,
                    subtitle:
                        'Detected inside another room boundary — never counted in ${_roomDisplayTitle()}',
                  ),
                  const SizedBox(height: 8),
                  if (otherRoomEntries.isEmpty)
                    const EmptyState(
                      icon: Icons.meeting_room_outlined,
                      message: 'No student devices detected in other rooms.',
                    )
                  else
                    ...otherRoomEntries.map(
                      (entry) => _StudentPresenceTile(
                        entry: entry,
                        isPreview: isPreview,
                        isOpen: isOpen,
                        isConfirmedPresent: _confirmedPresentIds.contains(
                          entry.studentId,
                        ),
                        onToggleConfirmed: isPreview || !isOpen
                            ? null
                            : (checked) => _quickOverride(entry, checked),
                      ),
                    ),
                  const SizedBox(height: 20),
                  _SectionHeader(
                    title: 'Outside Room / Perimeter',
                    count: outsideEntries.length,
                    color: AppColors.unknown,
                    subtitle:
                        'Outside the room boundary — never counted inside',
                  ),
                  const SizedBox(height: 8),
                  if (outsideEntries.isEmpty)
                    const EmptyState(
                      icon: Icons.check_circle_outline_rounded,
                      message: 'No devices detected outside the room.',
                    )
                  else
                    ...outsideEntries.map(
                      (entry) => _StudentPresenceTile(
                        entry: entry,
                        isPreview: isPreview,
                        isOpen: isOpen,
                        isConfirmedPresent: _confirmedPresentIds.contains(
                          entry.studentId,
                        ),
                        onToggleConfirmed: isPreview || !isOpen
                            ? null
                            : (checked) => _quickOverride(entry, checked),
                      ),
                    ),
                  const SizedBox(height: 20),
                  _SectionHeader(
                    title: 'Unknown / Position Unavailable',
                    count: unknownEntries.length,
                    color: context.tokens.muted,
                    subtitle:
                        'Detection unavailable, permission required, or device offline',
                  ),
                  const SizedBox(height: 8),
                  if (unknownEntries.isEmpty)
                    const EmptyState(
                      icon: Icons.sensors_rounded,
                      message: 'All enrolled devices have a known position.',
                    )
                  else
                    ...unknownEntries.map(
                      (entry) => _StudentPresenceTile(
                        entry: entry,
                        isPreview: isPreview,
                        isOpen: isOpen,
                        isConfirmedPresent: _confirmedPresentIds.contains(
                          entry.studentId,
                        ),
                        onToggleConfirmed: isPreview || !isOpen
                            ? null
                            : (checked) => _quickOverride(entry, checked),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class LiveZoneMapCard extends StatefulWidget {
  const LiveZoneMapCard({
    super.key,
    required this.zoneSize,
    this.layout,
    this.devices = const [],
    required this.entries,
    required this.confirmedPresentIds,
    required this.isOpen,
    required this.lang,
    required this.onTapStudent,
  });

  final ZoneSize zoneSize;
  final ZoneLayout? layout;
  final List<ZoneDevice> devices;
  final List<RosterEntry> entries;
  final Set<String> confirmedPresentIds;
  final bool isOpen;
  final AppLanguage lang;
  final ValueChanged<RosterEntry> onTapStudent;

  @override
  State<LiveZoneMapCard> createState() => _LiveZoneMapCardState();
}

class _LiveZoneMapCardState extends State<LiveZoneMapCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  (double widthM, double lengthM) _zoneDimensions() {
    final l = widget.layout;
    if (l != null && l.widthM > 0 && l.lengthM > 0) {
      return (l.widthM, l.lengthM);
    }
    return switch (widget.zoneSize) {
      ZoneSize.small => (6.0, 8.0),
      ZoneSize.medium => (10.0, 12.0),
      ZoneSize.large => (15.0, 20.0),
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final (widthM, lengthM) = _zoneDimensions();
    final detected = widget.entries
        .where((e) => e.presenceState == DevicePresenceState.detected)
        .toList();
    final uncertain = widget.entries
        .where((e) => e.presenceState == DevicePresenceState.uncertain)
        .toList();
    final plotted = [...detected, ...uncertain];

    final usesApproximatePositions = plotted.any(
      (e) => e.computedXM == null || e.computedYM == null,
    );

    final presentTotal = widget.isOpen
        ? widget.confirmedPresentIds.length
        : widget.entries
              .where((e) => e.status == AttendanceStatus.present)
              .length;

    return SectionCard(
      title: L10n.t('live_zone_map', widget.lang),
      subtitle:
          '${widthM.toStringAsFixed(0)}m × ${lengthM.toStringAsFixed(0)}m · Tap any student dot to toggle Present/Absent',
      trailing: usesApproximatePositions
          ? Container(
              key: const Key('approximate-positions-badge'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: tokens.surfaceSubtle,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(color: tokens.border),
              ),
              child: Text(
                L10n.t('approximate_positions', widget.lang),
                style: context.textTheme.labelSmall?.copyWith(
                  color: tokens.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final aspect = lengthM / widthM;
              final h = (w * aspect).clamp(180.0, 280.0);
              return Container(
                key: const Key('live-zone-rectangle'),
                width: w,
                height: h,
                decoration: BoxDecoration(
                  color: tokens.surfaceSubtle,
                  borderRadius: AppRadius.mdAll,
                  border: Border.all(
                    color: context.colors.primary,
                    width: 1.8,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: AppRadius.mdAll,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _ZoneGridPainter(
                            gridColor: tokens.border.withValues(alpha: 0.65),
                            showRings: usesApproximatePositions,
                          ),
                        ),
                      ),
                      for (final d in widget.devices)
                        Positioned(
                          left: ((d.xM / widthM) * w - 6).clamp(4.0, w - 16),
                          top: ((d.yM / lengthM) * h - 6).clamp(4.0, h - 16),
                          child: Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: d.isOnline
                                  ? tokens.present.withValues(alpha: 0.3)
                                  : tokens.absent.withValues(alpha: 0.3),
                              border: Border.all(
                                color: d.isOnline
                                    ? tokens.present
                                    : tokens.absent,
                                width: 1.4,
                              ),
                            ),
                          ),
                        ),
                      for (final entry in plotted)
                        _buildStudentDot(
                          context: context,
                          entry: entry,
                          detectedList: detected,
                          uncertainList: uncertain,
                          w: w,
                          h: h,
                          widthM: widthM,
                          lengthM: lengthM,
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                '${L10n.t('present', widget.lang)} $presentTotal / Total ${widget.entries.length}',
                key: const Key('zone-present-counter'),
                style: context.textTheme.titleSmall?.copyWith(
                  color: tokens.present,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              if (usesApproximatePositions)
                Text(
                  L10n.t('approximate_positions', widget.lang),
                  style: context.textTheme.labelSmall?.copyWith(
                    color: tokens.muted,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStudentDot({
    required BuildContext context,
    required RosterEntry entry,
    required List<RosterEntry> detectedList,
    required List<RosterEntry> uncertainList,
    required double w,
    required double h,
    required double widthM,
    required double lengthM,
  }) {
    final tokens = context.tokens;
    final isDetected = entry.presenceState == DevicePresenceState.detected;

    double left;
    double top;
    if (entry.computedXM != null && entry.computedYM != null) {
      left = ((entry.computedXM! / widthM) * w - 10).clamp(6.0, w - 26);
      top = ((entry.computedYM! / lengthM) * h - 10).clamp(6.0, h - 26);
    } else {
      // Distance-ring layout with evenly spread angles
      final ringList = isDetected ? detectedList : uncertainList;
      final idx = ringList.indexOf(entry).clamp(0, ringList.length - 1);
      final count = math.max(1, ringList.length);
      final angle = (2 * math.pi * idx) / count - math.pi / 2;
      final radiusFraction = isDetected ? 0.24 : 0.41;
      final cx = w * 0.5 + math.cos(angle) * (w * radiusFraction);
      final cy = h * 0.5 + math.sin(angle) * (h * radiusFraction);
      left = (cx - 10).clamp(6.0, w - 26);
      top = (cy - 10).clamp(6.0, h - 26);
    }

    final dotColor = isDetected ? tokens.present : tokens.muted;

    return Positioned(
      left: left,
      top: top,
      child: GestureDetector(
        key: Key('zone-dot-${entry.studentId}'),
        onTap: () => widget.onTapStudent(entry),
        child: Tooltip(
          message: '${entry.name} (${entry.studentCode})',
          child: AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) {
              final pulse = isDetected ? _pulseController.value : 0.0;
              return Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: dotColor,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: isDetected
                      ? [
                          BoxShadow(
                            color: dotColor.withValues(
                              alpha: 0.35 + pulse * 0.35,
                            ),
                            blurRadius: 8 + pulse * 8,
                            spreadRadius: 1 + pulse * 3,
                          ),
                        ]
                      : null,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ZoneGridPainter extends CustomPainter {
  const _ZoneGridPainter({
    required this.gridColor,
    required this.showRings,
  });

  final Color gridColor;
  final bool showRings;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;

    const cols = 6;
    const rows = 4;
    for (var i = 1; i < cols; i++) {
      final x = size.width * (i / cols);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var j = 1; j < rows; j++) {
      final y = size.height * (j / rows);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }

    if (showRings) {
      final ringPaint = Paint()
        ..color = gridColor.withValues(alpha: 0.7)
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke;
      final center = Offset(size.width / 2, size.height / 2);
      final minDim = math.min(size.width, size.height);
      canvas.drawCircle(center, minDim * 0.25, ringPaint);
      canvas.drawCircle(center, minDim * 0.42, ringPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ZoneGridPainter oldDelegate) =>
      oldDelegate.gridColor != gridColor || oldDelegate.showRings != showRings;
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({
    required this.label,
    required this.value,
    required this.color,
    required this.bg,
  });

  final String label;
  final int value;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Text(
            '$value',
            style: TextStyle(
              color: color,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.count,
    required this.color,
    required this.subtitle,
  });

  final String title;
  final int count;
  final Color color;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                subtitle,
                style: context.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$count',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }
}

class _StudentPresenceTile extends StatelessWidget {
  const _StudentPresenceTile({
    required this.entry,
    required this.isPreview,
    required this.isOpen,
    required this.isConfirmedPresent,
    this.onToggleConfirmed,
  });

  final RosterEntry entry;
  final bool isPreview;
  final bool isOpen;
  final bool isConfirmedPresent;
  final ValueChanged<bool>? onToggleConfirmed;

  @override
  Widget build(BuildContext context) {
    final effectiveStatus = isPreview
        ? null
        : (isOpen
              ? (isConfirmedPresent
                    ? AttendanceStatus.present
                    : AttendanceStatus.absent)
              : entry.status);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          onTap: isPreview || !isOpen || onToggleConfirmed == null
              ? null
              : () => onToggleConfirmed!(!isConfirmedPresent),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 6,
          ),
          leading: PersonAvatar(name: entry.name, radius: 20),
          title: Text(
            entry.name,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 2),
              Text(
                [
                  entry.studentCode,
                  if (entry.detectedAt != null)
                    'Detected ${Fmt.time(entry.detectedAt!)}',
                  if (entry.positioningMethod.isNotEmpty)
                    entry.positioningMethod,
                  if (entry.confidenceScore > 0)
                    '${(entry.confidenceScore * 100).round()}% conf.',
                ].join(' · '),
                style: context.textTheme.bodySmall,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  PresencePill(state: entry.presenceState),
                  if (effectiveStatus != null)
                    StatusPill(status: effectiveStatus),
                ],
              ),
            ],
          ),
          trailing: isPreview
              ? null
              : (isOpen
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: isConfirmedPresent
                                ? 'Mark Absent'
                                : 'Mark Present',
                            onPressed: onToggleConfirmed == null
                                ? null
                                : () => onToggleConfirmed!(!isConfirmedPresent),
                            icon: Icon(
                              isConfirmedPresent
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              color: isConfirmedPresent
                                  ? context.tokens.present
                                  : context.tokens.absent,
                            ),
                          ),
                        ],
                      )
                    : StatusPill(status: entry.status)),
        ),
      ),
    );
  }
}

class _RollCallResult {
  const _RollCallResult(this.defaultStatus, this.exceptions);

  final AttendanceStatus defaultStatus;
  final Map<String, AttendanceStatus> exceptions;
}

class _RollCallDialog extends StatefulWidget {
  const _RollCallDialog({required this.entries});

  final List<RosterEntry> entries;

  @override
  State<_RollCallDialog> createState() => _RollCallDialogState();
}

class _RollCallDialogState extends State<_RollCallDialog> {
  AttendanceStatus _defaultStatus = AttendanceStatus.present;
  final Set<String> _exceptionIds = {};

  @override
  Widget build(BuildContext context) {
    final exceptionTarget = _defaultStatus == AttendanceStatus.present
        ? AttendanceStatus.absent
        : AttendanceStatus.present;

    return AlertDialog(
      title: const Text('Roll call (Present / Absent)'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegmentedButton<AttendanceStatus>(
              segments: const [
                ButtonSegment(
                  value: AttendanceStatus.present,
                  label: Text('All Present'),
                ),
                ButtonSegment(
                  value: AttendanceStatus.absent,
                  label: Text('All Absent'),
                ),
              ],
              selected: {_defaultStatus},
              onSelectionChanged: (s) => setState(() {
                _defaultStatus = s.first;
                _exceptionIds.clear();
              }),
            ),
            const SizedBox(height: 10),
            Text(
              'Tap exceptions to mark ${exceptionTarget == AttendanceStatus.present ? 'Present' : 'Absent'}:',
              style: context.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: widget.entries.length,
                itemBuilder: (context, idx) {
                  final entry = widget.entries[idx];
                  final isException = _exceptionIds.contains(entry.studentId);
                  return CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: isException,
                    title: Text(entry.name),
                    subtitle: Text(entry.studentCode),
                    secondary: StatusPill(
                      status: isException ? exceptionTarget : _defaultStatus,
                    ),
                    onChanged: (checked) {
                      setState(() {
                        if (checked == true) {
                          _exceptionIds.add(entry.studentId);
                        } else {
                          _exceptionIds.remove(entry.studentId);
                        }
                      });
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final exceptions = {
              for (final id in _exceptionIds) id: exceptionTarget,
            };
            Navigator.pop(context, _RollCallResult(_defaultStatus, exceptions));
          },
          child: const Text('Apply'),
        ),
      ],
    );
  }
}
