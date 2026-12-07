import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';
import 'attendance_calendar.dart';

class StudentAttendanceScreen extends StatefulWidget {
  const StudentAttendanceScreen({super.key, required this.course});

  final Course course;

  @override
  State<StudentAttendanceScreen> createState() =>
      _StudentAttendanceScreenState();
}

class _StudentAttendanceScreenState extends State<StudentAttendanceScreen> {
  late Future<_AttendancePageData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_AttendancePageData> _load() async {
    final repo = context.read<AppState>().repository;
    final summary = await repo.studentCourseSummary(widget.course.id);
    List<StudentSessionStatus> records;
    try {
      records = await repo.studentCourseRecords(widget.course.id);
      if (records.isEmpty && summary.sessions.isNotEmpty) {
        records = summary.sessions;
      }
    } catch (_) {
      records = summary.sessions;
    }
    return _AttendancePageData(summary: summary, records: records);
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().language;
    final tokens = context.tokens;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.course.code),
        actions: const [AppMenu()],
      ),
      body: FutureBuilder<_AttendancePageData>(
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
          final summary = data.summary;
          final records = data.records;
          final ringColor = summary.examEligible
              ? tokens.present
              : tokens.absent;

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
              children: [
                SectionCard(
                  title: widget.course.title,
                  subtitle: widget.course.schedule.isNotEmpty
                      ? widget.course.schedule
                      : widget.course.code,
                  trailing: Container(
                    padding: AppSpacing.pill,
                    decoration: BoxDecoration(
                      color: summary.examEligible
                          ? tokens.presentSoft
                          : tokens.absentSoft,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      summary.examEligible
                          ? L10n.t('exam_eligible', language)
                          : L10n.t('exam_ineligible', language),
                      style: context.textTheme.labelSmall?.copyWith(
                        color: ringColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 96,
                        height: 96,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox(
                              width: 92,
                              height: 92,
                              child: CircularProgressIndicator(
                                value: (summary.percentage / 100).clamp(
                                  0.0,
                                  1.0,
                                ),
                                strokeWidth: 9,
                                backgroundColor: tokens.border,
                                color: ringColor,
                                strokeCap: StrokeCap.round,
                              ),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  Fmt.percent(summary.percentage),
                                  style: context.textTheme.titleLarge?.copyWith(
                                    color: ringColor,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  '/ ${summary.threshold}%',
                                  style: context.textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _Count(
                                  value: summary.totalSessions,
                                  label: 'Total',
                                  color: context.colors.primary,
                                ),
                                _Count(
                                  value: summary.presentCount,
                                  label: L10n.t('present', language),
                                  color: tokens.present,
                                ),
                                _Count(
                                  value: summary.absentCount,
                                  label: L10n.t('absent', language),
                                  color: tokens.absent,
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: summary.examEligible
                                    ? tokens.primarySoft
                                    : tokens.absentSoft,
                                borderRadius: AppRadius.smAll,
                              ),
                              child: Text(
                                summary.examEligible
                                    ? '${L10n.t('safe_misses', language)}: ${summary.safeMissesRemaining}'
                                    : '${L10n.t('classes_needed', language)}: ${summary.classesNeededForEligibility}',
                                style: context.textTheme.labelMedium?.copyWith(
                                  color: summary.examEligible
                                      ? context.colors.primary
                                      : tokens.absent,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                AttendanceCalendar(
                  sessions: records,
                  language: language,
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  L10n.t('history', language),
                  style: context.textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                if (records.isEmpty)
                  const EmptyState(
                    icon: Icons.event_note_outlined,
                    message: 'No completed sessions yet.',
                  )
                else
                  ...records.reversed.map(
                    (session) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SectionCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: (session.status == AttendanceStatus.present
                                        ? tokens.present
                                        : tokens.absent)
                                    .withValues(alpha: 0.12),
                                borderRadius: AppRadius.mdAll,
                              ),
                              child: Icon(
                                session.status == AttendanceStatus.present
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.cancel_outlined,
                                color: session.status == AttendanceStatus.present
                                    ? tokens.present
                                    : tokens.absent,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${Fmt.date(session.startsAt)} · ${Fmt.time(session.startsAt)}',
                                    style: context.textTheme.titleSmall,
                                  ),
                                  if (session.method.isNotEmpty)
                                    Text(
                                      session.method.replaceAll('_', ' '),
                                      style: context.textTheme.bodySmall,
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            StatusPill(
                              status: session.status ?? AttendanceStatus.absent,
                              label: L10n.attendance(
                                session.status ?? AttendanceStatus.absent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _AttendancePageData {
  const _AttendancePageData({required this.summary, required this.records});

  final CourseAttendanceSummary summary;
  final List<StudentSessionStatus> records;
}

class _Count extends StatelessWidget {
  const _Count({required this.value, required this.label, required this.color});

  final int value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          '$value',
          style: context.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(label, style: context.textTheme.labelSmall),
      ],
    );
  }
}
