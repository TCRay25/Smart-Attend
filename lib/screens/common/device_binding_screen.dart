import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import 'widgets.dart';

class DeviceBindingScreen extends StatefulWidget {
  const DeviceBindingScreen({super.key});

  @override
  State<DeviceBindingScreen> createState() => _DeviceBindingScreenState();
}

class _DeviceBindingScreenState extends State<DeviceBindingScreen> {
  bool _working = false;
  DeviceProfile? _profile;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await context.read<AppState>().identity.profile();
      if (!mounted) return;
      setState(() => _profile = profile);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _bind() async {
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final status = await context.read<AppState>().bindDevice();
      if (!mounted) return;
      setState(() => _working = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status == DeviceStatus.approved
                ? 'Device bound successfully.'
                : 'Device change request sent for admin approval.',
          ),
        ),
      );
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
    final app = context.watch<AppState>();
    final language = app.language;
    final user = app.user;
    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('device', language))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          SectionCard(
            title: 'One account, one phone',
            child: Column(
              children: [
                const InfoBanner(
                  message: 'Your device secret signs every check-in. If you move to a new phone, an admin must approve the change.',
                  icon: Icons.shield_outlined,
                  color: AppColors.primary,
                ),
                const SizedBox(height: 14),
                _row(
                  Icons.smartphone_rounded,
                  'Model',
                  _profile?.model ?? 'Loading…',
                ),
                _row(
                  Icons.android_rounded,
                  'Platform',
                  _profile?.osVersion ?? 'Loading…',
                ),
                _row(
                  Icons.fingerprint_rounded,
                  'Fingerprint',
                  _profile == null
                      ? 'Loading…'
                      : _profile!.fingerprintHash.substring(0, 16),
                ),
                _row(
                  Icons.verified_user_rounded,
                  'Status',
                  user == null
                      ? '—'
                      : user.deviceStatus == DeviceStatus.approved
                      ? L10n.t('device_bound', language)
                      : user.deviceStatus == DeviceStatus.pending
                      ? L10n.t('device_pending', language)
                      : 'Not bound',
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
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _working ? null : _bind,
            icon: _working
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.phonelink_lock_rounded),
            label: Text(L10n.t('bind_device', language)),
          ),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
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
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
