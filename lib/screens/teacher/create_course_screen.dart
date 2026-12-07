import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

class CreateCourseScreen extends StatefulWidget {
  const CreateCourseScreen({super.key});

  @override
  State<CreateCourseScreen> createState() => _CreateCourseScreenState();
}

class _CreateCourseScreenState extends State<CreateCourseScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _title = TextEditingController();
  final _section = TextEditingController(text: 'A');
  final _room = TextEditingController();
  final _schedule = TextEditingController();
  String? _departmentId;
  String? _semesterId;
  String? _termId;
  String? _roomId;
  bool _saving = false;
  String? _error;
  late Future<({RegistrationOptions options, List<Room> rooms})> _future;

  @override
  void initState() {
    super.initState();
    final user = context.read<AppState>().user;
    _departmentId = user?.departmentId;
    _future = _load();
  }

  Future<({RegistrationOptions options, List<Room> rooms})> _load() async {
    final repo = context.read<AppState>().repository;
    final options = await repo.registrationOptions();
    final rooms = await repo.rooms();
    return (options: options, rooms: rooms);
  }

  @override
  void dispose() {
    _code.dispose();
    _title.dispose();
    _section.dispose();
    _room.dispose();
    _schedule.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_departmentId == null || _semesterId == null || _termId == null) {
      setState(() => _error = 'Select department, semester and term.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final course = await context.read<AppState>().repository.createCourse(
        code: _code.text,
        title: _title.text,
        departmentId: _departmentId!,
        semesterId: _semesterId!,
        termId: _termId!,
        section: _section.text,
        room: _room.text,
        schedule: _schedule.text,
        roomId: _roomId,
      );
      if (!mounted) return;
      Navigator.of(context).pop(course);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().language;
    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('create_course', language))),
      body: FutureBuilder<({RegistrationOptions options, List<Room> rooms})>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return ErrorView(
              message: snapshot.error?.toString() ?? 'Could not load options.',
              onRetry: () => setState(() => _future = _load()),
            );
          }
          final options = snapshot.data!.options;
          final rooms = snapshot.data!.rooms;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: _code,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: L10n.t('course_code', language),
                      hintText: 'CSE-3101',
                      prefixIcon: const Icon(Icons.tag_rounded),
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a course code'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _title,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: L10n.t('course_title', language),
                      prefixIcon: const Icon(Icons.menu_book_outlined),
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a course title'
                        : null,
                  ),
                  const SizedBox(height: 12),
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
                    onChanged: (value) => setState(() => _departmentId = value),
                    validator: (value) =>
                        value == null ? 'Select a department' : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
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
                          onChanged: (value) =>
                              setState(() => _semesterId = value),
                          validator: (value) =>
                              value == null ? 'Required' : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _termId,
                          decoration: InputDecoration(
                            labelText: L10n.t('term', language),
                            prefixIcon: const Icon(Icons.date_range_outlined),
                          ),
                          items: options.terms
                              .map(
                                (term) => DropdownMenuItem(
                                  value: term.id,
                                  child: Text(term.name),
                                ),
                              )
                              .toList(),
                          onChanged: (value) => setState(() => _termId = value),
                          validator: (value) =>
                              value == null ? 'Required' : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _section,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: L10n.t('section', language),
                            prefixIcon: const Icon(Icons.groups_2_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: rooms.isNotEmpty
                            ? DropdownButtonFormField<String>(
                                initialValue: _roomId,
                                decoration: InputDecoration(
                                  labelText: L10n.t('room', language),
                                  prefixIcon: const Icon(
                                    Icons.meeting_room_outlined,
                                  ),
                                ),
                                items: rooms
                                    .map(
                                      (r) => DropdownMenuItem(
                                        value: r.id,
                                        child: Text('Room ${r.code}'),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) {
                                  setState(() {
                                    _roomId = v;
                                    final matched = rooms.firstWhere(
                                      (r) => r.id == v,
                                    );
                                    _room.text = matched.code;
                                  });
                                },
                              )
                            : TextFormField(
                                controller: _room,
                                textInputAction: TextInputAction.next,
                                decoration: InputDecoration(
                                  labelText: L10n.t('room', language),
                                  prefixIcon: const Icon(
                                    Icons.meeting_room_outlined,
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _schedule,
                    decoration: InputDecoration(
                      labelText: L10n.t('schedule', language),
                      hintText: 'Sun 10:00–11:30',
                      prefixIcon: const Icon(Icons.schedule_rounded),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const InfoBanner(
                    message:
                        'Students in the selected department and semester are snapshotted into this course when it is created.',
                    icon: Icons.info_outline_rounded,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    InfoBanner(
                      message: _error!,
                      icon: Icons.error_outline_rounded,
                      color: AppColors.absent,
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _saving ? null : _submit,
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Text(L10n.t('create_course', language)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
