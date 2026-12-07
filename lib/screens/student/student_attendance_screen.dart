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
  late Future<_AttendancePageData> _future;
  late DateTime _calendarMonth;
  DateTime? _selectedDate;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _calendarMonth = DateTime(now.year, now.month);
    _selectedDate = DateTime(now.year, now.month, now.day);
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
                                  color: AppColors.calendarPresent,
                                ),
                                _Count(
                                  value: summary.absentCount,
                                  label: L10n.t('absent', language),
                                  color: AppColors.calendarAbsent,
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
                _AttendanceCalendarCard(
                  month: _calendarMonth,
                  selectedDate: _selectedDate,
                  sessions: records,
                  language: language,
                  onChangeMonth: (next) => setState(() {
                    _calendarMonth = next;
                    _selectedDate = null;
                  }),
                  onSelectDate: (date) => setState(() => _selectedDate = date),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  L10n.t('attendance_history', language),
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
                                        ? AppColors.calendarPresent
                                        : AppColors.calendarAbsent)
                                    .withValues(alpha: 0.12),
                                borderRadius: AppRadius.mdAll,
                              ),
                              child: Icon(
                                session.status == AttendanceStatus.present
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.cancel_outlined,
                                color: session.status == AttendanceStatus.present
                                    ? AppColors.calendarPresent
                                    : AppColors.calendarAbsent,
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

class _AttendanceCalendarCard extends StatelessWidget {
  const _AttendanceCalendarCard({
    required this.month,
    required this.selectedDate,
    required this.sessions,
    required this.language,
    required this.onChangeMonth,
    required this.onSelectDate,
  });

  final DateTime month;
  final DateTime? selectedDate;
  final List<StudentSessionStatus> sessions;
  final AppLanguage language;
  final ValueChanged<DateTime> onChangeMonth;
  final ValueChanged<DateTime> onSelectDate;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final now = DateTime.now();

    // Group sessions by day of the displayed month
    final sessionsByDay = <int, List<StudentSessionStatus>>{};
    for (final s in sessions) {
      if (s.startsAt.year == month.year && s.startsAt.month == month.month) {
        sessionsByDay.putIfAbsent(s.startsAt.day, () => []).add(s);
      }
    }

    final firstDay = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadingBlanks = firstDay.weekday % 7; // Sunday = 0
    final totalCells = leadingBlanks + daysInMonth;
    const monthNames = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];

    final selectedDaySessions =
        (selectedDate != null &&
            selectedDate!.year == month.year &&
            selectedDate!.month == month.month)
        ? (sessionsByDay[selectedDate!.day] ?? const <StudentSessionStatus>[])
        : const <StudentSessionStatus>[];

    return SectionCard(
      title: L10n.t('attendance_calendar', language),
      subtitle: L10n.t('tap_date_hint', language),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const ['S', 'M', 'T', 'W', 'T', 'F', 'S']
                .map(
                  (d) => Expanded(
                    child: Center(
                      child: Text(
                        d,
                        style: const TextStyle(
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
              final date = DateTime(month.year, month.month, day);
              final dayList = sessionsByDay[day] ?? const [];
              final hasClass = dayList.isNotEmpty;
              // Multiple sessions on a day: RED if any session is absent, else BLUE.
              final anyAbsent = dayList.any(
                (s) => s.status != AttendanceStatus.present,
              );
              final isToday =
                  date.year == now.year &&
                  date.month == now.month &&
                  date.day == now.day;
              final isSelected =
                  selectedDate != null &&
                  selectedDate!.year == date.year &&
                  selectedDate!.month == date.month &&
                  selectedDate!.day == date.day;

              final bgColor = !hasClass
                  ? tokens.surfaceSubtle
                  : (anyAbsent
                        ? AppColors.calendarAbsent
                        : AppColors.calendarPresent);
              final textColor = hasClass ? Colors.white : tokens.muted;

              return GestureDetector(
                onTap: () => onSelectDate(date),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: AppRadius.smAll,
                    border: Border.all(
                      color: isSelected
                          ? context.colors.primary
                          : (isToday ? tokens.ink : tokens.border),
                      width: isSelected ? 2.2 : (isToday ? 1.8 : 1),
                    ),
                  ),
                  child: Text(
                    '$day',
                    style: context.textTheme.labelSmall?.copyWith(
                      color: textColor,
                      fontWeight: hasClass || isToday
                          ? FontWeight.w800
                          : FontWeight.w500,
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          // Strictly two-state legend: Blue = Present, Red = Absent
          Row(
            children: [
              _LegendDot(
                color: AppColors.calendarPresent,
                label: L10n.t('present', language),
              ),
              const SizedBox(width: 16),
              _LegendDot(
                color: AppColors.calendarAbsent,
                label: L10n.t('absent', language),
              ),
            ],
          ),
          if (selectedDate != null) ...[
            const SizedBox(height: AppSpacing.md),
            const Divider(height: 1),
            const SizedBox(height: 10),
            Text(
              Fmt.date(selectedDate!),
              style: context.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            if (selectedDaySessions.isEmpty)
              Text(
                L10n.t('no_classes_on_day', language),
                style: context.textTheme.bodySmall,
              )
            else
              ...selectedDaySessions.map((s) {
                final isPresent = s.status == AttendanceStatus.present;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isPresent
                              ? AppColors.calendarPresent
                              : AppColors.calendarAbsent,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          Fmt.time(s.startsAt),
                          style: context.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Container(
                        padding: AppSpacing.pill,
                        decoration: BoxDecoration(
                          color: isPresent
                              ? AppColors.calendarPresent
                              : AppColors.calendarAbsent,
                          borderRadius: AppRadius.smAll,
                        ),
                        child: Text(
                          L10n.attendance(
                            isPresent
                                ? AttendanceStatus.present
                                : AttendanceStatus.absent,
                          ),
                          style: context.textTheme.labelSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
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
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: context.textTheme.labelMedium),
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
