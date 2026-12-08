import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';
import 'admin_indoor_config_screen.dart';
import 'admin_rooms_screen.dart';
import 'admin_zone_devices_screen.dart';

/// Hidden Admin Advanced Tools screen — reachable ONLY by long-pressing the
/// app version label on the Profile tab. Preserves legacy room/floor-plan/indoor
/// configuration screens without cluttering the primary Admin panel.
class AdminAdvancedScreen extends StatelessWidget {
  const AdminAdvancedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<AppState>().language;
    final primary = context.colors.primary;
    final secondary = context.colors.secondary;

    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('advanced_tools', lang))),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          const InfoBanner(
            message:
                'Legacy & hardware configuration tools. Hidden from main menus to keep daily admin workflows simple.',
            icon: Icons.build_circle_outlined,
          ),
          const SizedBox(height: AppSpacing.md),
          SectionCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.meeting_room_outlined, color: primary),
                  title: Text(L10n.t('room_management', lang)),
                  subtitle: const Text(
                    'Buildings, floors, room boundaries & floor-plan editor',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AdminRoomsScreen()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.my_location_rounded, color: secondary),
                  title: Text(L10n.t('indoor_config', lang)),
                  subtitle: const Text(
                    'Indoor positioning mode & confidence thresholds',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AdminIndoorConfigScreen(),
                    ),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.router_outlined, color: primary),
                  title: Text(L10n.t('zone_devices', lang)),
                  subtitle: const Text(
                    'Fixed BLE/Wi-Fi zone devices & campus CIDR allowlist',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AdminZoneDevicesScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
