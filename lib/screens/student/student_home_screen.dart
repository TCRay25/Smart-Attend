import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/offline_queue_screen.dart';
import '../common/profile_screen.dart';
import '../common/widgets.dart';
import 'student_attendance_screen.dart';
import 'student_checkin_screen.dart';

class StudentHomeScreen extends StatefulWidget {
  const StudentHomeScreen({super.key});

  @override
  State<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends State<StudentHomeScreen> {
  int _tabIndex = 0;
  late Future<List<_StudentCourse>> _future;
  List<TodayPresentRecord> _todayPresent = const [];
  bool _loadingRecent = false;
  bool _hasUnreadRecent = false;
  int _seenRecentCount = 0;
  Timer? _recentTimer;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _loadRecent(initial: true);
    _recentTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) {
        if (mounted) _loadRecent();
      },
    );
  }

  @override
  void dispose() {
    _recentTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadRecent({bool initial = false}) async {
    if (_loadingRecent) return;
    _loadingRecent = true;
    try {
      final list = await context.read<AppState>().repository.studentTodayPresent();
      if (!mounted) return;
      setState(() {
        if (initial) {
          _seenRecentCount = list.length;
        } else if (_tabIndex != 1 && list.length > _seenRecentCount) {
          _hasUnreadRecent = true;
        } else if (_tabIndex == 1) {
          _seenRecentCount = list.length;
          _hasUnreadRecent = false;
        }
        _todayPresent = list;
        _loadingRecent = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingRecent = false);
    }
  }

  Future<List<_StudentCourse>> _load() async {
    final repo = context.read<AppState>().repository;
    final courses = await repo.myCourses();
    final result = <_StudentCourse>[];
    for (final course in courses) {
      try {
        final summary = await repo.studentCourseSummary(course.id);
        result.add(_StudentCourse(course, summary));
      } catch (_) {
        result.add(_StudentCourse(course, null));
      }
    }
    return result;
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final language = app.language;
    final user = app.user;

    final titles = [
      L10n.t('student_panel', language),
      L10n.t('recent', language),
      L10n.t('profile', language),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_tabIndex]),
        actions: [
          const LanguageToggleChip(),
          if (_tabIndex != 2)
            ProfileIconButton(onTap: () => setState(() => _tabIndex = 2)),
          const SizedBox(width: 6),
        ],
      ),
      body: _tabIndex == 2
          ? const ProfileBody()
          : _tabIndex == 1
          ? _buildRecentTab(language)
          : RefreshIndicator(
              onRefresh: _refresh,
              child: FutureBuilder<List<_StudentCourse>>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const LoadingView();
                  }
                  if (snapshot.hasError) {
                    return ErrorView(
                      message: snapshot.error.toString(),
                      onRetry: _refresh,
                    );
                  }
                  final items = snapshot.data ?? const [];
                  final avgPct = items.isEmpty
                      ? 0.0
                      : items
                              .map((e) => e.summary?.percentage ?? 0.0)
                              .reduce((a, b) => a + b) /
                          items.length;

                  return ListView(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
                    children: [
                      HeroGradientCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 24,
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.18),
                                  child: Text(
                                    Fmt.initials(user?.fullName ?? 'S'),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        user?.fullName ?? 'Student',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        '${user?.studentId ?? ''} · ${user?.semesterName ?? ''}',
                                        style: TextStyle(
                                          color: Colors.white
                                              .withValues(alpha: 0.8),
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    Fmt.percent(avgPct),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    user?.deviceStatus == DeviceStatus.approved
                                        ? Icons.phonelink_lock_rounded
                                        : Icons.warning_amber_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      user?.deviceStatus ==
                                              DeviceStatus.approved
                                          ? L10n.t('device_bound', language)
                                          : L10n.t('device_pending', language),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (user?.deviceStatus != DeviceStatus.approved) ...[
                        const SizedBox(height: AppSpacing.md),
                        InfoBanner(
                          message:
                              'Bind this phone before checking in. Attendance cannot be recorded from an unbound device.',
                          icon: Icons.phonelink_lock_rounded,
                          color: context.tokens.unknown,
                          action: TextButton(
                            onPressed: () => app.bindDevice(),
                            child: const Text('Bind'),
                          ),
                        ),
                      ],
                      if (app.offlineCount > 0) ...[
                        const SizedBox(height: AppSpacing.md),
                        InkWell(
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const OfflineQueueScreen(),
                              ),
                            );
                          },
                          borderRadius: AppRadius.lgAll,
                          child: InfoBanner(
                            message:
                                '${app.offlineCount} check-in proof(s) waiting to sync.',
                            icon: Icons.cloud_upload_outlined,
                            color: context.colors.secondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.xl),
                      Text(
                        L10n.t('my_courses', language),
                        style: context.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      if (items.isEmpty)
                        const EmptyState(
                          icon: Icons.menu_book_outlined,
                          message: 'You are not enrolled in any course yet.',
                        )
                      else
                        ...items.map(
                          (item) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _CourseCard(
                              item: item,
                              language: language,
                              onOpen: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => StudentAttendanceScreen(
                                      course: item.course,
                                    ),
                                  ),
                                );
                              },
                              onCheckIn: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => StudentCheckInScreen(
                                      course: item.course,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
      bottomNavigationBar: SmartBottomNavBar(
        selectedIndex: _tabIndex,
        onSelected: (idx) {
          setState(() {
            _tabIndex = idx;
            if (idx == 1) {
              _hasUnreadRecent = false;
              _seenRecentCount = _todayPresent.length;
            }
          });
          if (idx == 1) _loadRecent();
        },
        items: [
          SmartNavItem(
            icon: Icons.menu_book_outlined,
            selectedIcon: Icons.menu_book_rounded,
            label: L10n.t('my_courses', language),
          ),
          SmartNavItem(
            icon: Icons.notifications_none_rounded,
            selectedIcon: Icons.notifications_rounded,
            label: L10n.t('recent', language),
            showBadge: _hasUnreadRecent,
          ),
          SmartNavItem(
            icon: Icons.person_outline_rounded,
            selectedIcon: Icons.person_rounded,
            label: L10n.t('profile', language),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentTab(AppLanguage language) {
    final tokens = context.tokens;
    return RefreshIndicator(
      onRefresh: () => _loadRecent(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Text(
            L10n.t('today_present_feed', language),
            style: context.textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          if (_todayPresent.isEmpty)
            EmptyState(
              icon: Icons.notifications_none_rounded,
              message: L10n.t('no_present_today', language),
            )
          else
            ..._todayPresent.map((rec) {
              final timeStr = Fmt.time(rec.markedAt);
              final courseLabel = rec.courseTitle.isNotEmpty
                  ? '${rec.courseCode} · ${rec.courseTitle}'
                  : rec.courseCode;
              final feedLine = language == AppLanguage.bn
                  ? 'আপনি $timeStr-এ $courseLabel ক্লাসে উপস্থিত চিহ্নিত হয়েছেন'
                  : 'You were marked Present in $courseLabel at $timeStr';
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SectionCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.calendarPresent.withValues(
                            alpha: 0.12,
                          ),
                          borderRadius: AppRadius.mdAll,
                        ),
                        child: const Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.calendarPresent,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              courseLabel,
                              style: context.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              feedLine,
                              style: context.textTheme.bodySmall?.copyWith(
                                color: tokens.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              timeStr,
                              style: context.textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _StudentCourse {
  const _StudentCourse(this.course, this.summary);

  final Course course;
  final CourseAttendanceSummary? summary;
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({
    required this.item,
    required this.language,
    required this.onOpen,
    required this.onCheckIn,
  });

  final _StudentCourse item;
  final AppLanguage language;
  final VoidCallback onOpen;
  final VoidCallback onCheckIn;

  @override
  Widget build(BuildContext context) {
    final course = item.course;
    final summary = item.summary;
    final percentage = summary?.percentage ?? 0;
    final atRisk = summary?.atRisk ?? false;
    final tokens = context.tokens;
    final primary = context.colors.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: AppRadius.lgAll,
        boxShadow: tokens.cardShadow,
      ),
      child: Material(
        color: tokens.surfaceCard,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.lgAll,
          side: BorderSide(color: tokens.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: AppSpacing.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.primarySoft,
                              borderRadius: AppRadius.smAll,
                            ),
                            child: Text(
                              course.code,
                              style: context.textTheme.labelMedium?.copyWith(
                                color: primary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            course.title,
                            style: context.textTheme.titleMedium,
                          ),
                        ],
                      ),
                    ),
                    if (atRisk)
                      const StatusPill(
                        status: AttendanceStatus.absent,
                        label: 'At risk',
                      )
                    else
                      StatusPill(
                        status: AttendanceStatus.present,
                        label: Fmt.percent(percentage),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: LinearProgressIndicator(
                    value: (percentage / 100).clamp(0, 1),
                    minHeight: 7,
                    backgroundColor: tokens.border,
                    color: atRisk ? tokens.absent : tokens.present,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                if (summary != null) ...[
                  Text(
                    summary.examEligible
                        ? '${L10n.t('exam_eligible', language)} · ${L10n.t('safe_misses', language)}: ${summary.safeMissesRemaining}'
                        : '${L10n.t('exam_ineligible', language)} · ${L10n.t('classes_needed', language)}: ${summary.classesNeededForEligibility}',
                    style: context.textTheme.labelSmall?.copyWith(
                      color: summary.examEligible
                          ? tokens.present
                          : tokens.absent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                Row(
                  children: [
                    Text(
                      '${summary?.presentCount ?? 0} ${L10n.t('present', language)} · ${summary?.absentCount ?? 0} ${L10n.t('absent', language)}',
                      style: context.textTheme.bodySmall,
                    ),
                    const Spacer(),
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      onPressed: onCheckIn,
                      icon: const Icon(
                        Icons.my_location_rounded,
                        size: 18,
                      ),
                      label: Text(L10n.t('check_in', language)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
