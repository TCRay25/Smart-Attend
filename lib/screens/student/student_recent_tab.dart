import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../common/widgets.dart';

class StudentRecentTab extends StatelessWidget {
  const StudentRecentTab({
    super.key,
    required this.items,
    required this.language,
    required this.onRefresh,
    this.nowOverride,
  });

  final List<StudentTodayItem> items;
  final AppLanguage language;
  final Future<void> Function() onRefresh;
  final DateTime? nowOverride;

  String _toBanglaDigits(String input) {
    const en = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
    const bn = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
    var out = input;
    for (var i = 0; i < 10; i++) {
      out = out.replaceAll(en[i], bn[i]);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final now = nowOverride ?? DateTime.now();
    final dateText = language == AppLanguage.bn
        ? _toBanglaDigits(Fmt.date(now))
        : Fmt.date(now);

    final presentCount = items
        .where((i) => !i.isOpen && i.studentStatus == AttendanceStatus.present)
        .length;
    final absentCount = items
        .where((i) => !i.isOpen && i.studentStatus != AttendanceStatus.present)
        .length;

    // Keep open sessions pinned at the top, newest first within each group.
    final sorted = [...items]
      ..sort((a, b) {
        if (a.isOpen != b.isOpen) return a.isOpen ? -1 : 1;
        return b.startsAt.compareTo(a.startsAt);
      });

    final summaryText = language == AppLanguage.bn
        ? '${_toBanglaDigits('$presentCount')} ${L10n.t('present', language)} · '
              '${_toBanglaDigits('$absentCount')} ${L10n.t('absent', language)} '
              '${L10n.t('today_word', language)}'
        : '$presentCount ${L10n.t('present', language).toLowerCase()} · '
              '$absentCount ${L10n.t('absent', language).toLowerCase()} '
              '${L10n.t('today_word', language)}';

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(dateText, style: context.textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      summaryText,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: tokens.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (sorted.isEmpty)
            EmptyState(
              icon: Icons.notifications_none_rounded,
              message: L10n.t('no_classes_today', language),
            )
          else
            ...sorted.map((item) => _RecentItemCard(item: item, language: language)),
        ],
      ),
    );
  }
}

class _RecentItemCard extends StatelessWidget {
  const _RecentItemCard({required this.item, required this.language});

  final StudentTodayItem item;
  final AppLanguage language;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final courseLabel = item.courseTitle.isNotEmpty
        ? '${item.courseCode} · ${item.courseTitle}'
        : item.courseCode;
    final classTime = Fmt.time(item.startsAt);

    late final IconData icon;
    late final Color iconColor;
    late final Color? cardBorderColor;
    late final String statusLine;
    String? hintLine;

    if (item.isOpen) {
      if (item.detected) {
        icon = Icons.sensors_rounded;
        iconColor = AppColors.calendarPresent;
        cardBorderColor = AppColors.calendarPresent;
        statusLine = language == AppLanguage.bn
            ? 'আপনাকে ক্লাসে শনাক্ত করা হয়েছে - ${item.courseCode}। ক্লাস শেষ হলে উপস্থিতি চিহ্নিত হবে।'
            : 'You are detected in class - ${item.courseCode}. You will be marked Present when the class ends.';
      } else {
        icon = Icons.hourglass_top_rounded;
        iconColor = tokens.muted;
        cardBorderColor = null;
        statusLine = language == AppLanguage.bn
            ? 'ক্লাস চলছে - ${item.courseCode}। এখনো শনাক্ত করা হয়নি।'
            : 'Class in progress - ${item.courseCode}. Not detected yet.';
        hintLine = L10n.t('open_checkin_hint', language);
      }
    } else if (item.studentStatus == AttendanceStatus.present) {
      final markedTime = Fmt.time(item.markedAt ?? item.startsAt);
      icon = Icons.check_circle_rounded;
      iconColor = AppColors.calendarPresent;
      cardBorderColor = null;
      statusLine = language == AppLanguage.bn
          ? 'আপনি $markedTime-এ ${item.courseCode} ক্লাসে উপস্থিত চিহ্নিত হয়েছেন'
          : 'You were marked Present in ${item.courseCode} at $markedTime';
    } else {
      icon = Icons.cancel_rounded;
      iconColor = AppColors.calendarAbsent;
      cardBorderColor = null;
      statusLine = language == AppLanguage.bn
          ? 'আপনি ${item.courseCode} ক্লাসে অনুপস্থিত চিহ্নিত হয়েছেন'
          : 'You were marked Absent in ${item.courseCode}';
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.lgAll,
          side: BorderSide(
            color: cardBorderColor ?? tokens.border,
            width: cardBorderColor != null ? 1.5 : 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: AppRadius.mdAll,
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            courseLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (item.isOpen) ...[
                          const SizedBox(width: 6),
                          _PulsingDot(color: iconColor),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      classTime,
                      style: context.textTheme.labelSmall?.copyWith(
                        color: tokens.muted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      statusLine,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: tokens.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (hintLine != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        hintLine,
                        style: context.textTheme.labelSmall?.copyWith(
                          color: context.colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PulsingDot extends StatefulWidget {
  const _PulsingDot({required this.color});

  final Color color;

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.35, end: 1.0).animate(_controller),
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: widget.color,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
