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

  @override
  void initState() {
    super.initState();
    _future = _load();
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
      L10n.t('profile', language),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_tabIndex]),
        actions: [
          const LanguageToggleChip(),
          if (_tabIndex != 1)
            ProfileIconButton(onTap: () => setState(() => _tabIndex = 1)),
          const SizedBox(width: 6),
        ],
      ),
      body: _tabIndex == 1
          ? const ProfileBody()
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
                        const SizedBox(height: 12),
                        InfoBanner(
                          message:
                              'Bind this phone before checking in. Attendance cannot be recorded from an unbound device.',
                          icon: Icons.phonelink_lock_rounded,
                          color: AppColors.unknown,
                          action: TextButton(
                            onPressed: () => app.bindDevice(),
                            child: const Text('Bind'),
                          ),
                        ),
                      ],
                      if (app.offlineCount > 0) ...[
                        const SizedBox(height: 12),
                        InkWell(
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const OfflineQueueScreen(),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(16),
                          child: InfoBanner(
                            message:
                                '${app.offlineCount} check-in proof(s) waiting to sync.',
                            icon: Icons.cloud_upload_outlined,
                            color: AppColors.accent,
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      Text(
                        L10n.t('my_courses', language),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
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
        onSelected: (idx) => setState(() => _tabIndex = idx),
        items: [
          SmartNavItem(
            icon: Icons.menu_book_outlined,
            selectedIcon: Icons.menu_book_rounded,
            label: L10n.t('my_courses', language),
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
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(16),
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
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            course.code,
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          course.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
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
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: (percentage / 100).clamp(0, 1),
                  minHeight: 7,
                  backgroundColor: AppColors.border,
                  color: atRisk ? AppColors.absent : AppColors.present,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    '${summary?.presentCount ?? 0} ${L10n.t('present', language)} · ${summary?.absentCount ?? 0} ${L10n.t('absent', language)}',
                    style: const TextStyle(color: AppColors.muted, fontSize: 12),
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
    );
  }
}
