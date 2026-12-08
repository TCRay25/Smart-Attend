import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/profile_screen.dart';
import '../common/widgets.dart';
import 'admin_audit_screen.dart';
import 'admin_campus_location_screen.dart';
import 'admin_devices_screen.dart';
import 'admin_import_screen.dart';
import 'admin_promotion_screen.dart';
import 'admin_settings_screen.dart';

enum _UsersSegment { pending, students, teachers, phoneRequests }

class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  int _tabIndex = 0;

  late Future<AdminDashboardStats> _homeFuture;
  Future<_UsersTabData>? _usersFuture;
  Future<_SemestersTabData>? _semestersFuture;

  _UsersSegment _usersSegment = _UsersSegment.pending;
  String _userSearch = '';
  String? _selectedDepartmentId;
  String? _selectedSemesterId;
  final Set<String> _busyIds = <String>{};

  @override
  void initState() {
    super.initState();
    _homeFuture = _loadHome();
  }

  Future<AdminDashboardStats> _loadHome() =>
      context.read<AppState>().repository.adminDashboardStats();

  Future<_UsersTabData> _loadUsers() async {
    final repo = context.read<AppState>().repository;
    final users = await repo.allUsers();
    final devices = await repo.deviceRequests();
    final options = await repo.registrationOptions();
    return _UsersTabData(users: users, devices: devices, options: options);
  }

  Future<_SemestersTabData> _loadSemesters() async {
    final repo = context.read<AppState>().repository;
    final options = await repo.registrationOptions();
    final courses = await repo.adminAllCourses();
    return _SemestersTabData(
      semesters: options.semesters,
      courses: courses,
    );
  }

  void _selectTab(int idx) {
    setState(() {
      _tabIndex = idx;
      if (idx == 1 && _usersFuture == null) {
        _usersFuture = _loadUsers();
      } else if (idx == 2 && _semestersFuture == null) {
        _semestersFuture = _loadSemesters();
      }
    });
  }

  Future<void> _refreshHome() async {
    final future = _loadHome();
    setState(() => _homeFuture = future);
    await future;
  }

  Future<void> _refreshUsers() async {
    final future = _loadUsers();
    setState(() => _usersFuture = future);
    await future;
  }

  Future<void> _refreshSemesters() async {
    final future = _loadSemesters();
    setState(() => _semestersFuture = future);
    await future;
  }

  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (!mounted) return;
    setState(() {
      _homeFuture = _loadHome();
      if (_usersFuture != null) _usersFuture = _loadUsers();
      if (_semestersFuture != null) _semestersFuture = _loadSemesters();
    });
  }

  Future<void> _approveUser(AppUser user) async {
    if (_busyIds.contains(user.id)) return;
    setState(() => _busyIds.add(user.id));
    try {
      await context.read<AppState>().repository.approveUser(user.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Approved ${user.fullName}.')),
      );
      await _refreshUsers();
      setState(() => _homeFuture = _loadHome());
    } catch (error) {
      if (mounted) await showError(context, error);
    } finally {
      if (mounted) setState(() => _busyIds.remove(user.id));
    }
  }

  Future<void> _rejectUser(AppUser user) async {
    if (_busyIds.contains(user.id)) return;
    final actionWord =
        user.status == AccountStatus.active ? 'Suspend' : 'Reject';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$actionWord ${user.fullName}?'),
        content: Text(
          user.status == AccountStatus.active
              ? 'This account will be marked rejected/suspended and unable to sign in.'
              : 'This pending registration will be rejected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(actionWord),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busyIds.add(user.id));
    try {
      await context.read<AppState>().repository.rejectUser(user.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Updated ${user.fullName}.')),
      );
      await _refreshUsers();
      setState(() => _homeFuture = _loadHome());
    } catch (error) {
      if (mounted) await showError(context, error);
    } finally {
      if (mounted) setState(() => _busyIds.remove(user.id));
    }
  }

  Future<void> _approveDevice(DeviceRequest request) async {
    if (_busyIds.contains(request.id)) return;
    setState(() => _busyIds.add(request.id));
    try {
      await context.read<AppState>().repository.approveDevice(request.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Approved phone for ${request.userName}.')),
      );
      await _refreshUsers();
      setState(() => _homeFuture = _loadHome());
    } catch (error) {
      if (mounted) await showError(context, error);
    } finally {
      if (mounted) setState(() => _busyIds.remove(request.id));
    }
  }

  Future<void> _revokeDevice(DeviceRequest request) async {
    if (_busyIds.contains(request.id)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Revoke ${request.userName}\'s device?'),
        content: const Text(
          'The student will need to bind again and wait for admin approval.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Revoke'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busyIds.add(request.id));
    try {
      await context.read<AppState>().repository.revokeDevice(request.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Revoked phone for ${request.userName}.')),
      );
      await _refreshUsers();
      setState(() => _homeFuture = _loadHome());
    } catch (error) {
      if (mounted) await showError(context, error);
    } finally {
      if (mounted) setState(() => _busyIds.remove(request.id));
    }
  }

  Future<void> _toggleCourseActive(Course course) async {
    if (_busyIds.contains(course.id)) return;
    setState(() => _busyIds.add(course.id));
    try {
      await context.read<AppState>().repository.setCourseActive(
            courseId: course.id,
            isActive: !course.isActive,
          );
      if (!mounted) return;
      await _refreshSemesters();
      setState(() => _homeFuture = _loadHome());
    } catch (error) {
      if (mounted) await showError(context, error);
    } finally {
      if (mounted) setState(() => _busyIds.remove(course.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final language = app.language;
    final user = app.user;

    final titles = [
      L10n.t('admin_panel', language),
      L10n.t('users_tab', language),
      L10n.t('semesters_tab', language),
      L10n.t('profile', language),
    ];

    Widget body;
    switch (_tabIndex) {
      case 0:
        body = _buildHomeTab(user, language);
        break;
      case 1:
        body = _buildUsersTab(language);
        break;
      case 2:
        body = _buildSemestersTab(language);
        break;
      default:
        body = const ProfileBody();
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_tabIndex]),
        actions: const [
          LanguageToggleChip(),
          SizedBox(width: 6),
        ],
      ),
      body: body,
      bottomNavigationBar: SmartBottomNavBar(
        selectedIndex: _tabIndex,
        onSelected: _selectTab,
        items: [
          SmartNavItem(
            icon: Icons.home_outlined,
            selectedIcon: Icons.home_rounded,
            label: L10n.t('home_tab', language),
          ),
          SmartNavItem(
            icon: Icons.people_outline_rounded,
            selectedIcon: Icons.people_rounded,
            label: L10n.t('users_tab', language),
          ),
          SmartNavItem(
            icon: Icons.layers_outlined,
            selectedIcon: Icons.layers_rounded,
            label: L10n.t('semesters_tab', language),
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

  Widget _buildHomeTab(AppUser? user, AppLanguage language) {
    return RefreshIndicator(
      onRefresh: _refreshHome,
      child: FutureBuilder<AdminDashboardStats>(
        future: _homeFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return ErrorView(
              message: snapshot.error.toString(),
              onRetry: _refreshHome,
            );
          }
          final stats = snapshot.data!;
          final totalPending =
              stats.pendingApprovals + stats.pendingPhoneRequests;

          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            children: [
              HeroGradientCard(
                colors: const [AppColors.adminNavy, AppColors.adminNavyDark],
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.shield_outlined,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user?.fullName ?? 'System Administrator',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            totalPending == 0
                                ? 'All approvals and phone requests are clear'
                                : '$totalPending item(s) waiting for admin review',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      value: '${stats.pendingApprovals}',
                      label: L10n.t('pending_approvals', language),
                      icon: Icons.how_to_reg_outlined,
                      color: AppColors.unknown,
                      onTap: () {
                        setState(() => _usersSegment = _UsersSegment.pending);
                        _selectTab(1);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StatCard(
                      value: '${stats.activeStudents}',
                      label: L10n.t('active_students', language),
                      icon: Icons.school_outlined,
                      color: AppColors.primary,
                      onTap: () {
                        setState(() => _usersSegment = _UsersSegment.students);
                        _selectTab(1);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      value: '${stats.teachers}',
                      label: L10n.t('teachers_label', language),
                      icon: Icons.badge_outlined,
                      color: AppColors.adminNavy,
                      onTap: () {
                        setState(() => _usersSegment = _UsersSegment.teachers);
                        _selectTab(1);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StatCard(
                      value: '${stats.activeCourses}',
                      label: L10n.t('active_courses', language),
                      icon: Icons.menu_book_outlined,
                      color: AppColors.accent,
                      onTap: () => _selectTab(2),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      value: '${stats.todaySessions}',
                      label: L10n.t('today_sessions', language),
                      icon: Icons.event_available_outlined,
                      color: AppColors.primary,
                      onTap: () => _selectTab(2),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StatCard(
                      value: '${stats.todayAttendancePct.toStringAsFixed(0)}%',
                      label: L10n.t('today_attendance', language),
                      icon: Icons.pie_chart_outline_rounded,
                      color: AppColors.present,
                      onTap: () => _push(const AdminAuditScreen()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Text(
                L10n.t('manage', language),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 10),
              Card(
                child: Column(
                  children: [
                    _ActionTile(
                      icon: Icons.place_outlined,
                      color: AppColors.primary,
                      title: 'Campus location',
                      subtitle:
                          'Set campus and building coordinates for zone check-in',
                      onTap: () => _push(const AdminCampusLocationScreen()),
                    ),
                    const Divider(height: 1),
                    _ActionTile(
                      icon: Icons.upload_file_outlined,
                      color: AppColors.accent,
                      title: L10n.t('import_csv', language),
                      subtitle:
                          'Upload valid student IDs by department and semester',
                      onTap: () => _push(const AdminImportScreen()),
                    ),
                    const Divider(height: 1),
                    _ActionTile(
                      icon: Icons.history_rounded,
                      color: AppColors.adminNavy,
                      title: L10n.t('audit_logs', language),
                      subtitle:
                          'Review all approvals, overrides, and promotions',
                      onTap: () => _push(const AdminAuditScreen()),
                    ),
                    const Divider(height: 1),
                    _ActionTile(
                      icon: Icons.tune_rounded,
                      color: AppColors.present,
                      title: L10n.t('settings', language),
                      subtitle:
                          'Attendance threshold, session duration & offline grace',
                      onTap: () => _push(const AdminSettingsScreen()),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildUsersTab(AppLanguage language) {
    _usersFuture ??= _loadUsers();
    return RefreshIndicator(
      onRefresh: _refreshUsers,
      child: FutureBuilder<_UsersTabData>(
        future: _usersFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return ErrorView(
              message: snapshot.error.toString(),
              onRetry: _refreshUsers,
            );
          }
          final data = snapshot.data!;
          final query = _userSearch.trim().toLowerCase();

          final pendingUsers = data.users
              .where((u) => u.status == AccountStatus.pending)
              .toList();
          final students = data.users
              .where((u) => u.role == UserRole.student)
              .toList();
          final teachers = data.users
              .where((u) => u.role == UserRole.teacher)
              .toList();

          bool matchesFilters(AppUser u) {
            if (_selectedDepartmentId != null &&
                u.departmentId != _selectedDepartmentId) {
              return false;
            }
            if (_selectedSemesterId != null &&
                u.semesterId != _selectedSemesterId) {
              return false;
            }
            if (query.isNotEmpty) {
              return u.fullName.toLowerCase().contains(query) ||
                  u.identifier.toLowerCase().contains(query) ||
                  u.email.toLowerCase().contains(query);
            }
            return true;
          }

          final filteredDevices = data.devices.where((d) {
            if (query.isEmpty) return true;
            return d.userName.toLowerCase().contains(query) ||
                d.studentId.toLowerCase().contains(query) ||
                d.model.toLowerCase().contains(query);
          }).toList();

          List<AppUser> visibleUsers = const [];
          if (_usersSegment == _UsersSegment.pending) {
            visibleUsers = pendingUsers.where(matchesFilters).toList();
          } else if (_usersSegment == _UsersSegment.students) {
            visibleUsers = students.where(matchesFilters).toList();
          } else if (_usersSegment == _UsersSegment.teachers) {
            visibleUsers = teachers.where(matchesFilters).toList();
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<_UsersSegment>(
                  segments: [
                    ButtonSegment(
                      value: _UsersSegment.pending,
                      label: Text(
                        '${L10n.t('pending', language)} (${pendingUsers.length})',
                      ),
                    ),
                    ButtonSegment(
                      value: _UsersSegment.students,
                      label: Text(L10n.t('student', language)),
                    ),
                    ButtonSegment(
                      value: _UsersSegment.teachers,
                      label: Text(L10n.t('teachers_label', language)),
                    ),
                    ButtonSegment(
                      value: _UsersSegment.phoneRequests,
                      label: Text(L10n.t('phone_requests', language)),
                    ),
                  ],
                  selected: {_usersSegment},
                  onSelectionChanged: (selection) {
                    setState(() => _usersSegment = selection.first);
                  },
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                decoration: InputDecoration(
                  hintText: _usersSegment == _UsersSegment.phoneRequests
                      ? 'Search by student name, ID, or phone'
                      : 'Search by name, ID, or email',
                  prefixIcon: const Icon(Icons.search_rounded),
                ),
                onChanged: (v) => setState(() => _userSearch = v),
              ),
              if (_usersSegment != _UsersSegment.phoneRequests) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        initialValue: _selectedDepartmentId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: L10n.t('department', language),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('All'),
                          ),
                          ...data.options.departments.map(
                            (d) => DropdownMenuItem<String?>(
                              value: d.id,
                              child: Text(
                                d.code,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (value) =>
                            setState(() => _selectedDepartmentId = value),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        initialValue: _selectedSemesterId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: L10n.t('semester', language),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('All'),
                          ),
                          ...data.options.semesters.map(
                            (s) => DropdownMenuItem<String?>(
                              value: s.id,
                              child: Text(
                                s.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (value) =>
                            setState(() => _selectedSemesterId = value),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              if (_usersSegment == _UsersSegment.phoneRequests) ...[
                Row(
                  children: [
                    Text(
                      L10n.t('phone_requests', language),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => _push(const AdminDevicesScreen()),
                      child: const Text('Full screen'),
                    ),
                  ],
                ),
                if (filteredDevices.isEmpty)
                  const EmptyState(
                    icon: Icons.phonelink_lock_outlined,
                    message: 'No phone change requests.',
                  )
                else
                  ...filteredDevices.map(
                    (request) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _buildDeviceCard(request, language),
                    ),
                  ),
              ] else if (visibleUsers.isEmpty)
                const EmptyState(
                  icon: Icons.people_outline_rounded,
                  message: 'No matching users found.',
                )
              else
                ...visibleUsers.map(
                  (u) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _buildUserCard(u, language),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildUserCard(AppUser u, AppLanguage language) {
    final busy = _busyIds.contains(u.id);
    final statusColor = u.status == AccountStatus.active
        ? AppColors.present
        : u.status == AccountStatus.pending
            ? AppColors.unknown
            : AppColors.absent;

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PersonAvatar(name: u.fullName),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      u.fullName,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        L10n.role(u.role),
                        if (u.identifier.isNotEmpty) u.identifier,
                        if (u.departmentName.isNotEmpty) u.departmentName,
                        if (u.isStudent && u.semesterName.isNotEmpty)
                          u.semesterName,
                      ].join(' · '),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  u.status.value.toUpperCase(),
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          if (!u.isAdmin) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (u.status != AccountStatus.active)
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                    ),
                    onPressed: busy ? null : () => _approveUser(u),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: Text(L10n.t('approve', language)),
                  ),
                if (u.status != AccountStatus.rejected) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                    ),
                    onPressed: busy ? null : () => _rejectUser(u),
                    icon: const Icon(Icons.block_rounded, size: 18),
                    label: Text(
                      u.status == AccountStatus.active
                          ? 'Suspend'
                          : L10n.t('reject', language),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDeviceCard(DeviceRequest request, AppLanguage language) {
    final busy = _busyIds.contains(request.id);
    final pending = request.status == 'pending';
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PersonAvatar(name: request.userName),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.userName,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${request.studentId} · ${request.model}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                    Text(
                      Fmt.dateTime(request.requestedAt),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: (pending ? AppColors.unknown : AppColors.present)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  request.status.toUpperCase(),
                  style: TextStyle(
                    color: pending ? AppColors.unknown : AppColors.present,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (pending)
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 40),
                  ),
                  onPressed: busy ? null : () => _approveDevice(request),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: Text(L10n.t('approve', language)),
                ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 40),
                ),
                onPressed: busy ? null : () => _revokeDevice(request),
                icon: const Icon(Icons.link_off_rounded, size: 18),
                label: const Text('Revoke'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSemestersTab(AppLanguage language) {
    _semestersFuture ??= _loadSemesters();
    return RefreshIndicator(
      onRefresh: _refreshSemesters,
      child: FutureBuilder<_SemestersTabData>(
        future: _semestersFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return ErrorView(
              message: snapshot.error.toString(),
              onRetry: _refreshSemesters,
            );
          }
          final data = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
            children: [
              Card(
                child: _ActionTile(
                  icon: Icons.trending_up_rounded,
                  color: AppColors.present,
                  title: L10n.t('promotion', language),
                  subtitle: 'Promote students to the next semester safely',
                  onTap: () => _push(const AdminPromotionScreen()),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                L10n.t('semesters_tab', language),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 10),
              if (data.semesters.isEmpty)
                const EmptyState(
                  icon: Icons.layers_outlined,
                  message: 'No semesters configured.',
                )
              else
                ...data.semesters.map((semester) {
                  final semesterCourses = data.courses
                      .where((c) => c.semesterId == semester.id)
                      .toList();
                  final activeCount =
                      semesterCourses.where((c) => c.isActive).length;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  semester.name,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ),
                              Text(
                                '$activeCount active / ${semesterCourses.length} total',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                          if (semesterCourses.isEmpty) ...[
                            const SizedBox(height: 8),
                            const Text(
                              'No courses in this semester.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.muted,
                              ),
                            ),
                          ] else ...[
                            const SizedBox(height: 8),
                            for (var i = 0; i < semesterCourses.length; i++) ...[
                              if (i > 0) const Divider(height: 16),
                              _buildCourseRow(semesterCourses[i], language),
                            ],
                          ],
                        ],
                      ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCourseRow(Course course, AppLanguage language) {
    final busy = _busyIds.contains(course.id);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    course.code,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(width: 8),
                  if (!course.isActive)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.absent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        L10n.t('course_closed_badge', language),
                        style: const TextStyle(
                          color: AppColors.absent,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                course.title,
                style: const TextStyle(fontSize: 13),
              ),
              if (course.teacherName.isNotEmpty ||
                  course.departmentName.isNotEmpty)
                Text(
                  [
                    if (course.departmentName.isNotEmpty) course.departmentName,
                    if (course.teacherName.isNotEmpty) course.teacherName,
                  ].join(' · '),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.muted,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 40),
          ),
          onPressed: busy ? null : () => _toggleCourseActive(course),
          child: Text(
            course.isActive
                ? L10n.t('close_course', language)
                : L10n.t('reopen_course', language),
          ),
        ),
      ],
    );
  }
}

class _UsersTabData {
  const _UsersTabData({
    required this.users,
    required this.devices,
    required this.options,
  });

  final List<AppUser> users;
  final List<DeviceRequest> devices;
  final RegistrationOptions options;
}

class _SemestersTabData {
  const _SemestersTabData({
    required this.semesters,
    required this.courses,
  });

  final List<Semester> semesters;
  final List<Course> courses;
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.value,
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String value;
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: SectionCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: color),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}
