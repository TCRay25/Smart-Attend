import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  late Future<List<AppUser>> _future;
  UserRole? _roleFilter;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<AppUser>> _load() =>
      context.read<AppState>().repository.allUsers();

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().language;
    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('user_management', language))),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder<List<AppUser>>(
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
            final all = snapshot.data ?? const [];
            final filtered = all.where((u) {
              if (_roleFilter != null && u.role != _roleFilter) return false;
              if (_query.isNotEmpty) {
                final q = _query.toLowerCase();
                return u.fullName.toLowerCase().contains(q) ||
                    u.identifier.toLowerCase().contains(q) ||
                    u.email.toLowerCase().contains(q);
              }
              return true;
            }).toList();

            return ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
              children: [
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search by name, ID, or email',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                  onChanged: (v) => setState(() => _query = v.trim()),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        label: Text('All (${all.length})'),
                        selected: _roleFilter == null,
                        onSelected: (_) => setState(() => _roleFilter = null),
                      ),
                      const SizedBox(width: 8),
                      for (final role in UserRole.values) ...[
                        FilterChip(
                          label: Text(
                            '${L10n.role(role)} (${all.where((u) => u.role == role).length})',
                          ),
                          selected: _roleFilter == role,
                          onSelected: (_) => setState(() => _roleFilter = role),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (filtered.isEmpty)
                  const EmptyState(
                    icon: Icons.people_outline_rounded,
                    message: 'No matching users found.',
                  )
                else
                  ...filtered.map(
                    (u) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: ListTile(
                          leading: PersonAvatar(name: u.fullName),
                          title: Text(
                            u.fullName,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            [
                              L10n.role(u.role),
                              if (u.identifier.isNotEmpty) u.identifier,
                              if (u.departmentName.isNotEmpty) u.departmentName,
                              if (u.isStudent && u.semesterName.isNotEmpty)
                                u.semesterName,
                            ].join(' · '),
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: (u.status == AccountStatus.active
                                          ? AppColors.present
                                          : u.status == AccountStatus.pending
                                          ? AppColors.unknown
                                          : AppColors.absent)
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  u.status.value.toUpperCase(),
                                  style: TextStyle(
                                    color: u.status == AccountStatus.active
                                        ? AppColors.present
                                        : u.status == AccountStatus.pending
                                        ? AppColors.unknown
                                        : AppColors.absent,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                              if (u.isStudent) ...[
                                const SizedBox(height: 4),
                                Text(
                                  u.deviceStatus == DeviceStatus.approved
                                      ? 'Device bound'
                                      : 'Device: ${u.deviceStatus.value}',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
