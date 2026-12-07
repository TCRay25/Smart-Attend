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

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<CourseAttendanceSummary> _load() {
    return context.read<AppState>().repository.studentCourseSummary(
      widget.course.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().language;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.course.code),
        actions: const [AppMenu()],
      ),
      body: FutureBuilder<CourseAttendanceSummary>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return ErrorView(
              message: snapshot.error.toString(),
              onRetry: () => setState(() => _future = _load()),
            );
          }
          final summary = snapshot.data!;
          return RefreshIndicator(
            onRefresh: () async {
              setState(() => _future = _load());
              await _future;
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
              children: [
                SectionCard(
                  title: widget.course.title,
                  subtitle:
                      '${widget.course.schedule} · Room ${widget.course.room}',
                  child: Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            Fmt.percent(summary.percentage),
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: summary.atRisk
                                      ? AppColors.absent
                                      : AppColors.present,
                                ),
                          ),
                          const SizedBox(width: 8),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '/ ${summary.threshold}%',
                              style: const TextStyle(color: AppColors.muted),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: (summary.percentage / 100).clamp(0, 1),
                          minHeight: 9,
                          backgroundColor: AppColors.border,
                          color: summary.atRisk
                              ? AppColors.absent
                              : AppColors.present,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _Count(
                            value: summary.totalSessions,
                            label: 'Total',
                            color: AppColors.primary,
                          ),
                          _Count(
                            value: summary.presentCount,
                            label: L10n.t('present', language),
                            color: AppColors.present,
                          ),
                          _Count(
                            value: summary.absentCount,
                            label: L10n.t('absent', language),
                            color: AppColors.absent,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Score = (Present ÷ Total Sessions) × 100% · Target ≥ ${summary.threshold}%',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (summary.atRisk) ...[
                  const SizedBox(height: 12),
                  InfoBanner(
                    message:
                        'You are below the ${summary.threshold}% attendance threshold. '
                        'Contact your teacher if you have an excused absence.',
                    icon: Icons.warning_amber_rounded,
                    color: AppColors.absent,
                  ),
                ],
                const SizedBox(height: 20),
                Text(
                  L10n.t('attendance', language),
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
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
                          horizontal: 16,
                          vertical: 14,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(
                                  alpha: 0.08,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.event_available_outlined,
                                color: AppColors.primary,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    Fmt.date(session.startsAt),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    Fmt.time(session.startsAt),
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            StatusPill(
                              status: session.status,
                              label: session.status == null
                                  ? 'No record'
                                  : L10n.attendance(session.status!),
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
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(
          label,
          style: const TextStyle(color: AppColors.muted, fontSize: 12),
        ),
      ],
    );
  }
}
