import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../auth/login_screen.dart';
import '../common/profile_screen.dart';

class LanguageToggleChip extends StatelessWidget {
  const LanguageToggleChip({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final isBn = app.language == AppLanguage.bn;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Material(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            app.setLanguage(isBn ? AppLanguage.en : AppLanguage.bn);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.translate_rounded,
                  size: 14,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 5),
                Text(
                  isBn ? 'EN' : 'বাংলা',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SmartNavItem {
  const SmartNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

class SmartBottomNavBar extends StatelessWidget {
  const SmartBottomNavBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.items,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<SmartNavItem> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 58,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: _SmartNavTab(
                    item: items[i],
                    selected: i == selectedIndex,
                    onTap: () => onSelected(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmartNavTab extends StatelessWidget {
  const _SmartNavTab({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final SmartNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primary : AppColors.muted;
    return InkWell(
      onTap: onTap,
      splashColor: AppColors.primarySoft,
      highlightColor: Colors.transparent,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
            decoration: BoxDecoration(
              color: selected ? AppColors.primarySoft : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              selected ? item.selectedIcon : item.icon,
              size: 21,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: color,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

class ProfileIconButton extends StatelessWidget {
  const ProfileIconButton({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user;
    return IconButton(
      tooltip: L10n.t('profile', context.watch<AppState>().language),
      onPressed:
          onTap ??
          () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    const Scaffold(body: ProfileBody(showAppBar: true)),
              ),
            );
          },
      icon: PersonAvatar(name: user?.fullName ?? 'U', radius: 15),
    );
  }
}

/// Clean architectural summary header card used across dashboards and Profile.
class HeroGradientCard extends StatelessWidget {
  const HeroGradientCard({
    super.key,
    required this.child,
    this.colors = const [AppColors.primaryDark, AppColors.primary],
    this.padding = const EdgeInsets.all(18),
  });

  final Widget child;
  final List<Color> colors;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: colors.first,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
          width: 1,
        ),
      ),
      child: child,
    );
  }
}

/// Shared architectural room visualization used consistently in Admin floor plans
/// and Teacher's selected-room live detection view.
class RoomBlueprintCard extends StatelessWidget {
  const RoomBlueprintCard({
    super.key,
    required this.roomLabel,
    this.roomSubtitle = '',
    this.dimensionsText = '',
    required this.insideCount,
    this.outsideOrUnknownCount,
    this.isLive = false,
    this.statusLabel = '',
    this.lastUpdatedText = '',
    this.aspectRatio = 1.45,
  });

  final String roomLabel;
  final String roomSubtitle;
  final String dimensionsText;
  final int insideCount;
  final int? outsideOrUnknownCount;
  final bool isLive;
  final String statusLabel;
  final String lastUpdatedText;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final borderColor = isLive ? AppColors.present : AppColors.primary;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isLive
                      ? AppColors.presentSoft
                      : AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isLive
                          ? Icons.sensors_rounded
                          : Icons.meeting_room_outlined,
                      size: 14,
                      color: borderColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      statusLabel.isNotEmpty
                          ? statusLabel
                          : (isLive ? 'Detection Active' : 'Room Preview'),
                      style: TextStyle(
                        color: borderColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (lastUpdatedText.isNotEmpty)
                Text(
                  lastUpdatedText,
                  style: const TextStyle(color: AppColors.muted, fontSize: 11),
                ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final height = (constraints.maxWidth / aspectRatio).clamp(
                170.0,
                220.0,
              );
              return SizedBox(
                width: constraints.maxWidth,
                height: height,
                child: CustomPaint(
                  painter: _RoomBlueprintPainter(
                    accentColor: borderColor,
                    isLive: isLive,
                  ),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            roomLabel,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                              color: AppColors.ink,
                            ),
                          ),
                          if (roomSubtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              roomSubtitle,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: isLive
                                  ? AppColors.present
                                  : AppColors.primaryDark,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  '$insideCount',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 24,
                                    height: 1.05,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'Inside Room',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (dimensionsText.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              dimensionsText,
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (outsideOrUnknownCount != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _BlueprintStatPill(
                    label: 'Inside Room',
                    value: '$insideCount',
                    color: AppColors.present,
                    bg: AppColors.presentSoft,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _BlueprintStatPill(
                    label: 'Outside / Unknown',
                    value: '$outsideOrUnknownCount',
                    color: AppColors.unknown,
                    bg: AppColors.unknownSoft,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _BlueprintStatPill extends StatelessWidget {
  const _BlueprintStatPill({
    required this.label,
    required this.value,
    required this.color,
    required this.bg,
  });

  final String label;
  final String value;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _RoomBlueprintPainter extends CustomPainter {
  const _RoomBlueprintPainter({
    required this.accentColor,
    required this.isLive,
  });

  final Color accentColor;
  final bool isLive;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(14),
    );
    canvas.drawRRect(rect, Paint()..color = AppColors.surface);

    final gridPaint = Paint()
      ..color = AppColors.primaryDark.withValues(alpha: 0.05)
      ..strokeWidth = 1;
    const step = 20.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final roomRect = Rect.fromLTWH(10, 10, size.width - 20, size.height - 20);
    canvas.drawRect(
      roomRect,
      Paint()..color = accentColor.withValues(alpha: isLive ? 0.07 : 0.04),
    );
    canvas.drawRect(
      roomRect,
      Paint()
        ..color = accentColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // Subtle architectural corner ticks
    final tickPaint = Paint()
      ..color = accentColor.withValues(alpha: 0.55)
      ..strokeWidth = 1.6;
    const tick = 8.0;
    // Top-left
    canvas.drawLine(roomRect.topLeft, roomRect.topLeft + const Offset(tick, 0), tickPaint);
    canvas.drawLine(roomRect.topLeft, roomRect.topLeft + const Offset(0, tick), tickPaint);
    // Top-right
    canvas.drawLine(roomRect.topRight, roomRect.topRight + const Offset(-tick, 0), tickPaint);
    canvas.drawLine(roomRect.topRight, roomRect.topRight + const Offset(0, tick), tickPaint);
    // Bottom-left
    canvas.drawLine(roomRect.bottomLeft, roomRect.bottomLeft + const Offset(tick, 0), tickPaint);
    canvas.drawLine(roomRect.bottomLeft, roomRect.bottomLeft + const Offset(0, -tick), tickPaint);
    // Bottom-right
    canvas.drawLine(roomRect.bottomRight, roomRect.bottomRight + const Offset(-tick, 0), tickPaint);
    canvas.drawLine(roomRect.bottomRight, roomRect.bottomRight + const Offset(0, -tick), tickPaint);

    final doorClear = Paint()
      ..color = AppColors.surface
      ..strokeWidth = 4;
    canvas.drawLine(
      Offset(size.width * 0.42, roomRect.bottom),
      Offset(size.width * 0.58, roomRect.bottom),
      doorClear,
    );
  }

  @override
  bool shouldRepaint(covariant _RoomBlueprintPainter oldDelegate) =>
      oldDelegate.accentColor != accentColor || oldDelegate.isLive != isLive;
}

class AppMenu extends StatelessWidget {
  const AppMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (value) async {
        switch (value) {
          case 'language':
            await app.setLanguage(
              app.language == AppLanguage.en ? AppLanguage.bn : AppLanguage.en,
            );
            break;
          case 'profile':
            if (!context.mounted) return;
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    const Scaffold(body: ProfileBody(showAppBar: true)),
              ),
            );
            break;
          case 'logout':
            await app.logout();
            if (!context.mounted) return;
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const LoginScreen()),
              (_) => false,
            );
            break;
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: 'profile',
          child: ListTile(
            leading: const Icon(Icons.person_outline_rounded),
            title: Text(L10n.t('profile', app.language)),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        PopupMenuItem(
          value: 'language',
          child: ListTile(
            leading: const Icon(Icons.translate_rounded),
            title: Text(app.language == AppLanguage.en ? 'বাংলা' : 'English'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        PopupMenuItem(
          value: 'logout',
          child: ListTile(
            leading: const Icon(Icons.logout_rounded),
            title: Text(L10n.t('logout', app.language)),
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ],
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.child,
    this.title,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null || trailing != null)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (title != null)
                          Text(
                            title!,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15.5,
                                ),
                          ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.muted),
                          ),
                        ],
                      ],
                    ),
                  ),
                  ?trailing,
                ],
              ),
            if (title != null || trailing != null) const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.status, this.label});

  final AttendanceStatus? status;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final color = statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label ?? (status == null ? '—' : L10n.attendance(status!)),
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}

class PresencePill extends StatelessWidget {
  const PresencePill({super.key, required this.state});

  final DevicePresenceState state;

  @override
  Widget build(BuildContext context) {
    final isInside = state.isInsideRoom;
    final color = isInside
        ? AppColors.present
        : (state == DevicePresenceState.undetected
              ? AppColors.absent
              : AppColors.unknown);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        isInside ? L10n.t('inside_room') : L10n.t('outside_unknown'),
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: 11,
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 24, color: AppColors.primary),
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    );
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(strokeWidth: 2.5),
            if (message != null) ...[
              const SizedBox(height: 12),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 40,
              color: AppColors.absent,
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: 140,
                child: OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.color = AppColors.primary,
    this.action,
  });

  final String message;
  final IconData icon;
  final Color color;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

class PersonAvatar extends StatelessWidget {
  const PersonAvatar({super.key, required this.name, this.radius = 20});

  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.primarySoft,
      child: Text(
        Fmt.initials(name),
        style: TextStyle(
          color: AppColors.primaryDark,
          fontWeight: FontWeight.w700,
          fontSize: radius * 0.68,
        ),
      ),
    );
  }
}

Future<void> showError(BuildContext context, Object error) async {
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Error'),
      content: Text(error.toString()),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
