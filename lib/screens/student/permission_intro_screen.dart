import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

enum _PermissionOutcome { initial, deniedOnce, permanentlyDenied, locationOff }

class PermissionIntroScreen extends StatefulWidget {
  const PermissionIntroScreen({super.key, this.onGranted});

  final VoidCallback? onGranted;

  @override
  State<PermissionIntroScreen> createState() => _PermissionIntroScreenState();
}

class _PermissionIntroScreenState extends State<PermissionIntroScreen>
    with WidgetsBindingObserver {
  bool _busy = false;
  _PermissionOutcome _outcome = _PermissionOutcome.initial;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _outcome != _PermissionOutcome.initial) {
      _recheckOnResume();
    }
  }

  Future<void> _recheckOnResume() async {
    final app = context.read<AppState>();
    final caps = await app.indoorPositioning.getCapabilities();
    if (!mounted) return;
    if (caps.locationPermissionGranted && caps.locationEnabled) {
      await app.recordLocationConsent();
      if (!mounted) return;
      widget.onGranted?.call();
    } else if (caps.locationPermissionGranted && !caps.locationEnabled) {
      setState(() => _outcome = _PermissionOutcome.locationOff);
    }
  }

  Future<void> _onPrimaryTap() async {
    final app = context.read<AppState>();
    if (_outcome == _PermissionOutcome.permanentlyDenied) {
      await app.indoorPositioning.openAppPermissionSettings();
      return;
    }
    if (_outcome == _PermissionOutcome.locationOff) {
      await app.indoorPositioning.openLocationSettings();
      return;
    }

    setState(() => _busy = true);
    try {
      final caps = await app.indoorPositioning.requestPermissions();
      if (!mounted) return;

      // In demo mode on non-Android hosts (desktop/web), allow proceeding cleanly.
      final granted =
          caps.locationPermissionGranted ||
          (app.isDemo && !caps.locationSupported);

      if (granted && (caps.locationEnabled || !caps.locationSupported)) {
        await app.recordLocationConsent();
        if (!mounted) return;
        setState(() => _busy = false);
        widget.onGranted?.call();
        return;
      }

      if (granted && !caps.locationEnabled) {
        setState(() {
          _outcome = _PermissionOutcome.locationOff;
          _busy = false;
        });
        return;
      }

      final permanentlyDenied = await app.indoorPositioning
          .isLocationPermanentlyDenied();
      if (!mounted) return;
      setState(() {
        _outcome = permanentlyDenied
            ? _PermissionOutcome.permanentlyDenied
            : _PermissionOutcome.deniedOnce;
        _busy = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _outcome = _PermissionOutcome.deniedOnce;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<AppState>().language;
    final tokens = context.tokens;

    final String primaryLabel = switch (_outcome) {
      _PermissionOutcome.initial => L10n.t('allow', lang),
      _PermissionOutcome.deniedOnce => L10n.t('try_again', lang),
      _PermissionOutcome.permanentlyDenied => L10n.t('open_settings', lang),
      _PermissionOutcome.locationOff => L10n.t('turn_on_location', lang),
    };

    final String? hintMessage = switch (_outcome) {
      _PermissionOutcome.initial => null,
      _PermissionOutcome.deniedOnce => L10n.t(
        'location_denied_once_hint',
        lang,
      ),
      _PermissionOutcome.permanentlyDenied => L10n.t(
        'location_permanently_denied_hint',
        lang,
      ),
      _PermissionOutcome.locationOff => L10n.t(
        'location_service_off_hint',
        lang,
      ),
    };

    return Scaffold(
      appBar: AppBar(actions: const [LanguageToggleChip(), SizedBox(width: 8)]),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: tokens.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.location_on_rounded,
                  size: 42,
                  color: context.colors.primary,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                L10n.t('location_permission_title', lang),
                textAlign: TextAlign.center,
                style: context.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                L10n.t('location_permission_body', lang),
                textAlign: TextAlign.center,
                style: context.textTheme.bodyMedium?.copyWith(
                  color: tokens.muted,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                L10n.t('bluetooth_scan_explanation', lang),
                textAlign: TextAlign.center,
                style: context.textTheme.bodySmall?.copyWith(
                  color: tokens.muted,
                  height: 1.4,
                ),
              ),
              if (hintMessage != null) ...[
                const SizedBox(height: 20),
                InfoBanner(
                  message: hintMessage,
                  icon: Icons.info_outline_rounded,
                  color: _outcome == _PermissionOutcome.locationOff
                      ? tokens.unknown
                      : tokens.absent,
                ),
              ],
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _busy ? null : _onPrimaryTap,
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(primaryLabel),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
