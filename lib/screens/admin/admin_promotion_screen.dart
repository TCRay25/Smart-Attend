import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

class AdminPromotionScreen extends StatefulWidget {
  const AdminPromotionScreen({super.key});

  @override
  State<AdminPromotionScreen> createState() => _AdminPromotionScreenState();
}

class _AdminPromotionScreenState extends State<AdminPromotionScreen> {
  late Future<RegistrationOptions> _options;
  String? _departmentId;
  String? _fromId;
  String? _toId;
  PromotionPreview? _preview;
  int? _promoted;
  bool _working = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _options = context.read<AppState>().repository.registrationOptions();
  }

  Future<void> _previewPromotion() async {
    if (_departmentId == null || _fromId == null || _toId == null) {
      setState(() => _error = 'Select department and both semesters.');
      return;
    }
    if (_fromId == _toId) {
      setState(() => _error = 'From and to semesters must be different.');
      return;
    }
    setState(() {
      _working = true;
      _error = null;
      _promoted = null;
    });
    try {
      final preview = await context
          .read<AppState>()
          .repository
          .previewPromotion(
            departmentId: _departmentId!,
            fromSemesterId: _fromId!,
            toSemesterId: _toId!,
          );
      if (!mounted) return;
      setState(() {
        _preview = preview;
        _working = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _promote() async {
    final preview = _preview;
    if (preview == null || preview.count == 0) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Promote ${preview.count} student(s)?'),
        content: const Text(
          'This updates current semester only. Historical course enrollments and attendance remain unchanged.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Promote'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!mounted) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final count = await context.read<AppState>().repository.promoteStudents(
        departmentId: _departmentId!,
        fromSemesterId: _fromId!,
        toSemesterId: _toId!,
      );
      if (!mounted) return;
      setState(() {
        _working = false;
        _promoted = count;
        _preview = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().language;
    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('promotion', language))),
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
                message: 'Promotion changes each student\'s current semester. Old courses stay attached to the semester they were created for.',
                icon: Icons.info_outline_rounded,
              ),
              const SizedBox(height: 14),
              SectionCard(
                title: 'Promotion range',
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
                              child: Text(department.code),
                            ),
                          )
                          .toList(),
                      onChanged: (value) => setState(() {
                        _departmentId = value;
                        _preview = null;
                        _promoted = null;
                      }),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _fromId,
                      decoration: InputDecoration(
                        labelText: L10n.t('from_semester', language),
                        prefixIcon: const Icon(Icons.login_rounded),
                      ),
                      items: options.semesters
                          .map(
                            (semester) => DropdownMenuItem(
                              value: semester.id,
                              child: Text(semester.name),
                            ),
                          )
                          .toList(),
                      onChanged: (value) => setState(() {
                        _fromId = value;
                        _preview = null;
                        _promoted = null;
                      }),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _toId,
                      decoration: InputDecoration(
                        labelText: L10n.t('to_semester', language),
                        prefixIcon: const Icon(Icons.logout_rounded),
                      ),
                      items: options.semesters
                          .map(
                            (semester) => DropdownMenuItem(
                              value: semester.id,
                              child: Text(semester.name),
                            ),
                          )
                          .toList(),
                      onChanged: (value) => setState(() {
                        _toId = value;
                        _preview = null;
                        _promoted = null;
                      }),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.tonalIcon(
                      onPressed: _working ? null : _previewPromotion,
                      icon: _working
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.preview_outlined),
                      label: Text(L10n.t('preview', language)),
                    ),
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
              if (_promoted != null) ...[
                const SizedBox(height: 14),
                InfoBanner(
                  message: 'Promoted $_promoted student(s) successfully.',
                  icon: Icons.check_circle_outline_rounded,
                  color: AppColors.present,
                ),
              ],
              if (_preview != null) ...[
                const SizedBox(height: 16),
                SectionCard(
                  title: '${_preview!.count} student(s) will move',
                  subtitle: 'Review before confirming',
                  child: _preview!.items.isEmpty
                      ? const EmptyState(
                          icon: Icons.people_outline_rounded,
                          message: 'No students match this range.',
                        )
                      : Column(
                          children: [
                            ..._preview!.items
                                .take(25)
                                .map(
                                  (item) => ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: PersonAvatar(
                                      name: item.name,
                                      radius: 16,
                                    ),
                                    title: Text(item.name),
                                    subtitle: Text(item.studentId),
                                    trailing: Text(item.currentSemester),
                                  ),
                                ),
                            if (_preview!.items.length > 25)
                              Text(
                                '…and ${_preview!.items.length - 25} more',
                                style: const TextStyle(color: AppColors.muted),
                              ),
                            const SizedBox(height: 10),
                            FilledButton.icon(
                              onPressed: _working ? null : _promote,
                              icon: const Icon(Icons.trending_up_rounded),
                              label: Text(L10n.t('promote', language)),
                            ),
                          ],
                        ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
