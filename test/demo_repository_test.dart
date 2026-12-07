import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
