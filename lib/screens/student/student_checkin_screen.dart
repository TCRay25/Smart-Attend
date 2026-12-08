import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../../services/auto_checkin_service.dart';
import '../common/widgets.dart';

class StudentCheckInScreen extends StatefulWidget {
  const StudentCheckInScreen({super.key, required this.course});

  final Course course;

  @override
  State<StudentCheckInScreen> createState() => _StudentCheckInScreenState();
}

class _StudentCheckInScreenState extends State<StudentCheckInScreen>
    with WidgetsBindingObserver {
  late final AutoCheckInController _controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final app = context.read<AppState>();
    _controller = AutoCheckInController(
      repository: app.repository,
      positioning: app.indoorPositioning,
      identity: app.identity,
      integrity: app.integrity,
      offlineQueue: app.offlineQueue,
    );
    _controller.addListener(_onControllerChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _controller.startForeground(courseId: widget.course.id);
      }
    });
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _controller.stopForeground();
    } else if (state == AppLifecycleState.resumed) {
      _controller.onResumed(courseId: widget.course.id);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _checkAgain() async {
    final app = context.read<AppState>();
    if (!app.canCheckIn) {
      await app.ensureDeviceBinding();
      if (!mounted || !app.canCheckIn) return;
    }
    await _controller.runProbeCycle(courseId: widget.course.id);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final lang = app.language;
    final tokens = context.tokens;
    final status = _controller.status;
    final session = _controller.activeSession;

    final (
      String headline,
      Color accent,
      IconData icon,
    ) = switch (status) {
      AutoCheckInStatus.idle || AutoCheckInStatus.detecting => (
        L10n.t('detecting_location', lang),
        context.colors.primary,
        Icons.radar_rounded,
      ),
      AutoCheckInStatus.inClass => (
        L10n.t('you_are_in_class', lang),
        AppColors.calendarPresent,
        Icons.verified_rounded,
      ),
      AutoCheckInStatus.moveCloser => (
        L10n.t('move_closer_to_teacher', lang),
        tokens.unknown,
        Icons.near_me_rounded,
      ),
      AutoCheckInStatus.classEnded => (
        L10n.t('class_ended', lang),
        tokens.muted,
        Icons.event_busy_rounded,
      ),
      AutoCheckInStatus.offlineQueued => (
        'Queued offline',
        tokens.unknown,
        Icons.cloud_upload_outlined,
      ),
      AutoCheckInStatus.error => (
        L10n.t('move_closer_to_teacher', lang),
        tokens.absent,
        Icons.error_outline_rounded,
      ),
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.course.code),
        actions: const [AppMenu()],
      ),
      body: RefreshIndicator(
        onRefresh: _checkAgain,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
          children: [
            if (app.isLocationPermissionRevoked) ...[
              InfoBanner(
                message: L10n.t('location_permission_off', lang),
                icon: Icons.location_off_rounded,
                color: tokens.absent,
                action: TextButton(
                  onPressed: () =>
                      app.indoorPositioning.openAppPermissionSettings(),
                  child: Text(L10n.t('open_settings', lang)),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (app.isBluetoothPermissionRevoked) ...[
              InfoBanner(
                message: L10n.t('bluetooth_permission_off', lang),
                icon: Icons.bluetooth_disabled_rounded,
                color: tokens.unknown,
                action: TextButton(
                  onPressed: () =>
                      app.indoorPositioning.openAppPermissionSettings(),
                  child: Text(L10n.t('open_settings', lang)),
                ),
              ),
              const SizedBox(height: 12),
            ],
            SectionCard(
              key: const Key('student-checkin-status-card'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: _controller.isDetecting
                        ? Padding(
                            padding: const EdgeInsets.all(20),
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              color: accent,
                            ),
                          )
                        : Icon(icon, size: 36, color: accent),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    headline,
                    key: const Key('student-checkin-headline'),
                    textAlign: TextAlign.center,
                    style: context.textTheme.headlineSmall?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${widget.course.code} · ${widget.course.title}',
                    textAlign: TextAlign.center,
                    style: context.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (_controller.explanation.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      _controller.explanation,
                      textAlign: TextAlign.center,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: tokens.muted,
                      ),
                    ),
                  ],
                  if (session?.endsAt != null &&
                      status != AutoCheckInStatus.classEnded) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Window ends ${Fmt.time(session!.endsAt!)}',
                      style: context.textTheme.labelSmall?.copyWith(
                        color: tokens.muted,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('check-again-button'),
                      onPressed: _controller.isDetecting ? null : _checkAgain,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(L10n.t('check_again', lang)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
