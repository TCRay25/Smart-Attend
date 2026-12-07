import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/indoor_locator.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

class AdminFloorPlanScreen extends StatefulWidget {
  const AdminFloorPlanScreen({
    super.key,
    required this.building,
    required this.floor,
  });

  final Building building;
  final Floor floor;

  @override
  State<AdminFloorPlanScreen> createState() => _AdminFloorPlanScreenState();
}

class _AdminFloorPlanScreenState extends State<AdminFloorPlanScreen> {
  final TransformationController _transformCtrl = TransformationController();
  late Floor _floor;
  List<Room> _rooms = [];
  List<Room> _initialRooms = [];
  late Floor _initialFloor;
  final Set<String> _dirtyRoomIds = {};
  bool _floorDirty = false;
  String? _selectedRoomId;
  bool _loading = true;
  bool _saving = false;
  bool _resizingCorner = false;
  String? _error;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _floor = widget.floor;
    _initialFloor = widget.floor;
    _load();
  }

  @override
  void dispose() {
    _transformCtrl.dispose();
    super.dispose();
  }

  bool get _hasUnsavedChanges => _dirtyRoomIds.isNotEmpty || _floorDirty;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = context.read<AppState>().repository;
      final floors = await repo.floors(widget.building.id);
      _floor = floors.firstWhere(
        (f) => f.id == widget.floor.id,
        orElse: () => widget.floor,
      );
      final rooms = await repo.rooms(
        buildingId: widget.building.id,
        floorId: _floor.id,
      );
      final aps = await repo.roomAccessPoints(_floor.id);
      if (!mounted) return;
      setState(() {
        _rooms = List<Room>.from(rooms);
        _initialRooms = List<Room>.from(rooms);
        _initialFloor = _floor;
        _aps = aps;
        _dirtyRoomIds.clear();
        _floorDirty = false;
        if (_selectedRoomId == null ||
            !rooms.any((r) => r.id == _selectedRoomId)) {
          _selectedRoomId = rooms.isNotEmpty ? rooms.first.id : null;
        }
        _loading = false;
        _recomputeValidation();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  List<RoomAccessPoint> _aps = [];

  Room? get _selectedRoom {
    if (_selectedRoomId == null) return null;
    for (final r in _rooms) {
      if (r.id == _selectedRoomId) return r;
    }
    return null;
  }

  void _recomputeValidation() {
    // Validate all rooms so overlaps or out-of-bounds are caught immediately.
    for (final room in _rooms) {
      final err = IndoorLocator.validateRoomPlacement(
        floor: _floor,
        candidate: room,
        existingRooms: _rooms,
      );
      if (err != null) {
        _validationError = err;
        return;
      }
    }
    _validationError = null;
  }

  void _updateSelectedRoom(Room updated) {
    final idx = _rooms.indexWhere((r) => r.id == updated.id);
    if (idx < 0) return;
    setState(() {
      _rooms[idx] = updated;
      _dirtyRoomIds.add(updated.id);
      _recomputeValidation();
    });
  }

  Future<void> _saveAll() async {
    _recomputeValidation();
    if (_validationError != null) {
      await showError(context, _validationError!);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = context.read<AppState>().repository;
      if (_floorDirty) {
        _floor = await repo.saveFloor(
          id: _floor.id,
          buildingId: _floor.buildingId,
          floorNumber: _floor.floorNumber,
          name: _floor.name,
          widthM: _floor.widthM,
          lengthM: _floor.lengthM,
          elevationM: _floor.elevationM,
          corridors: _floor.corridors,
        );
      }

      for (final room in List<Room>.from(_rooms)) {
        if (!_dirtyRoomIds.contains(room.id)) continue;
        final saved = await repo.saveRoom(
          id: room.id,
          buildingId: room.buildingId,
          floorId: room.floorId,
          code: room.code,
          name: room.name,
          centerLat: room.centerLat,
          centerLon: room.centerLon,
          widthM: room.widthM,
          lengthM: room.lengthM,
          heightM: room.heightM,
          originXM: room.originXM,
          originYM: room.originYM,
          rotationDeg: room.rotationDeg,
          boundaryType: room.boundaryType,
          boundaryPoints: room.boundaryPoints,
          positioningMode: room.positioningMode,
          minConfidenceScore: room.minConfidenceScore,
          attendanceThreshold: room.attendanceThreshold,
        );
        final idx = _rooms.indexWhere((r) => r.id == room.id);
        if (idx >= 0) {
          _rooms[idx] = saved;
        }
      }

      if (!mounted) return;
      setState(() {
        _initialRooms = List<Room>.from(_rooms);
        _initialFloor = _floor;
        _dirtyRoomIds.clear();
        _floorDirty = false;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved floor plan for ${_floor.name}.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _cancelChanges() async {
    if (!_hasUnsavedChanges) {
      Navigator.of(context).pop();
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard Unsaved Changes?'),
        content: const Text(
          'You have unsaved floor-plan edits. Revert them and keep the last saved layout?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep Editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() {
      _rooms = List<Room>.from(_initialRooms);
      _floor = _initialFloor;
      _dirtyRoomIds.clear();
      _floorDirty = false;
      if (_selectedRoomId != null &&
          !_rooms.any((r) => r.id == _selectedRoomId)) {
        _selectedRoomId = _rooms.isNotEmpty ? _rooms.first.id : null;
      }
      _recomputeValidation();
    });
  }

  ({double x, double y}) _findFreeSpot(double widthM, double lengthM) {
    for (var y = 1.0; y <= (_floor.lengthM - lengthM).clamp(1.0, 200.0); y += 1.0) {
      for (var x = 1.0; x <= (_floor.widthM - widthM).clamp(1.0, 200.0); x += 1.0) {
        final probe = Room(
          id: 'probe',
          buildingId: widget.building.id,
          floorId: _floor.id,
          code: 'NEW',
          name: 'New Room',
          widthM: widthM,
          lengthM: lengthM,
          originXM: x,
          originYM: y,
        );
        if (IndoorLocator.validateRoomPlacement(
              floor: _floor,
              candidate: probe,
              existingRooms: _rooms,
            ) ==
            null) {
          return (x: x, y: y);
        }
      }
    }
    return (x: 1.0, y: 1.0);
  }

  Future<void> _addOrEditRoomDialog([Room? existing]) async {
    final spot = existing == null ? _findFreeSpot(8, 10) : (x: existing.originXM, y: existing.originYM);
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final widthCtrl = TextEditingController(
      text: (existing?.widthM ?? 8).toStringAsFixed(1),
    );
    final lengthCtrl = TextEditingController(
      text: (existing?.lengthM ?? 10).toStringAsFixed(1),
    );
    final heightCtrl = TextEditingController(
      text: (existing?.heightM ?? 3.2).toStringAsFixed(1),
    );
    final xCtrl = TextEditingController(text: spot.x.toStringAsFixed(1));
    final yCtrl = TextEditingController(text: spot.y.toStringAsFixed(1));

    String? dialogError;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setInner) => AlertDialog(
          title: Text(existing == null ? 'Add Room' : 'Edit ${existing.displayLabel}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (dialogError != null) ...[
                  InfoBanner(
                    message: dialogError!,
                    icon: Icons.warning_amber_rounded,
                    color: AppColors.absent,
                  ),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: codeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Room Number (e.g. 301)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Room Name'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: xCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(labelText: 'X (m)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: yCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(labelText: 'Y (m)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: widthCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(labelText: 'Width (m)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: lengthCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(labelText: 'Length (m)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: heightCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(labelText: 'Height (m)'),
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
              onPressed: () {
                final code = codeCtrl.text.trim();
                final w = double.tryParse(widthCtrl.text.trim()) ?? 0;
                final l = double.tryParse(lengthCtrl.text.trim()) ?? 0;
                final h = double.tryParse(heightCtrl.text.trim()) ?? 0;
                final x = double.tryParse(xCtrl.text.trim()) ?? -1;
                final y = double.tryParse(yCtrl.text.trim()) ?? -1;
                if (code.isEmpty) {
                  setInner(() => dialogError = 'Room number is required.');
                  return;
                }
                if (w <= 0 || l <= 0 || h <= 0) {
                  setInner(
                    () => dialogError =
                        'Width, length, and height must be greater than 0.',
                  );
                  return;
                }
                if (x < 0 || y < 0) {
                  setInner(
                    () => dialogError = 'Position X and Y must be >= 0.',
                  );
                  return;
                }
                Navigator.pop(context, true);
              },
              child: Text(existing == null ? 'Add Room' : 'Apply'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;

    final w = double.parse(widthCtrl.text.trim());
    final l = double.parse(lengthCtrl.text.trim());
    final h = double.parse(heightCtrl.text.trim());
    final x = double.parse(xCtrl.text.trim());
    final y = double.parse(yCtrl.text.trim());
    final code = codeCtrl.text.trim();
    final name = nameCtrl.text.trim();

    if (existing == null) {
      setState(() => _saving = true);
      try {
        final created = await context.read<AppState>().repository.saveRoom(
          buildingId: widget.building.id,
          floorId: _floor.id,
          code: code,
          name: name,
          centerLat: widget.building.latitude,
          centerLon: widget.building.longitude,
          widthM: w,
          lengthM: l,
          heightM: h,
          originXM: x,
          originYM: y,
          boundaryType: RoomBoundaryType.rectangle,
          boundaryPoints: [
            RoomPoint(x: x, y: y),
            RoomPoint(x: x + w, y: y),
            RoomPoint(x: x + w, y: y + l),
            RoomPoint(x: x, y: y + l),
          ],
        );
        if (!mounted) return;
        setState(() {
          _rooms.add(created);
          _initialRooms.add(created);
          _selectedRoomId = created.id;
          _saving = false;
          _recomputeValidation();
        });
      } catch (e) {
        if (!mounted) return;
        setState(() => _saving = false);
        await showError(context, e);
      }
    } else {
      final updated = existing.copyWith(
        code: code,
        name: name,
        widthM: w,
        lengthM: l,
        heightM: h,
        originXM: x,
        originYM: y,
        boundaryPoints: [
          RoomPoint(x: x, y: y),
          RoomPoint(x: x + w, y: y),
          RoomPoint(x: x + w, y: y + l),
          RoomPoint(x: x, y: y + l),
        ],
      );
      _updateSelectedRoom(updated);
    }
  }

  Future<void> _deleteSelectedRoom() async {
    final room = _selectedRoom;
    if (room == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${room.displayLabel}?'),
        content: const Text(
          'This removes the room boundary and configuration from this floor.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.absent),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await context.read<AppState>().repository.deleteRoom(room.id);
      if (!mounted) return;
      setState(() {
        _rooms.removeWhere((r) => r.id == room.id);
        _initialRooms.removeWhere((r) => r.id == room.id);
        _dirtyRoomIds.remove(room.id);
        _selectedRoomId = _rooms.isNotEmpty ? _rooms.first.id : null;
        _saving = false;
        _recomputeValidation();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      await showError(context, e);
    }
  }

  Future<void> _addOrEditCorridor([FloorCorridor? existing]) async {
    final labelCtrl = TextEditingController(
      text: existing?.label ?? 'Corridor',
    );
    final xCtrl = TextEditingController(
      text: (existing?.x ?? 1).toStringAsFixed(1),
    );
    final yCtrl = TextEditingController(
      text: (existing?.y ?? 13).toStringAsFixed(1),
    );
    final wCtrl = TextEditingController(
      text: (existing?.width ?? (_floor.widthM - 2).clamp(4, 60))
          .toStringAsFixed(1),
    );
    final lCtrl = TextEditingController(
      text: (existing?.length ?? 3).toStringAsFixed(1),
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'Add Corridor' : 'Edit Corridor'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(labelText: 'Corridor Label'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: xCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(labelText: 'X (m)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: yCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Y (m)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: wCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Width (m)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: lCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Length (m)'),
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
            onPressed: () => Navigator.pop(context, true),
            child: Text(existing == null ? 'Add' : 'Apply'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final nextCorridor = FloorCorridor(
      id: existing?.id ?? 'cor-${DateTime.now().microsecondsSinceEpoch}',
      label: labelCtrl.text.trim().isEmpty
          ? 'Corridor'
          : labelCtrl.text.trim(),
      x: (double.tryParse(xCtrl.text) ?? 1).clamp(0, _floor.widthM),
      y: (double.tryParse(yCtrl.text) ?? 13).clamp(0, _floor.lengthM),
      width: (double.tryParse(wCtrl.text) ?? 10).clamp(1, _floor.widthM),
      length: (double.tryParse(lCtrl.text) ?? 3).clamp(1, _floor.lengthM),
    );
    final nextCorridors = existing == null
        ? [..._floor.corridors, nextCorridor]
        : _floor.corridors
            .map((c) => c.id == existing.id ? nextCorridor : c)
            .toList();
    setState(() {
      _floor = Floor(
        id: _floor.id,
        buildingId: _floor.buildingId,
        floorNumber: _floor.floorNumber,
        name: _floor.name,
        widthM: _floor.widthM,
        lengthM: _floor.lengthM,
        elevationM: _floor.elevationM,
        corridors: nextCorridors,
      );
      _floorDirty = true;
    });
  }

  void _removeCorridor(FloorCorridor c) {
    final next = _floor.corridors.where((item) => item.id != c.id).toList();
    setState(() {
      _floor = Floor(
        id: _floor.id,
        buildingId: _floor.buildingId,
        floorNumber: _floor.floorNumber,
        name: _floor.name,
        widthM: _floor.widthM,
        lengthM: _floor.lengthM,
        elevationM: _floor.elevationM,
        corridors: next,
      );
      _floorDirty = true;
    });
  }

  void _zoomBy(double factor) {
    final current = _transformCtrl.value.clone();
    final currentScale = current.getMaxScaleOnAxis();
    final targetScale = (currentScale * factor).clamp(0.6, 4.0);
    final ratio = targetScale / currentScale;
    _transformCtrl.value = current..scaleByDouble(ratio, ratio, 1.0, 1.0);
  }

  void _resetZoom() {
    _transformCtrl.value = Matrix4.identity();
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedRoom;
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.building.code} · ${_floor.name}'),
        actions: [
          IconButton(
            tooltip: 'Add Room',
            onPressed: _saving ? null : () => _addOrEditRoomDialog(),
            icon: const Icon(Icons.add_box_outlined),
          ),
          IconButton(
            tooltip: 'Add Corridor',
            onPressed: _saving ? null : () => _addOrEditCorridor(),
            icon: const Icon(Icons.route_outlined),
          ),
          if (_hasUnsavedChanges)
            TextButton(
              onPressed: _saving ? null : _cancelChanges,
              child: const Text('Cancel'),
            ),
          TextButton.icon(
            onPressed: _saving || _validationError != null || !_hasUnsavedChanges
                ? null
                : _saveAll,
            icon: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined, size: 18),
            label: const Text('Save'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const LoadingView()
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                if (_error != null) ...[
                  InfoBanner(
                    message: _error!,
                    icon: Icons.error_outline_rounded,
                    color: AppColors.absent,
                  ),
                  const SizedBox(height: 10),
                ],
                if (_validationError != null) ...[
                  InfoBanner(
                    message: _validationError!,
                    icon: Icons.warning_amber_rounded,
                    color: AppColors.absent,
                  ),
                  const SizedBox(height: 10),
                ],
                SectionCard(
                  title:
                      'Floor Plan (${_floor.widthM.toStringAsFixed(0)}m × ${_floor.lengthM.toStringAsFixed(0)}m)',
                  subtitle:
                      'Pinch or use +/- to zoom & pan. Tap a room to select, drag inside to move, or drag bottom-right handle to resize.',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Zoom Out',
                        onPressed: () => _zoomBy(0.8),
                        icon: const Icon(Icons.zoom_out_rounded, size: 20),
                      ),
                      IconButton(
                        tooltip: 'Zoom In',
                        onPressed: () => _zoomBy(1.25),
                        icon: const Icon(Icons.zoom_in_rounded, size: 20),
                      ),
                      IconButton(
                        tooltip: 'Reset View',
                        onPressed: _resetZoom,
                        icon: const Icon(Icons.center_focus_strong_outlined, size: 18),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final canvasWidth = constraints.maxWidth;
                          final pxPerMeterX = canvasWidth / _floor.widthM;
                          final rawHeight = _floor.lengthM * pxPerMeterX;
                          final canvasHeight = rawHeight.clamp(240.0, 440.0);
                          final pxPerMeterY = canvasHeight / _floor.lengthM;
                          final mScale = pxPerMeterX < pxPerMeterY
                              ? pxPerMeterX
                              : pxPerMeterY;

                          return ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              width: canvasWidth,
                              height: canvasHeight,
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: InteractiveViewer(
                                transformationController: _transformCtrl,
                                minScale: 0.6,
                                maxScale: 4.0,
                                boundaryMargin: const EdgeInsets.all(60),
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTapUp: (details) {
                                    final mx = details.localPosition.dx / mScale;
                                    final my = details.localPosition.dy / mScale;
                                    for (final r in _rooms) {
                                      if (IndoorLocator.isPointInPolygon(
                                        RoomPoint(x: mx, y: my),
                                        r.effectivePolygon(),
                                      )) {
                                        setState(() {
                                          _selectedRoomId = r.id;
                                          _recomputeValidation();
                                        });
                                        return;
                                      }
                                    }
                                  },
                                  onPanStart: (details) {
                                    final cur = _selectedRoom;
                                    if (cur == null) return;
                                    final mx = details.localPosition.dx / mScale;
                                    final my = details.localPosition.dy / mScale;
                                    final handleX = cur.originXM + cur.widthM;
                                    final handleY = cur.originYM + cur.lengthM;
                                    final distToHandle =
                                        ((mx - handleX).abs() <= 1.2) &&
                                            ((my - handleY).abs() <= 1.2);
                                    _resizingCorner = distToHandle;
                                  },
                                  onPanUpdate: (details) {
                                    final cur = _selectedRoom;
                                    if (cur == null) return;
                                    final dxM = details.delta.dx / mScale;
                                    final dyM = details.delta.dy / mScale;
                                    if (_resizingCorner) {
                                      final newW = (cur.widthM + dxM).clamp(
                                        2.0,
                                        (_floor.widthM - cur.originXM).clamp(
                                          2.0,
                                          _floor.widthM,
                                        ),
                                      );
                                      final newL = (cur.lengthM + dyM).clamp(
                                        2.0,
                                        (_floor.lengthM - cur.originYM).clamp(
                                          2.0,
                                          _floor.lengthM,
                                        ),
                                      );
                                      final rw = (newW * 2).round() / 2;
                                      final rl = (newL * 2).round() / 2;
                                      _updateSelectedRoom(
                                        cur.copyWith(
                                          widthM: rw,
                                          lengthM: rl,
                                          boundaryPoints: [
                                            RoomPoint(
                                              x: cur.originXM,
                                              y: cur.originYM,
                                            ),
                                            RoomPoint(
                                              x: cur.originXM + rw,
                                              y: cur.originYM,
                                            ),
                                            RoomPoint(
                                              x: cur.originXM + rw,
                                              y: cur.originYM + rl,
                                            ),
                                            RoomPoint(
                                              x: cur.originXM,
                                              y: cur.originYM + rl,
                                            ),
                                          ],
                                        ),
                                      );
                                    } else {
                                      final newX = (cur.originXM + dxM).clamp(
                                        0.0,
                                        (_floor.widthM - cur.widthM).clamp(
                                          0.0,
                                          _floor.widthM,
                                        ),
                                      );
                                      final newY = (cur.originYM + dyM).clamp(
                                        0.0,
                                        (_floor.lengthM - cur.lengthM).clamp(
                                          0.0,
                                          _floor.lengthM,
                                        ),
                                      );
                                      final rx = (newX * 2).round() / 2;
                                      final ry = (newY * 2).round() / 2;
                                      _updateSelectedRoom(
                                        cur.copyWith(
                                          originXM: rx,
                                          originYM: ry,
                                          boundaryPoints: [
                                            RoomPoint(x: rx, y: ry),
                                            RoomPoint(
                                              x: rx + cur.widthM,
                                              y: ry,
                                            ),
                                            RoomPoint(
                                              x: rx + cur.widthM,
                                              y: ry + cur.lengthM,
                                            ),
                                            RoomPoint(
                                              x: rx,
                                              y: ry + cur.lengthM,
                                            ),
                                          ],
                                        ),
                                      );
                                    }
                                  },
                                  onPanEnd: (_) => _resizingCorner = false,
                                  child: CustomPaint(
                                    size: Size(canvasWidth, canvasHeight),
                                    painter: _FloorPlanPainter(
                                      floor: _floor,
                                      rooms: _rooms,
                                      aps: _aps,
                                      selectedRoomId: _selectedRoomId,
                                      hasOverlapError: _validationError != null,
                                      pxPerMeter: mScale,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () => _addOrEditRoomDialog(),
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('Add Room'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () => _addOrEditCorridor(),
                            icon: const Icon(Icons.route_outlined, size: 16),
                            label: const Text('Add Corridor'),
                          ),
                        ],
                      ),
                      if (_floor.corridors.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: _floor.corridors
                              .map(
                                (c) => InputChip(
                                  label: Text(
                                    '${c.label} (${c.width.toStringAsFixed(0)}×${c.length.toStringAsFixed(0)}m)',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  onPressed: () => _addOrEditCorridor(c),
                                  onDeleted: () => _removeCorridor(c),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
                if (selected != null) ...[
                  const SizedBox(height: 14),
                  SectionCard(
                    title: '${selected.displayLabel} · Boundary & Dimensions',
                    subtitle:
                        'Position (${selected.originXM.toStringAsFixed(1)}m, ${selected.originYM.toStringAsFixed(1)}m) · '
                        '${selected.widthM.toStringAsFixed(1)}m × ${selected.lengthM.toStringAsFixed(1)}m × ${selected.heightM.toStringAsFixed(1)}m',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Edit Room Details',
                          onPressed: _saving
                              ? null
                              : () => _addOrEditRoomDialog(selected),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        IconButton(
                          tooltip: 'Delete Room',
                          onPressed: _saving ? null : _deleteSelectedRoom,
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: AppColors.absent,
                          ),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Width: ${selected.widthM.toStringAsFixed(1)} m',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Slider(
                          value: selected.widthM.clamp(2, _floor.widthM),
                          min: 2,
                          max: _floor.widthM,
                          onChanged: (v) {
                            final rw = (v * 2).round() / 2;
                            _updateSelectedRoom(
                              selected.copyWith(
                                widthM: rw,
                                boundaryPoints: [
                                  RoomPoint(
                                    x: selected.originXM,
                                    y: selected.originYM,
                                  ),
                                  RoomPoint(
                                    x: selected.originXM + rw,
                                    y: selected.originYM,
                                  ),
                                  RoomPoint(
                                    x: selected.originXM + rw,
                                    y: selected.originYM + selected.lengthM,
                                  ),
                                  RoomPoint(
                                    x: selected.originXM,
                                    y: selected.originYM + selected.lengthM,
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        Text(
                          'Length: ${selected.lengthM.toStringAsFixed(1)} m',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Slider(
                          value: selected.lengthM.clamp(2, _floor.lengthM),
                          min: 2,
                          max: _floor.lengthM,
                          onChanged: (v) {
                            final rl = (v * 2).round() / 2;
                            _updateSelectedRoom(
                              selected.copyWith(
                                lengthM: rl,
                                boundaryPoints: [
                                  RoomPoint(
                                    x: selected.originXM,
                                    y: selected.originYM,
                                  ),
                                  RoomPoint(
                                    x: selected.originXM + selected.widthM,
                                    y: selected.originYM,
                                  ),
                                  RoomPoint(
                                    x: selected.originXM + selected.widthM,
                                    y: selected.originYM + rl,
                                  ),
                                  RoomPoint(
                                    x: selected.originXM,
                                    y: selected.originYM + rl,
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        Text(
                          'Height: ${selected.heightM.toStringAsFixed(1)} m',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Slider(
                          value: selected.heightM.clamp(2.0, 8.0),
                          min: 2.0,
                          max: 8.0,
                          onChanged: (v) => _updateSelectedRoom(
                            selected.copyWith(heightM: (v * 2).round() / 2),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: _saving || !_hasUnsavedChanges
                                    ? null
                                    : _cancelChanges,
                                child: const Text('Cancel'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: FilledButton.icon(
                                onPressed: _saving ||
                                        _validationError != null ||
                                        !_hasUnsavedChanges
                                    ? null
                                    : _saveAll,
                                icon: const Icon(Icons.save_outlined),
                                label: const Text('Save Floor Plan'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _FloorPlanPainter extends CustomPainter {
  const _FloorPlanPainter({
    required this.floor,
    required this.rooms,
    required this.aps,
    required this.selectedRoomId,
    required this.hasOverlapError,
    required this.pxPerMeter,
  });

  final Floor floor;
  final List<Room> rooms;
  final List<RoomAccessPoint> aps;
  final String? selectedRoomId;
  final bool hasOverlapError;
  final double pxPerMeter;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = AppColors.primaryDark.withValues(alpha: 0.06)
      ..strokeWidth = 1;

    for (var x = 0.0; x <= floor.widthM; x += 2.0) {
      final dx = x * pxPerMeter;
      canvas.drawLine(
        Offset(dx, 0),
        Offset(dx, floor.lengthM * pxPerMeter),
        gridPaint,
      );
    }
    for (var y = 0.0; y <= floor.lengthM; y += 2.0) {
      final dy = y * pxPerMeter;
      canvas.drawLine(
        Offset(0, dy),
        Offset(floor.widthM * pxPerMeter, dy),
        gridPaint,
      );
    }

    for (final c in floor.corridors) {
      final rect = Rect.fromLTWH(
        c.x * pxPerMeter,
        c.y * pxPerMeter,
        c.width * pxPerMeter,
        c.length * pxPerMeter,
      );
      canvas.drawRect(
        rect,
        Paint()..color = AppColors.muted.withValues(alpha: 0.14),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..color = AppColors.muted.withValues(alpha: 0.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: c.label.toUpperCase(),
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 9,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(rect.center.dx - tp.width / 2, rect.center.dy - tp.height / 2),
      );
    }

    for (final room in rooms) {
      final isSelected = room.id == selectedRoomId;
      final poly = room.effectivePolygon();
      if (poly.length < 3) continue;

      final path = Path()
        ..moveTo(poly.first.x * pxPerMeter, poly.first.y * pxPerMeter);
      for (var i = 1; i < poly.length; i++) {
        path.lineTo(poly[i].x * pxPerMeter, poly[i].y * pxPerMeter);
      }
      path.close();

      final color = isSelected && hasOverlapError
          ? AppColors.absent
          : isSelected
              ? AppColors.primary
              : AppColors.primaryDark;

      canvas.drawPath(
        path,
        Paint()..color = color.withValues(alpha: isSelected ? 0.18 : 0.08),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = isSelected ? 2.6 : 1.5
          ..style = PaintingStyle.stroke,
      );

      if (isSelected) {
        final handleCenter = Offset(
          (room.originXM + room.widthM) * pxPerMeter,
          (room.originYM + room.lengthM) * pxPerMeter,
        );
        canvas.drawCircle(handleCenter, 6, Paint()..color = color);
        canvas.drawCircle(
          handleCenter,
          3,
          Paint()..color = Colors.white,
        );
      }

      var cx = 0.0;
      var cy = 0.0;
      for (final p in poly) {
        cx += p.x;
        cy += p.y;
      }
      cx = (cx / poly.length) * pxPerMeter;
      cy = (cy / poly.length) * pxPerMeter;

      final tp = TextPainter(
        text: TextSpan(
          text:
              '${room.displayLabel}\n${room.widthM.toStringAsFixed(0)}×${room.lengthM.toStringAsFixed(0)}m',
          style: TextStyle(
            color: isSelected && hasOverlapError
                ? AppColors.absent
                : AppColors.ink,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx - tp.width / 2, cy - tp.height / 2));
    }

    final apPaint = Paint()..color = AppColors.accent;
    for (final ap in aps) {
      canvas.drawCircle(
        Offset(ap.posXM * pxPerMeter, ap.posYM * pxPerMeter),
        4.5,
        apPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FloorPlanPainter oldDelegate) => true;
}
