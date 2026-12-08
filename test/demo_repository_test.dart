import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/core/canonical_json.dart';
import 'package:gstu_attendence/core/csv_parser.dart';
import 'package:gstu_attendence/data/demo_repository.dart';
import 'package:gstu_attendence/models/domain.dart';

void main() {
  late DemoRepository repository;

  setUp(() {
    repository = DemoRepository();
  });

  test('only Student, Teacher, and Admin roles can sign in and edit profile', () async {
    expect(UserRole.values, [UserRole.admin, UserRole.teacher, UserRole.student]);
    expect(AttendanceStatus.values, [
      AttendanceStatus.present,
      AttendanceStatus.absent,
    ]);
    expect(AttendanceStatus.parse('late'), AttendanceStatus.present);
    expect(AttendanceStatus.parse('partial'), AttendanceStatus.absent);

    final admin = await repository.login(
      identifier: 'admin@smartattend.edu',
      password: 'admin123',
    );
    expect(admin.role, UserRole.admin);
    final updatedAdmin = await repository.updateProfile(
      fullName: 'Updated Admin',
      phone: '+8801711111111',
    );
    expect(updatedAdmin.fullName, 'Updated Admin');

    final teacher = await repository.login(
      identifier: 'teacher@smartattend.edu',
      password: 'teacher123',
    );
    expect(teacher.role, UserRole.teacher);

    final student = await repository.login(
      identifier: '2021001',
      password: 'student123',
    );
    expect(student.role, UserRole.student);
    expect(student.studentId, '2021001');
  });

  test('pending accounts cannot sign in until approved', () async {
    await expectLater(
      repository.login(identifier: '2025999', password: 'student123'),
      throwsA(
        predicate(
          (error) => error.toString().contains('awaiting admin approval'),
        ),
      ),
    );

    await repository.login(
      identifier: 'admin@smartattend.edu',
      password: 'admin123',
    );
    final pending = await repository.pendingUsers();
    expect(pending.map((user) => user.studentId), contains('2025999'));

    await repository.approveUser('pending-student-1');
    final student = await repository.login(
      identifier: '2025999',
      password: 'student123',
    );
    expect(student.status, AccountStatus.active);
  });

  test('teacher starts room session, student sends probe, teacher reviews and finalizes', () async {
    await repository.login(
      identifier: 'teacher@smartattend.edu',
      password: 'teacher123',
    );
    final course = (await repository.myCourses()).firstWhere(
      (item) => item.id == 'course-1',
    );
    final preview = await repository.roomPreviewRoster(course.id, 'room-301');
    expect(
      preview.insideCount + preview.outsideOrUnknownCount,
      preview.entries.length,
    );
    final session = await repository.startSession(course.id, roomId: 'room-301');
    expect(session.roomId, 'room-301');

    await repository.login(identifier: '2021001', password: 'student123');
    const profile = DeviceProfile(
      fingerprintHash: 'fingerprint-2021001',
      platform: 'android',
      model: 'Test Phone',
      osVersion: 'Android 14',
      secret: 'device-secret',
    );
    await repository.bindDevice(profile);
    // Approve pending change request if fingerprint changed
    await repository.login(identifier: 'admin@smartattend.edu', password: 'admin123');
    final reqs = await repository.deviceRequests();
    final pendingReq = reqs.where((r) => r.userId == 'student-2021001' && r.status == 'pending').toList();
    if (pendingReq.isNotEmpty) {
      await repository.approveDevice(pendingReq.first.id);
    }

    await repository.login(identifier: '2021001', password: 'student123');
    const requestId = 'probe-req-1';
    final signature = Hmac(
      sha256,
      utf8.encode(profile.secret),
    ).convert(utf8.encode('${session.id}:room-301:$requestId')).toString();

    final result = await repository.submitRoomPresenceProbe(
      sessionId: session.id,
      roomId: 'room-301',
      presenceState: DevicePresenceState.detected,
      positioningMethod: 'wifi_rtt',
      confidenceScore: 0.92,
      deviceSignature: signature,
      clientRequestId: requestId,
    );
    expect(result.presenceState, DevicePresenceState.detected);

    await repository.login(
      identifier: 'teacher@smartattend.edu',
      password: 'teacher123',
    );
    final roster = await repository.liveRoster(session.id);
    final entry = roster.entries.firstWhere(
      (item) => item.studentCode == '2021001',
    );
    expect(entry.presenceState, DevicePresenceState.detected);

    await repository.finalizeSession(
      sessionId: session.id,
      confirmedStudentIds: const ['student-2021001'],
    );
    final sheet = await repository.attendanceSheet(course.id);
    final row = sheet.rows.firstWhere((item) => item.studentCode == '2021001');
    expect(row.statuses[session.id], AttendanceStatus.present);
    expect(sheet.rows, hasLength(8));
  });

  test('admin manages buildings, floors, rooms, boundaries, and indoor config', () async {
    await repository.login(
      identifier: 'admin@smartattend.edu',
      password: 'admin123',
    );
    final building = await repository.saveBuilding(
      name: 'Science Complex',
      code: 'SC-1',
      latitude: 23.0200,
      longitude: 89.8350,
      geofenceRadiusM: 150,
      address: 'Smart Attend Central Campus',
    );
    final floor = await repository.saveFloor(
      buildingId: building.id,
      floorNumber: 2,
      name: '2nd Floor',
      widthM: 50,
      lengthM: 35,
      corridors: const [
        FloorCorridor(
          id: 'corr-1',
          label: 'Main Corridor',
          x: 0,
          y: 14,
          width: 50,
          length: 4,
        ),
      ],
    );
    expect(floor.corridors, hasLength(1));
    final room = await repository.saveRoom(
      buildingId: building.id,
      floorId: floor.id,
      code: '201',
      name: 'Physics Lab',
      widthM: 12,
      lengthM: 10,
      heightM: 3.5,
    );
    expect(room.code, '201');
    expect(room.widthM, 12);

    final updatedRoom = await repository.saveRoom(
      id: room.id,
      buildingId: building.id,
      floorId: floor.id,
      code: '201',
      name: 'Physics Lab',
      widthM: 14,
      lengthM: 11,
      boundaryType: RoomBoundaryType.polygon,
      boundaryPoints: const [
        RoomPoint(x: 1, y: 1),
        RoomPoint(x: 15, y: 1),
        RoomPoint(x: 15, y: 12),
        RoomPoint(x: 1, y: 12),
      ],
    );
    expect(updatedRoom.boundaryType, RoomBoundaryType.polygon);
    expect(updatedRoom.boundaryPoints, hasLength(4));

    // Overlapping room on the same floor must be rejected.
    await expectLater(
      repository.saveRoom(
        buildingId: building.id,
        floorId: floor.id,
        code: '202',
        name: 'Overlap Room',
        widthM: 6,
        lengthM: 6,
        originXM: 3,
        originYM: 3,
      ),
      throwsException,
    );

    final cfg = await repository.updateIndoorConfig(
      const IndoorLocationConfig(preferredMode: 'wifi_rtt', minConfidenceScore: 0.75),
    );
    expect(cfg.preferredMode, 'wifi_rtt');
    expect(cfg.minConfidenceScore, 0.75);
  });

  test('admin can import IDs, preview and promote students', () async {
    await repository.login(
      identifier: 'admin@smartattend.edu',
      password: 'admin123',
    );
    final options = await repository.registrationOptions();
    final cse = options.departments.firstWhere((item) => item.code == 'CSE');
    final semesterOne = options.semesters.firstWhere(
      (item) => item.number == 1,
    );

    final importResult = await repository.importValidStudentIds(
      departmentId: cse.id,
      semesterId: semesterOne.id,
      rows: const [
        ParsedStudentId(studentId: '2025998', fullName: 'Imported Student'),
      ],
    );
    expect(importResult.inserted, 1);
    expect(importResult.errors, isEmpty);

    final semesterFive = options.semesters.firstWhere(
      (item) => item.number == 5,
    );
    final semesterSix = options.semesters.firstWhere(
      (item) => item.number == 6,
    );
    final preview = await repository.previewPromotion(
      departmentId: cse.id,
      fromSemesterId: semesterFive.id,
      toSemesterId: semesterSix.id,
    );
    expect(preview.count, 8);

    final promoted = await repository.promoteStudents(
      departmentId: cse.id,
      fromSemesterId: semesterFive.id,
      toSemesterId: semesterSix.id,
    );
    expect(promoted, 8);
    expect((await repository.auditLogs()).isNotEmpty, isTrue);
  });

  test('auth security: invalid credentials, duplicate IDs, and password reset', () async {
    expect(
      () => repository.login(identifier: '2021001', password: 'wrong-password'),
      throwsA(isA<Exception>()),
    );

    final options = await repository.registrationOptions();
    final cse = options.departments.first;
    final sem = options.semesters.first;

    expect(
      () => repository.registerStudent(
        fullName: 'Duplicate Student',
        studentId: '2021001',
        departmentId: cse.id,
        semesterId: sem.id,
        sessionLabel: '2021-22',
        email: 'dup@smartattend.edu',
        password: 'password123',
      ),
      throwsA(isA<Exception>()),
    );

    expect(
      () => repository.registerTeacher(
        fullName: 'Duplicate Teacher',
        teacherId: 'T-9999',
        departmentId: cse.id,
        email: 'teacher@smartattend.edu',
        password: 'password123',
      ),
      throwsA(isA<Exception>()),
    );

    expect(
      () => repository.requestPasswordReset('2021001'),
      throwsA(isA<Exception>()),
    );

    final resetMsg = await repository.requestPasswordReset(
      'teacher@smartattend.edu',
    );
    expect(resetMsg, contains('teacher@smartattend.edu'));
  });

  test('automatic attendance marks detected students Present without manual action and rejects uncertain/outside', () async {
    await repository.login(
      identifier: 'teacher@smartattend.edu',
      password: 'teacher123',
    );
    final course = (await repository.myCourses()).firstWhere(
      (item) => item.id == 'course-1',
    );
    final now = DateTime.now();
    final session = await repository.startSession(
      course.id,
      roomId: 'room-301',
      startsAt: now,
      endsAt: now.add(const Duration(minutes: 30)),
    );

    // Student 1 inside room -> automatically Present
    await repository.login(identifier: '2021001', password: 'student123');
    final sig1 = Hmac(
      sha256,
      utf8.encode('demo-secret-2021001'),
    ).convert(utf8.encode('${session.id}:room-301:auto-req-1')).toString();
    final res1 = await repository.submitRoomPresenceProbe(
      sessionId: session.id,
      roomId: 'room-301',
      presenceState: DevicePresenceState.detected,
      positioningMethod: 'wifi_rtt',
      confidenceScore: 0.90,
      deviceSignature: sig1,
      clientRequestId: 'auto-req-1',
    );
    expect(res1.status, AttendanceStatus.present);

    // Duplicate probe for same student does not duplicate records
    await repository.submitRoomPresenceProbe(
      sessionId: session.id,
      roomId: 'room-301',
      presenceState: DevicePresenceState.detected,
      positioningMethod: 'wifi_rtt',
      confidenceScore: 0.92,
      deviceSignature: sig1,
      clientRequestId: 'auto-req-1',
    );

    // Student 2 uncertain -> NOT marked Present
    await repository.login(identifier: '2021002', password: 'student123');
    final sig2 = Hmac(
      sha256,
      utf8.encode('demo-secret-2021002'),
    ).convert(utf8.encode('${session.id}:room-301:auto-req-2')).toString();
    final res2 = await repository.submitRoomPresenceProbe(
      sessionId: session.id,
      roomId: 'room-301',
      presenceState: DevicePresenceState.uncertain,
      positioningMethod: 'uncalibrated',
      confidenceScore: 0.25,
      deviceSignature: sig2,
      clientRequestId: 'auto-req-2',
    );
    expect(res2.status, AttendanceStatus.absent);

    await repository.login(
      identifier: 'teacher@smartattend.edu',
      password: 'teacher123',
    );
    final roster = await repository.liveRoster(session.id);
    expect(roster.presentCount, 1);
    final s1 = roster.entries.firstWhere((e) => e.studentCode == '2021001');
    final s2 = roster.entries.firstWhere((e) => e.studentCode == '2021002');
    expect(s1.status, AttendanceStatus.present);
    expect(s2.status, isNull);
  });

  test('Phase 2 raw presence probe enforces HMAC, nonce, timestamp, GPS, mock flag, and room', () async {
    await repository.login(
      identifier: 'teacher@smartattend.edu',
      password: 'teacher123',
    );
    final course = (await repository.myCourses()).firstWhere(
      (item) => item.id == 'course-1',
    );
    final session = await repository.startSession(course.id, roomId: 'room-301');

    await repository.login(identifier: '2021001', password: 'student123');
    String signPayload(Map<String, dynamic> p) => Hmac(
      sha256,
      utf8.encode('demo-secret-2021001'),
    ).convert(utf8.encode(canonicalJsonEncode(p))).toString();

    final basePayload = <String, dynamic>{
      'session_id': session.id,
      'room_id': 'room-301',
      'timestamp_ms': DateTime.now().millisecondsSinceEpoch,
      'nonce': 'nonce-phase2-0001',
      'latitude': 23.0183,
      'longitude': 89.8324,
      'gps_accuracy_m': 10.0,
      'is_mock_location': false,
      'wifi_samples': const [],
    };

    // Forged signature rejected
    await expectLater(
      repository.submitRawPresenceProbe(
        rawPayload: basePayload,
        payloadSignature: 'deadbeef',
      ),
      throwsA(isA<Exception>()),
    );

    // Mock location rejected
    final mockPayload = {...basePayload, 'nonce': 'nonce-phase2-0002', 'is_mock_location': true};
    await expectLater(
      repository.submitRawPresenceProbe(
        rawPayload: mockPayload,
        payloadSignature: signPayload(mockPayload),
      ),
      throwsA(isA<Exception>()),
    );

    // Missing GPS rejected
    final noGpsPayload = Map<String, dynamic>.from(basePayload)
      ..remove('latitude')
      ..['nonce'] = 'nonce-phase2-0003';
    await expectLater(
      repository.submitRawPresenceProbe(
        rawPayload: noGpsPayload,
        payloadSignature: signPayload(noGpsPayload),
      ),
      throwsA(isA<Exception>()),
    );

    // Stale timestamp (>30s) rejected
    final stalePayload = {
      ...basePayload,
      'nonce': 'nonce-phase2-0004',
      'timestamp_ms': DateTime.now().millisecondsSinceEpoch - 60000,
    };
    await expectLater(
      repository.submitRawPresenceProbe(
        rawPayload: stalePayload,
        payloadSignature: signPayload(stalePayload),
      ),
      throwsA(isA<Exception>()),
    );

    // Wrong room rejected
    final wrongRoomPayload = {
      ...basePayload,
      'nonce': 'nonce-phase2-0005',
      'room_id': 'room-302',
    };
    await expectLater(
      repository.submitRawPresenceProbe(
        rawPayload: wrongRoomPayload,
        payloadSignature: signPayload(wrongRoomPayload),
      ),
      throwsA(isA<Exception>()),
    );

    // Valid raw probe accepted, then replayed nonce rejected
    final validRes = await repository.submitRawPresenceProbe(
      rawPayload: basePayload,
      payloadSignature: signPayload(basePayload),
    );
    expect(validRes.presenceState, isNotNull);

    await expectLater(
      repository.submitRawPresenceProbe(
        rawPayload: basePayload,
        payloadSignature: signPayload(basePayload),
      ),
      throwsA(isA<Exception>()),
    );
  });

  test('teacher-location zone session: start without room, refresh anchor, verify GPS+Wi-Fi+BLE probe, and student appeal', () async {
    await repository.login(
      identifier: 'teacher@smartattend.edu',
      password: 'teacher123',
    );
    final courses = await repository.myCourses();
    final course = courses.first;

    final zoneSession = await repository.startZoneSession(
      courseId: course.id,
      zoneSize: ZoneSize.medium,
      anchor: {
        'latitude': 23.0225,
        'longitude': 89.8266,
        'gps_accuracy_m': 8.0,
        'wifi_samples': [
          {'bssid': 'aa:bb:cc:dd:ee:01', 'rssi': -52},
          {'bssid': 'aa:bb:cc:dd:ee:02', 'rssi': -61},
        ],
      },
    );
    expect(zoneSession.isOpen, isTrue);
    expect(zoneSession.isZoneSession, isTrue);
    expect(zoneSession.roomId, isNull);
    expect(zoneSession.zoneSize, ZoneSize.medium);
    expect(zoneSession.zoneRadiusM, 22.0);
    expect(zoneSession.bleBeaconId, isNotEmpty);

    final refreshedAt = await repository.refreshSessionAnchor(
      sessionId: zoneSession.id,
      anchor: {
        'latitude': 23.02251,
        'longitude': 89.82661,
        'gps_accuracy_m': 7.5,
        'wifi_samples': [
          {'bssid': 'aa:bb:cc:dd:ee:01', 'rssi': -50},
          {'bssid': 'aa:bb:cc:dd:ee:02', 'rssi': -60},
        ],
      },
    );
    expect(refreshedAt, isNotNull);

    // Student submits raw GPS + Wi-Fi + BLE RSSI inside teacher zone
    await repository.login(identifier: '2021001', password: 'student123');
    const secret = 'demo-secret-2021001';

    String sign(Map<String, dynamic> p) => Hmac(
      sha256,
      utf8.encode(secret),
    ).convert(utf8.encode(canonicalJsonEncode(p))).toString();

    final insidePayload = <String, dynamic>{
      'session_id': zoneSession.id,
      'room_id': '',
      'timestamp_ms': DateTime.now().millisecondsSinceEpoch,
      'nonce': 'nonce-zone-inside-01',
      'latitude': 23.02252,
      'longitude': 89.82662,
      'gps_accuracy_m': 9.0,
      'is_mock_location': false,
      'wifi_samples': [
        {'bssid': 'aa:bb:cc:dd:ee:01', 'rssi': -53},
        {'bssid': 'aa:bb:cc:dd:ee:02', 'rssi': -63},
      ],
      'ble_rssi': -64,
      'ble_beacon_id': zoneSession.bleBeaconId,
    };

    final insideRes = await repository.submitRawPresenceProbe(
      rawPayload: insidePayload,
      payloadSignature: sign(insidePayload),
    );
    expect(insideRes.presenceState, DevicePresenceState.detected);
    expect(insideRes.status, AttendanceStatus.present);
    expect(insideRes.positioningMethod, 'zone_fusion');

    // Far-away student probe is rejected as undetected
    final farPayload = <String, dynamic>{
      ...insidePayload,
      'nonce': 'nonce-zone-far-02',
      'latitude': 23.0500,
      'longitude': 89.8600,
      'wifi_samples': const [],
      'ble_rssi': null,
    };
    final farRes = await repository.submitRawPresenceProbe(
      rawPayload: farPayload,
      payloadSignature: sign(farPayload),
    );
    expect(farRes.presenceState, DevicePresenceState.undetected);

    // Student appeal on an absent historical session moves it to underReview
    final beforeSummary = await repository.studentCourseSummary(course.id);
    expect(beforeSummary.safeMissesRemaining, greaterThanOrEqualTo(0));
    final absentSessions = beforeSummary.sessions
        .where((s) => s.status == AttendanceStatus.absent)
        .toList();
    if (absentSessions.isNotEmpty) {
      await repository.submitAttendanceAppeal(
        sessionId: absentSessions.first.sessionId,
        reason: 'Medical appointment with certificate',
      );
      final afterSummary = await repository.studentCourseSummary(course.id);
      final appealed = afterSummary.sessions.firstWhere(
        (s) => s.sessionId == absentSessions.first.sessionId,
      );
      expect(appealed.appealReason, contains('Medical'));
      final records = await repository.studentCourseRecords(course.id);
      expect(records.length, afterSummary.sessions.length);
    }
  });

  test('Tasks A, B, C: extend_session, auto_close_expired_sessions, fixed zone devices, and RSSI trilateration', () async {
    // Task B: Admin manages zone layouts, devices, and campus CIDRs
    await repository.login(
      identifier: 'admin@smartattend.edu',
      password: 'admin123',
    );
    final layouts = await repository.zoneLayouts();
    expect(layouts, isNotEmpty);
    final devices = await repository.zoneDevices(layoutId: layouts.first.id);
    expect(devices.where((d) => d.isOnline).length, greaterThanOrEqualTo(3));
    expect(devices.where((d) => !d.isOnline).length, greaterThanOrEqualTo(1));

    final updatedCidrs = await repository.updateCampusCidrs(['10.20.0.0/16']);
    expect(updatedCidrs, ['10.20.0.0/16']);

    // Task A & C: Teacher starts zone session, extends +10m, student trilaterates (x, y)
    await repository.login(
      identifier: 'teacher@smartattend.edu',
      password: 'teacher123',
    );
    final course = (await repository.myCourses()).first;
    final session = await repository.startZoneSession(
      courseId: course.id,
      zoneSize: ZoneSize.medium,
      anchor: {
        'latitude': 23.0225,
        'longitude': 89.8266,
        'gps_accuracy_m': 8.0,
      },
    );
    final extended = await repository.extendSession(
      sessionId: session.id,
      extraMinutes: 10,
    );
    expect(extended.endsAt!.isAfter(session.endsAt!), isTrue);

    // Student submits raw RSSI for 3 online fixed zone devices near center (6, 6)
    await repository.login(identifier: '2021001', password: 'student123');
    const secret = 'demo-secret-2021001';
    final trilatPayload = <String, dynamic>{
      'session_id': session.id,
      'room_id': '',
      'timestamp_ms': DateTime.now().millisecondsSinceEpoch,
      'nonce': 'nonce-trilat-0001',
      'latitude': 23.0225,
      'longitude': 89.8266,
      'gps_accuracy_m': 10.0,
      'is_mock_location': false,
      'wifi_samples': const [],
      'device_rssi': [
        {'device_id': 'zdev-1', 'mac': 'a4:c1:38:00:01:01', 'rssi': -77},
        {'device_id': 'zdev-2', 'mac': 'a4:c1:38:00:01:02', 'rssi': -77},
        {'device_id': 'zdev-3', 'mac': 'a4:c1:38:00:01:03', 'rssi': -75},
      ],
    };
    final sig = Hmac(
      sha256,
      utf8.encode(secret),
    ).convert(utf8.encode(canonicalJsonEncode(trilatPayload))).toString();

    final res = await repository.submitRawPresenceProbe(
      rawPayload: trilatPayload,
      payloadSignature: sig,
    );
    expect(res.presenceState, DevicePresenceState.detected);
    expect(res.status, AttendanceStatus.present);

    // Teacher live roster includes computed (x, y) coordinates for live map
    await repository.login(
      identifier: 'teacher@smartattend.edu',
      password: 'teacher123',
    );
    final roster = await repository.liveRoster(session.id);
    final studentEntry = roster.entries.firstWhere(
      (e) => e.studentCode == '2021001',
    );
    expect(studentEntry.computedXM, isNotNull);
    expect(studentEntry.computedYM, isNotNull);

    // Task A: Expired session auto-closes
    final expired = await repository.startZoneSession(
      courseId: course.id,
      zoneSize: ZoneSize.small,
      anchor: {'latitude': 23.0225, 'longitude': 89.8266},
      startsAt: DateTime.now().subtract(const Duration(minutes: 60)),
      endsAt: DateTime.now().subtract(const Duration(minutes: 1)),
    );
    final closedCount = await repository.autoCloseExpiredSessions();
    expect(closedCount, greaterThanOrEqualTo(1));
    final refreshedRoster = await repository.liveRoster(expired.id);
    expect(refreshedRoster.session.isOpen, isFalse);

    // Task 3: studentTodayPresent returns today's Present records newest first
    await repository.login(identifier: '2021001', password: 'student123');
    final todayPresent = await repository.studentTodayPresent();
    expect(todayPresent, isNotEmpty);
    expect(todayPresent.first.courseCode, course.code);
  });

  test('Part 7B: teacher manual retake enrollment, inactive rejection, history removal block, and promotion survival', () async {
    // Register a pending student (inactive) and an active retake student in another semester
    final opts = await repository.registrationOptions();
    final cse = opts.departments.firstWhere((d) => d.code == 'CSE');
    final sem1 = opts.semesters.firstWhere((s) => s.number == 1);
    final sem6 = opts.semesters.firstWhere((s) => s.number == 6);
    final sem7 = opts.semesters.firstWhere((s) => s.number == 7);

    await repository.registerStudent(
      fullName: 'Pending Retake',
      studentId: '2026991',
      departmentId: cse.id,
      semesterId: sem1.id,
      sessionLabel: '2025-26',
      email: 'pending991@smartattend.edu',
      password: 'password123',
    );

    // Import valid ID & register active retake student in Semester 6
    await repository.login(
      identifier: 'admin@smartattend.edu',
      password: 'admin123',
    );
    await repository.importValidStudentIds(
      departmentId: cse.id,
      semesterId: sem6.id,
      rows: const [
        ParsedStudentId(studentId: '2026992', fullName: 'Active Retake'),
      ],
    );
    await repository.registerStudent(
      fullName: 'Active Retake',
      studentId: '2026992',
      departmentId: cse.id,
      semesterId: sem6.id,
      sessionLabel: '2022-23',
      email: 'retake992@smartattend.edu',
      password: 'password123',
    );

    // Teacher logs in and tries to add pending student -> rejected
    await repository.login(
      identifier: 'teacher@smartattend.edu',
      password: 'teacher123',
    );
    final course = (await repository.myCourses()).first;

    await expectLater(
      repository.teacherAddStudentToCourse(
        courseId: course.id,
        studentId: '2026991',
      ),
      throwsA(isA<Exception>()),
    );

    // Teacher looks up and adds active retake student
    final found = await repository.teacherFindStudent('2026992');
    expect(found.fullName, 'Active Retake');
    final msg = await repository.teacherAddStudentToCourse(
      courseId: course.id,
      studentId: '2026992',
    );
    expect(msg, contains('Active Retake'));

    final students = await repository.teacherCourseStudents(course.id);
    final retake = students.firstWhere((s) => s.studentCode == '2026992');
    expect(retake.isManual, isTrue);
    expect(retake.canRemove, isTrue);
    // Earlier closed sessions before enrolledAt must not count
    expect(retake.totalSessions, 0);

    // Promote Semester 6 -> Semester 7: manual enrollment must survive
    await repository.login(
      identifier: 'admin@smartattend.edu',
      password: 'admin123',
    );
    await repository.promoteStudents(
      departmentId: cse.id,
      fromSemesterId: sem6.id,
      toSemesterId: sem7.id,
    );

    await repository.login(
      identifier: 'teacher@smartattend.edu',
      password: 'teacher123',
    );
    final afterPromote = await repository.teacherCourseStudents(course.id);
    expect(
      afterPromote.any((s) => s.studentCode == '2026992' && s.isManual),
      isTrue,
    );

    // Remove manual student with no history -> succeeds
    await repository.teacherRemoveStudentFromCourse(
      courseId: course.id,
      studentId: retake.studentId,
    );
    final afterRemove = await repository.teacherCourseStudents(course.id);
    expect(afterRemove.any((s) => s.studentCode == '2026992'), isFalse);

    // Re-add, record attendance, then removal must be blocked
    await repository.teacherAddStudentToCourse(
      courseId: course.id,
      studentId: '2026992',
    );
    final openSess = await repository.startZoneSession(
      courseId: course.id,
      zoneSize: ZoneSize.medium,
      anchor: {'latitude': 23.0225, 'longitude': 89.8266},
    );
    await repository.manualMark(
      sessionId: openSess.id,
      studentId: retake.studentId,
      status: AttendanceStatus.present,
      reason: 'Marked by teacher',
    );
    await expectLater(
      repository.teacherRemoveStudentFromCourse(
        courseId: course.id,
        studentId: retake.studentId,
      ),
      throwsA(
        predicate(
          (e) => e.toString().contains(
            'This student has attendance history and cannot be removed.',
          ),
        ),
      ),
    );
  });
}
