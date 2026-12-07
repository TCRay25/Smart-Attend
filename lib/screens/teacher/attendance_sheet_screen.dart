import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../../services/export_service.dart';
import '../common/widgets.dart';

class AttendanceSheetScreen extends StatefulWidget {
  const AttendanceSheetScreen({super.key, required this.course});

  final Course course;

  @override
  State<AttendanceSheetScreen> createState() => _AttendanceSheetScreenState();
}

class _AttendanceSheetScreenState extends State<AttendanceSheetScreen> {
  late Future<AttendanceSheet> _future;
  AttendanceSheet? _sheet;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<AttendanceSheet> _load() async {
    final sheet = await context.read<AppState>().repository.attendanceSheet(
      widget.course.id,
    );
    _sheet = sheet;
    return sheet;
  }

  Future<void> _export(ExportFormat format) async {
    final sheet = _sheet;
    if (sheet == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      await ExportService().share(
        sheet,
        format,
        context.read<AppState>().language,
      );
    } catch (error) {
      if (mounted) await showError(context, error);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _chooseExport() async {
    final format = await showModalBottomSheet<ExportFormat>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('CSV'),
              subtitle: const Text('Spreadsheet-friendly, opens anywhere'),
              onTap: () => Navigator.pop(context, ExportFormat.csv),
            ),
            ListTile(
              leading: const Icon(Icons.table_view_outlined),
              title: const Text('Excel'),
              subtitle: const Text('Formatted .xlsx workbook'),
              onTap: () => Navigator.pop(context, ExportFormat.xlsx),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: const Text('PDF'),
              subtitle: const Text('Printable landscape report'),
              onTap: () => Navigator.pop(context, ExportFormat.pdf),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (format != null) await _export(format);
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().language;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.course.code),
        actions: [
          IconButton(
            onPressed: _sheet == null || _exporting ? null : _chooseExport,
            tooltip: 'Export',
            icon: _exporting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.ios_share_rounded),
          ),
        ],
      ),
      body: FutureBuilder<AttendanceSheet>(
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
          final sheet = snapshot.data!;
          final atRisk = sheet.rows.where((row) => row.atRisk).length;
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
                      '${widget.course.departmentName} · ${widget.course.semesterName} · Section ${widget.course.section}',
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _Stat(
                            value: '${sheet.sessions.length}',
                            label: 'Sessions',
                          ),
                          _Stat(
                            value: '${sheet.rows.length}',
                            label: 'Students',
                          ),
                          _Stat(
                            value: '$atRisk',
                            label: 'At risk',
                            color: atRisk > 0 ? AppColors.absent : null,
                          ),
                          _Stat(
                            value: '${sheet.threshold}%',
                            label: L10n.t('threshold', language),
                          ),
                        ],
                      ),
                      if (sheet.rows.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        const Divider(height: 1),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          children: [
                            _Legend(
                              color: AppColors.present,
                              label: '${L10n.t('present', language)} (P)',
                            ),
                            _Legend(
                              color: AppColors.absent,
                              label: '${L10n.t('absent', language)} (A)',
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Rule: Score = (Present ÷ Total Sessions) × 100% · Target ≥ ${sheet.threshold}%',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (sheet.sessions.isEmpty)
                  const EmptyState(
                    icon: Icons.table_chart_outlined,
                    message: 'No completed sessions yet. Close a live session to build the sheet.',
                  )
                else
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowColor: WidgetStatePropertyAll(
                          AppColors.primary.withValues(alpha: 0.07),
                        ),
                        columnSpacing: 18,
                        horizontalMargin: 14,
                        columns: [
                          const DataColumn(label: Text('ID')),
                          const DataColumn(label: Text('Name')),
                          ...sheet.sessions.map(
                            (session) => DataColumn(
                              label: Text(
                                Fmt.shortDate(session.startsAt),
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ),
                          const DataColumn(label: Text('Total')),
                          const DataColumn(label: Text('P')),
                          const DataColumn(label: Text('A')),
                          const DataColumn(label: Text('Score %')),
                        ],
                        rows: sheet.rows.map((row) {
                          return DataRow(
                            cells: [
                              DataCell(
                                Text(
                                  row.studentCode,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              DataCell(
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 170,
                                  ),
                                  child: Text(
                                    row.name,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ),
                              ...sheet.sessions.map(
                                (session) => DataCell(
                                  _StatusCell(status: row.statuses[session.id]),
                                ),
                              ),
                              DataCell(Text('${sheet.sessions.length}')),
                              DataCell(Text('${row.presentCount}')),
                              DataCell(Text('${row.absentCount}')),
                              DataCell(
                                Text(
                                  Fmt.percent(row.percentage),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: row.atRisk
                                        ? AppColors.absent
                                        : AppColors.present,
                                  ),
                                ),
                              ),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                if (sheet.rows.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  InfoBanner(
                    message:
                        '$atRisk student(s) are below the ${sheet.threshold}% threshold. '
                        'Tap Export to share CSV, Excel or PDF.',
                    icon: Icons.info_outline_rounded,
                    color: atRisk > 0 ? AppColors.unknown : AppColors.present,
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.color});

  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: color ?? AppColors.primaryDark,
          ),
        ),
        Text(
          label,
          style: const TextStyle(color: AppColors.muted, fontSize: 11),
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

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
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}

class _StatusCell extends StatelessWidget {
  const _StatusCell({required this.status});

  final AttendanceStatus? status;

  @override
  Widget build(BuildContext context) {
    final color = statusColor(status);
    return Text(
      status?.shortLabel ?? '·',
      style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12),
    );
  }
}
