import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _thresholdCtrl = TextEditingController();
  final _sessionMinsCtrl = TextEditingController();
  final _graceSecsCtrl = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _thresholdCtrl.dispose();
    _sessionMinsCtrl.dispose();
    _graceSecsCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final settings = await context.read<AppState>().repository.appSettings();
      if (!mounted) return;
      _thresholdCtrl.text = '${settings.attendanceThreshold}';
      _sessionMinsCtrl.text = '${settings.defaultSessionMinutes}';
      _graceSecsCtrl.text = '${settings.offlineGraceSeconds}';
      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = AppSettings(
        attendanceThreshold: int.parse(_thresholdCtrl.text.trim()),
        defaultSessionMinutes: int.parse(_sessionMinsCtrl.text.trim()),
        offlineGraceSeconds: int.parse(_graceSecsCtrl.text.trim()),
      );
      await context.read<AppState>().repository.updateAppSettings(updated);
      if (!mounted) return;
      setState(() => _saving = false);
      final lang = context.read<AppState>().language;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.t('settings_saved', lang))),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<AppState>().language;
    final tokens = context.tokens;

    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('settings_label', lang))),
      body: _loading
          ? const LoadingView()
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                if (_error != null) ...[
                  InfoBanner(
                    message: _error!,
                    icon: Icons.error_outline_rounded,
                    color: tokens.absent,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                SectionCard(
                  title: L10n.t('settings_label', lang),
                  subtitle:
                      'Institution-wide attendance rules and session defaults.',
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _thresholdCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: '${L10n.t('threshold', lang)} (0–100%)',
                            prefixIcon: const Icon(Icons.percent_rounded),
                          ),
                          validator: (v) {
                            final n = int.tryParse(v?.trim() ?? '');
                            if (n == null || n < 0 || n > 100) {
                              return 'Enter a whole number between 0 and 100';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _sessionMinsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: L10n.t('default_session_minutes', lang),
                            prefixIcon: const Icon(Icons.timer_outlined),
                          ),
                          validator: (v) {
                            final n = int.tryParse(v?.trim() ?? '');
                            if (n == null || n < 5 || n > 240) {
                              return 'Enter minutes between 5 and 240';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _graceSecsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: L10n.t('offline_grace_seconds', lang),
                            prefixIcon: const Icon(Icons.cloud_off_outlined),
                          ),
                          validator: (v) {
                            final n = int.tryParse(v?.trim() ?? '');
                            if (n == null || n < 30 || n > 3600) {
                              return 'Enter seconds between 30 and 3600';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 18),
                        FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: context.colors.onPrimary,
                                  ),
                                )
                              : const Icon(Icons.save_outlined),
                          label: Text(L10n.t('save', lang)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
