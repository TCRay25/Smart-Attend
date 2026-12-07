import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/csv_parser.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

class AdminImportScreen extends StatefulWidget {
  const AdminImportScreen({super.key});

  @override
  State<AdminImportScreen> createState() => _AdminImportScreenState();
}

class _AdminImportScreenState extends State<AdminImportScreen> {
  late Future<RegistrationOptions> _options;
  String? _departmentId;
  String? _semesterId;
  String? _fileName;
  List<ParsedStudentId> _rows = const [];
  List<String> _parseErrors = const [];
  CsvImportResult? _result;
  bool _importing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _options = context.read<AppState>().repository.registrationOptions();
  }

  Future<void> _pickFile() async {
    setState(() => _error = null);
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'txt'],
      );
      if (picked.isEmpty) return;
      final file = picked.single;
      final bytes = await file.readAsBytes();
      final content = utf8.decode(bytes, allowMalformed: true);
      final parsed = StudentIdCsvParser.parse(content);
      if (!mounted) return;
      setState(() {
        _fileName = file.name;
        _rows = parsed.rows;
        _parseErrors = parsed.errors;
        _result = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _import() async {
    if (_rows.isEmpty) {
      setState(
        () => _error = 'Choose a CSV file with at least one student ID.',
      );
      return;
    }
    if (_departmentId == null || _semesterId == null) {
      setState(() => _error = 'Select department and semester first.');
      return;
    }
    setState(() {
      _importing = true;
      _error = null;
    });
    try {
      final result = await context.read<AppState>().importValidIds(
        departmentId: _departmentId!,
        semesterId: _semesterId!,
        rows: _rows,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _importing = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().language;
    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('import_csv', language))),
      body: FutureBuilder<RegistrationOptions>(
        future: _options,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return ErrorView(
              message: snapshot.error?.toString() ?? 'Could not load options.',
              onRetry: () => setState(() {
                _options = context
                    .read<AppState>()
                    .repository
                    .registrationOptions();
              }),
            );
          }
          final options = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            children: [
              const InfoBanner(
                message: 'Upload a CSV of pre-approved student IDs. Students who register with a matching ID are activated automatically; others still need manual approval.',
                icon: Icons.info_outline_rounded,
              ),
              const SizedBox(height: 14),
              SectionCard(
                title: '1. Choose the target group',
                child: Column(
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: _departmentId,
                      decoration: InputDecoration(
                        labelText: L10n.t('department', language),
                        prefixIcon: const Icon(Icons.account_tree_outlined),
                      ),
                      items: options.departments
                          .map(
                            (department) => DropdownMenuItem(
                              value: department.id,
                              child: Text(
                                '${department.code} · ${department.name}',
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (value) =>
                          setState(() => _departmentId = value),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _semesterId,
                      decoration: InputDecoration(
                        labelText: L10n.t('semester', language),
                        prefixIcon: const Icon(Icons.layers_outlined),
                      ),
                      items: options.semesters
                          .map(
                            (semester) => DropdownMenuItem(
                              value: semester.id,
                              child: Text(semester.name),
                            ),
                          )
                          .toList(),
                      onChanged: (value) => setState(() => _semesterId = value),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SectionCard(
                title: '2. Upload CSV',
                subtitle: 'Accepted: .csv or .txt',
                child: Column(
                  children: [
                    InfoBanner(
                      message: 'Header example: student_id,name,session. A plain list with one ID per line also works.',
                      icon: Icons.description_outlined,
                      color: AppColors.primary,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _pickFile,
                      icon: const Icon(Icons.upload_file_outlined),
                      label: Text(
                        _fileName == null ? 'Choose CSV file' : _fileName!,
                      ),
                    ),
                    if (_rows.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Text(
                            '${_rows.length} unique ID(s) found',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const Spacer(),
                          if (_parseErrors.isNotEmpty)
                            Text(
                              '${_parseErrors.length} issue(s)',
                              style: const TextStyle(color: AppColors.absent),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ..._rows
                          .take(8)
                          .map(
                            (row) => ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(
                                Icons.badge_outlined,
                                size: 20,
                              ),
                              title: Text(row.studentId),
                              subtitle: Text(
                                [
                                  if (row.fullName.isNotEmpty) row.fullName,
                                  if (row.sessionLabel.isNotEmpty)
                                    row.sessionLabel,
                                ].join(' · '),
                              ),
                            ),
                          ),
                      if (_rows.length > 8)
                        Text(
                          '…and ${_rows.length - 8} more',
                          style: const TextStyle(color: AppColors.muted),
                        ),
                      if (_parseErrors.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        InfoBanner(
                          message: _parseErrors.take(3).join('\n'),
                          icon: Icons.warning_amber_rounded,
                          color: AppColors.unknown,
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                InfoBanner(
                  message: _error!,
                  icon: Icons.error_outline_rounded,
                  color: AppColors.absent,
                ),
              ],
              if (_result != null) ...[
                const SizedBox(height: 14),
                InfoBanner(
                  message:
                      'Inserted ${_result!.inserted}, updated ${_result!.updated}, skipped ${_result!.skipped}.'
                      '${_result!.errors.isEmpty ? '' : '\n${_result!.errors.take(3).join('\n')}'}',
                  icon: Icons.check_circle_outline_rounded,
                  color: AppColors.present,
                ),
              ],
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _importing ? null : _import,
                icon: _importing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.cloud_upload_outlined),
                label: Text(
                  _importing ? 'Importing…' : L10n.t('import_csv', language),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
