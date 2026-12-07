import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _id = TextEditingController();
  final _session = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _student = true;
  bool _obscure = true;
  String? _departmentId;
  String? _semesterId;
  String? _error;
  bool _submitting = false;
  late Future<RegistrationOptions> _options;

  @override
  void initState() {
    super.initState();
    _options = context.read<AppState>().repository.registrationOptions();
  }

  @override
  void dispose() {
    _name.dispose();
    _id.dispose();
    _session.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit(RegistrationOptions options) async {
    if (!_formKey.currentState!.validate()) return;
    if (_departmentId == null) {
      setState(() => _error = 'Select a department.');
      return;
    }
    if (_student && _semesterId == null) {
      setState(() => _error = 'Select a semester.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final app = context.read<AppState>();
    try {
      final result = _student
          ? await app.registerStudent(
              fullName: _name.text,
              studentId: _id.text,
              departmentId: _departmentId!,
              semesterId: _semesterId!,
              sessionLabel: _session.text,
              email: _email.text,
              password: _password.text,
            )
          : await app.registerTeacher(
              fullName: _name.text,
              teacherId: _id.text,
              departmentId: _departmentId!,
              email: _email.text,
              password: _password.text,
            );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            result.status == AccountStatus.active
                ? 'Account created'
                : 'Approval pending',
          ),
          content: Text(result.message),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().language;
    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('register', language))),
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
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Create your account',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Choose Student or Teacher to register for Smart Attend',
                            style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                          ),
                          const SizedBox(height: 16),
                          SegmentedButton<bool>(
                            segments: [
                              ButtonSegment(
                                value: true,
                                label: Text(L10n.t('student', language)),
                                icon: const Icon(Icons.school_outlined),
                              ),
                              ButtonSegment(
                                value: false,
                                label: Text(L10n.t('teacher', language)),
                                icon: const Icon(Icons.co_present_outlined),
                              ),
                            ],
                            selected: {_student},
                            onSelectionChanged: (value) {
                              setState(() {
                                _student = value.first;
                                _error = null;
                              });
                            },
                          ),
                          const SizedBox(height: 18),
                          TextFormField(
                            controller: _name,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: L10n.t('full_name', language),
                              prefixIcon: const Icon(Icons.person_outline_rounded),
                            ),
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                ? 'Enter your full name'
                                : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _id,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: _student
                                  ? L10n.t('student_id', language)
                                  : L10n.t('teacher_id', language),
                              prefixIcon: const Icon(Icons.badge_outlined),
                            ),
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                ? 'Enter your ID'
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
                            onChanged: (value) =>
                                setState(() => _departmentId = value),
                            validator: (value) =>
                                value == null ? 'Select a department' : null,
                          ),
                          if (_student) ...[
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
                              onChanged: (value) =>
                                  setState(() => _semesterId = value),
                              validator: (value) =>
                                  value == null ? 'Select a semester' : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _session,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: L10n.t('session_label', language),
                                prefixIcon: const Icon(Icons.groups_outlined),
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: _student
                                  ? '${L10n.t('email', language)} (optional)'
                                  : L10n.t('email', language),
                              prefixIcon: const Icon(Icons.mail_outline_rounded),
                            ),
                            validator: (value) {
                              if (!_student &&
                                  (value == null || value.trim().isEmpty)) {
                                return 'Teacher accounts require an email';
                              }
                              if (value != null &&
                                  value.isNotEmpty &&
                                  !value.contains('@')) {
                                return 'Enter a valid email';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _password,
                            obscureText: _obscure,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: L10n.t('password', language),
                              prefixIcon: const Icon(Icons.lock_outline_rounded),
                              suffixIcon: IconButton(
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                            validator: (value) =>
                                value == null || value.length < 6
                                ? 'Use at least 6 characters'
                                : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _confirm,
                            obscureText: _obscure,
                            decoration: InputDecoration(
                              labelText: L10n.t('confirm_password', language),
                              prefixIcon: const Icon(Icons.lock_outline_rounded),
                            ),
                            validator: (value) => value != _password.text
                                ? 'Passwords do not match'
                                : null,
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
                            onPressed: _submitting ? null : () => _submit(options),
                            child: _submitting
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(L10n.t('register', language)),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Students with pre-approved IDs are activated automatically. '
                            'All other requests require Admin approval.',
                            style: TextStyle(color: AppColors.muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          );
        },
      ),
    );
  }
}
