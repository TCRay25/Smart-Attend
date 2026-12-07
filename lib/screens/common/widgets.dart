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
    final tokens = context.tokens;
    final primary = context.colors.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: Material(
        color: tokens.primarySoft,
        borderRadius: AppRadius.smAll,
        child: InkWell(
          borderRadius: AppRadius.smAll,
          onTap: () {
            app.setLanguage(isBn ? AppLanguage.en : AppLanguage.bn);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.translate_rounded,
                  size: 14,
                  color: primary,
                ),
                const SizedBox(width: 5),
                Text(
                  isBn ? 'EN' : 'বাংলা',
                  style: context.textTheme.labelMedium?.copyWith(
                    color: primary,
                    fontWeight: FontWeight.w700,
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
    this.showBadge = false,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool showBadge;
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
    final tokens = context.tokens;
    return Container(
      decoration: BoxDecoration(
        color: tokens.surfaceCard,
        border: Border(top: BorderSide(color: tokens.border, width: 1)),
        boxShadow: tokens.cardShadow,
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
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
    final tokens = context.tokens;
    final primary = context.colors.primary;
    final color = selected ? primary : tokens.muted;
    return InkWell(
      onTap: onTap,
      splashColor: tokens.primarySoft,
      highlightColor: Colors.transparent,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: selected ? tokens.primarySoft : Colors.transparent,
              borderRadius: AppRadius.smAll,
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  selected ? item.selectedIcon : item.icon,
                  size: 21,
                  color: color,
                ),
                if (item.showBadge)
                  Positioned(
                    right: -4,
                    top: -2,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: AppColors.calendarPresent,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: tokens.surfaceCard,
                          width: 1.2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.labelSmall?.copyWith(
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

/// Clean deep-emerald summary header card used across dashboards and Profile.
class HeroGradientCard extends StatelessWidget {
  const HeroGradientCard({
    super.key,
    required this.child,
    this.colors,
    this.padding = const EdgeInsets.all(AppSpacing.xl),
  });

  final Widget child;
  final List<Color>? colors;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final gradientColors = colors ?? tokens.heroGradient;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors.length >= 2
              ? gradientColors
              : [gradientColors.first, gradientColors.first],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: AppRadius.lgAll,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 1,
        ),
        boxShadow: tokens.cardShadow,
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
    final tokens = context.tokens;
    final primary = context.colors.primary;
    final borderColor = isLive ? tokens.present : primary;
    return Container(
      decoration: BoxDecoration(
        color: tokens.surfaceCard,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: tokens.border),
        boxShadow: tokens.cardShadow,
      ),
      padding: AppSpacing.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: AppSpacing.pill,
                decoration: BoxDecoration(
                  color: isLive ? tokens.presentSoft : tokens.primarySoft,
                  borderRadius: AppRadius.smAll,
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
                      style: context.textTheme.labelMedium?.copyWith(
                        color: borderColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (lastUpdatedText.isNotEmpty)
                Text(
                  lastUpdatedText,
                  style: context.textTheme.labelSmall,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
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
                    surfaceColor: tokens.surfaceSubtle,
                    gridColor: tokens.ink.withValues(alpha: 0.06),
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
                            style: context.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (roomSubtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              roomSubtitle,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.textTheme.bodySmall,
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
                              borderRadius: AppRadius.mdAll,
                            ),
                            child: Column(
                              children: [
                                Text(
                                  '$insideCount',
                                  style: context.textTheme.headlineMedium
                                      ?.copyWith(
                                        color: Colors.white,
                                        height: 1.05,
                                      ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Inside Room',
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: Colors.white.withValues(alpha: 0.9),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (dimensionsText.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              dimensionsText,
                              style: context.textTheme.labelSmall,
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
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: _BlueprintStatPill(
                    label: 'Inside Room',
                    value: '$insideCount',
                    color: tokens.present,
                    bg: tokens.presentSoft,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _BlueprintStatPill(
                    label: 'Outside / Unknown',
                    value: '$outsideOrUnknownCount',
                    color: tokens.unknown,
                    bg: tokens.unknownSoft,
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
        borderRadius: AppRadius.smAll,
      ),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              label,
              style: context.textTheme.labelMedium?.copyWith(color: color),
            ),
          ),
          Text(
            value,
            style: context.textTheme.titleSmall?.copyWith(
              color: color,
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
    required this.surfaceColor,
    required this.gridColor,
    required this.isLive,
  });

  final Color accentColor;
  final Color surfaceColor;
  final Color gridColor;
  final bool isLive;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(14),
    );
    canvas.drawRRect(rect, Paint()..color = surfaceColor);

    final gridPaint = Paint()
      ..color = gridColor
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
      Paint()..color = accentColor.withValues(alpha: isLive ? 0.09 : 0.05),
    );
    canvas.drawRect(
      roomRect,
      Paint()
        ..color = accentColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    final tickPaint = Paint()
      ..color = accentColor.withValues(alpha: 0.55)
      ..strokeWidth = 1.6;
    const tick = 8.0;
    canvas.drawLine(roomRect.topLeft, roomRect.topLeft + const Offset(tick, 0), tickPaint);
    canvas.drawLine(roomRect.topLeft, roomRect.topLeft + const Offset(0, tick), tickPaint);
    canvas.drawLine(roomRect.topRight, roomRect.topRight + const Offset(-tick, 0), tickPaint);
    canvas.drawLine(roomRect.topRight, roomRect.topRight + const Offset(0, tick), tickPaint);
    canvas.drawLine(roomRect.bottomLeft, roomRect.bottomLeft + const Offset(tick, 0), tickPaint);
    canvas.drawLine(roomRect.bottomLeft, roomRect.bottomLeft + const Offset(0, -tick), tickPaint);
    canvas.drawLine(roomRect.bottomRight, roomRect.bottomRight + const Offset(-tick, 0), tickPaint);
    canvas.drawLine(roomRect.bottomRight, roomRect.bottomRight + const Offset(0, -tick), tickPaint);

    final doorClear = Paint()
      ..color = surfaceColor
      ..strokeWidth = 4;
    canvas.drawLine(
      Offset(size.width * 0.42, roomRect.bottom),
      Offset(size.width * 0.58, roomRect.bottom),
      doorClear,
    );
  }

  @override
  bool shouldRepaint(covariant _RoomBlueprintPainter oldDelegate) =>
      oldDelegate.accentColor != accentColor ||
      oldDelegate.surfaceColor != surfaceColor ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.isLive != isLive;
}

class AppMenu extends StatelessWidget {
  const AppMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final isDark = context.isDark;
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (value) async {
        switch (value) {
          case 'theme':
            AppThemeController.cycle(context);
            break;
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
          value: 'theme',
          child: ListTile(
            leading: Icon(
              isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            ),
            title: Text(isDark ? 'Light Mode' : 'Dark Mode'),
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
    this.padding = AppSpacing.card,
  });

  final Widget child;
  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: AppRadius.lgAll,
        boxShadow: tokens.cardShadow,
      ),
      child: Material(
        color: tokens.surfaceCard,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.lgAll,
          side: BorderSide(color: tokens.border),
        ),
        clipBehavior: Clip.antiAlias,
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
                              style: context.textTheme.titleMedium,
                            ),
                          if (subtitle != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle!,
                              style: context.textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                    ?trailing,
                  ],
                ),
              if (title != null || trailing != null)
                const SizedBox(height: AppSpacing.md),
              child,
            ],
          ),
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
    final tokens = context.tokens;
    final color = switch (status) {
      AttendanceStatus.present => tokens.present,
      AttendanceStatus.absent => tokens.absent,
      null => tokens.muted,
    };
    return Container(
      padding: AppSpacing.pill,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadius.smAll,
      ),
      child: Text(
        label ?? (status == null ? '—' : L10n.attendance(status!)),
        style: context.textTheme.labelMedium?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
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
    final tokens = context.tokens;
    final isInside = state.isInsideRoom;
    final color = isInside
        ? tokens.present
        : (state == DevicePresenceState.undetected
              ? tokens.absent
              : tokens.unknown);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadius.smAll,
      ),
      child: Text(
        isInside ? L10n.t('inside_room') : L10n.t('outside_unknown'),
        style: context.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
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
    final tokens = context.tokens;
    final primary = context.colors.primary;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: BoxDecoration(
        color: tokens.surfaceCard,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: tokens.border),
        boxShadow: tokens.cardShadow,
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: tokens.primarySoft,
              borderRadius: AppRadius.mdAll,
            ),
            child: Icon(icon, size: 24, color: primary),
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: context.textTheme.bodyMedium?.copyWith(color: tokens.muted),
          ),
          if (action != null) ...[
            const SizedBox(height: AppSpacing.md),
            action!,
          ],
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
              const SizedBox(height: AppSpacing.md),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: context.textTheme.bodySmall,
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
    final tokens = context.tokens;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 40,
              color: tokens.absent,
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.textTheme.bodyMedium,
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
    this.color,
    this.action,
  });

  final String message;
  final IconData icon;
  final Color? color;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = color ?? context.colors.primary;
    return Container(
      padding: AppSpacing.cardCompact,
      decoration: BoxDecoration(
        color: effectiveColor.withValues(alpha: 0.1),
        borderRadius: AppRadius.mdAll,
        border: Border.all(color: effectiveColor.withValues(alpha: 0.24)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: effectiveColor, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: context.textTheme.bodySmall?.copyWith(
                color: effectiveColor,
                fontWeight: FontWeight.w600,
                height: 1.38,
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
    final tokens = context.tokens;
    final primary = context.colors.primary;
    return CircleAvatar(
      radius: radius,
      backgroundColor: tokens.primarySoft,
      child: Text(
        Fmt.initials(name),
        style: context.textTheme.labelLarge?.copyWith(
          color: primary,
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
