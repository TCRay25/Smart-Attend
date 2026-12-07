import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../common/widgets.dart';

/// Month attendance calendar using two states only:
/// Blue ([AppColors.calendarPresent]) = Present,
/// Red ([AppColors.calendarAbsent]) = Absent.
class AttendanceCalendar extends StatefulWidget {
  const AttendanceCalendar({
    super.key,
    required this.sessions,
    required this.language,
    this.nowOverride,
  });

  final List<StudentSessionStatus> sessions;
  final AppLanguage language;

  /// Optional fixed reference timestamp for deterministic testing.
  final DateTime? nowOverride;

  @override
  State<AttendanceCalendar> createState() => _AttendanceCalendarState();
}

class _AttendanceCalendarState extends State<AttendanceCalendar> {
  static const _weekdaysEn = ['Sat', 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri'];
  static const _weekdaysBn = ['শনি', 'রবি', 'সোম', 'মঙ্গল', 'বুধ', 'বৃহ', 'শুক্র'];

  late DateTime _month;
  DateTime? _selectedDate;

  DateTime _toDhaka(DateTime dt) => dt.toUtc().add(const Duration(hours: 6));

  DateTime get _nowDhaka => _toDhaka(widget.nowOverride ?? DateTime.now());

  @override
  void initState() {
    super.initState();
    final now = _nowDhaka;
    _month = DateTime(now.year, now.month);
  }

  AttendanceStatus _normalizeStatus(AttendanceStatus? raw) {
    return raw == AttendanceStatus.present
        ? AttendanceStatus.present
        : AttendanceStatus.absent;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final primary = context.colors.primary;
    final lang = widget.language;
    final now = _nowDhaka;
    final currentMonthStart = DateTime(now.year, now.month);
    final canGoNext = _month.isBefore(currentMonthStart);

    // Group sessions by Asia/Dhaka calendar date (YYYY-MM-DD).
    final sessionsByDate = <DateTime, List<StudentSessionStatus>>{};
    var monthPresent = 0;
    var monthAbsent = 0;

    for (final s in widget.sessions) {
      final d = _toDhaka(s.startsAt);
      final key = DateTime(d.year, d.month, d.day);
      sessionsByDate.putIfAbsent(key, () => []).add(s);
      if (d.year == _month.year && d.month == _month.month) {
        if (_normalizeStatus(s.status) == AttendanceStatus.present) {
          monthPresent++;
        } else {
          monthAbsent++;
        }
      }
    }

    final firstOfMonth = DateTime(_month.year, _month.month, 1);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    // Saturday = 0, Sunday = 1, ..., Friday = 6 (Bangladesh standard week).
    final leadingDays = (firstOfMonth.weekday + 1) % 7;
    final totalCells = ((leadingDays + daysInMonth + 6) ~/ 7) * 7;
    final gridStart = firstOfMonth.subtract(Duration(days: leadingDays));

    final monthHeader = DateFormat('MMMM yyyy').format(_month);
    final weekdays = lang == AppLanguage.bn ? _weekdaysBn : _weekdaysEn;
    final monthSummary =
        '$monthPresent ${L10n.t('present', lang).toLowerCase()} · '
        '$monthAbsent ${L10n.t('absent', lang).toLowerCase()} '
        '${L10n.t('present_absent_month', lang)}';

    final selectedSessions = _selectedDate == null
        ? const <StudentSessionStatus>[]
        : (sessionsByDate[_selectedDate!] ?? const <StudentSessionStatus>[]);

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      monthHeader,
                      style: context.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      monthSummary,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: tokens.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: L10n.t('previous_month', lang),
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                onPressed: () => setState(() {
                  _month = DateTime(_month.year, _month.month - 1);
                  _selectedDate = null;
                }),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              IconButton(
                tooltip: L10n.t('next_month', lang),
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                onPressed: canGoNext
                    ? () => setState(() {
                        _month = DateTime(_month.year, _month.month + 1);
                        _selectedDate = null;
                      })
                    : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: weekdays
                .map(
                  (d) => Expanded(
                    child: Center(
                      child: Text(
                        d,
                        style: context.textTheme.labelSmall?.copyWith(
                          color: tokens.muted,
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
              final cellDate = DateTime(
                gridStart.year,
                gridStart.month,
                gridStart.day + idx,
              );
              final isCurrentMonth =
                  cellDate.year == _month.year &&
                  cellDate.month == _month.month;
              final dayList =
                  sessionsByDate[cellDate] ?? const <StudentSessionStatus>[];
              final hasClass = isCurrentMonth && dayList.isNotEmpty;
              final anyAbsent = dayList.any(
                (s) => _normalizeStatus(s.status) == AttendanceStatus.absent,
              );

              final isToday =
                  cellDate.year == now.year &&
                  cellDate.month == now.month &&
                  cellDate.day == now.day;
              final isSelected = _selectedDate == cellDate;

              final Color bgColor = !hasClass
                  ? Colors.transparent
                  : (anyAbsent
                        ? AppColors.calendarAbsent
                        : AppColors.calendarPresent);
              final Color textColor = hasClass ? Colors.white : tokens.muted;

              final semanticsLabel = !isCurrentMonth
                  ? DateFormat('d MMM').format(cellDate)
                  : '${DateFormat('d MMM').format(cellDate)}, '
                        '${!hasClass ? 'No class' : (anyAbsent ? L10n.t('absent', lang) : L10n.t('present', lang))}';

              return Semantics(
                button: hasClass,
                selected: isSelected,
                label: semanticsLabel,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 40,
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: hasClass
                          ? () => setState(() {
                              _selectedDate = isSelected ? null : cellDate;
                            })
                          : null,
                      child: Opacity(
                        opacity: isCurrentMonth ? 1.0 : 0.35,
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: bgColor,
                            borderRadius: BorderRadius.circular(10),
                            border: isToday
                                ? Border.all(color: primary, width: 2)
                                : (isSelected
                                      ? Border.all(color: tokens.ink, width: 1.5)
                                      : null),
                          ),
                          child: Text(
                            '${cellDate.day}',
                            style: context.textTheme.labelMedium?.copyWith(
                              color: textColor,
                              fontWeight: hasClass || isToday
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          // Strictly two-item legend: Blue square = Present, Red square = Absent.
          Row(
            children: [
              _LegendSquare(
                color: AppColors.calendarPresent,
                label: L10n.t('present', lang),
              ),
              const SizedBox(width: 18),
              _LegendSquare(
                color: AppColors.calendarAbsent,
                label: L10n.t('absent', lang),
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, -0.08),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: _selectedDate == null || selectedSessions.isEmpty
                  ? const SizedBox.shrink()
                  : Padding(
                      key: ValueKey(_selectedDate),
                      padding: const EdgeInsets.only(top: AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Divider(height: 1),
                          const SizedBox(height: 10),
                          Text(
                            Fmt.date(_selectedDate!),
                            style: context.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ...selectedSessions.map((s) {
                            final isPresent =
                                _normalizeStatus(s.status) ==
                                AttendanceStatus.present;
                            final pillColor = isPresent
                                ? AppColors.calendarPresent
                                : AppColors.calendarAbsent;
                            final statusLabel = isPresent
                                ? L10n.t('present', lang)
                                : L10n.t('absent', lang);
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.schedule_rounded,
                                    size: 16,
                                    color: tokens.muted,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      Fmt.time(_toDhaka(s.startsAt)),
                                      style: context.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  Container(
                                    padding: AppSpacing.pill,
                                    decoration: BoxDecoration(
                                      color: pillColor,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      statusLabel,
                                      style: context.textTheme.labelSmall
                                          ?.copyWith(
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
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendSquare extends StatelessWidget {
  const _LegendSquare({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: context.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
