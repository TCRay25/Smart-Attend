import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/domain.dart';

class IndoorPositioningService extends ChangeNotifier {
  static const MethodChannel _channel = MethodChannel(
    'gstu.smart_attendance/indoor_location',
  );

  bool _isDetecting = false;
  bool get isDetecting => _isDetecting;

  bool _bleBeaconActive = false;
  bool get bleBeaconActive => _bleBeaconActive;

  Future<bool> startBleBeacon(String beaconId) async {
    if (kIsWeb || !Platform.isAndroid) {
      _bleBeaconActive = false;
      notifyListeners();
      return false;
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'startBleBeacon',
        {'beacon_id': beaconId},
      );
      _bleBeaconActive = raw?['active'] == true;
      notifyListeners();
      return _bleBeaconActive;
    } on PlatformException {
      _bleBeaconActive = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> stopBleBeacon() async {
    if (_bleBeaconActive) {
      _bleBeaconActive = false;
      notifyListeners();
    }
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('stopBleBeacon');
    } on PlatformException {
      // Ignore cleanup errors on unsupported devices.
    }
  }

  Future<Map<String, dynamic>?> scanTeacherBeacon(
    String? beaconId, {
    int durationMs = 5000,
  }) async {
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'scanTeacherBeacon',
        {'beacon_id': beaconId ?? '', 'duration_ms': durationMs},
      );
      return raw;
    } on PlatformException {
      return null;
    }
  }

  Future<bool> isGoogleMapsConfigured() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('isGoogleMapsConfigured');
      return ok == true;
    } on PlatformException {
      return false;
    }
  }

  Future<HardwareCapabilities> getCapabilities() async {
    if (kIsWeb || !Platform.isAndroid) {
      return HardwareCapabilities(
        platform: kIsWeb ? 'web' : Platform.operatingSystem,
        wifiSupported: false,
        wifiEnabled: false,
        rttSupported: false,
        locationSupported: false,
        locationEnabled: false,
        locationPermissionGranted: false,
        nearbyWifiPermissionGranted: false,
        barometerSupported: false,
        limitationReason: Platform.isIOS
            ? 'iOS restricts Wi-Fi AP scanning (TN3111) and lacks Wi-Fi RTT APIs; room verification uses assisted teacher review.'
            : 'Native Android Wi-Fi RTT / Wi-Fi AP scanning is unavailable on this platform.',
      );
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getCapabilities',
      );
      if (raw == null) {
        return const HardwareCapabilities(
          platform: 'android',
          wifiSupported: false,
          wifiEnabled: false,
          rttSupported: false,
          locationSupported: false,
          locationEnabled: false,
          locationPermissionGranted: false,
          nearbyWifiPermissionGranted: false,
          barometerSupported: false,
          limitationReason: 'Native indoor location plugin unavailable.',
        );
      }
      return HardwareCapabilities.fromJson(raw);
    } on PlatformException catch (error) {
      return HardwareCapabilities(
        platform: 'android',
        wifiSupported: false,
        wifiEnabled: false,
        rttSupported: false,
        locationSupported: false,
        locationEnabled: false,
        locationPermissionGranted: false,
        nearbyWifiPermissionGranted: false,
        barometerSupported: false,
        limitationReason: error.message ?? 'Capability check failed.',
      );
    }
  }

  Future<HardwareCapabilities> requestPermissions() async {
    if (kIsWeb || !Platform.isAndroid) {
      return getCapabilities();
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'requestPermissions',
      );
      return raw == null
          ? await getCapabilities()
          : HardwareCapabilities.fromJson(raw);
    } on PlatformException {
      return getCapabilities();
    }
  }

  Future<bool> isLocationPermanentlyDenied() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      return false;
    }
    try {
      return await Permission.locationWhenInUse.isPermanentlyDenied;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openAppPermissionSettings() async {
    try {
      return await openAppSettings();
    } catch (_) {
      return false;
    }
  }

  Future<void> openLocationSettings() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('openLocationSettings');
    } on PlatformException {
      // Ignore on unsupported devices.
    }
  }

  Future<IndoorProbePayload> captureProbe() async {
    _setDetecting(true);
    try {
      if (kIsWeb || !Platform.isAndroid) {
        return IndoorProbePayload(
          capturedAt: DateTime.now(),
          limitationNote: Platform.isIOS
              ? 'iOS restricts multi-AP Wi-Fi scanning and 802.11mc RTT; room verification requires teacher review.'
              : 'Wi-Fi indoor scan is only implemented on Android hardware.',
        );
      }
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'probeIndoorLocation',
      );
      if (raw == null) {
        return IndoorProbePayload(
          capturedAt: DateTime.now(),
          limitationNote: 'No sensor payload returned by Android.',
        );
      }
      return IndoorProbePayload.fromJson(raw);
    } on PlatformException catch (error) {
      return IndoorProbePayload(
        capturedAt: DateTime.now(),
        limitationNote: error.message ?? 'Indoor probe failed.',
      );
    } finally {
      _setDetecting(false);
    }
  }

  /// Captures a teacher zone anchor: waits up to [timeout] (default 10s) for
  /// a GPS fix with accuracy < [targetAccuracyM] (default 20m), plus Wi-Fi
  /// scan samples (`{bssid, rssi}`). Reports progress via [onProgress].
  Future<Map<String, dynamic>> captureZoneAnchor({
    Duration timeout = const Duration(seconds: 10),
    double targetAccuracyM = 20.0,
    void Function(String status)? onProgress,
  }) async {
    onProgress?.call('Capturing GPS fix & Wi-Fi anchor…');
    if (kIsWeb || !Platform.isAndroid) {
      final probe = await captureProbe();
      return _anchorMapFromProbe(probe);
    }

    final deadline = DateTime.now().add(timeout);
    IndoorProbePayload best = await captureProbe();
    var attempt = 1;

    while (DateTime.now().isBefore(deadline)) {
      final acc = best.gpsAccuracyM;
      if (best.latitude != null &&
          best.longitude != null &&
          acc != null &&
          acc > 0 &&
          acc < targetAccuracyM) {
        onProgress?.call('GPS locked (±${acc.round()}m)');
        break;
      }
      final secsLeft = deadline.difference(DateTime.now()).inSeconds.clamp(0, 10);
      onProgress?.call(
        acc != null
            ? 'Refining GPS (±${acc.round()}m, ${secsLeft}s left)…'
            : 'Waiting for GPS fix (${secsLeft}s left)…',
      );
      await Future<void>.delayed(const Duration(seconds: 2));
      attempt++;
      final next = await captureProbe();
      final bestAcc = best.gpsAccuracyM ?? double.infinity;
      final nextAcc = next.gpsAccuracyM ?? double.infinity;
      if (next.latitude != null &&
          next.longitude != null &&
          (best.latitude == null || nextAcc < bestAcc)) {
        best = next;
      } else if (next.wifiSamples.length > best.wifiSamples.length &&
          best.latitude == null) {
        best = next;
      }
      if (attempt >= 5) break;
    }

    return _anchorMapFromProbe(best);
  }

  Map<String, dynamic> _anchorMapFromProbe(IndoorProbePayload probe) {
    final wifi = probe.wifiSamples
        .map((s) => {'bssid': s.bssid, 'rssi': s.rssi})
        .toList();
    return {
      'lat': probe.latitude,
      'lon': probe.longitude,
      'accuracy': probe.gpsAccuracyM,
      'latitude': probe.latitude,
      'longitude': probe.longitude,
      'gps_accuracy_m': probe.gpsAccuracyM,
      'wifi': wifi,
      'wifi_samples': probe.wifiSamples.map((s) => s.toJson()).toList(),
    };
  }

  void stopDetection() {
    _setDetecting(false);
  }

  void _setDetecting(bool value) {
    if (_isDetecting == value) return;
    _isDetecting = value;
    notifyListeners();
  }
}
