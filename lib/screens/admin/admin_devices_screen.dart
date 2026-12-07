import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

class AdminDevicesScreen extends StatefulWidget {
  const AdminDevicesScreen({super.key});

  @override
  State<AdminDevicesScreen> createState() => _AdminDevicesScreenState();
}

class _AdminDevicesScreenState extends State<AdminDevicesScreen> {
  late Future<List<DeviceRequest>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<DeviceRequest>> _load() =>
      context.read<AppState>().repository.deviceRequests();

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await _future;
  }

  Future<void> _approve(DeviceRequest request) async {
    try {
      await context.read<AppState>().repository.approveDevice(request.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Approved device for ${request.userName}.')),
      );
      await _refresh();
    } catch (error) {
      if (mounted) await showError(context, error);
    }
  }

  Future<void> _revoke(DeviceRequest request) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Revoke ${request.userName}\'s device?'),
        content: const Text(
          'The student will need to bind again and an admin will need to approve the new phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Revoke'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!mounted) return;
    try {
      await context.read<AppState>().repository.revokeDevice(request.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Revoked device for ${request.userName}.')),
      );
      await _refresh();
    } catch (error) {
      if (mounted) await showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().language;
    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('devices', language))),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder<List<DeviceRequest>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const LoadingView();
            }
            if (snapshot.hasError) {
              return ErrorView(
                message: snapshot.error.toString(),
                onRetry: _refresh,
              );
            }
            final requests = snapshot.data ?? const [];
            if (requests.isEmpty) {
              return const EmptyState(
                icon: Icons.phonelink_lock_outlined,
                message: 'No device change requests.',
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
              itemCount: requests.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final request = requests[index];
                final pending = request.status == 'pending';
                return SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          PersonAvatar(name: request.userName),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  request.userName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  request.studentId,
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          StatusPill(
                            status: null,
                            label: request.status.toUpperCase(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _Info(
                        icon: Icons.smartphone_rounded,
                        text: '${request.model} · ${request.platform}',
                      ),
                      _Info(
                        icon: Icons.fingerprint_rounded,
                        text: request.fingerprintHash,
                      ),
                      _Info(
                        icon: Icons.schedule_rounded,
                        text: Fmt.dateTime(request.requestedAt),
                      ),
                      if (pending) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => _revoke(request),
                                child: Text(L10n.t('reject', language)),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton(
                                onPressed: () => _approve(request),
                                child: Text(L10n.t('approve', language)),
                              ),
                            ),
                          ],
                        ),
                      ] else if (request.status == 'approved') ...[
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () => _revoke(request),
                          icon: const Icon(Icons.block_rounded),
                          label: const Text('Revoke device'),
                        ),
                      ],
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppColors.muted),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
