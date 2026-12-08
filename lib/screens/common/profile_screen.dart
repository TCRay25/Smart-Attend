import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../admin/admin_advanced_screen.dart';
import '../auth/login_screen.dart';
import '../student/student_attendance_screen.dart';
import 'offline_queue_screen.dart';
import 'widgets.dart';

class ProfileBody extends StatefulWidget {
  const ProfileBody({super.key, this.showAppBar = false});

  final bool showAppBar;

  @override
  State<ProfileBody> createState() => _ProfileBodyState();
}

class _ProfileBodyState extends State<ProfileBody> {
  bool _loadingRoleSummary = false;
  List<CourseAttendanceSummary> _studentSummaries = const [];
  int _teacherCourseCount = 0;
  int _teacherEnrolledCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRoleSummary());
  }

  Future<void> _loadRoleSummary() async {
    final app = context.read<AppState>();
    final user = app.user;
    if (user == null || user.isAdmin) return;

    setState(() => _loadingRoleSummary = true);
    try {
      final repo = app.repository;
      if (user.isStudent) {
        final courses = await repo.myCourses();
        final fetched = await Future.wait<CourseAttendanceSummary?>(
          courses.map((c) async {
            try {
              return await repo.studentCourseSummary(c.id);
            } catch (_) {
              return null;
            }
          }),
        );
        if (!mounted) return;
        setState(() {
          _studentSummaries = fetched.whereType<CourseAttendanceSummary>().toList();
          _loadingRoleSummary = false;
        });
      } else if (user.isTeacher) {
        final courses = await repo.myCourses();
        final enrolledTotal = courses.fold<int>(
          0,
          (sum, c) => sum + c.studentCount,
        );
        if (!mounted) return;
        setState(() {
          _teacherCourseCount = courses.length;
          _teacherEnrolledCount = enrolledTotal;
          _loadingRoleSummary = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingRoleSummary = false);
    }
  }

  Future<void> _refresh() async {
    final app = context.read<AppState>();
    await app.refreshUser();
    if (app.user?.isStudent == true) {
      await app.ensureDeviceBinding();
      await app.refreshCapabilitiesSilently();
    }
    await _loadRoleSummary();
  }

  Future<void> _openEditProfile(BuildContext context, AppUser user) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EditProfileSheet(user: user),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Profile updated.')));
    }
  }

  Future<void> _confirmLogout(BuildContext context, AppLanguage lang) async {
    final app = context.read<AppState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(L10n.t('logout_confirm_smart_attend', lang)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(L10n.t('cancel', lang)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.tokens.absent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(L10n.t('log_out_btn', lang)),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await app.logout();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  String _fmtNum(String raw, AppLanguage lang) =>
      lang == AppLanguage.bn ? Fmt.banglaDigits(raw) : raw;

  bool _isRealEmail(String email) {
    final trimmed = email.trim().toLowerCase();
    return trimmed.isNotEmpty && !trimmed.endsWith('.internal');
  }

  ({String label, Color color, Color bg}) _statusChipStyle(
    AccountStatus status,
    AppThemeTokens tokens,
    AppLanguage lang,
  ) {
    switch (status) {
      case AccountStatus.active:
        return (
          label: L10n.t('status_approved', lang),
          color: AppColors.statusApproved,
          bg: AppColors.statusApprovedSoft,
        );
      case AccountStatus.pending:
        return (
          label: L10n.t('status_pending', lang),
          color: AppColors.statusPending,
          bg: AppColors.statusPendingSoft,
        );
      case AccountStatus.suspended:
        return (
          label: L10n.t('status_suspended', lang),
          color: AppColors.statusSuspended,
          bg: AppColors.statusSuspendedSoft,
        );
      case AccountStatus.rejected:
        return (
          label: L10n.t('status_rejected', lang),
          color: tokens.muted,
          bg: tokens.absentSoft,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final language = app.language;
    final user = app.user;
    final tokens = context.tokens;

    if (user == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final heroColors = user.isAdmin
        ? tokens.adminHeroGradient
        : tokens.heroGradient;
    final statusStyle = _statusChipStyle(user.status, tokens, language);

    final detailRows = <({IconData icon, String label, String value})>[
      if (user.isStudent) ...[
        (
          icon: Icons.badge_outlined,
          label: L10n.t('student_id', language),
          value: user.studentId.isEmpty ? '—' : user.studentId,
        ),
        if (user.departmentName.isNotEmpty)
          (
            icon: Icons.apartment_rounded,
            label: L10n.t('department', language),
            value: user.departmentName,
          ),
        if (user.semesterName.isNotEmpty)
          (
            icon: Icons.layers_outlined,
            label: L10n.t('semester', language),
            value: user.semesterName,
          ),
        if (user.sessionLabel.isNotEmpty)
          (
            icon: Icons.calendar_today_outlined,
            label: L10n.t('session_label', language),
            value: user.sessionLabel,
          ),
      ] else if (user.isTeacher) ...[
        (
          icon: Icons.badge_outlined,
          label: L10n.t('teacher_id', language),
          value: user.teacherId.isEmpty ? '—' : user.teacherId,
        ),
        if (user.departmentName.isNotEmpty)
          (
            icon: Icons.apartment_rounded,
            label: L10n.t('department', language),
            value: user.departmentName,
          ),
      ] else if (user.isAdmin) ...[
        const (
          icon: Icons.admin_panel_settings_outlined,
          label: 'Role',
          value: 'Smart Attend Administrator',
        ),
      ],
      if (user.phone.isNotEmpty)
        (
          icon: Icons.phone_outlined,
          label: L10n.t('phone', language),
          value: user.phone,
        ),
      if (_isRealEmail(user.email))
        (
          icon: Icons.mail_outline_rounded,
          label: L10n.t('email', language),
          value: user.email,
        ),
    ];

    final content = RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          HeroGradientCard(
            colors: heroColors,
            child: Stack(
              children: [
                Align(
                  alignment: Alignment.topRight,
                  child: Semantics(
                    button: true,
                    label: L10n.t('edit_profile', language),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: IconButton(
                        tooltip: L10n.t('edit_profile', language),
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onPressed: () => _openEditProfile(context, user),
                        icon: const Icon(
                          Icons.edit_outlined,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    child: Column(
                      children: [
                        Semantics(
                          label: user.fullName,
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.78),
                                width: 2,
                              ),
                            ),
                            child: CircleAvatar(
                              radius: 32,
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.16),
                              child: Text(
                                Fmt.initials(user.fullName),
                                style: context.textTheme.headlineSmall?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          user.fullName,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.textTheme.headlineSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (user.fullNameBn.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            user.fullNameBn,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.bodyMedium?.copyWith(
                              color: Colors.white.withValues(alpha: 0.86),
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            Semantics(
                              label: L10n.role(user.role),
                              child: Container(
                                padding: AppSpacing.pill,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Text(
                                  L10n.role(user.role),
                                  style: context.textTheme.labelMedium?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            Semantics(
                              label: statusStyle.label,
                              child: Container(
                                padding: AppSpacing.pill,
                                decoration: BoxDecoration(
                                  color: statusStyle.bg,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                ),
                                child: Text(
                                  statusStyle.label,
                                  style: context.textTheme.labelMedium?.copyWith(
                                    color: statusStyle.color,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionCard(
            child: Column(
              children: [
                for (var i = 0; i < detailRows.length; i++) ...[
                  if (i > 0)
                    Divider(height: AppSpacing.lg, color: tokens.border),
                  _ProfileRow(
                    icon: detailRows[i].icon,
                    label: detailRows[i].label,
                    value: detailRows[i].value,
                  ),
                ],
              ],
            ),
          ),
          if (user.isStudent) ...[
            const SizedBox(height: AppSpacing.lg),
            _buildStudentAttendanceCard(context, language),
          ],
          if (user.isTeacher) ...[
            const SizedBox(height: AppSpacing.lg),
            _buildTeacherStatsCard(context, language),
          ],
          const SizedBox(height: AppSpacing.lg),
          _buildSettingsCard(context, app, user, language),
          const SizedBox(height: AppSpacing.lg),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: tokens.absent,
              side: BorderSide(color: tokens.absent),
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(borderRadius: AppRadius.lgAll),
            ),
            onPressed: () => _confirmLogout(context, language),
            icon: const Icon(Icons.logout_rounded),
            label: Text(L10n.t('logout', language)),
          ),
          const SizedBox(height: AppSpacing.lg),
          Center(
            child: GestureDetector(
              key: const Key('app-version-label'),
              onLongPress: user.isAdmin
                  ? () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const AdminAdvancedScreen(),
                        ),
                      );
                    }
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                child: Text(
                  'Smart Attend v1.0.0',
                  style: context.textTheme.bodySmall?.copyWith(
                    color: tokens.muted,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
      ),
    );

    if (!widget.showAppBar) return content;

    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('profile', language))),
      body: content,
    );
  }

  Widget _buildStudentAttendanceCard(BuildContext context, AppLanguage lang) {
    final tokens = context.tokens;
    if (_loadingRoleSummary) {
      return SectionCard(
        title: L10n.t('overall_attendance', lang),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: tokens.surfaceSubtle,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 14,
                        width: 120,
                        decoration: BoxDecoration(
                          color: tokens.surfaceSubtle,
                          borderRadius: AppRadius.smAll,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Container(
                        height: 12,
                        width: 160,
                        decoration: BoxDecoration(
                          color: tokens.surfaceSubtle,
                          borderRadius: AppRadius.smAll,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (_studentSummaries.isEmpty) {
      return SectionCard(
        title: L10n.t('overall_attendance', lang),
        child: EmptyState(
          icon: Icons.menu_book_outlined,
          message: L10n.t('no_courses_yet', lang),
        ),
      );
    }

    final overallPct = CourseAttendanceSummary.overallPercentage(
      _studentSummaries,
    );
    final threshold = _studentSummaries.first.threshold;
    final overallColor = overallPct >= threshold
        ? tokens.present
        : tokens.absent;
    final overallText = _fmtNum('${overallPct.round()}%', lang);

    return SectionCard(
      title: L10n.t('overall_attendance', lang),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Semantics(
                label: '${L10n.t('overall_attendance', lang)} $overallText',
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 68,
                        height: 68,
                        child: CircularProgressIndicator(
                          value: (overallPct / 100).clamp(0.0, 1.0),
                          strokeWidth: 7,
                          backgroundColor: tokens.border,
                          color: overallColor,
                          strokeCap: StrokeCap.round,
                        ),
                      ),
                      Text(
                        overallText,
                        style: context.textTheme.titleMedium?.copyWith(
                          color: overallColor,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Text(
                  '${_fmtNum('${_studentSummaries.length}', lang)} ${L10n.t('courses_label', lang).toLowerCase()}',
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: tokens.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Divider(height: AppSpacing.md, color: tokens.border),
          ..._studentSummaries.map((summary) {
            final barColor = summary.atRisk ? tokens.absent : tokens.present;
            final pctText = _fmtNum('${summary.percentage.round()}%', lang);
            return InkWell(
              borderRadius: AppRadius.smAll,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        StudentAttendanceScreen(course: summary.course),
                  ),
                );
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 82,
                        child: Text(
                          summary.course.code,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          child: LinearProgressIndicator(
                            value: (summary.percentage / 100).clamp(0.0, 1.0),
                            minHeight: 6,
                            backgroundColor: tokens.border,
                            color: barColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        pctText,
                        style: context.textTheme.labelMedium?.copyWith(
                          color: barColor,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildTeacherStatsCard(BuildContext context, AppLanguage lang) {
    final tokens = context.tokens;
    if (_loadingRoleSummary) {
      return SectionCard(
        title: L10n.t('my_courses', lang),
        child: Container(
          height: 36,
          decoration: BoxDecoration(
            color: tokens.surfaceSubtle,
            borderRadius: AppRadius.smAll,
          ),
        ),
      );
    }

    return SectionCard(
      title: L10n.t('my_courses', lang),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _fmtNum('$_teacherCourseCount', lang),
                  style: context.textTheme.headlineSmall?.copyWith(
                    color: context.colors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  L10n.t('courses_label', lang),
                  style: context.textTheme.bodySmall?.copyWith(
                    color: tokens.muted,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _fmtNum('$_teacherEnrolledCount', lang),
                  style: context.textTheme.headlineSmall?.copyWith(
                    color: tokens.present,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  L10n.t('enrolled_students', lang),
                  style: context.textTheme.bodySmall?.copyWith(
                    color: tokens.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsCard(
    BuildContext context,
    AppState app,
    AppUser user,
    AppLanguage lang,
  ) {
    final tokens = context.tokens;
    return SectionCard(
      title: L10n.t('settings_label', lang),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  L10n.t('language', lang),
                  style: context.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              SegmentedButton<AppLanguage>(
                segments: const [
                  ButtonSegment(value: AppLanguage.en, label: Text('English')),
                  ButtonSegment(value: AppLanguage.bn, label: Text('বাংলা')),
                ],
                selected: {lang},
                onSelectionChanged: (value) => app.setLanguage(value.first),
              ),
            ],
          ),
          if (user.isStudent) ...[
            Divider(height: AppSpacing.xl, color: tokens.border),
            if (app.deviceBindingState == DeviceBindingState.bound)
              Row(
                children: [
                  Icon(
                    Icons.smartphone_rounded,
                    size: 18,
                    color: tokens.present,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      L10n.t('phone_registered', lang),
                      style: context.textTheme.bodyMedium?.copyWith(
                        color: tokens.present,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              )
            else if (app.deviceBindingState ==
                DeviceBindingState.pendingApproval)
              Row(
                children: [
                  Icon(
                    Icons.phonelink_lock_rounded,
                    size: 18,
                    color: tokens.unknown,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      L10n.t('pending_admin_approval', lang),
                      style: context.textTheme.bodyMedium?.copyWith(
                        color: tokens.unknown,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              )
            else
              InfoBanner(
                message: L10n.t('device_binding_failed', lang),
                icon: Icons.phonelink_erase_rounded,
                color: tokens.absent,
                action: TextButton(
                  onPressed: () => app.ensureDeviceBinding(),
                  child: Text(L10n.t('retry', lang)),
                ),
              ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Icon(
                  app.isLocationPermissionRevoked
                      ? Icons.location_off_rounded
                      : Icons.location_on_outlined,
                  size: 18,
                  color: app.isLocationPermissionRevoked
                      ? tokens.absent
                      : tokens.present,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    '${L10n.t('location_permission_label', lang)}: '
                    '${app.isLocationPermissionRevoked ? L10n.t('off_label', lang) : L10n.t('on_label', lang)}',
                    style: context.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (app.isLocationPermissionRevoked)
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () =>
                        app.indoorPositioning.openAppPermissionSettings(),
                    child: Text(L10n.t('open_settings', lang)),
                  ),
              ],
            ),
            if (app.offlineCount > 0) ...[
              Divider(height: AppSpacing.xl, color: tokens.border),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const OfflineQueueScreen(),
                    ),
                  );
                },
                icon: const Icon(Icons.cloud_upload_outlined),
                label: Text(
                  '${L10n.t('offline_queue', lang)} (${_fmtNum('${app.offlineCount}', lang)})',
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: tokens.primarySoft,
            child: Icon(icon, size: 17, color: context.colors.primary),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: context.textTheme.labelSmall?.copyWith(
                    color: tokens.muted,
                  ),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  value,
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: tokens.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet({required this.user});

  final AppUser user;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _fullName;
  late final TextEditingController _fullNameBn;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fullName = TextEditingController(text: widget.user.fullName);
    _fullNameBn = TextEditingController(text: widget.user.fullNameBn);
    _phone = TextEditingController(text: widget.user.phone);
    _email = TextEditingController(text: widget.user.email);
  }

  @override
  void dispose() {
    _fullName.dispose();
    _fullNameBn.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<AppState>().updateProfile(
        fullName: _fullName.text,
        fullNameBn: _fullNameBn.text,
        phone: _phone.text,
        email: _email.text,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().language;
    final tokens = context.tokens;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xs,
        AppSpacing.xl,
        AppSpacing.xxl + bottomInset,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              L10n.t('edit_profile', language),
              style: context.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Institutional IDs and role assignments are managed by Admin.',
              style: context.textTheme.bodySmall?.copyWith(color: tokens.muted),
            ),
            const SizedBox(height: AppSpacing.lg),
            TextFormField(
              controller: _fullName,
              decoration: InputDecoration(
                labelText: L10n.t('full_name', language),
                prefixIcon: const Icon(Icons.person_outline_rounded),
              ),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Full name is required' : null,
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _fullNameBn,
              decoration: InputDecoration(
                labelText: L10n.t('full_name_bn', language),
                prefixIcon: const Icon(Icons.translate_rounded),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: L10n.t('phone', language),
                prefixIcon: const Icon(Icons.phone_outlined),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: L10n.t('email', language),
                prefixIcon: const Icon(Icons.mail_outline_rounded),
              ),
              validator: (v) {
                if (v != null && v.isNotEmpty && !v.contains('@')) {
                  return 'Enter a valid email';
                }
                return null;
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.md),
              InfoBanner(
                message: _error!,
                icon: Icons.error_outline_rounded,
                color: tokens.absent,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(L10n.t('save', language)),
            ),
          ],
        ),
      ),
    );
  }
}
