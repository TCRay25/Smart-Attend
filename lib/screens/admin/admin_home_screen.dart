import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/profile_screen.dart';
import '../common/widgets.dart';
import 'admin_approvals_screen.dart';
import 'admin_audit_screen.dart';
import 'admin_campus_location_screen.dart';
import 'admin_devices_screen.dart';
import 'admin_import_screen.dart';
import 'admin_indoor_config_screen.dart';
import 'admin_promotion_screen.dart';
import 'admin_rooms_screen.dart';
import 'admin_users_screen.dart';
import 'admin_zone_devices_screen.dart';

class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  int _tabIndex = 0;
  late Future<_AdminData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_AdminData> _load() async {
    final repo = context.read<AppState>().repository;
    final pending = await repo.pendingUsers();
    final devices = await repo.deviceRequests();
    final audit = await repo.auditLogs();
    final rooms = await repo.rooms();
    return _AdminData(
      pendingUsers: pending,
      deviceRequests: devices,
      audit: audit,
      roomCount: rooms.length,
    );
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await _future;
  }

  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final language = app.language;
    final user = app.user;

    final titles = [
      L10n.t('admin_panel', language),
      L10n.t('manage', language),
      L10n.t('profile', language),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_tabIndex]),
        actions: [
          const LanguageToggleChip(),
          if (_tabIndex != 2)
            ProfileIconButton(onTap: () => setState(() => _tabIndex = 2)),
          const SizedBox(width: 6),
        ],
      ),
      body: _tabIndex == 2
          ? const ProfileBody()
          : RefreshIndicator(
              onRefresh: _refresh,
              child: FutureBuilder<_AdminData>(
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
                  final pendingDevices = data.deviceRequests
                      .where((request) => request.status == 'pending')
                      .length;

                  if (_tabIndex == 1) {
                    return _buildManageTab(data, pendingDevices, language);
                  }
                  return _buildOverviewTab(
                    user,
                    data,
                    pendingDevices,
                    language,
                  );
                },
              ),
            ),
      bottomNavigationBar: SmartBottomNavBar(
        selectedIndex: _tabIndex,
        onSelected: (idx) => setState(() => _tabIndex = idx),
        items: [
          SmartNavItem(
            icon: Icons.dashboard_outlined,
            selectedIcon: Icons.dashboard_rounded,
            label: L10n.t('overview', language),
          ),
          SmartNavItem(
            icon: Icons.admin_panel_settings_outlined,
            selectedIcon: Icons.admin_panel_settings_rounded,
            label: L10n.t('manage', language),
          ),
          SmartNavItem(
            icon: Icons.person_outline_rounded,
            selectedIcon: Icons.person_rounded,
            label: L10n.t('profile', language),
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewTab(
    AppUser? user,
    _AdminData data,
    int pendingDevices,
    AppLanguage language,
  ) {
    final totalPending = data.pendingUsers.length + pendingDevices;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
      children: [
        HeroGradientCard(
          colors: const [AppColors.adminNavy, AppColors.adminNavyDark],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.shield_outlined,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.fullName ?? 'System Administrator',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          totalPending == 0
                              ? 'All approvals and device requests are clear'
                              : '$totalPending item(s) waiting for admin review',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.78),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.adminNavyDark,
                        minimumSize: const Size.fromHeight(44),
                      ),
                      onPressed: () => _push(const AdminRoomsScreen()),
                      icon: const Icon(Icons.meeting_room_outlined, size: 18),
                      label: Text(L10n.t('room_management', language)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.35),
                        ),
                        minimumSize: const Size.fromHeight(44),
                      ),
                      onPressed: () => _push(const AdminApprovalsScreen()),
                      icon: const Icon(Icons.how_to_reg_rounded, size: 18),
                      label: Text(L10n.t('pending_approvals', language)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                value: '${data.pendingUsers.length}',
                label: L10n.t('pending_approvals', language),
                icon: Icons.how_to_reg_outlined,
                color: AppColors.unknown,
                onTap: () => _push(const AdminApprovalsScreen()),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                value: '$pendingDevices',
                label: L10n.t('devices', language),
                icon: Icons.phonelink_lock_outlined,
                color: AppColors.accent,
                onTap: () => _push(const AdminDevicesScreen()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                value: '${data.roomCount}',
                label: L10n.t('room_management', language),
                icon: Icons.apartment_rounded,
                color: AppColors.primary,
                onTap: () => _push(const AdminRoomsScreen()),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                value: 'Term',
                label: L10n.t('promotion', language),
                icon: Icons.trending_up_rounded,
                color: AppColors.present,
                onTap: () => _push(const AdminPromotionScreen()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Text(
              L10n.t('audit_logs', language),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            TextButton(
              onPressed: () => _push(const AdminAuditScreen()),
              child: const Text('View all'),
            ),
          ],
        ),
        if (data.audit.isEmpty)
          const EmptyState(
            icon: Icons.history_rounded,
            message: 'No audit entries yet.',
          )
        else
          ...data.audit.take(4).map(
                (entry) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SectionCard(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor:
                              AppColors.adminNavy.withValues(alpha: 0.08),
                          child: const Icon(
                            Icons.history_rounded,
                            size: 17,
                            color: AppColors.adminNavy,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.action.replaceAll('_', ' '),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${entry.actorName} · ${Fmt.dateTime(entry.createdAt)}',
                                style: const TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ],
    );
  }

  Widget _buildManageTab(
    _AdminData data,
    int pendingDevices,
    AppLanguage language,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
      children: [
        Card(
          child: Column(
            children: [
              _ActionTile(
                icon: Icons.router_outlined,
                color: context.colors.primary,
                title: L10n.t('zone_devices', language),
                subtitle:
                    'Register fixed BLE/Wi-Fi zone devices by IP, place on rectangle & campus CIDRs',
                onTap: () => _push(const AdminZoneDevicesScreen()),
              ),
              const Divider(height: 1),
              _ActionTile(
                icon: Icons.place_outlined,
                color: AppColors.primary,
                title: 'Campus & Building Location',
                subtitle:
                    'Choose campus/building coordinates on Google Maps',
                onTap: () => _push(const AdminCampusLocationScreen()),
              ),
              const Divider(height: 1),
              _ActionTile(
                icon: Icons.meeting_room_outlined,
                color: AppColors.primary,
                title: L10n.t('room_management', language),
                subtitle:
                    'Buildings, floors, room boundaries, floor-plan editor & Wi-Fi calibration',
                onTap: () => _push(const AdminRoomsScreen()),
              ),
              const Divider(height: 1),
              _ActionTile(
                icon: Icons.my_location_rounded,
                color: AppColors.accent,
                title: L10n.t('indoor_config', language),
                subtitle:
                    'Indoor positioning mode, confidence thresholds & attendance policy',
                onTap: () => _push(const AdminIndoorConfigScreen()),
              ),
              const Divider(height: 1),
              _ActionTile(
                icon: Icons.people_outline_rounded,
                color: AppColors.adminNavy,
                title: L10n.t('user_management', language),
                subtitle: 'Inspect Student, Teacher, and Admin accounts',
                onTap: () => _push(const AdminUsersScreen()),
              ),
              const Divider(height: 1),
              _ActionTile(
                icon: Icons.how_to_reg_outlined,
                color: AppColors.unknown,
                title: L10n.t('pending_approvals', language),
                subtitle:
                    '${data.pendingUsers.length} student/teacher account(s) waiting',
                onTap: () => _push(const AdminApprovalsScreen()),
              ),
              const Divider(height: 1),
              _ActionTile(
                icon: Icons.upload_file_outlined,
                color: AppColors.primary,
                title: L10n.t('import_csv', language),
                subtitle:
                    'Upload valid student IDs by department and semester',
                onTap: () => _push(const AdminImportScreen()),
              ),
              const Divider(height: 1),
              _ActionTile(
                icon: Icons.trending_up_rounded,
                color: AppColors.present,
                title: L10n.t('promotion', language),
                subtitle: 'Promote students to the next semester safely',
                onTap: () => _push(const AdminPromotionScreen()),
              ),
              const Divider(height: 1),
              _ActionTile(
                icon: Icons.phonelink_lock_outlined,
                color: AppColors.accent,
                title: L10n.t('devices', language),
                subtitle: '$pendingDevices pending device change request(s)',
                onTap: () => _push(const AdminDevicesScreen()),
              ),
              const Divider(height: 1),
              _ActionTile(
                icon: Icons.history_rounded,
                color: AppColors.adminNavy,
                title: L10n.t('audit_logs', language),
                subtitle: 'Review all approvals, overrides, and promotions',
                onTap: () => _push(const AdminAuditScreen()),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AdminData {
  const _AdminData({
    required this.pendingUsers,
    required this.deviceRequests,
    required this.audit,
    required this.roomCount,
  });

  final List<AppUser> pendingUsers;
  final List<DeviceRequest> deviceRequests;
  final List<AuditEntry> audit;
  final int roomCount;
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.value,
    required this.label,
    required this.icon,
    required this.color,
    this.onTap,
  });

  final String value;
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(height: 12),
              Text(
                value,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: color, size: 22),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 12, color: AppColors.muted),
      ),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}
