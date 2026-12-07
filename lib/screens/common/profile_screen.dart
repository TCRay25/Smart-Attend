import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../auth/login_screen.dart';
import 'offline_queue_screen.dart';
import 'widgets.dart';

class ProfileBody extends StatelessWidget {
  const ProfileBody({super.key, this.showAppBar = false});

  final bool showAppBar;

  Future<void> _openEditProfile(BuildContext context, AppUser user) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EditProfileSheet(user: user),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final language = app.language;
    final user = app.user;

    if (user == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final heroColors = user.isAdmin
        ? const [AppColors.adminNavyDark, AppColors.adminNavy]
        : const [AppColors.primaryDark, AppColors.primary];

    final content = ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
      children: [
        HeroGradientCard(
          colors: heroColors,
          child: Column(
            children: [
              CircleAvatar(
                radius: 36,
                backgroundColor: Colors.white.withValues(alpha: 0.16),
                child: Text(
                  _initials(user.fullName),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                user.fullName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (user.fullNameBn.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  user.fullNameBn,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                user.email,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Text(
                      L10n.role(user.role).toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: user.isAdmin
                          ? AppColors.adminNavyDark
                          : AppColors.primaryDark,
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () => _openEditProfile(context, user),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: Text(L10n.t('edit_profile', language)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: L10n.t('profile', language),
          trailing: TextButton.icon(
            onPressed: () => _openEditProfile(context, user),
            icon: const Icon(Icons.edit_outlined, size: 17),
            label: Text(L10n.t('edit_profile', language)),
          ),
          child: Column(
            children: [
              _ProfileRow(
                icon: Icons.verified_user_outlined,
                label: L10n.t('account_status', language),
                value: L10n.t('active_status', language),
                valueColor: AppColors.present,
              ),
              if (user.phone.isNotEmpty)
                _ProfileRow(
                  icon: Icons.phone_outlined,
                  label: L10n.t('phone', language),
                  value: user.phone,
                ),
              if (user.isStudent) ...[
                _ProfileRow(
                  icon: Icons.badge_outlined,
                  label: L10n.t('student_id', language),
                  value: user.studentId.isEmpty ? '—' : user.studentId,
                ),
                _ProfileRow(
                  icon: Icons.apartment_rounded,
                  label: L10n.t('department', language),
                  value: user.departmentName.isEmpty ? '—' : user.departmentName,
                ),
                _ProfileRow(
                  icon: Icons.layers_outlined,
                  label: L10n.t('semester', language),
                  value: user.semesterName.isEmpty ? '—' : user.semesterName,
                ),
                _ProfileRow(
                  icon: Icons.calendar_today_outlined,
                  label: L10n.t('session_label', language),
                  value: user.sessionLabel.isEmpty ? '—' : user.sessionLabel,
                ),
              ],
              if (user.isTeacher) ...[
                _ProfileRow(
                  icon: Icons.badge_outlined,
                  label: L10n.t('teacher_id', language),
                  value: user.teacherId.isEmpty ? '—' : user.teacherId,
                ),
                _ProfileRow(
                  icon: Icons.apartment_rounded,
                  label: L10n.t('department', language),
                  value: user.departmentName.isEmpty ? '—' : user.departmentName,
                ),
              ],
              if (user.isAdmin)
                const _ProfileRow(
                  icon: Icons.admin_panel_settings_outlined,
                  label: 'Role',
                  value: 'Smart Attend Administrator',
                ),
            ],
          ),
        ),
        if (user.isStudent) ...[
          const SizedBox(height: 14),
          SectionCard(
            title: L10n.t('device', language),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (app.deviceBindingState == DeviceBindingState.bound)
                  Row(
                    children: [
                      const Icon(
                        Icons.verified_outlined,
                        size: 18,
                        color: AppColors.present,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          L10n.t('phone_registered', language),
                          style: context.textTheme.bodyMedium?.copyWith(
                            color: AppColors.present,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  )
                else if (app.deviceBindingState ==
                    DeviceBindingState.pendingApproval)
                  InfoBanner(
                    message: L10n.t('device_pending_banner', language),
                    icon: Icons.phonelink_lock_rounded,
                    color: AppColors.unknown,
                  )
                else
                  InfoBanner(
                    message: L10n.t('device_binding_failed', language),
                    icon: Icons.phonelink_erase_rounded,
                    color: AppColors.absent,
                    action: TextButton(
                      onPressed: () => app.ensureDeviceBinding(),
                      child: Text(L10n.t('retry', language)),
                    ),
                  ),
                const Divider(height: 20),
                Row(
                  children: [
                    Icon(
                      app.isLocationPermissionRevoked
                          ? Icons.location_off_rounded
                          : Icons.location_on_outlined,
                      size: 18,
                      color: app.isLocationPermissionRevoked
                          ? AppColors.absent
                          : AppColors.present,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${L10n.t('location_permission_label', language)}: '
                        '${app.isLocationPermissionRevoked ? L10n.t('off_label', language) : L10n.t('on_label', language)}',
                        style: context.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (app.isLocationPermissionRevoked)
                      TextButton(
                        onPressed: () =>
                            app.indoorPositioning.openAppPermissionSettings(),
                        child: Text(L10n.t('open_settings', language)),
                      ),
                  ],
                ),
                if (app.isLocationPermissionRevoked) ...[
                  const SizedBox(height: 8),
                  InfoBanner(
                    message: L10n.t('location_permission_off', language),
                    icon: Icons.location_off_rounded,
                    color: AppColors.absent,
                    action: TextButton(
                      onPressed: () =>
                          app.indoorPositioning.openAppPermissionSettings(),
                      child: Text(L10n.t('open_settings', language)),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (app.offlineCount > 0) ...[
            const SizedBox(height: 14),
            SectionCard(
              title: L10n.t('offline_queue', language),
              subtitle: '${app.offlineCount} probe(s) waiting to sync',
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const OfflineQueueScreen(),
                    ),
                  );
                },
                icon: const Icon(Icons.cloud_upload_outlined),
                label: Text(L10n.t('sync_now', language)),
              ),
            ),
          ],
        ],
        const SizedBox(height: 14),
        SectionCard(
          title: L10n.t('language', language),
          child: SegmentedButton<AppLanguage>(
            segments: const [
              ButtonSegment(value: AppLanguage.en, label: Text('English')),
              ButtonSegment(value: AppLanguage.bn, label: Text('বাংলা')),
            ],
            selected: {language},
            onSelectionChanged: (value) => app.setLanguage(value.first),
          ),
        ),
        const SizedBox(height: 18),
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.absentSoft,
            foregroundColor: AppColors.absent,
          ),
          onPressed: () async {
            await app.logout();
            if (!context.mounted) return;
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const LoginScreen()),
              (_) => false,
            );
          },
          icon: const Icon(Icons.logout_rounded),
          label: Text(L10n.t('logout', language)),
        ),
      ],
    );

    if (!showAppBar) return content;

    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('profile', language))),
      body: content,
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
}

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet({required this.user});

  final AppUser user;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _fullName;
  late final TextEditingController _fullNameBn;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fullName = TextEditingController(text: widget.user.fullName);
    _fullNameBn = TextEditingController(text: widget.user.fullNameBn);
    _phone = TextEditingController(text: widget.user.phone);
    _email = TextEditingController(text: widget.user.email);
  }

  @override
  void dispose() {
    _fullName.dispose();
    _fullNameBn.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<AppState>().updateProfile(
        fullName: _fullName.text,
        fullNameBn: _fullNameBn.text,
        phone: _phone.text,
        email: _email.text,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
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
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 24 + bottomInset),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              L10n.t('edit_profile', language),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Institutional IDs and role assignments are managed by Admin.',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _fullName,
              decoration: InputDecoration(
                labelText: L10n.t('full_name', language),
                prefixIcon: const Icon(Icons.person_outline_rounded),
              ),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Full name is required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _fullNameBn,
              decoration: InputDecoration(
                labelText: L10n.t('full_name_bn', language),
                prefixIcon: const Icon(Icons.translate_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: L10n.t('phone', language),
                prefixIcon: const Icon(Icons.phone_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: L10n.t('email', language),
                prefixIcon: const Icon(Icons.mail_outline_rounded),
              ),
              validator: (v) {
                if (v != null && v.isNotEmpty && !v.contains('@')) {
                  return 'Enter a valid email';
                }
                return null;
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              InfoBanner(
                message: _error!,
                icon: Icons.error_outline_rounded,
                color: AppColors.absent,
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(L10n.t('save', language)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 19, color: AppColors.muted),
          const SizedBox(width: 10),
          Text(label, style: const TextStyle(color: AppColors.muted)),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: valueColor ?? AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
