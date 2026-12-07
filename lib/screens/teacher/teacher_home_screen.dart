import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/profile_screen.dart';
import '../common/widgets.dart';
import 'attendance_sheet_screen.dart';
import 'create_course_screen.dart';
import 'teacher_session_screen.dart';

class TeacherHomeScreen extends StatefulWidget {
  const TeacherHomeScreen({super.key});

  @override
  State<TeacherHomeScreen> createState() => _TeacherHomeScreenState();
}

class _TeacherHomeScreenState extends State<TeacherHomeScreen> {
  int _tabIndex = 0;
  late Future<_TeacherDashboardData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_TeacherDashboardData> _load() async {
    final repo = context.read<AppState>().repository;
    final courses = await repo.myCourses();
    final rooms = await repo.rooms();

    final openSessions = <String, ClassSession>{};
    for (final course in courses) {
      final sessions = await repo.courseSessions(course.id);
      for (final session in sessions) {
        if (session.isOpen) {
          openSessions[course.id] = session;
          break;
        }
      }
    }

    return _TeacherDashboardData(
      courses: courses,
      rooms: rooms,
      openSessions: openSessions,
    );
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await _future;
  }

  Future<void> _openCreateCourse() async {
    final created = await Navigator.of(context).push<Course>(
      MaterialPageRoute(builder: (_) => const CreateCourseScreen()),
    );
    if (created != null) {
      await _refresh();
    }
  }

  Room? _defaultRoomFor(Course course, List<Room> rooms) {
    if (rooms.isEmpty) return null;
    if (course.roomId != null) {
      for (final room in rooms) {
        if (room.id == course.roomId) return room;
      }
    }
    final normalized = course.room.trim().toLowerCase();
    for (final room in rooms) {
      if (room.code.toLowerCase() == normalized ||
          room.displayLabel.toLowerCase() == normalized) {
        return room;
      }
    }
    return rooms.first;
  }

  Future<void> _startTakeAttendanceFlow(
    _TeacherDashboardData data, {
    Course? preselectedCourse,
  }) async {
    final lang = context.read<AppState>().language;
    if (data.courses.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Create a course first before taking attendance.'),
        ),
      );
      return;
    }

    Course? selectedCourse = preselectedCourse;
    if (selectedCourse == null) {
      selectedCourse = await _pickCourseSheet(data, lang);
      if (selectedCourse == null || !mounted) return;
    }

    final existingOpen = data.openSessions[selectedCourse.id];
    if (existingOpen != null) {
      Room? openRoom;
      for (final r in data.rooms) {
        if (r.id == existingOpen.roomId) {
          openRoom = r;
          break;
        }
      }
      openRoom ??= _defaultRoomFor(selectedCourse, data.rooms);
      await _openSessionScreen(
        course: selectedCourse,
        initialSession: existingOpen,
        initialRoom: openRoom,
      );
      return;
    }

    final selectedRoom = await _pickRoomSheet(
      course: selectedCourse,
      rooms: data.rooms,
      language: lang,
    );
    if (selectedRoom == null || !mounted) return;

    await _openSessionScreen(course: selectedCourse, initialRoom: selectedRoom);
  }

  Future<Course?> _pickCourseSheet(
    _TeacherDashboardData data,
    AppLanguage language,
  ) {
    return showModalBottomSheet<Course>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.menu_book_rounded, color: AppColors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Select Course for ${L10n.t('take_attendance', language)}',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Step 1 of 2 · Choose which class roster to verify.',
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: data.courses.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final course = data.courses[idx];
                    final isLive = data.openSessions.containsKey(course.id);
                    return Material(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(
                            color: isLive
                                ? AppColors.present
                                : AppColors.border,
                          ),
                        ),
                        leading: CircleAvatar(
                          backgroundColor: isLive
                              ? AppColors.presentSoft
                              : AppColors.primarySoft,
                          child: Icon(
                            isLive
                                ? Icons.sensors_rounded
                                : Icons.class_outlined,
                            color: isLive
                                ? AppColors.present
                                : AppColors.primary,
                          ),
                        ),
                        title: Text(
                          '${course.code} · ${course.title}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${course.studentCount} ${L10n.t('students', language)} · ${course.room}',
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: isLive ? AppColors.present : AppColors.muted,
                        ),
                        onTap: () => Navigator.of(context).pop(course),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<Room?> _pickRoomSheet({
    required Course course,
    required List<Room> rooms,
    required AppLanguage language,
  }) async {
    if (rooms.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('No classrooms configured'),
          content: const Text(
            'Ask an Admin to add buildings, floors, and rooms (with room numbers such as Room 301) before running room-based attendance.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return null;
    }

    final defaultRoom = _defaultRoomFor(course, rooms);
    final buildingNames = <String, String>{};
    for (final r in rooms) {
      if (r.buildingId.isNotEmpty) {
        buildingNames[r.buildingId] =
            r.buildingName.isNotEmpty ? r.buildingName : r.buildingId;
      }
    }
    var selectedBuildingId =
        defaultRoom?.buildingId ??
        (buildingNames.isNotEmpty ? buildingNames.keys.first : '');

    return showModalBottomSheet<Room>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        var currentBuildingId = selectedBuildingId;
        var currentFloorId = defaultRoom?.floorId ?? '';
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final floorsForBuilding = <String, String>{};
            for (final r in rooms) {
              if (currentBuildingId.isEmpty ||
                  r.buildingId == currentBuildingId) {
                if (r.floorId.isNotEmpty) {
                  floorsForBuilding[r.floorId] =
                      r.floorName.isNotEmpty ? r.floorName : r.floorId;
                }
              }
            }
            if (currentFloorId.isNotEmpty &&
                !floorsForBuilding.containsKey(currentFloorId)) {
              currentFloorId = floorsForBuilding.isNotEmpty
                  ? floorsForBuilding.keys.first
                  : '';
            }
            final filteredRooms = rooms.where((r) {
              final matchB =
                  currentBuildingId.isEmpty ||
                  r.buildingId == currentBuildingId;
              final matchF =
                  currentFloorId.isEmpty || r.floorId == currentFloorId;
              return matchB && matchF;
            }).toList();

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.meeting_room_outlined,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Select Building, Floor & Room (${course.code})',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Step 2 of 2 · Only registered student devices detected inside the selected room boundary will be counted.',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                  if (buildingNames.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: buildingNames.entries.map((entry) {
                          final sel = currentBuildingId == entry.key;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(entry.value),
                              selected: sel,
                              onSelected: (_) => setSheetState(() {
                                currentBuildingId = entry.key;
                                currentFloorId = '';
                              }),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                  if (floorsForBuilding.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: floorsForBuilding.entries.map((entry) {
                          final sel = currentFloorId == entry.key;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(entry.value),
                              selected: sel,
                              onSelected: (_) => setSheetState(
                                () => currentFloorId = sel ? '' : entry.key,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 320),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: filteredRooms.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, idx) {
                        final room = filteredRooms[idx];
                        final isSuggested = defaultRoom?.id == room.id;
                        return Material(
                          color: isSuggested
                              ? AppColors.primarySoft
                              : AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          child: ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color: isSuggested
                                    ? AppColors.primary
                                    : AppColors.border,
                                width: isSuggested ? 1.5 : 1,
                              ),
                            ),
                            leading: CircleAvatar(
                              backgroundColor: isSuggested
                                  ? AppColors.primary
                                  : Colors.white,
                              child: Icon(
                                Icons.meeting_room_rounded,
                                color: isSuggested
                                    ? Colors.white
                                    : AppColors.primary,
                                size: 20,
                              ),
                            ),
                            title: Row(
                              children: [
                                Text(
                                  room.displayLabel,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (isSuggested) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: const Text(
                                      'Assigned',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            subtitle: Text(
                              '${room.name} · ${room.buildingName} ${room.floorName}\n${room.widthM.toStringAsFixed(1)}m × ${room.lengthM.toStringAsFixed(1)}m · Height ${room.heightM.toStringAsFixed(1)}m',
                              style: const TextStyle(fontSize: 12),
                            ),
                            isThreeLine: true,
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => Navigator.of(context).pop(room),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openSessionScreen({
    required Course course,
    ClassSession? initialSession,
    Room? initialRoom,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TeacherSessionScreen(
          course: course,
          initialSession: initialSession,
          initialRoom: initialRoom,
        ),
      ),
    );
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final language = app.language;
    final user = app.user;

    final titles = [
      L10n.t('teacher_panel', language),
      L10n.t('sheets', language),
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
          : RefreshIndicator(
              onRefresh: _refresh,
              child: FutureBuilder<_TeacherDashboardData>(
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
                  final data = snapshot.data!;
                  if (_tabIndex == 1) {
                    return _buildSheetsTab(data, language);
                  }
                  return _buildHomeTab(user, data, language);
                },
              ),
            ),
      bottomNavigationBar: SmartBottomNavBar(
        selectedIndex: _tabIndex,
        onSelected: (idx) => setState(() => _tabIndex = idx),
        items: [
          SmartNavItem(
            icon: Icons.space_dashboard_outlined,
            selectedIcon: Icons.space_dashboard_rounded,
            label: L10n.t('overview', language),
          ),
          SmartNavItem(
            icon: Icons.table_chart_outlined,
            selectedIcon: Icons.table_chart_rounded,
            label: L10n.t('sheets', language),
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

  Widget _buildHomeTab(
    AppUser? user,
    _TeacherDashboardData data,
    AppLanguage language,
  ) {
    final totalStudents = data.courses.fold<int>(
      0,
      (sum, c) => sum + c.studentCount,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
      children: [
        HeroGradientCard(
          colors: const [AppColors.primaryDark, AppColors.primary],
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
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'Smart Attend · Faculty',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (data.openSessions.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.present,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${data.openSessions.length} LIVE',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                user?.fullName ?? 'Instructor',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  if (user?.identifier.isNotEmpty == true) user!.identifier,
                  if (user?.departmentName.isNotEmpty == true)
                    user!.departmentName,
                ].join(' · '),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.primaryDark,
                        minimumSize: const Size.fromHeight(46),
                      ),
                      onPressed: () => _startTakeAttendanceFlow(data),
                      icon: const Icon(Icons.sensors_rounded, size: 19),
                      label: Text(L10n.t('take_attendance', language)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.4),
                        ),
                        minimumSize: const Size.fromHeight(46),
                      ),
                      onPressed: _openCreateCourse,
                      icon: const Icon(Icons.add_rounded, size: 19),
                      label: Text(
                        L10n.t('create_course', language),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _MetricTile(
                value: '${data.courses.length}',
                label: 'Courses',
                color: AppColors.primary,
                icon: Icons.menu_book_rounded,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MetricTile(
                value: '$totalStudents',
                label: 'Enrollments',
                color: AppColors.present,
                icon: Icons.groups_outlined,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MetricTile(
                value: '${data.rooms.length}',
                label: 'Rooms',
                color: AppColors.adminNavy,
                icon: Icons.meeting_room_outlined,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(
                L10n.t('my_courses', language),
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            TextButton.icon(
              onPressed: _openCreateCourse,
              icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
              label: Text(L10n.t('create_course', language)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (data.courses.isEmpty)
          EmptyState(
            icon: Icons.class_outlined,
            message: 'No courses yet. Create your first course to begin.',
            action: FilledButton.icon(
              onPressed: _openCreateCourse,
              icon: const Icon(Icons.add_rounded),
              label: Text(L10n.t('create_course', language)),
            ),
          )
        else
          ...data.courses.map((course) {
            final open = data.openSessions[course.id];
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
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
                              color: AppColors.primarySoft,
                              borderRadius: BorderRadius.circular(999),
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
                          const SizedBox(width: 8),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Text(
                                course.room,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.ink,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (open != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.presentSoft,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'LIVE · ${open.presentCount}/${course.studentCount}',
                                style: const TextStyle(
                                  color: AppColors.present,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        course.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (course.departmentName.isNotEmpty)
                            course.departmentName,
                          if (course.semesterName.isNotEmpty)
                            course.semesterName,
                          if (course.termName.isNotEmpty) course.termName,
                          Fmt.count(
                            course.studentCount,
                            L10n.t('students', language),
                          ),
                        ].join(' · '),
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                      if (course.schedule.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          course.schedule,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: FilledButton.icon(
                              onPressed: () => _startTakeAttendanceFlow(
                                data,
                                preselectedCourse: course,
                              ),
                              icon: Icon(
                                open != null
                                    ? Icons.sensors_rounded
                                    : Icons.play_arrow_rounded,
                                size: 18,
                              ),
                              label: Text(
                                open != null
                                    ? 'Open Live Room'
                                    : L10n.t('take_attendance', language),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        AttendanceSheetScreen(course: course),
                                  ),
                                );
                                await _refresh();
                              },
                              icon: const Icon(
                                Icons.table_chart_outlined,
                                size: 18,
                              ),
                              label: Text(
                                L10n.t('sheets', language),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildSheetsTab(_TeacherDashboardData data, AppLanguage language) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        const InfoBanner(
          message:
              'Attendance records use two statuses (Present / Absent). Score = (Present ÷ Total Sessions) × 100%.',
          icon: Icons.analytics_outlined,
        ),
        const SizedBox(height: 12),
        if (data.courses.isEmpty)
          EmptyState(
            icon: Icons.table_chart_outlined,
            message: L10n.t('no_data', language),
          )
        else
          ...data.courses.map(
            (course) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primarySoft,
                    child: const Icon(
                      Icons.description_outlined,
                      color: AppColors.primary,
                    ),
                  ),
                  title: Text(
                    '${course.code} · ${course.title}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${course.semesterName} · ${course.termName} · ${course.studentCount} students',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => AttendanceSheetScreen(course: course),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _TeacherDashboardData {
  const _TeacherDashboardData({
    required this.courses,
    required this.rooms,
    required this.openSessions,
  });

  final List<Course> courses;
  final List<Room> rooms;
  final Map<String, ClassSession> openSessions;
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.value,
    required this.label,
    required this.color,
    required this.icon,
  });

  final String value;
  final String label;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: color,
                height: 1.05,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
