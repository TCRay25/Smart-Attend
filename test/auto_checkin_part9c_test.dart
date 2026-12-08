import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/core/canonical_json.dart';
import 'package:gstu_attendence/core/theme.dart';
import 'package:gstu_attendence/data/demo_repository.dart';
import 'package:gstu_attendence/models/domain.dart';
import 'package:gstu_attendence/screens/student/student_checkin_screen.dart';
import 'package:gstu_attendence/services/app_state.dart';
import 'package:gstu_attendence/services/auto_checkin_service.dart';
import 'package:gstu_attendence/services/device_identity_service.dart';
import 'package:gstu_attendence/services/indoor_positioning_service.dart';
import 'package:gstu_attendence/services/integrity_service.dart';
import 'package:gstu_attendence/services/offline_queue.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeIdentity extends DeviceIdentityService {
  @override
  Future<String> getOrCreateSecret() async => 'secret-device-key-9c';

  @override
  Future<DeviceProfile> profile() async => const DeviceProfile(
        fingerprintHash: 'fp-9c',
        platform: 'android',
        model: 'Test Phone',
        osVersion: 'Android 14',
        secret: 'secret-device-key-9c',
      );

  @override
  Future<String> sign(String payload) async => 'signed:$payload';

  @override
  Future<int?> androidSdkInt() async => 34;
}

class _FakeIntegrity extends IntegrityService {
  @override
  Future<String?> token(String requestHash) async =>
      'integrity-tok-$requestHash';
}

class _FakePositioning extends IndoorPositioningService {
  IndoorProbePayload nextProbe = IndoorProbePayload(
    capturedAt: DateTime.now(),
    latitude: 23.0184,
    longitude: 89.8324,
    gpsAccuracyM: 8.0,
    wifiSamples: const [
      WifiSignalSample(bssid: 'aa:bb:cc:dd:ee:01', ssid: 'Campus', rssi: -55),
    ],
  );
  Map<String, dynamic>? nextBleHit = {'ble_rssi': -64, 'ble_beacon_id': 'abc'};
  int probeCalls = 0;

  @override
  Future<IndoorProbePayload> captureProbe() async {
    probeCalls++;
    return nextProbe;
  }

  @override
  Future<Map<String, dynamic>?> scanTeacherBeacon(
    String? beaconId, {
    int durationMs = 5000,
  }) async {
    return nextBleHit;
  }
}

class _FakeProbeRepo extends DemoRepository {
  List<StudentOpenSession> fakeOpenSessions = const [];
  PresentResult nextResult = const PresentResult(
    status: AttendanceStatus.present,
    message: 'Verified inside class zone.',
    presenceState: DevicePresenceState.detected,
    positioningMethod: 'zone_anchor',
    confidenceScore: 0.91,
  );
  bool failWithNetworkError = false;
  final List<Map<String, dynamic>> submittedPayloads = [];
  final List<String> submittedSignatures = [];
  final List<String?> submittedIntegrityTokens = [];

  @override
  Future<List<StudentOpenSession>> myOpenSessions() async => fakeOpenSessions;

  @override
  Future<PresentResult> submitRawPresenceProbe({
    required Map<String, dynamic> rawPayload,
    required String payloadSignature,
    String? integrityToken,
  }) async {
    if (failWithNetworkError) {
      throw Exception('SocketException: Network is unreachable');
    }
    submittedPayloads.add(Map<String, dynamic>.from(rawPayload));
    submittedSignatures.add(payloadSignature);
    submittedIntegrityTokens.add(integrityToken);
    return nextResult;
  }
}

StudentOpenSession _openSession() => StudentOpenSession(
      sessionId: 'sess-9c-1',
      courseId: 'course-1',
      courseCode: 'CSE-301',
      courseTitle: 'Operating Systems',
      zoneSize: ZoneSize.medium,
      anchorBleId: '0123456789abcdef',
      startsAt: DateTime.now().subtract(const Duration(minutes: 5)),
      endsAt: DateTime.now().add(const Duration(minutes: 45)),
    );

void main() {
  group('Part 9C - AutoCheckInController & StudentCheckInScreen', () {
    test(
      'state machine transitions (inClass, moveCloser, classEnded) and raw payload never contains presence_state or scores',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final repo = _FakeProbeRepo()..fakeOpenSessions = [_openSession()];
        final positioning = _FakePositioning();
        final queue = OfflineQueue(prefs);

        final controller = AutoCheckInController(
          repository: repo,
          positioning: positioning,
          identity: _FakeIdentity(),
          integrity: _FakeIntegrity(),
          offlineQueue: queue,
        );

        // 1. Detected -> inClass
        await controller.runProbeCycle();
        expect(controller.status, AutoCheckInStatus.inClass);
        expect(repo.submittedPayloads.length, 1);

        final payload = repo.submittedPayloads.first;
        // Must NEVER contain presence_state, confidence, or x/y
        expect(payload.containsKey('presence_state'), isFalse);
        expect(payload.containsKey('confidence'), isFalse);
        expect(payload.containsKey('confidence_score'), isFalse);
        expect(payload.containsKey('computed_x_m'), isFalse);
        expect(payload.containsKey('computed_y_m'), isFalse);
        expect(payload.containsKey('x'), isFalse);
        expect(payload.containsKey('y'), isFalse);

        // Verify raw fields & HMAC-SHA256 over canonical JSON
        expect(payload['session_id'], 'sess-9c-1');
        expect(payload['gps'], isA<Map<String, dynamic>>());
        expect(payload['wifi'], isA<List<dynamic>>());
        expect(payload['ble'], {'rssi': -64, 'seen': true});

        final expectedSig = Hmac(sha256, utf8.encode('secret-device-key-9c'))
            .convert(utf8.encode(canonicalJsonEncode(payload)))
            .toString();
        expect(repo.submittedSignatures.first, expectedSig);
        expect(repo.submittedIntegrityTokens.first, startsWith('integrity-tok-'));

        // 2. Uncertain -> moveCloser
        repo.nextResult = const PresentResult(
          status: AttendanceStatus.absent,
          message: 'Near zone boundary.',
          presenceState: DevicePresenceState.uncertain,
          positioningMethod: 'zone_anchor',
          confidenceScore: 0.52,
        );
        await controller.runProbeCycle();
        expect(controller.status, AutoCheckInStatus.moveCloser);

        // 3. No open sessions -> classEnded
        repo.fakeOpenSessions = const [];
        await controller.runProbeCycle();
        expect(controller.status, AutoCheckInStatus.classEnded);

        controller.dispose();
      },
    );

    test(
      'reuses Wi-Fi scan within 30s and queues/flushes raw probes when offline',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final repo = _FakeProbeRepo()..fakeOpenSessions = [_openSession()];
        final positioning = _FakePositioning();
        final queue = OfflineQueue(prefs);

        var now = DateTime(2026, 12, 8, 10, 0, 0);
        final controller = AutoCheckInController(
          repository: repo,
          positioning: positioning,
          identity: _FakeIdentity(),
          integrity: _FakeIntegrity(),
          offlineQueue: queue,
          clock: () => now,
        );

        // Offline probe gets queued with offline=true and original timestamp
        repo.failWithNetworkError = true;
        await controller.runProbeCycle();
        expect(controller.status, AutoCheckInStatus.offlineQueued);
        expect(queue.count, 1);
        final queued = queue.all().first;
        expect(queued.isRawProbe, isTrue);
        expect(queued.rawPayload!['offline'], isTrue);
        expect(queued.rawPayload!['timestamp'], now.millisecondsSinceEpoch);
        expect(queued.rawPayload!.containsKey('presence_state'), isFalse);

        // 10s later (within 30s Wi-Fi cache TTL), network comes back online:
        // queued probe is flushed and Wi-Fi scan is reused!
        now = now.add(const Duration(seconds: 10));
        positioning.nextProbe = IndoorProbePayload(
          capturedAt: now,
          latitude: 23.0184,
          longitude: 89.8324,
          gpsAccuracyM: 7.0,
          wifiSamples: const [], // empty new scan -> should reuse cached Wi-Fi!
        );
        repo.failWithNetworkError = false;

        await controller.runProbeCycle();
        expect(queue.count, 0);
        // 1 flushed offline probe + 1 fresh live probe = 2 submissions
        expect(repo.submittedPayloads.length, 2);
        expect(repo.submittedPayloads.first['offline'], isTrue);
        expect(repo.submittedPayloads.last['offline'], isFalse);
        expect((repo.submittedPayloads.last['wifi'] as List).length, 1);

        controller.dispose();
      },
    );

    test('push session_started probes in foreground and notifies in background',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeProbeRepo()..fakeOpenSessions = [_openSession()];
      final controller = AutoCheckInController(
        repository: repo,
        positioning: _FakePositioning(),
        identity: _FakeIdentity(),
        integrity: _FakeIntegrity(),
        offlineQueue: OfflineQueue(prefs),
      );

      var notified = false;
      await controller.handlePushMessage(
        {'type': 'session_started', 'course_id': 'course-1'},
        onShowNotification: () => notified = true,
      );
      expect(notified, isTrue);
      expect(repo.submittedPayloads, isEmpty);

      controller.startForeground(courseId: 'course-1');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(repo.submittedPayloads.length, 1);

      controller.dispose();
    });

    testWidgets(
      'StudentCheckInScreen shows single status card and Check again button with no room picker',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final repo = DemoRepository();
        final state = AppState(
          repository: repo,
          identity: _FakeIdentity(),
          integrity: _FakeIntegrity(),
          offlineQueue: OfflineQueue(prefs),
          preferences: prefs,
          indoorPositioning: _FakePositioning(),
        );
        await state.initialize();
        await state.login(identifier: '2021001', password: 'student123');
        final courses = await repo.myCourses();

        await tester.pumpWidget(
          ChangeNotifierProvider<AppState>.value(
            value: state,
            child: MaterialApp(
              theme: AppTheme.light,
              home: StudentCheckInScreen(course: courses.first),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('student-checkin-status-card')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('check-again-button')), findsOneWidget);
        expect(find.text('Check again'), findsOneWidget);
        // No room selection UI anywhere
        expect(find.text('Select Room'), findsNothing);
      },
    );
  });
}
