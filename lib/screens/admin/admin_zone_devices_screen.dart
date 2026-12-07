import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

class AdminZoneDevicesScreen extends StatefulWidget {
  const AdminZoneDevicesScreen({super.key});

  @override
  State<AdminZoneDevicesScreen> createState() => _AdminZoneDevicesScreenState();
}

class _AdminZoneDevicesScreenState extends State<AdminZoneDevicesScreen> {
  List<ZoneLayout> _layouts = const [];
  ZoneLayout? _selectedLayout;
  List<ZoneDevice> _devices = const [];
  List<String> _cidrs = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = context.read<AppState>().repository;
      final layouts = await repo.zoneLayouts();
      final selected = _selectedLayout != null
          ? layouts.cast<ZoneLayout?>().firstWhere(
              (l) => l?.id == _selectedLayout!.id,
              orElse: () => layouts.isNotEmpty ? layouts.first : null,
            )
          : (layouts.isNotEmpty ? layouts.first : null);
      final devices = await repo.zoneDevices(layoutId: selected?.id);
      final cidrs = await repo.campusCidrs();
      if (!mounted) return;
      setState(() {
        _layouts = layouts;
        _selectedLayout = selected;
        _devices = devices;
        _cidrs = cidrs;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _editLayout({ZoneLayout? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final widthCtrl = TextEditingController(
      text: (existing?.widthM ?? 12.0).toStringAsFixed(1),
    );
    final lengthCtrl = TextEditingController(
      text: (existing?.lengthM ?? 14.0).toStringAsFixed(1),
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'New Zone Layout' : 'Edit Zone Layout'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Layout name'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: widthCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Width (m)'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: lengthCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Length (m)'),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final w = double.tryParse(widthCtrl.text) ?? 12.0;
              final l = double.tryParse(lengthCtrl.text) ?? 14.0;
              if (nameCtrl.text.trim().isEmpty || w <= 0 || l <= 0) return;
              final layout = await context
                  .read<AppState>()
                  .repository
                  .saveZoneLayout(
                    id: existing?.id,
                    name: nameCtrl.text.trim(),
                    widthM: w,
                    lengthM: l,
                  );
              _selectedLayout = layout;
              if (context.mounted) Navigator.pop(context, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    widthCtrl.dispose();
    lengthCtrl.dispose();
    if (saved == true) await _load();
  }

  Future<void> _editDevice({ZoneDevice? existing, double? tapX, double? tapY}) async {
    final layout = _selectedLayout;
    if (layout == null) {
      await _editLayout();
      return;
    }
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final ipCtrl = TextEditingController(text: existing?.ipAddress ?? '');
    final macCtrl = TextEditingController(text: existing?.mac ?? '');
    final xCtrl = TextEditingController(
      text: (tapX ?? existing?.xM ?? (layout.widthM / 2)).toStringAsFixed(1),
    );
    final yCtrl = TextEditingController(
      text: (tapY ?? existing?.yM ?? (layout.lengthM / 2)).toStringAsFixed(1),
    );
    final txCtrl = TextEditingController(
      text: (existing?.txPowerDbm ?? -59.0).toStringAsFixed(1),
    );
    final nCtrl = TextEditingController(
      text: (existing?.pathLossN ?? 2.4).toStringAsFixed(2),
    );
    var kind = existing?.kind ?? 'ble';

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setInner) => AlertDialog(
          title: Text(existing == null ? 'Register Zone Device' : 'Edit Device'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Device name'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: ipCtrl,
                  decoration: const InputDecoration(
                    labelText: 'IP address (e.g. 192.168.1.101)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: macCtrl,
                  decoration: const InputDecoration(
                    labelText: 'MAC / BSSID (e.g. a4:c1:38:00:01:01)',
                  ),
                ),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'ble', label: Text('BLE')),
                    ButtonSegment(value: 'wifi', label: Text('Wi-Fi')),
                  ],
                  selected: {kind},
                  onSelectionChanged: (s) => setInner(() => kind = s.first),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: xCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'X (m)'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: yCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Y (m)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: txCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Tx @1m (dBm)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: nCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Path-loss n',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                await context.read<AppState>().repository.saveZoneDevice(
                  id: existing?.id,
                  layoutId: layout.id,
                  name: nameCtrl.text.trim(),
                  ipAddress: ipCtrl.text.trim(),
                  mac: macCtrl.text.trim(),
                  kind: kind,
                  xM: (double.tryParse(xCtrl.text) ?? 0).clamp(
                    0.0,
                    layout.widthM,
                  ),
                  yM: (double.tryParse(yCtrl.text) ?? 0).clamp(
                    0.0,
                    layout.lengthM,
                  ),
                  txPowerDbm: double.tryParse(txCtrl.text) ?? -59.0,
                  pathLossN: (double.tryParse(nCtrl.text) ?? 2.4).clamp(
                    1.0,
                    5.0,
                  ),
                );
                if (context.mounted) Navigator.pop(context, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    ipCtrl.dispose();
    macCtrl.dispose();
    xCtrl.dispose();
    yCtrl.dispose();
    txCtrl.dispose();
    nCtrl.dispose();
    if (saved == true) await _load();
  }

  Future<void> _editCampusCidrs() async {
    final ctrl = TextEditingController(text: _cidrs.join(', '));
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          L10n.t('campus_cidrs', context.read<AppState>().language),
        ),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Comma-separated CIDRs',
            hintText: '103.145.120.0/24, 192.168.1.0/24',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final list = ctrl.text
                  .split(',')
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty)
                  .toList();
              await context.read<AppState>().repository.updateCampusCidrs(list);
              if (context.mounted) Navigator.pop(context, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<AppState>().language;
    final tokens = context.tokens;
    final onlineCount = _devices.where((d) => d.isOnline).length;
    final offlineCount = _devices.length - onlineCount;

    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('zone_devices', lang)),
        actions: [
          IconButton(
            tooltip: 'New Layout',
            onPressed: () => _editLayout(),
            icon: const Icon(Icons.add_box_outlined),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editDevice(),
        icon: const Icon(Icons.add_rounded),
        label: Text(L10n.t('add_device', lang)),
      ),
      body: _loading
          ? const LoadingView()
          : _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
              children: [
                if (_layouts.isNotEmpty) ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _layouts.map((layout) {
                        final selected = _selectedLayout?.id == layout.id;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(
                              '${layout.name} (${layout.widthM.toStringAsFixed(0)}×${layout.lengthM.toStringAsFixed(0)}m)',
                            ),
                            selected: selected,
                            onSelected: (_) {
                              setState(() => _selectedLayout = layout);
                              _load();
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_selectedLayout != null)
                  SectionCard(
                    title: '${L10n.t('zone_layout', lang)} · ${_selectedLayout!.name}',
                    subtitle:
                        'Tap anywhere on the rectangle to place a new fixed device · $onlineCount ${L10n.t('online', lang)}, $offlineCount ${L10n.t('offline', lang)}',
                    trailing: TextButton(
                      onPressed: () => _editLayout(existing: _selectedLayout),
                      child: const Text('Resize'),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final layout = _selectedLayout!;
                        final w = constraints.maxWidth;
                        final h = (w * (layout.lengthM / layout.widthM)).clamp(
                          180.0,
                          280.0,
                        );
                        return GestureDetector(
                          onTapUp: (details) {
                            final dx = (details.localPosition.dx / w) *
                                layout.widthM;
                            final dy = (details.localPosition.dy / h) *
                                layout.lengthM;
                            _editDevice(tapX: dx, tapY: dy);
                          },
                          child: Container(
                            width: w,
                            height: h,
                            decoration: BoxDecoration(
                              color: tokens.surfaceSubtle,
                              borderRadius: AppRadius.mdAll,
                              border: Border.all(
                                color: context.colors.primary,
                                width: 1.8,
                              ),
                            ),
                            child: Stack(
                              children: [
                                for (final d in _devices)
                                  Positioned(
                                    left: ((d.xM / layout.widthM) * w - 14)
                                        .clamp(4.0, w - 32),
                                    top: ((d.yM / layout.lengthM) * h - 14)
                                        .clamp(4.0, h - 32),
                                    child: GestureDetector(
                                      onTap: () => _editDevice(existing: d),
                                      child: Tooltip(
                                        message:
                                            '${d.name} (${d.ipAddress}) · ${d.isOnline ? 'Online' : 'Offline'}',
                                        child: Container(
                                          width: 28,
                                          height: 28,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: d.isOnline
                                                ? tokens.present
                                                : tokens.absent,
                                            border: Border.all(
                                              color: Colors.white,
                                              width: 2,
                                            ),
                                          ),
                                          child: Icon(
                                            d.kind == 'wifi'
                                                ? Icons.wifi_rounded
                                                : Icons.bluetooth_rounded,
                                            size: 14,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 12),
                SectionCard(
                  title: L10n.t('campus_cidrs', lang),
                  subtitle:
                      'Soft signal: requests outside these CIDRs receive lower confidence (never the only check).',
                  trailing: TextButton(
                    onPressed: _editCampusCidrs,
                    child: const Text('Edit'),
                  ),
                  child: _cidrs.isEmpty
                      ? Text(
                          'No CIDRs configured (campus IP check inactive).',
                          style: context.textTheme.bodySmall,
                        )
                      : Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: _cidrs
                              .map((c) => Chip(label: Text(c)))
                              .toList(),
                        ),
                ),
                const SizedBox(height: 14),
                if (_devices.isEmpty)
                  const EmptyState(
                    icon: Icons.router_outlined,
                    message: 'No fixed zone devices registered yet.',
                  )
                else
                  ..._devices.map(
                    (d) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SectionCard(
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: d.isOnline
                                ? tokens.presentSoft
                                : tokens.absentSoft,
                            child: Icon(
                              d.kind == 'wifi'
                                  ? Icons.wifi_rounded
                                  : Icons.bluetooth_rounded,
                              color: d.isOnline ? tokens.present : tokens.absent,
                            ),
                          ),
                          title: Text(
                            d.name,
                            style: context.textTheme.titleSmall,
                          ),
                          subtitle: Text(
                            '${d.ipAddress.isNotEmpty ? d.ipAddress : 'No IP'} · (${d.xM.toStringAsFixed(1)}m, ${d.yM.toStringAsFixed(1)}m)'
                            '${d.lastSeenAt != null ? ' · Seen ${Fmt.time(d.lastSeenAt!)}' : ' · Never seen'}',
                            style: context.textTheme.bodySmall,
                          ),
                          trailing: Container(
                            padding: AppSpacing.pill,
                            decoration: BoxDecoration(
                              color: d.isOnline
                                  ? tokens.presentSoft
                                  : tokens.absentSoft,
                              borderRadius: AppRadius.smAll,
                            ),
                            child: Text(
                              d.isOnline
                                  ? L10n.t('online', lang)
                                  : L10n.t('offline', lang),
                              style: context.textTheme.labelSmall?.copyWith(
                                color: d.isOnline
                                    ? tokens.present
                                    : tokens.absent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          onTap: () => _editDevice(existing: d),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
