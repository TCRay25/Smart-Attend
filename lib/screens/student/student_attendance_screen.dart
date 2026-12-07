import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

class StudentAttendanceScreen extends StatefulWidget {
  const StudentAttendanceScreen({super.key, required this.course});

  final Course course;

  @override
  State<StudentAttendanceScreen> createState() =>
      _StudentAttendanceScreenState();
}

class _StudentAttendanceScreenState extends State<StudentAttendanceScreen> {
  late Future<CourseAttendanceSummary> _future;
  late DateTime _calendarMonth;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _calendarMonth = DateTime(now.year, now.month);
    _future = _load();
  }

  Future<CourseAttendanceSummary> _load() {
    return context.read<AppState>().repository.studentCourseSummary(
      widget.course.id,
    );
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await _future;
  }

  Future<void> _openAppealDialog(
    StudentSessionStatus session,
    AppLanguage language,
  ) async {
    final ctrl = TextEditingController();
    String? dialogError;
    final submitted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setInner) => AlertDialog(
          title: Text(L10n.t('appeal_absence', language)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${Fmt.date(session.startsAt)} · ${Fmt.time(session.startsAt)}',
                style: context.textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: ctrl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: L10n.t('override_reason', language),
                  hintText: 'Medical leave, network/GPS issue, etc.',
                ),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: AppSpacing.sm),
                InfoBanner(
                  message: dialogError!,
                  icon: Icons.error_outline_rounded,
                  color: context.tokens.absent,
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(L10n.t('cancel', language)),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await context
                      .read<AppState>()
                      .repository
                      .submitAttendanceAppeal(
                        sessionId: session.sessionId,
                        reason: ctrl.text,
                      );
                  if (context.mounted) Navigator.pop(context, true);
                } catch (e) {
                  setInner(() => dialogError = e.toString());
                }
              },
              child: Text(L10n.t('appeal', language)),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (submitted == true && mounted) {
      await _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.t('appeal_submitted', language))),
      );
    }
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
      body: FutureBuilder<CourseAttendanceSummary>(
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
          final summary = snapshot.data!;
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
                  child: Column(
                    children: [
                      Row(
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
                                      style: context.textTheme.titleLarge
                                          ?.copyWith(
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
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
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
                                    style: context.textTheme.labelMedium
                                        ?.copyWith(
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
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                _AttendanceCalendarCard(
                  month: _calendarMonth,
                  sessions: summary.sessions,
                  language: language,
                  onChangeMonth: (next) => setState(() => _calendarMonth = next),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  L10n.t('attendance_history', language),
                  style: context.textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                if (summary.sessions.isEmpty)
                  const EmptyState(
                    icon: Icons.event_note_outlined,
                    message: 'No completed sessions yet.',
                  )
                else
                  ...summary.sessions.reversed.map(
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
                                color: statusColor(
                                  session.status,
                                ).withValues(alpha: 0.12),
                                borderRadius: AppRadius.mdAll,
                              ),
                              child: Icon(
                                Icons.event_available_outlined,
                                color: statusColor(session.status),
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
                                  if (session.appealReason != null &&
                                      session.appealReason!.isNotEmpty)
                                    Text(
                                      'Appeal: ${session.appealReason}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.textTheme.labelSmall
                                          ?.copyWith(
                                            color: context.colors.primary,
                                          ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                StatusPill(
                                  status: session.status,
                                  label: session.status == null
                                      ? '—'
                                      : L10n.attendance(session.status!),
                                ),
                                if (session.status ==
                                    AttendanceStatus.absent) ...[
                                  const SizedBox(height: 4),
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      minimumSize: Size.zero,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: () =>
                                        _openAppealDialog(session, language),
                                    child: Text(L10n.t('appeal', language)),
                                  ),
                                ],
                              ],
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

class _AttendanceCalendarCard extends StatelessWidget {
  const _AttendanceCalendarCard({
    required this.month,
    required this.sessions,
    required this.language,
    required this.onChangeMonth,
  });

  final DateTime month;
  final List<StudentSessionStatus> sessions;
  final AppLanguage language;
  final ValueChanged<DateTime> onChangeMonth;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final byDay = <int, AttendanceStatus>{};
    for (final s in sessions) {
      if (s.startsAt.year == month.year &&
          s.startsAt.month == month.month &&
          s.status != null) {
        byDay[s.startsAt.day] = s.status!;
      }
    }

    final firstDay = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadingBlanks = firstDay.weekday % 7; // Sunday = 0
    final totalCells = leadingBlanks + daysInMonth;
    final monthNames = const [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];

    return SectionCard(
      title: L10n.t('attendance_calendar', language),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () =>
                onChangeMonth(DateTime(month.year, month.month - 1)),
            icon: const Icon(Icons.chevron_left_rounded, size: 20),
          ),
          Text(
            '${monthNames[month.month - 1]} ${month.year}',
            style: context.textTheme.labelLarge,
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () =>
                onChangeMonth(DateTime(month.year, month.month + 1)),
            icon: const Icon(Icons.chevron_right_rounded, size: 20),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: const ['S', 'M', 'T', 'W', 'T', 'F', 'S']
                .map(
                  (d) => Expanded(
                    child: Center(
                      child: Text(
                        d,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: AppSpacing.sm),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
            ),
            itemCount: totalCells,
            itemBuilder: (context, idx) {
              if (idx < leadingBlanks) return const SizedBox.shrink();
              final day = idx - leadingBlanks + 1;
              final status = byDay[day];
              final color = status == null ? null : statusColor(status);
              return Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color != null
                      ? color.withValues(alpha: 0.16)
                      : tokens.surfaceSubtle,
                  borderRadius: AppRadius.smAll,
                  border: Border.all(
                    color: color ?? tokens.border,
                    width: color != null ? 1.4 : 1,
                  ),
                ),
                child: Text(
                  '$day',
                  style: context.textTheme.labelSmall?.copyWith(
                    color: color ?? tokens.muted,
                    fontWeight: color != null ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            children: [
              _LegendDot(
                color: tokens.present,
                label: L10n.t('present', language),
              ),
              _LegendDot(
                color: tokens.absent,
                label: L10n.t('absent', language),
              ),
              _LegendDot(
                color: tokens.unknown,
                label: L10n.t('late', language),
              ),
              _LegendDot(
                color: context.colors.secondary,
                label: L10n.t('excused', language),
              ),
              _LegendDot(
                color: context.colors.primary,
                label: L10n.t('under_review', language),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: context.textTheme.labelSmall),
      ],
    );
  }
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
