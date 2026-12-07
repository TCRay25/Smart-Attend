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

  Future<Map<String, dynamic>?> scanTeacherBeacon(String? beaconId) async {
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'scanTeacherBeacon',
        {'beacon_id': beaconId ?? ''},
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

  void stopDetection() {
    _setDetecting(false);
  }

  void _setDetecting(bool value) {
    if (_isDetecting == value) return;
    _isDetecting = value;
    notifyListeners();
  }
}
