import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

class CourseStudentsScreen extends StatefulWidget {
  const CourseStudentsScreen({super.key, required this.course});

  final Course course;

  @override
  State<CourseStudentsScreen> createState() => _CourseStudentsScreenState();
}

class _CourseStudentsScreenState extends State<CourseStudentsScreen> {
  late Future<List<CourseEnrolledStudent>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<CourseEnrolledStudent>> _load() {
    return context
        .read<AppState>()
        .repository
        .teacherCourseStudents(widget.course.id);
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await _future;
  }

  Future<void> _openAddStudentSheet(AppLanguage lang) async {
    final idCtrl = TextEditingController();
    StudentLookupResult? preview;
    String? error;
    bool busy = false;

    final addedMessage = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setInner) {
          final tokens = context.tokens;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              18,
              20,
              MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  L10n.t('add_student', lang),
                  style: context.textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  '${widget.course.code} · ${widget.course.title}',
                  style: context.textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: idCtrl,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          labelText: L10n.t('student_id', lang),
                          hintText: L10n.t('student_id_hint', lang),
                          prefixIcon: const Icon(Icons.badge_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 48,
                      child: FilledButton.tonal(
                        onPressed: busy
                            ? null
                            : () async {
                                setInner(() {
                                  busy = true;
                                  error = null;
                                  preview = null;
                                });
                                try {
                                  final found = await context
                                      .read<AppState>()
                                      .repository
                                      .teacherFindStudent(idCtrl.text);
                                  setInner(() {
                                    preview = found;
                                    busy = false;
                                  });
                                } catch (e) {
                                  setInner(() {
                                    error = e.toString();
                                    busy = false;
                                  });
                                }
                              },
                        child: Text(L10n.t('lookup_student', lang)),
                      ),
                    ),
                  ],
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  InfoBanner(
                    message: error!,
                    icon: Icons.error_outline_rounded,
                    color: tokens.absent,
                  ),
                ],
                if (preview != null) ...[
                  const SizedBox(height: 14),
                  SectionCard(
                    padding: AppSpacing.cardCompact,
                    child: Row(
                      children: [
                        PersonAvatar(name: preview!.fullName, radius: 22),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                preview!.fullName,
                                style: context.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                [
                                  preview!.studentId,
                                  if (preview!.department.isNotEmpty)
                                    preview!.department,
                                  if (preview!.semester.isNotEmpty)
                                    preview!.semester,
                                ].join(' · '),
                                style: context.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: busy
                        ? null
                        : () async {
                            setInner(() {
                              busy = true;
                              error = null;
                            });
                            try {
                              final msg = await context
                                  .read<AppState>()
                                  .repository
                                  .teacherAddStudentToCourse(
                                    courseId: widget.course.id,
                                    studentId: preview!.studentId,
                                  );
                              if (context.mounted) Navigator.pop(context, msg);
                            } catch (e) {
                              setInner(() {
                                error = e.toString();
                                busy = false;
                              });
                            }
                          },
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                    label: Text(L10n.t('confirm_add_student', lang)),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
    idCtrl.dispose();
    if (addedMessage != null && mounted) {
      await _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(addedMessage)),
      );
    }
  }

  Future<void> _confirmRemove(
    CourseEnrolledStudent student,
    AppLanguage lang,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(L10n.t('confirm_remove_title', lang)),
        content: Text(
          '${student.fullName} (${student.studentCode}) — ${widget.course.code}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(L10n.t('cancel', lang)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.tokens.absent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(L10n.t('remove_student', lang)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<AppState>().repository.teacherRemoveStudentFromCourse(
        courseId: widget.course.id,
        studentId: student.studentId,
      );
      await _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${student.fullName} removed.')),
      );
    } catch (e) {
      if (mounted) await showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<AppState>().language;
    final tokens = context.tokens;
    final primary = context.colors.primary;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.course.code} · ${L10n.t('course_students', lang)}',
              style: context.textTheme.titleMedium,
            ),
            Text(widget.course.title, style: context.textTheme.labelSmall),
          ],
        ),
        actions: [
          IconButton(
            tooltip: L10n.t('add_student', lang),
            onPressed: () => _openAddStudentSheet(lang),
            icon: const Icon(Icons.person_add_alt_1_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddStudentSheet(lang),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(L10n.t('add_student', lang)),
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder<List<CourseEnrolledStudent>>(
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
            final students = snapshot.data ?? const [];
            if (students.isEmpty) {
              return ListView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  EmptyState(
                    icon: Icons.groups_outlined,
                    message: L10n.t('no_enrolled_students', lang),
                  ),
                ],
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
              itemCount: students.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, idx) {
                final s = students[idx];
                final pctColor = s.totalSessions > 0 && s.percentage < 75
                    ? tokens.absent
                    : tokens.present;
                return SectionCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      PersonAvatar(name: s.fullName, radius: 20),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.fullName,
                              style: context.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [
                                s.studentCode,
                                if (s.department.isNotEmpty) s.department,
                                if (s.semester.isNotEmpty) s.semester,
                              ].join(' · '),
                              style: context.textTheme.bodySmall,
                            ),
                            if (s.isManual) ...[
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.primarySoft,
                                  borderRadius: AppRadius.smAll,
                                ),
                                child: Text(
                                  L10n.t('retake_manual', lang),
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            Fmt.percent(s.percentage),
                            style: context.textTheme.titleSmall?.copyWith(
                              color: pctColor,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            '${s.presentCount}/${s.totalSessions}',
                            style: context.textTheme.labelSmall,
                          ),
                        ],
                      ),
                      if (s.canRemove)
                        PopupMenuButton<String>(
                          icon: const Icon(Icons.more_vert_rounded, size: 20),
                          onSelected: (val) {
                            if (val == 'remove') _confirmRemove(s, lang);
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'remove',
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.person_remove_outlined,
                                    size: 18,
                                    color: tokens.absent,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    L10n.t('remove_student', lang),
                                    style: TextStyle(color: tokens.absent),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
