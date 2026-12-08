import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../core/canonical_json.dart';
import '../data/app_repository.dart';
import '../models/domain.dart';
import 'device_identity_service.dart';
import 'indoor_positioning_service.dart';
import 'integrity_service.dart';
import 'offline_queue.dart';

enum AutoCheckInStatus {
  idle,
  detecting,
  inClass,
  moveCloser,
  classEnded,
  offlineQueued,
  error,
}

class AutoCheckInController extends ChangeNotifier {
  AutoCheckInController({
    required this.repository,
    required this.positioning,
    required this.identity,
    required this.integrity,
    required this.offlineQueue,
    this.pollInterval = const Duration(seconds: 60),
    this.wifiCacheTtl = const Duration(seconds: 30),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AppRepository repository;
  final IndoorPositioningService positioning;
  final DeviceIdentityService identity;
  final IntegrityService integrity;
  final OfflineQueue offlineQueue;
  final Duration pollInterval;
  final Duration wifiCacheTtl;
  final DateTime Function() _clock;
  final Uuid _uuid = const Uuid();

  AutoCheckInStatus _status = AutoCheckInStatus.idle;
  String _explanation = '';
  StudentOpenSession? _activeSession;
  PresentResult? _lastResult;
  bool _inForeground = false;
  bool _probing = false;
  Timer? _timer;

  DateTime? _lastWifiScanAt;
  List<WifiSignalSample> _cachedWifiSamples = const [];

  AutoCheckInStatus get status => _status;
  String get explanation => _explanation;
  StudentOpenSession? get activeSession => _activeSession;
  PresentResult? get lastResult => _lastResult;
  bool get isDetecting => _status == AutoCheckInStatus.detecting || _probing;
  int get queuedCount => offlineQueue.count;

  void startForeground({String? courseId}) {
    _inForeground = true;
    _timer?.cancel();
    _timer = Timer.periodic(
      pollInterval,
      (_) => unawaited(runProbeCycle(courseId: courseId)),
    );
    unawaited(runProbeCycle(courseId: courseId));
  }

  void onResumed({String? courseId}) {
    _inForeground = true;
    if (_timer == null || !_timer!.isActive) {
      startForeground(courseId: courseId);
    } else {
      unawaited(runProbeCycle(courseId: courseId));
    }
  }

  void stopForeground() {
    _inForeground = false;
    _timer?.cancel();
    _timer = null;
  }

  /// Handles push data messages of type 'session_started'.
  /// Runs one probe immediately when in foreground; otherwise invokes
  /// [onShowNotification] so tapping the notification opens the app and runs it.
  Future<void> handlePushMessage(
    Map<String, dynamic> data, {
    bool allowBackgroundWork = false,
    VoidCallback? onShowNotification,
  }) async {
    if (data['type']?.toString() != 'session_started') return;
    final courseId = data['course_id']?.toString();
    if (_inForeground || allowBackgroundWork) {
      await runProbeCycle(courseId: courseId);
    } else {
      onShowNotification?.call();
    }
  }

  /// Runs one probe cycle now: flushes queued offline probes, loads open
  /// sessions via `get_my_open_sessions()`, and probes each open session.
  Future<void> runProbeCycle({String? courseId}) async {
    if (_probing) return;
    _probing = true;
    _status = AutoCheckInStatus.detecting;
    notifyListeners();

    try {
      await flushQueuedProbes();

      final openSessions = await repository.myOpenSessions();
      final targets = courseId == null
          ? openSessions
          : openSessions.where((s) => s.courseId == courseId).toList();

      if (targets.isEmpty) {
        _activeSession = null;
        _status = AutoCheckInStatus.classEnded;
        _explanation = 'No active class session right now.';
        return;
      }

      for (final session in targets) {
        _activeSession = session;
        if (session.isExpired) {
          _status = AutoCheckInStatus.classEnded;
          _explanation = 'This class session has ended.';
          continue;
        }
        await _probeSession(session);
      }
    } catch (error) {
      _status = AutoCheckInStatus.error;
      _explanation = error.toString();
    } finally {
      _probing = false;
      notifyListeners();
    }
  }

  Future<void> _probeSession(StudentOpenSession session) async {
    final now = _clock();
    final rawProbe = await positioning.captureProbe();

    // Reuse Wi-Fi scan if newer than 30s (Android throttles Wi-Fi scans)
    List<WifiSignalSample> wifiSamples;
    if (_lastWifiScanAt != null &&
        now.difference(_lastWifiScanAt!) <= wifiCacheTtl &&
        _cachedWifiSamples.isNotEmpty) {
      wifiSamples = _cachedWifiSamples;
    } else {
      wifiSamples = rawProbe.wifiSamples;
      if (wifiSamples.isNotEmpty) {
        _cachedWifiSamples = wifiSamples;
        _lastWifiScanAt = now;
      }
    }

    // Native 5-second BLE scan filtered on the session's anchor_ble_id
    final bleHit = await positioning.scanTeacherBeacon(
      session.anchorBleId,
      durationMs: 5000,
    );
    final bleRssi = (bleHit?['ble_rssi'] as num?)?.toInt();
    final bleSeen = bleRssi != null && bleRssi < 0;

    final nonce = _uuid.v4().replaceAll('-', '');
    final timestampMs = _clock().millisecondsSinceEpoch;

    // Strictly RAW sensor payload — NEVER include presence_state, confidence, or x/y.
    final Map<String, dynamic> payload = {
      'session_id': session.sessionId,
      'timestamp': timestampMs,
      'nonce': nonce,
      if (rawProbe.latitude != null && rawProbe.longitude != null)
        'gps': {
          'lat': rawProbe.latitude,
          'lon': rawProbe.longitude,
          'accuracy': rawProbe.gpsAccuracyM ?? 20.0,
        },
      'wifi': wifiSamples
          .map((s) => {'bssid': s.bssid, 'rssi': s.rssi})
          .toList(),
      'ble': {
        'rssi': bleRssi,
        'seen': bleSeen,
      },
      'offline': false,
    };

    final signed = await _signAndAttest(payload);

    try {
      final result = await repository.submitRawPresenceProbe(
        rawPayload: payload,
        payloadSignature: signed.signature,
        integrityToken: signed.integrityToken,
      );
      _lastResult = result;
      _applyResult(result);
    } catch (error) {
      if (_isNetworkOrOfflineError(error)) {
        final offlinePayload = Map<String, dynamic>.from(payload)
          ..['offline'] = true;
        final offlineSigned = await _signAndAttest(offlinePayload);
        await offlineQueue.add(
          PendingProof(
            id: nonce,
            sessionId: session.sessionId,
            roomId: '',
            presenceState: DevicePresenceState.offline,
            positioningMethod: 'zone_anchor',
            confidenceScore: 0,
            deviceSignature: offlineSigned.signature,
            createdAt: DateTime.fromMillisecondsSinceEpoch(timestampMs),
            rawPayload: offlinePayload,
            integrityToken: offlineSigned.integrityToken,
          ),
        );
        _status = AutoCheckInStatus.offlineQueued;
        _explanation = 'Offline — check-in queued and will sync automatically.';
      } else {
        _status = AutoCheckInStatus.error;
        _explanation = error.toString();
      }
    }
  }

  /// Flushes any queued raw probes from [OfflineQueue] to `submitRawPresenceProbe`.
  Future<int> flushQueuedProbes() async {
    final items = offlineQueue.all().where((p) => p.isRawProbe).toList();
    var sent = 0;
    for (final proof in items) {
      try {
        final payload = proof.rawPayload!;
        final result = await repository.submitRawPresenceProbe(
          rawPayload: payload,
          payloadSignature: proof.deviceSignature,
          integrityToken: proof.integrityToken,
        );
        await offlineQueue.remove(proof.id);
        _lastResult = result;
        _applyResult(result);
        sent++;
      } catch (error) {
        if (_isNetworkOrOfflineError(error)) {
          await offlineQueue.update(
            proof.copyWith(
              attempts: proof.attempts + 1,
              lastError: error.toString(),
            ),
          );
          break;
        }
        // Non-network server rejection (e.g. expired grace window): drop or record error
        await offlineQueue.remove(proof.id);
      }
    }
    if (sent > 0) notifyListeners();
    return sent;
  }

  void _applyResult(PresentResult result) {
    _explanation = result.message;
    if (result.presenceState == DevicePresenceState.detected ||
        result.status == AttendanceStatus.present) {
      _status = AutoCheckInStatus.inClass;
    } else {
      _status = AutoCheckInStatus.moveCloser;
    }
  }

  Future<({String signature, String? integrityToken})> _signAndAttest(
    Map<String, dynamic> payload,
  ) async {
    final canonical = canonicalJsonEncode(payload);
    final secret = await identity.getOrCreateSecret();
    final sig = Hmac(sha256, utf8.encode(secret))
        .convert(utf8.encode(canonical))
        .toString();
    final reqHash = sha256.convert(utf8.encode(canonical)).toString();
    String? token;
    try {
      token = await integrity.token(reqHash);
    } catch (_) {
      token = null;
    }
    return (signature: sig, integrityToken: token);
  }

  bool _isNetworkOrOfflineError(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('socketexception') ||
        msg.contains('network') ||
        msg.contains('offline') ||
        msg.contains('connection') ||
        msg.contains('timeout') ||
        msg.contains('failed host lookup');
  }

  @override
  void dispose() {
    stopForeground();
    super.dispose();
  }
}
