import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/app_exception.dart';
import '../core/canonical_json.dart';
import '../core/csv_parser.dart';
import '../core/indoor_locator.dart';
import '../core/localization.dart';
import '../data/app_repository.dart';
import '../models/domain.dart';
import 'device_identity_service.dart';
import 'indoor_positioning_service.dart';
import 'integrity_service.dart';
import 'offline_queue.dart';

class AppState extends ChangeNotifier {
  static const String locationConsentPrefsKey = 'location_consent_v1';

  AppState({
    required this.repository,
    required this.identity,
    required this.integrity,
    required this.offlineQueue,
    required this.preferences,
    required this.indoorPositioning,
    this.bindingRetryDelays = const [
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 10),
    ],
  });

  final AppRepository repository;
  final DeviceIdentityService identity;
  final IntegrityService integrity;
  final OfflineQueue offlineQueue;
  final SharedPreferences preferences;
  final IndoorPositioningService indoorPositioning;
  final List<Duration> bindingRetryDelays;
  final Uuid _uuid = const Uuid();

  AppUser? _user;
  AppLanguage _language = AppLanguage.en;
  IndoorLocationConfig _indoorConfig = const IndoorLocationConfig();
  DeviceBindingState _deviceBindingState = DeviceBindingState.bound;
  HardwareCapabilities? _lastCapabilities;
  int _offlineCount = 0;
  bool _busy = false;
  bool _initialized = false;

  AppUser? get user => _user;
  AppLanguage get language => _language;
  IndoorLocationConfig get indoorConfig => _indoorConfig;
  DeviceBindingState get deviceBindingState => _deviceBindingState;
  HardwareCapabilities? get lastCapabilities => _lastCapabilities;
  int get offlineCount => _offlineCount;
  bool get busy => _busy;
  bool get initialized => _initialized;
  bool get isDemo => repository.isDemo;
  bool get isSignedIn => _user != null;
  bool get canCheckIn =>
      _user?.deviceStatus == DeviceStatus.approved &&
      _deviceBindingState == DeviceBindingState.bound;
  bool get hasLocationConsent =>
      preferences.getBool(locationConsentPrefsKey) == true ||
      _user?.locationConsentAt != null;
  bool get shouldShowPermissionIntro =>
      (_user?.isStudent ?? false) && !hasLocationConsent;
  bool get isLocationPermissionRevoked =>
      hasLocationConsent &&
      _lastCapabilities != null &&
      _lastCapabilities!.locationSupported &&
      !_lastCapabilities!.locationPermissionGranted;
  bool get isBluetoothPermissionRevoked =>
      hasLocationConsent &&
      _lastCapabilities != null &&
      _lastCapabilities!.platform == 'android' &&
      !_lastCapabilities!.bluetoothScanPermissionGranted;

  Future<void> initialize() async {
    if (_initialized) return;
    final storedLanguage = preferences.getString('app_language');
    if (storedLanguage == 'bn') {
      _language = AppLanguage.bn;
    } else {
      _language = AppLanguage.en;
    }
    L10n.current = _language;
    _offlineCount = offlineQueue.count;
    try {
      _indoorConfig = await repository.indoorConfig();
    } catch (_) {
      // Keep defaults when config is unavailable.
    }
    try {
      _user = await repository.restoreSession();
      if (_user != null) {
        await _ensureDeviceBinding();
        if (_user!.isStudent) {
          await refreshCapabilitiesSilently();
        }
      }
    } catch (_) {
      _user = null;
    }
    _initialized = true;
    notifyListeners();
    unawaited(integrity.warmUp());
  }

  Future<void> setLanguage(AppLanguage language) async {
    _language = language;
    L10n.current = language;
    await preferences.setString('app_language', language.name);
    notifyListeners();
  }

  Future<void> refreshIndoorConfig() async {
    try {
      _indoorConfig = await repository.indoorConfig();
      notifyListeners();
    } catch (_) {
      // Ignore refresh failure.
    }
  }

  Future<AppUser> login({
    required String identifier,
    required String password,
  }) async {
    _setBusy(true);
    try {
      _user = await repository.login(
        identifier: identifier,
        password: password,
      );
      await _ensureDeviceBinding();
      if (_user?.isStudent == true) {
        await refreshCapabilitiesSilently();
      }
      _indoorConfig = await repository.indoorConfig();
      return _user!;
    } finally {
      _setBusy(false);
    }
  }

  Future<String> requestPasswordReset(String identifier) =>
      repository.requestPasswordReset(identifier);

  Future<void> logout() async {
    indoorPositioning.stopDetection();
    await repository.logout();
    _user = null;
    _deviceBindingState = DeviceBindingState.bound;
    _lastCapabilities = null;
    _offlineCount = offlineQueue.count;
    notifyListeners();
  }

  Future<AppUser> updateProfile({
    required String fullName,
    String fullNameBn = '',
    String phone = '',
    String email = '',
  }) async {
    final updated = await repository.updateProfile(
      fullName: fullName,
      fullNameBn: fullNameBn,
      phone: phone,
      email: email,
    );
    _user = updated;
    notifyListeners();
    return updated;
  }

  Future<RegistrationResult> registerStudent({
    required String fullName,
    required String studentId,
    required String departmentId,
    required String semesterId,
    required String sessionLabel,
    required String email,
    required String password,
  }) {
    return repository.registerStudent(
      fullName: fullName,
      studentId: studentId,
      departmentId: departmentId,
      semesterId: semesterId,
      sessionLabel: sessionLabel,
      email: email,
      password: password,
    );
  }

  Future<RegistrationResult> registerTeacher({
    required String fullName,
    required String teacherId,
    required String departmentId,
    required String email,
    required String password,
  }) {
    return repository.registerTeacher(
      fullName: fullName,
      teacherId: teacherId,
      departmentId: departmentId,
      email: email,
      password: password,
    );
  }

  Future<void> refreshCapabilitiesSilently() async {
    try {
      _lastCapabilities = await indoorPositioning.getCapabilities();
      notifyListeners();
    } catch (_) {
      // Ignore silent capability check errors.
    }
  }

  Future<void> recordLocationConsent() async {
    await preferences.setBool(locationConsentPrefsKey, true);
    try {
      final consentAt = await repository.recordLocationConsent();
      if (_user != null) {
        _user = _user!.copyWith(locationConsentAt: consentAt);
      }
    } catch (_) {
      // Keep local consent flag even if offline; server sync can catch up later.
    }
    await refreshCapabilitiesSilently();
    notifyListeners();
  }

  Future<void> ensureDeviceBinding() => _ensureDeviceBinding();

  Future<DeviceStatus> bindDevice() async {
    final profile = await identity.profile();
    final requestHash = sha256
        .convert(
          utf8.encode(
            '${profile.fingerprintHash}:${profile.platform}:${profile.model}',
          ),
        )
        .toString();
    final integrityToken = await integrity.token(requestHash);
    final status = await repository.bindDevice(
      profile,
      integrityToken: integrityToken,
    );
    _deviceBindingState = status == DeviceStatus.approved
        ? DeviceBindingState.bound
        : DeviceBindingState.pendingApproval;
    if (_user != null) {
      _user = _user!.copyWith(deviceStatus: status);
      notifyListeners();
    }
    return status;
  }

  Future<void> _ensureDeviceBinding() async {
    final user = _user;
    if (user == null || !user.isStudent) return;

    final maxAttempts = 1 + bindingRetryDelays.length;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        final status = await bindDevice();
        _deviceBindingState = status == DeviceStatus.approved
            ? DeviceBindingState.bound
            : DeviceBindingState.pendingApproval;
        _user = _user?.copyWith(deviceStatus: status);
        notifyListeners();
        return;
      } catch (_) {
        if (attempt < bindingRetryDelays.length) {
          final delay = bindingRetryDelays[attempt];
          if (delay > Duration.zero) {
            await Future<void>.delayed(delay);
          }
          if (_user == null) return;
        }
      }
    }
    _deviceBindingState = DeviceBindingState.failed;
    notifyListeners();
  }

  Future<PresentResult> submitRoomCheckIn({
    required ClassSession session,
    Room? targetRoom,
    required IndoorProbePayload probe,
    required IndoorEvaluationResult evaluation,
  }) async {
    final roomId = targetRoom?.id ?? session.roomId ?? '';
    final nonce = _uuid.v4();
    final timestampMs = DateTime.now().millisecondsSinceEpoch;
    final rawPayload = <String, dynamic>{
      'session_id': session.id,
      'room_id': roomId,
      'timestamp_ms': timestampMs,
      'nonce': nonce,
      if (probe.latitude != null) 'latitude': probe.latitude,
      if (probe.longitude != null) 'longitude': probe.longitude,
      if (probe.gpsAccuracyM != null) 'gps_accuracy_m': probe.gpsAccuracyM,
      'is_mock_location': probe.isMockLocation,
      'wifi_samples': probe.wifiSamples.map((s) => s.toJson()).toList(),
      if (probe.bleRssi != null) 'ble_rssi': probe.bleRssi,
      if (probe.bleBeaconId != null && probe.bleBeaconId!.isNotEmpty)
        'ble_beacon_id': probe.bleBeaconId,
      if (probe.deviceRssi.isNotEmpty) 'device_rssi': probe.deviceRssi,
    };
    final canonical = canonicalJsonEncode(rawPayload);
    final signature = await identity.sign(canonical);
    final payloadHash = sha256.convert(utf8.encode(canonical)).toString();
    final integrityToken = await integrity.token(payloadHash);
    try {
      final result = await repository.submitRawPresenceProbe(
        rawPayload: rawPayload,
        payloadSignature: signature,
        integrityToken: integrityToken,
      );
      return result;
    } on AppException catch (error) {
      if (_shouldQueue(error)) {
        await _queueProof(
          clientRequestId: nonce,
          sessionId: session.id,
          roomId: roomId,
          evaluation: evaluation,
          signature: signature,
        );
        return const PresentResult(
          status: AttendanceStatus.absent,
          presenceState: DevicePresenceState.offline,
          message: 'Saved offline. It will sync automatically.',
          queued: true,
        );
      }
      rethrow;
    } catch (_) {
      await _queueProof(
        clientRequestId: nonce,
        sessionId: session.id,
        roomId: roomId,
        evaluation: evaluation,
        signature: signature,
      );
      return const PresentResult(
        status: AttendanceStatus.absent,
        presenceState: DevicePresenceState.offline,
        message: 'Saved offline. It will sync automatically.',
        queued: true,
      );
    }
  }

  bool _shouldQueue(AppException error) {
    final message = error.message.toLowerCase();
    return message.contains('network') ||
        message.contains('timeout') ||
        message.contains('failed host lookup') ||
        message.contains('socket') ||
        message.contains('connection');
  }

  Future<void> _queueProof({
    required String clientRequestId,
    required String sessionId,
    required String roomId,
    required IndoorEvaluationResult evaluation,
    required String signature,
  }) async {
    await offlineQueue.add(
      PendingProof(
        id: clientRequestId,
        sessionId: sessionId,
        roomId: roomId,
        presenceState: evaluation.presenceState,
        positioningMethod: evaluation.positioningMethod,
        confidenceScore: evaluation.confidenceScore,
        computedXM: evaluation.computedXM,
        computedYM: evaluation.computedYM,
        distanceFromRoomM: evaluation.distanceFromRoomM,
        signalSummary: evaluation.signalSummary,
        deviceSignature: signature,
        createdAt: DateTime.now(),
      ),
    );
    _offlineCount = offlineQueue.count;
    notifyListeners();
  }

  Future<int> syncOffline() async {
    final items = offlineQueue.all();
    var synced = 0;
    for (final proof in items) {
      try {
        await repository.submitRoomPresenceProbe(
          sessionId: proof.sessionId,
          roomId: proof.roomId,
          presenceState: proof.presenceState,
          positioningMethod: proof.positioningMethod,
          confidenceScore: proof.confidenceScore,
          computedXM: proof.computedXM,
          computedYM: proof.computedYM,
          distanceFromRoomM: proof.distanceFromRoomM,
          signalSummary: proof.signalSummary,
          deviceSignature: proof.deviceSignature,
          clientRequestId: proof.id,
        );
        await offlineQueue.remove(proof.id);
        synced++;
      } catch (error) {
        await offlineQueue.update(
          proof.copyWith(
            attempts: proof.attempts + 1,
            lastError: error.toString(),
          ),
        );
      }
    }
    _offlineCount = offlineQueue.count;
    notifyListeners();
    return synced;
  }

  Future<List<PendingProof>> pendingProofs() async => offlineQueue.all();

  Future<void> clearOffline() async {
    await offlineQueue.clear();
    _offlineCount = 0;
    notifyListeners();
  }

  Future<void> refreshUser() async {
    final restored = await repository.restoreSession();
    if (restored != null) {
      _user = restored;
      notifyListeners();
    }
  }

  Future<void> approveUser(String userId) async {
    await repository.approveUser(userId);
  }

  Future<void> rejectUser(String userId) async {
    await repository.rejectUser(userId);
  }

  Future<CsvImportResult> importValidIds({
    required String departmentId,
    required String semesterId,
    required List<ParsedStudentId> rows,
  }) {
    return repository.importValidStudentIds(
      departmentId: departmentId,
      semesterId: semesterId,
      rows: rows,
    );
  }

  void _setBusy(bool value) {
    _busy = value;
    notifyListeners();
  }
}

void unawaited(Future<void> future) {
  future.catchError((_) {});
}
