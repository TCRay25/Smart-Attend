import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../config/app_config.dart';
import '../core/app_exception.dart';
import '../core/canonical_json.dart';
import '../core/csv_parser.dart';
import '../core/indoor_locator.dart';
import '../core/server_clock.dart';
import '../models/domain.dart';
import 'app_repository.dart';

class _DemoDetection {
  _DemoDetection({
    required this.roomId,
    required this.presenceState,
    required this.positioningMethod,
    required this.confidenceScore,
    this.computedXM,
    this.computedYM,
    DateTime? detectedAt,
  }) : detectedAt = detectedAt ?? DateTime.now();

  final String roomId;
  final DevicePresenceState presenceState;
  final String positioningMethod;
  final double confidenceScore;
  final double? computedXM;
  final double? computedYM;
  final DateTime detectedAt;
  String teacherDecision = 'pending';
}

class DemoRepository implements AppRepository {
  DemoRepository() {
    _seed();
  }

  @override
  bool get isDemo => true;

  final Random _random = Random();
  final Map<String, AppUser> _users = {};
  final Map<String, String> _passwords = {};
  final Map<String, String> _deviceSecrets = {};
  final Map<String, String> _boundFingerprints = {};
  final List<Department> _departments = [];
  final List<Semester> _semesters = [];
  final List<AcademicTerm> _terms = [];
  final List<Building> _buildings = [];
  final List<Floor> _floors = [];
  final List<Room> _rooms = [];
  final List<RoomAccessPoint> _accessPoints = [];
  final Map<String, List<RoomWifiFingerprint>> _fingerprints = {};
  final Map<String, List<RoomAssignment>> _roomAssignments = {};
  final Map<String, Set<String>> _enrollments = {};
  final Map<String, Map<String, String>> _enrollmentSource = {};
  final Map<String, Map<String, DateTime>> _enrollmentAt = {};
  final List<Course> _courses = [];
  final List<ClassSession> _sessions = [];
  final Map<String, Map<String, AttendanceStatus>> _attendance = {};
  final Map<String, Map<String, DateTime>> _markedAt = {};
  final Map<String, Map<String, String>> _methods = {};
  final Map<String, Map<String, _DemoDetection>> _detections = {};
  final Set<String> _usedNonces = {};
  final Map<String, List<DateTime>> _probeRates = {};
  final Map<String, List<Map<String, dynamic>>> _sessionAnchorWifi = {};
  final Map<String, List<Map<String, dynamic>>> _anchorHistory = {};
  final Map<String, Map<String, String>> _appeals = {};
  final List<ZoneLayout> _zoneLayouts = [];
  final List<ZoneDevice> _zoneDevices = [];
  List<String> _campusCidrs = ['103.145.120.0/24', '192.168.1.0/24'];
  final Set<String> _validStudentIds = {};
  final List<DeviceRequest> _deviceRequests = [];
  final List<AuditEntry> _audit = [];
  IndoorLocationConfig _indoorConfig = const IndoorLocationConfig();
  AppSettings _appSettings = const AppSettings();
  String? _currentUserId;
  int _idCounter = 0;
  int _demoZoneTick = 0;
  final Set<String> _demoAnimatedSessions = {};

  void _seed() {
    _departments.addAll(const [
      Department(
        id: 'dept-cse',
        name: 'Computer Science & Engineering',
        code: 'CSE',
      ),
      Department(
        id: 'dept-eee',
        name: 'Electrical & Electronic Engineering',
        code: 'EEE',
      ),
      Department(id: 'dept-bba', name: 'Business Administration', code: 'BBA'),
    ]);

    for (var i = 1; i <= 8; i++) {
      _semesters.add(Semester(id: 'sem-$i', number: i, name: 'Semester $i'));
    }

    _terms.addAll(const [
      AcademicTerm(id: 'term-spring-2026', name: 'Spring 2026'),
      AcademicTerm(id: 'term-fall-2026', name: 'Fall 2026'),
    ]);

    _zoneLayouts.add(
      const ZoneLayout(
        id: 'layout-main-hall',
        name: 'Lecture Hall Zone A',
        widthM: 12.0,
        lengthM: 14.0,
      ),
    );
    final now = DateTime.now();
    _zoneDevices.addAll([
      ZoneDevice(
        id: 'zdev-1',
        layoutId: 'layout-main-hall',
        name: 'Corner NW Beacon',
        ipAddress: '192.168.1.101',
        mac: 'a4:c1:38:00:01:01',
        kind: 'ble',
        xM: 1.0,
        yM: 1.0,
        txPowerDbm: -59,
        pathLossN: 2.3,
        lastSeenAt: now.subtract(const Duration(seconds: 25)),
      ),
      ZoneDevice(
        id: 'zdev-2',
        layoutId: 'layout-main-hall',
        name: 'Corner NE Beacon',
        ipAddress: '192.168.1.102',
        mac: 'a4:c1:38:00:01:02',
        kind: 'ble',
        xM: 11.0,
        yM: 1.0,
        txPowerDbm: -59,
        pathLossN: 2.3,
        lastSeenAt: now.subtract(const Duration(seconds: 40)),
      ),
      ZoneDevice(
        id: 'zdev-3',
        layoutId: 'layout-main-hall',
        name: 'Rear Center AP',
        ipAddress: '192.168.1.103',
        mac: 'a4:c1:38:00:01:03',
        kind: 'wifi',
        xM: 6.0,
        yM: 13.0,
        txPowerDbm: -56,
        pathLossN: 2.4,
        lastSeenAt: now.subtract(const Duration(seconds: 15)),
      ),
      ZoneDevice(
        id: 'zdev-4',
        layoutId: 'layout-main-hall',
        name: 'Doorway Sensor (Offline)',
        ipAddress: '192.168.1.104',
        mac: 'a4:c1:38:00:01:04',
        kind: 'ble',
        xM: 11.0,
        yM: 12.5,
        txPowerDbm: -59,
        pathLossN: 2.4,
        lastSeenAt: now.subtract(const Duration(minutes: 25)),
      ),
    ]);

    _buildings.add(
      const Building(
        id: 'bldg-acad-1',
        name: 'Academic Building 1',
        code: 'AB-1',
        latitude: 23.0183,
        longitude: 89.8324,
        geofenceRadiusM: 120,
        address: 'Main University Campus, Academic Block 1',
      ),
    );

    _floors.addAll(const [
      Floor(
        id: 'floor-1',
        buildingId: 'bldg-acad-1',
        floorNumber: 1,
        name: '1st Floor',
        widthM: 36,
        lengthM: 24,
        elevationM: 0,
        corridors: [
          FloorCorridor(
            id: 'cor-1',
            label: 'Main Hallway',
            x: 1,
            y: 13,
            width: 34,
            length: 3,
          ),
        ],
      ),
      Floor(
        id: 'floor-2',
        buildingId: 'bldg-acad-1',
        floorNumber: 2,
        name: '2nd Floor',
        widthM: 36,
        lengthM: 24,
        elevationM: 3.5,
        corridors: [
          FloorCorridor(
            id: 'cor-2',
            label: 'North Corridor',
            x: 1,
            y: 13,
            width: 34,
            length: 3,
          ),
        ],
      ),
      Floor(
        id: 'floor-3',
        buildingId: 'bldg-acad-1',
        floorNumber: 3,
        name: '3rd Floor',
        widthM: 36,
        lengthM: 24,
        elevationM: 7.0,
        corridors: [
          FloorCorridor(
            id: 'cor-3',
            label: 'Central Corridor',
            x: 1,
            y: 13,
            width: 34,
            length: 3,
          ),
        ],
      ),
    ]);

    _rooms.addAll(const [
      Room(
        id: 'room-301',
        buildingId: 'bldg-acad-1',
        floorId: 'floor-3',
        buildingName: 'Academic Building 1',
        floorName: '3rd Floor',
        code: '301',
        name: 'Room 301 · CSE Lecture Hall',
        centerLat: 23.01832,
        centerLon: 89.83242,
        widthM: 10,
        lengthM: 10,
        heightM: 3.4,
        originXM: 2,
        originYM: 2,
      ),
      Room(
        id: 'room-302',
        buildingId: 'bldg-acad-1',
        floorId: 'floor-3',
        buildingName: 'Academic Building 1',
        floorName: '3rd Floor',
        code: '302',
        name: 'Room 302 · Software Lab',
        centerLat: 23.01838,
        centerLon: 89.83250,
        widthM: 10,
        lengthM: 10,
        heightM: 3.4,
        originXM: 14,
        originYM: 2,
      ),
      Room(
        id: 'room-205',
        buildingId: 'bldg-acad-1',
        floorId: 'floor-2',
        buildingName: 'Academic Building 1',
        floorName: '2nd Floor',
        code: '205',
        name: 'Room 205 · Data Lab',
        centerLat: 23.01831,
        centerLon: 89.83241,
        widthM: 9,
        lengthM: 10,
        heightM: 3.2,
        originXM: 2,
        originYM: 2,
      ),
      Room(
        id: 'room-105',
        buildingId: 'bldg-acad-1',
        floorId: 'floor-1',
        buildingName: 'Academic Building 1',
        floorName: '1st Floor',
        code: '105',
        name: 'Room 105 · Circuit Studio',
        centerLat: 23.01829,
        centerLon: 89.83239,
        widthM: 9,
        lengthM: 10,
        heightM: 3.2,
        originXM: 2,
        originYM: 2,
      ),
    ]);

    _addUser(
      const AppUser(
        id: 'admin-1',
        role: UserRole.admin,
        status: AccountStatus.active,
        fullName: 'System Administrator',
        email: 'admin@smartattend.edu',
        phone: '+8801700000001',
        deviceStatus: DeviceStatus.approved,
      ),
      'admin123',
    );
    _addUser(
      const AppUser(
        id: 'teacher-1',
        role: UserRole.teacher,
        status: AccountStatus.active,
        fullName: 'Dr. Mahmudur Rahman',
        teacherId: 'T-1001',
        departmentId: 'dept-cse',
        departmentName: 'Computer Science & Engineering',
        email: 'teacher@smartattend.edu',
        phone: '+8801700000002',
        deviceStatus: DeviceStatus.approved,
      ),
      'teacher123',
    );
    _addUser(
      const AppUser(
        id: 'teacher-2',
        role: UserRole.teacher,
        status: AccountStatus.active,
        fullName: 'Dr. Farzana Yasmin',
        teacherId: 'T-1002',
        departmentId: 'dept-eee',
        departmentName: 'Electrical & Electronic Engineering',
        email: 'farzana@smartattend.edu',
      ),
      'teacher123',
    );

    const cse5 = [
      ('2021001', 'Ayesha Siddika'),
      ('2021002', 'Rafi Ahmed'),
      ('2021003', 'Nusrat Jahan'),
      ('2021004', 'Tanvir Hasan'),
      ('2021005', 'Sadia Islam'),
      ('2021006', 'Mehedi Hasan'),
      ('2021007', 'Farhana Akter'),
      ('2021008', 'Arif Hossain'),
    ];
    const cse3 = [
      ('2022001', 'Jannatul Ferdous'),
      ('2022002', 'Sajid Rahman'),
      ('2022003', 'Mim Akter'),
      ('2022004', 'Rifat Chowdhury'),
    ];
    const eee3 = [('2022101', 'Sabbir Hossain'), ('2022102', 'Tania Sultana')];

    var index = 0;
    for (final entry in cse5) {
      _addStudent(entry.$1, entry.$2, 'dept-cse', 'sem-5', index++);
    }
    for (final entry in cse3) {
      _addStudent(entry.$1, entry.$2, 'dept-cse', 'sem-3', index++);
    }
    for (final entry in eee3) {
      _addStudent(entry.$1, entry.$2, 'dept-eee', 'sem-3', index++);
    }

    _addUser(
      const AppUser(
        id: 'pending-student-1',
        role: UserRole.student,
        status: AccountStatus.pending,
        fullName: 'Pending Student',
        studentId: '2025999',
        departmentId: 'dept-cse',
        departmentName: 'Computer Science & Engineering',
        semesterId: 'sem-1',
        semesterName: 'Semester 1',
        sessionLabel: '2025',
        email: '2025999@smartattend.edu',
      ),
      'student123',
    );
    _addUser(
      const AppUser(
        id: 'pending-teacher-1',
        role: UserRole.teacher,
        status: AccountStatus.pending,
        fullName: 'Md. New Teacher',
        teacherId: 'T-2002',
        departmentId: 'dept-cse',
        departmentName: 'Computer Science & Engineering',
        email: 'newteacher@smartattend.edu',
      ),
      'teacher123',
    );

    _addCourse(
      const Course(
        id: 'course-1',
        teacherId: 'teacher-1',
        code: 'CSE-3101',
        title: 'Database Systems',
        departmentId: 'dept-cse',
        semesterId: 'sem-5',
        termId: 'term-spring-2026',
        section: 'A',
        room: '301',
        roomId: 'room-301',
        schedule: 'Sun 10:00–11:30',
        studentCount: 0,
        teacherName: 'Dr. Mahmudur Rahman',
        departmentName: 'Computer Science & Engineering',
        semesterName: 'Semester 5',
        termName: 'Spring 2026',
      ),
      cse5.map((e) => e.$1).toList(),
    );
    _addCourse(
      const Course(
        id: 'course-2',
        teacherId: 'teacher-1',
        code: 'CSE-3201',
        title: 'Software Engineering',
        departmentId: 'dept-cse',
        semesterId: 'sem-5',
        termId: 'term-spring-2026',
        section: 'A',
        room: '302',
        roomId: 'room-302',
        schedule: 'Mon 11:30–01:00',
        studentCount: 0,
        teacherName: 'Dr. Mahmudur Rahman',
        departmentName: 'Computer Science & Engineering',
        semesterName: 'Semester 5',
        termName: 'Spring 2026',
      ),
      cse5.map((e) => e.$1).toList(),
    );
    _addCourse(
      const Course(
        id: 'course-3',
        teacherId: 'teacher-1',
        code: 'CSE-2101',
        title: 'Data Structures',
        departmentId: 'dept-cse',
        semesterId: 'sem-3',
        termId: 'term-spring-2026',
        section: 'B',
        room: '205',
        roomId: 'room-205',
        schedule: 'Tue 09:00–10:30',
        studentCount: 0,
        teacherName: 'Dr. Mahmudur Rahman',
        departmentName: 'Computer Science & Engineering',
        semesterName: 'Semester 3',
        termName: 'Spring 2026',
      ),
      cse3.map((e) => e.$1).toList(),
    );
    _addCourse(
      const Course(
        id: 'course-4',
        teacherId: 'teacher-2',
        code: 'EEE-2101',
        title: 'Electrical Circuit Analysis',
        departmentId: 'dept-eee',
        semesterId: 'sem-3',
        termId: 'term-spring-2026',
        section: 'A',
        room: '105',
        roomId: 'room-105',
        schedule: 'Wed 10:00–11:30',
        studentCount: 0,
        teacherName: 'Dr. Farzana Yasmin',
        departmentName: 'Electrical & Electronic Engineering',
        semesterName: 'Semester 3',
        termName: 'Spring 2026',
      ),
      eee3.map((e) => e.$1).toList(),
    );

    _seedHistory('course-1', 8, 7);
    _seedHistory('course-2', 6, 7);
    _seedHistory('course-3', 5, 7);
    _seedHistory('course-4', 3, 7);

    // Seed two closed sessions earlier today (1 Present, 1 Absent for 2021001)
    // alongside the open session below so the Recent tab shows all states.
    final nowUtc = DateTime.now().toUtc();
    final dhakaNow = nowUtc.add(const Duration(hours: 6));
    final todayStartUtc = DateTime.utc(
      dhakaNow.year,
      dhakaNow.month,
      dhakaNow.day,
    ).subtract(const Duration(hours: 6));
    final closed1Start = nowUtc.difference(todayStartUtc) >=
            const Duration(hours: 3)
        ? nowUtc.subtract(const Duration(hours: 3)).toLocal()
        : todayStartUtc.add(const Duration(minutes: 5)).toLocal();
    final closed2Start = nowUtc.difference(todayStartUtc) >=
            const Duration(hours: 2)
        ? nowUtc.subtract(const Duration(hours: 2)).toLocal()
        : todayStartUtc.add(const Duration(minutes: 20)).toLocal();

    final closedPresentSession = _newSession(
      'course-2',
      startsAt: closed1Start,
      endsAt: closed1Start.add(const Duration(minutes: 50)),
      roomId: 'room-302',
      status: 'closed',
      closedAt: closed1Start.add(const Duration(minutes: 50)),
      finalizedAt: closed1Start.add(const Duration(minutes: 50)),
    );
    _sessions.add(closedPresentSession);
    final c2Enrolled = _enrollments['course-2']?.toList() ?? const [];
    _attendance[closedPresentSession.id] = {
      for (final sid in c2Enrolled) sid: AttendanceStatus.present,
    };
    _markedAt[closedPresentSession.id] = {
      for (final sid in c2Enrolled)
        sid: closed1Start.add(const Duration(minutes: 4)),
    };

    final closedAbsentSession = _newSession(
      'course-1',
      startsAt: closed2Start,
      endsAt: closed2Start.add(const Duration(minutes: 50)),
      roomId: 'room-301',
      status: 'closed',
      closedAt: closed2Start.add(const Duration(minutes: 50)),
      finalizedAt: closed2Start.add(const Duration(minutes: 50)),
    );
    _sessions.add(closedAbsentSession);
    final c1Enrolled = _enrollments['course-1']?.toList() ?? const [];
    _attendance[closedAbsentSession.id] = {
      for (final sid in c1Enrolled)
        sid: sid == 'student-2021001'
            ? AttendanceStatus.absent
            : AttendanceStatus.present,
    };
    _markedAt[closedAbsentSession.id] = {
      for (final sid in c1Enrolled)
        sid: closed2Start.add(const Duration(minutes: 5)),
    };

    final open = _newSession(
      'course-1',
      startsAt: DateTime.now().subtract(const Duration(minutes: 5)),
      roomId: 'room-301',
    );
    _sessions.add(open);
    // Demo seed includes 1 detected inside Room 301, 1 uncertain, and 1 detected in another room (excluded from Room 301)
    _detections[open.id] = {
      'student-2021002': _DemoDetection(
        roomId: 'room-301',
        presenceState: DevicePresenceState.detected,
        positioningMethod: 'wifi_fingerprint',
        confidenceScore: 0.88,
      ),
      'student-2021003': _DemoDetection(
        roomId: 'room-301',
        presenceState: DevicePresenceState.uncertain,
        positioningMethod: 'uncalibrated',
        confidenceScore: 0.42,
      ),
      'student-2021004': _DemoDetection(
        roomId: 'room-302',
        presenceState: DevicePresenceState.undetected,
        positioningMethod: 'wifi_fingerprint',
        confidenceScore: 0.81,
      ),
    };

    _deviceRequests.add(
      DeviceRequest(
        id: 'device-request-1',
        userId: 'student-2021003',
        userName: 'Nusrat Jahan',
        studentId: '2021003',
        fingerprintHash: 'b7d4f6c2a1e3',
        platform: 'android',
        model: 'Samsung Galaxy A54',
        status: 'pending',
        requestedAt: DateTime.now().subtract(const Duration(hours: 4)),
      ),
    );

    _roomAssignments['room-301'] = [
      const RoomAssignment(
        id: 'assign-1',
        roomId: 'room-301',
        userId: 'teacher-1',
        role: UserRole.teacher,
        userName: 'Dr. Mahmudur Rahman',
        identifier: 'T-1001',
      ),
    ];

    _audit.addAll([
      AuditEntry(
        id: 'audit-1',
        action: 'demo_seed',
        actorName: 'System',
        details: 'Demo campus initialized for Smart Attend.',
        createdAt: DateTime.now().subtract(const Duration(days: 2)),
      ),
      AuditEntry(
        id: 'audit-2',
        action: 'course_created',
        actorName: 'Dr. Mahmudur Rahman',
        details: 'Created CSE-3101 Database Systems.',
        createdAt: DateTime.now().subtract(const Duration(days: 1, hours: 2)),
      ),
    ]);
  }

  String _hashPassword(String password) =>
      sha256.convert(utf8.encode('smart-attend:$password')).toString();

  void _addUser(AppUser user, String password) {
    _users[user.id] = user;
    _passwords[user.id] = _hashPassword(password);
    if (user.studentId.isNotEmpty) {
      _validStudentIds.add(user.studentId);
    }
  }

  void _addStudent(
    String studentId,
    String name,
    String departmentId,
    String semesterId,
    int index,
  ) {
    final id = 'student-$studentId';
    final semester = _semesters.firstWhere((s) => s.id == semesterId);
    final department = _departments.firstWhere((d) => d.id == departmentId);
    _addUser(
      AppUser(
        id: id,
        role: UserRole.student,
        status: AccountStatus.active,
        fullName: name,
        studentId: studentId,
        departmentId: departmentId,
        departmentName: department.name,
        semesterId: semesterId,
        semesterName: semester.name,
        sessionLabel: studentId.substring(0, 4),
        email: '$studentId@smartattend.edu',
        deviceStatus: index <= 1 ? DeviceStatus.approved : DeviceStatus.none,
      ),
      'student123',
    );
    if (index <= 1) {
      _boundFingerprints[id] = 'demo-fp-$studentId';
      _deviceSecrets[id] = 'demo-secret-$studentId';
    }
  }

  void _addCourse(Course course, List<String> studentIds) {
    _courses.add(course.withStudentCount(studentIds.length));
    _enrollments[course.id] = studentIds
        .map((studentId) => 'student-$studentId')
        .toSet();
  }

  void _seedHistory(String courseId, int count, int dayStep) {
    final enrolled = _enrollments[courseId]?.toList() ?? const [];
    final course = _courses.firstWhere((c) => c.id == courseId);
    for (var i = 0; i < count; i++) {
      final startsAt = DateTime.now().subtract(
        Duration(days: dayStep * (i + 1), hours: 2),
      );
      final session = _newSession(
        courseId,
        startsAt: startsAt,
        roomId: course.roomId,
        status: 'closed',
        closedAt: startsAt.add(const Duration(minutes: 90)),
        finalizedAt: startsAt.add(const Duration(minutes: 90)),
      );
      _sessions.add(session);
      final records = <String, AttendanceStatus>{};
      for (var j = 0; j < enrolled.length; j++) {
        final seed = (i * 3 + j * 7) % 11;
        final status = (seed == 0 || seed == 2)
            ? AttendanceStatus.absent
            : AttendanceStatus.present;
        records[enrolled[j]] = status;
        _markedAt.putIfAbsent(session.id, () => {})[enrolled[j]] = startsAt.add(
          Duration(minutes: 2 + j),
        );
        _methods.putIfAbsent(session.id, () => {})[enrolled[j]] =
            'indoor_location';
      }
      _attendance[session.id] = records;
    }
  }

  ClassSession _newSession(
    String courseId, {
    required DateTime startsAt,
    DateTime? endsAt,
    String? roomId,
    String status = 'open',
    DateTime? closedAt,
    DateTime? finalizedAt,
  }) {
    final course = _courses.firstWhere((c) => c.id == courseId);
    final shortId = _random.nextInt(0xFFFFFF);
    final resolvedRoomId = roomId ?? course.roomId;
    final roomObj = resolvedRoomId == null
        ? null
        : _rooms.cast<Room?>().firstWhere(
            (r) => r?.id == resolvedRoomId,
            orElse: () => null,
          );
    return ClassSession(
      id: _newId('session'),
      courseId: courseId,
      teacherId: course.teacherId,
      shortId: shortId,
      startsAt: startsAt,
      endsAt: endsAt ?? startsAt.add(const Duration(minutes: 50)),
      closedAt: closedAt,
      finalizedAt: finalizedAt,
      status: status,
      roomId: resolvedRoomId,
      roomCode: roomObj?.code ?? course.room,
      courseCode: course.code,
      courseTitle: course.title,
      enrolledCount: _enrollments[courseId]?.length ?? 0,
    );
  }

  String _newId(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_idCounter++}';

  AppUser _requireUser() {
    final id = _currentUserId;
    if (id == null || !_users.containsKey(id)) {
      throw const AppException('Please sign in again.');
    }
    return _users[id]!;
  }

  void _requireAdmin() {
    if (!_requireUser().isAdmin) {
      throw const AppException('Admin access is required.');
    }
  }

  void _requireTeacher() {
    if (!_requireUser().isTeacher) {
      throw const AppException('Teacher access is required.');
    }
  }

  Course _course(String courseId) {
    return _courses.firstWhere(
      (course) => course.id == courseId,
      orElse: () => throw const AppException('Course not found.'),
    );
  }

  ClassSession _session(String sessionId) {
    return _sessions.firstWhere(
      (session) => session.id == sessionId,
      orElse: () => throw const AppException('Session not found.'),
    );
  }

  void _replaceSession(ClassSession session) {
    final index = _sessions.indexWhere((item) => item.id == session.id);
    if (index >= 0) _sessions[index] = session;
  }

  bool _isEnrolled(String courseId, String userId) =>
      _enrollments[courseId]?.contains(userId) ?? false;

  Course _withCount(Course course) =>
      course.withStudentCount(_enrollments[course.id]?.length ?? 0);

  void _auditLog(String action, String details) {
    final actor = _currentUserId == null
        ? 'System'
        : _users[_currentUserId]?.fullName ?? 'System';
    _audit.insert(
      0,
      AuditEntry(
        id: _newId('audit'),
        action: action,
        actorName: actor,
        details: details,
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<AppUser?> restoreSession() async => null;

  @override
  Future<AppUser> login({
    required String identifier,
    required String password,
  }) async {
    final key = identifier.trim().toLowerCase();
    final user = _users.values.cast<AppUser?>().firstWhere(
      (item) =>
          item!.email.toLowerCase() == key ||
          item.studentId == identifier.trim() ||
          item.teacherId == identifier.trim(),
      orElse: () => null,
    );
    if (user == null || _passwords[user.id] != _hashPassword(password)) {
      throw const AppException('Invalid ID/email or password.');
    }
    if (user.status != AccountStatus.active) {
      throw AppException(
        user.status == AccountStatus.pending
            ? 'Your account is awaiting admin approval.'
            : user.status == AccountStatus.suspended
            ? 'This account has been suspended. Contact an administrator.'
            : 'This account is not active.',
      );
    }
    _currentUserId = user.id;
    return user;
  }

  @override
  Future<String> requestPasswordReset(String identifier) async {
    final trimmed = identifier.trim();
    if (trimmed.isEmpty || !trimmed.contains('@')) {
      throw const AppException(
        'Enter your registered email address to receive a password reset link. '
        'Students without a personal email should contact an Admin.',
      );
    }
    return 'Demo mode: password reset link simulated for $trimmed.';
  }

  @override
  Future<void> logout() async {
    _currentUserId = null;
  }

  @override
  Future<RegistrationOptions> registrationOptions() async =>
      RegistrationOptions(
        departments: List.unmodifiable(_departments),
        semesters: List.unmodifiable(_semesters),
        terms: List.unmodifiable(_terms),
      );

  @override
  Future<RegistrationResult> registerStudent({
    required String fullName,
    required String studentId,
    required String departmentId,
    required String semesterId,
    required String sessionLabel,
    required String email,
    required String password,
  }) async {
    final normalized = studentId.trim();
    if (_users.values.any((user) => user.studentId == normalized)) {
      throw const AppException('This student ID is already registered.');
    }
    final department = _departments.firstWhere(
      (item) => item.id == departmentId,
      orElse: () => throw const AppException('Department not found.'),
    );
    final semester = _semesters.firstWhere(
      (item) => item.id == semesterId,
      orElse: () => throw const AppException('Semester not found.'),
    );
    final active = _validStudentIds.contains(normalized);
    final user = AppUser(
      id: _newId('student'),
      role: UserRole.student,
      status: active ? AccountStatus.active : AccountStatus.pending,
      fullName: fullName.trim(),
      studentId: normalized,
      departmentId: departmentId,
      departmentName: department.name,
      semesterId: semesterId,
      semesterName: semester.name,
      sessionLabel: sessionLabel.trim(),
      email: email.trim().isEmpty
          ? '$normalized@smartattend.edu'
          : email.trim(),
    );
    _addUser(user, password);
    if (active) {
      for (final course in _courses) {
        if (course.departmentId == departmentId &&
            course.semesterId == semesterId) {
          _enrollments.putIfAbsent(course.id, () => {}).add(user.id);
        }
      }
    }
    _auditLog(
      'student_registered',
      '${user.fullName} ($normalized) registered as ${user.status.value}.',
    );
    return RegistrationResult(
      status: user.status,
      message: active
          ? 'Account created and matched with a valid student ID.'
          : 'Account created. An admin must approve it before sign-in.',
    );
  }

  @override
  Future<RegistrationResult> registerTeacher({
    required String fullName,
    required String teacherId,
    required String departmentId,
    required String email,
    required String password,
  }) async {
    if (_users.values.any((user) => user.teacherId == teacherId.trim())) {
      throw const AppException('This teacher ID is already registered.');
    }
    if (_users.values.any(
      (user) => user.email.toLowerCase() == email.trim().toLowerCase(),
    )) {
      throw const AppException('This email is already registered.');
    }
    final department = _departments.firstWhere(
      (item) => item.id == departmentId,
      orElse: () => throw const AppException('Department not found.'),
    );
    final user = AppUser(
      id: _newId('teacher'),
      role: UserRole.teacher,
      status: AccountStatus.pending,
      fullName: fullName.trim(),
      teacherId: teacherId.trim(),
      departmentId: departmentId,
      departmentName: department.name,
      email: email.trim(),
    );
    _addUser(user, password);
    _auditLog(
      'teacher_registered',
      '${user.fullName} requested a teacher account.',
    );
    return const RegistrationResult(
      status: AccountStatus.pending,
      message: 'Teacher account created. An admin must approve it.',
    );
  }

  @override
  Future<AppUser> updateProfile({
    required String fullName,
    String fullNameBn = '',
    String phone = '',
    String email = '',
  }) async {
    final user = _requireUser();
    if (fullName.trim().isEmpty) {
      throw const AppException('Full name cannot be empty.');
    }
    final updated = user.copyWith(
      fullName: fullName.trim(),
      fullNameBn: fullNameBn.trim(),
      phone: phone.trim(),
      email: email.trim().isEmpty ? user.email : email.trim(),
    );
    _users[user.id] = updated;
    _auditLog('profile_updated', '${updated.fullName} updated their profile.');
    return updated;
  }

  @override
  Future<DateTime> recordLocationConsent() async {
    final user = _requireUser();
    final now = user.locationConsentAt ?? DateTime.now();
    _users[user.id] = user.copyWith(locationConsentAt: now);
    return now;
  }

  @override
  Future<DeviceStatus> bindDevice(
    DeviceProfile profile, {
    String? integrityToken,
  }) async {
    final user = _requireUser();
    final existing = _boundFingerprints[user.id];
    if (existing != null && existing != profile.fingerprintHash) {
      _deviceRequests.insert(
        0,
        DeviceRequest(
          id: _newId('device-request'),
          userId: user.id,
          userName: user.fullName,
          studentId: user.studentId,
          fingerprintHash: profile.fingerprintHash,
          platform: profile.platform,
          model: profile.model,
          status: 'pending',
          requestedAt: DateTime.now(),
        ),
      );
      _deviceSecrets[user.id] = profile.secret;
      _users[user.id] = user.copyWith(deviceStatus: DeviceStatus.pending);
      return DeviceStatus.pending;
    }
    _boundFingerprints[user.id] = profile.fingerprintHash;
    _deviceSecrets[user.id] = profile.secret;
    _users[user.id] = user.copyWith(deviceStatus: DeviceStatus.approved);
    _auditLog('device_bound', '${user.fullName} bound ${profile.model}.');
    return DeviceStatus.approved;
  }

  @override
  Future<List<Course>> myCourses() async {
    final user = _requireUser();
    if (user.isAdmin) {
      return _courses.map(_withCount).toList();
    }
    if (user.isTeacher) {
      return _courses
          .where((course) => course.teacherId == user.id)
          .map(_withCount)
          .toList();
    }
    return _courses
        .where((course) => _isEnrolled(course.id, user.id))
        .map(_withCount)
        .toList();
  }

  @override
  Future<Course> createCourse({
    required String code,
    required String title,
    required String departmentId,
    required String semesterId,
    required String termId,
    required String section,
    required String room,
    required String schedule,
    String? roomId,
  }) async {
    _requireTeacher();
    final user = _requireUser();
    final department = _departments.firstWhere(
      (item) => item.id == departmentId,
      orElse: () => throw const AppException('Department not found.'),
    );
    final semester = _semesters.firstWhere(
      (item) => item.id == semesterId,
      orElse: () => throw const AppException('Semester not found.'),
    );
    final term = _terms.firstWhere(
      (item) => item.id == termId,
      orElse: () => throw const AppException('Term not found.'),
    );
    final selectedRoom = roomId == null
        ? null
        : _rooms.cast<Room?>().firstWhere(
            (r) => r?.id == roomId,
            orElse: () => null,
          );
    final studentIds = _users.values
        .where(
          (item) =>
              item.isStudent &&
              item.isActive &&
              item.departmentId == departmentId &&
              item.semesterId == semesterId,
        )
        .map((item) => item.id)
        .toList();
    final course = Course(
      id: _newId('course'),
      teacherId: user.id,
      code: code.trim(),
      title: title.trim(),
      departmentId: departmentId,
      semesterId: semesterId,
      termId: termId,
      section: section.trim().isEmpty ? 'A' : section.trim(),
      room: selectedRoom?.code ?? room.trim(),
      roomId: roomId,
      schedule: schedule.trim(),
      studentCount: studentIds.length,
      teacherName: user.fullName,
      departmentName: department.name,
      semesterName: semester.name,
      termName: term.name,
    );
    _courses.add(course);
    _enrollments[course.id] = studentIds.toSet();
    _auditLog(
      'course_created',
      '${user.fullName} created ${course.code} with ${studentIds.length} enrolled students.',
    );
    return course;
  }

  @override
  Future<List<ClassSession>> courseSessions(String courseId) async {
    final user = _requireUser();
    await autoCloseExpiredSessions();
    final course = _course(courseId);
    if (user.isTeacher && course.teacherId != user.id) {
      throw const AppException('You do not own this course.');
    }
    if (user.isStudent && !_isEnrolled(courseId, user.id)) {
      throw const AppException('You are not enrolled in this course.');
    }
    return _sessions.where((session) => session.courseId == courseId).toList()
      ..sort((a, b) => b.startsAt.compareTo(a.startsAt));
  }

  @override
  Future<ClassSession> startSession(
    String courseId, {
    String? roomId,
    DateTime? startsAt,
    DateTime? endsAt,
  }) async {
    _requireTeacher();
    final user = _requireUser();
    final course = _course(courseId);
    if (course.teacherId != user.id) {
      throw const AppException('You do not own this course.');
    }
    for (final existing in _sessions.where(
      (session) => session.courseId == courseId && session.isOpen,
    )) {
      await _closeSessionInternal(existing);
    }
    final start = startsAt ?? DateTime.now();
    final end = endsAt ?? start.add(const Duration(minutes: 50));
    final session = _newSession(
      courseId,
      startsAt: start,
      endsAt: end,
      roomId: roomId ?? course.roomId,
    );
    _sessions.add(session);
    _auditLog(
      'room_session_started',
      'Started room attendance for ${course.code} (Room ${session.roomCode}).',
    );
    return session;
  }

  @override
  Future<ClassSession> startZoneSession({
    required String courseId,
    required ZoneSize zoneSize,
    required Map<String, dynamic> anchor,
    String? roomId,
    DateTime? startsAt,
    DateTime? endsAt,
  }) async {
    _requireTeacher();
    final user = _requireUser();
    final course = _course(courseId);
    if (course.teacherId != user.id) {
      throw const AppException('You do not own this course.');
    }
    for (final existing in _sessions.where(
      (session) => session.courseId == courseId && session.isOpen,
    )) {
      await _closeSessionInternal(existing);
    }
    final start = startsAt ?? DateTime.now();
    final end = endsAt ?? start.add(const Duration(minutes: 50));
    final lat = (anchor['latitude'] as num?)?.toDouble() ?? 23.0225;
    final lon = (anchor['longitude'] as num?)?.toDouble() ?? 89.8266;
    final acc = (anchor['gps_accuracy_m'] as num?)?.toDouble() ?? 10.0;
    final radiusM =
        (anchor['zone_radius_m'] as num?)?.toDouble() ?? zoneSize.defaultRadiusM;
    final beaconId = (anchor['ble_beacon_id']?.toString().trim().isNotEmpty ?? false)
        ? anchor['ble_beacon_id'].toString().trim()
        : 'SA-${_idCounter + 1}';
    final wifiList = (anchor['wifi_samples'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final base = _newSession(
      courseId,
      startsAt: start,
      endsAt: end,
      roomId: roomId,
    );
    final session = ClassSession(
      id: base.id,
      courseId: base.courseId,
      teacherId: base.teacherId,
      shortId: base.shortId,
      startsAt: base.startsAt,
      endsAt: base.endsAt,
      status: base.status,
      roomId: roomId,
      roomCode: base.roomCode,
      courseCode: base.courseCode,
      courseTitle: base.courseTitle,
      enrolledCount: base.enrolledCount,
      absentCount: base.enrolledCount,
      anchorLat: lat,
      anchorLon: lon,
      anchorAccuracyM: acc,
      zoneSize: zoneSize,
      zoneRadiusM: radiusM,
      anchorUpdatedAt: DateTime.now(),
      bleBeaconId: beaconId,
    );
    _sessions.add(session);
    _sessionAnchorWifi[session.id] = wifiList;
    _anchorHistory[session.id] = [
      {
        'latitude': lat,
        'longitude': lon,
        'gps_accuracy_m': acc,
        'captured_at': DateTime.now().toIso8601String(),
      },
    ];
    _auditLog(
      'zone_session_started',
      'Started teacher-zone class for ${course.code} (${zoneSize.value}, ${radiusM.round()}m).',
    );
    if (anchor['demo_moving_dots'] == true) {
      _seedDemoZoneDots(session);
    }
    return session;
  }

  void _seedDemoZoneDots(ClassSession session) {
    _demoAnimatedSessions.add(session.id);
    final enrolled = _enrollments[session.courseId]?.toList() ?? const [];
    final detMap = _detections.putIfAbsent(session.id, () => {});
    final attMap = _attendance.putIfAbsent(session.id, () => {});
    final markedMap = _markedAt.putIfAbsent(session.id, () => {});
    final methodMap = _methods.putIfAbsent(session.id, () => {});
    final (w, l) = switch (session.zoneSize ?? ZoneSize.medium) {
      ZoneSize.small => (6.0, 8.0),
      ZoneSize.medium => (10.0, 12.0),
      ZoneSize.large => (15.0, 20.0),
    };
    for (var i = 0; i < enrolled.length; i++) {
      final sid = enrolled[i];
      if (i < (enrolled.length * 0.6).ceil()) {
        final angle = i * 2.1;
        final cx = (w * 0.5 + cos(angle) * (w * 0.24)).clamp(1.0, w - 1.0);
        final cy = (l * 0.5 + sin(angle) * (l * 0.24)).clamp(1.0, l - 1.0);
        detMap[sid] = _DemoDetection(
          roomId: '',
          presenceState: DevicePresenceState.detected,
          positioningMethod: 'zone_anchor',
          confidenceScore: 0.88,
          computedXM: cx,
          computedYM: cy,
          detectedAt: DateTime.now(),
        )..teacherDecision = 'confirmed';
        attMap[sid] = AttendanceStatus.present;
        markedMap[sid] = DateTime.now();
        methodMap[sid] = 'zone_anchor';
      } else if (i == (enrolled.length * 0.6).ceil()) {
        detMap[sid] = _DemoDetection(
          roomId: '',
          presenceState: DevicePresenceState.uncertain,
          positioningMethod: 'zone_anchor',
          confidenceScore: 0.55,
          computedXM: (w * 0.82).clamp(1.0, w - 0.8),
          computedYM: (l * 0.78).clamp(1.0, l - 0.8),
          detectedAt: DateTime.now(),
        );
      } else {
        detMap[sid] = _DemoDetection(
          roomId: '',
          presenceState: DevicePresenceState.undetected,
          positioningMethod: 'zone_anchor',
          confidenceScore: 0.15,
          detectedAt: DateTime.now(),
        );
      }
    }
  }

  @override
  Future<DateTime> refreshSessionAnchor({
    required String sessionId,
    required Map<String, dynamic> anchor,
  }) async {
    _requireTeacher();
    final idx = _sessions.indexWhere((s) => s.id == sessionId);
    if (idx < 0) throw const AppException('Session not found.');
    final s = _sessions[idx];
    if (!s.isOpen) {
      throw const AppException('Cannot refresh anchor on a closed session.');
    }
    final now = DateTime.now();
    final lat = (anchor['latitude'] as num?)?.toDouble() ?? s.anchorLat;
    final lon = (anchor['longitude'] as num?)?.toDouble() ?? s.anchorLon;
    final acc =
        (anchor['gps_accuracy_m'] as num?)?.toDouble() ?? s.anchorAccuracyM;
    if (anchor['wifi_samples'] is List) {
      _sessionAnchorWifi[sessionId] = (anchor['wifi_samples'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    _sessions[idx] = ClassSession(
      id: s.id,
      courseId: s.courseId,
      teacherId: s.teacherId,
      shortId: s.shortId,
      startsAt: s.startsAt,
      endsAt: s.endsAt,
      closedAt: s.closedAt,
      finalizedAt: s.finalizedAt,
      status: s.status,
      roomId: s.roomId,
      roomCode: s.roomCode,
      courseCode: s.courseCode,
      courseTitle: s.courseTitle,
      presentCount: s.presentCount,
      absentCount: s.absentCount,
      enrolledCount: s.enrolledCount,
      anchorLat: lat,
      anchorLon: lon,
      anchorAccuracyM: acc,
      zoneSize: s.zoneSize,
      zoneRadiusM: s.zoneRadiusM,
      anchorUpdatedAt: now,
      bleBeaconId: s.bleBeaconId,
    );
    _anchorHistory.putIfAbsent(sessionId, () => []).add({
      'latitude': lat,
      'longitude': lon,
      'gps_accuracy_m': acc,
      'captured_at': now.toIso8601String(),
    });
    return now;
  }

  /// Simulates pg_cron auto_close_expired_sessions() inside DemoRepository.
  Future<int> autoCloseExpiredSessions() async {
    var closed = 0;
    final now = ServerClock.now();
    for (final s in _sessions.toList()) {
      if (s.isOpen && s.endsAt != null && s.endsAt!.isBefore(now)) {
        await _closeSessionInternal(s);
        _auditLog(
          'session_auto_closed',
          'Auto-closed expired session ${s.id} for ${s.courseCode}.',
        );
        closed++;
      }
    }
    return closed;
  }

  @override
  Future<ClassSession> extendSession({
    required String sessionId,
    required int extraMinutes,
  }) async {
    final user = _requireUser();
    if (!user.isTeacher && !user.isAdmin) {
      throw const AppException(
        'Only the session owner or an admin can extend a session.',
      );
    }
    if (extraMinutes < 1 || extraMinutes > 60) {
      throw const AppException('Extra minutes must be between 1 and 60.');
    }
    final idx = _sessions.indexWhere((s) => s.id == sessionId);
    if (idx < 0) throw const AppException('Session not found.');
    final s = _sessions[idx];
    if (user.isTeacher && s.teacherId != user.id) {
      throw const AppException('You do not own this session.');
    }
    if (!s.isOpen) {
      throw const AppException('Cannot extend a closed session.');
    }
    final now = DateTime.now();
    final baseEnd = (s.endsAt != null && s.endsAt!.isAfter(now))
        ? s.endsAt!
        : now;
    final newEndsAt = baseEnd.add(Duration(minutes: extraMinutes));
    final updated = ClassSession(
      id: s.id,
      courseId: s.courseId,
      teacherId: s.teacherId,
      shortId: s.shortId,
      startsAt: s.startsAt,
      endsAt: newEndsAt,
      closedAt: s.closedAt,
      finalizedAt: s.finalizedAt,
      status: s.status,
      roomId: s.roomId,
      roomCode: s.roomCode,
      courseCode: s.courseCode,
      courseTitle: s.courseTitle,
      presentCount: s.presentCount,
      absentCount: s.absentCount,
      enrolledCount: s.enrolledCount,
      anchorLat: s.anchorLat,
      anchorLon: s.anchorLon,
      anchorAccuracyM: s.anchorAccuracyM,
      zoneSize: s.zoneSize,
      zoneRadiusM: s.zoneRadiusM,
      anchorUpdatedAt: s.anchorUpdatedAt,
      bleBeaconId: s.bleBeaconId,
    );
    _sessions[idx] = updated;
    _auditLog(
      'session_extended',
      'Extended session $sessionId by +$extraMinutes min.',
    );
    return updated;
  }

  @override
  Future<void> submitAttendanceAppeal({
    required String sessionId,
    required String reason,
  }) async {
    final user = _requireUser();
    final trimmed = reason.trim();
    if (trimmed.length < 3) {
      throw const AppException('Please provide a brief reason for your appeal.');
    }
    final session = _session(sessionId);
    if (!_isEnrolled(session.courseId, user.id)) {
      throw const AppException('You are not enrolled in this course.');
    }
    _appeals.putIfAbsent(sessionId, () => {})[user.id] = trimmed;
    _auditLog(
      'attendance_appeal_submitted',
      '${user.fullName} appealed absence for session $sessionId: $trimmed',
    );
  }

  @override
  Future<LiveRoster> roomPreviewRoster(String courseId, String roomId) async {
    final user = _requireUser();
    final course = _course(courseId);
    if (user.isTeacher && course.teacherId != user.id) {
      throw const AppException('You do not own this course.');
    }
    final existingOpen = _sessions.cast<ClassSession?>().firstWhere(
      (s) => s!.courseId == courseId && s.isOpen && s.roomId == roomId,
      orElse: () => null,
    );
    if (existingOpen != null) {
      return liveRoster(existingOpen.id);
    }

    final enrolled = _enrollments[courseId]?.toList() ?? const [];
    final entries = enrolled.map((studentId) {
      final student = _users[studentId]!;
      return RosterEntry(
        studentId: studentId,
        studentCode: student.studentId,
        name: student.fullName,
        presenceState: DevicePresenceState.offline,
        isDeviceBound: student.deviceStatus == DeviceStatus.approved,
      );
    }).toList()..sort((a, b) => a.studentCode.compareTo(b.studentCode));

    return LiveRoster(
      session: ClassSession(
        id: '',
        courseId: courseId,
        teacherId: course.teacherId,
        shortId: 0,
        startsAt: DateTime.now(),
        status: 'preview',
        roomId: roomId,
        roomCode: course.room,
        courseCode: course.code,
        courseTitle: course.title,
      ),
      entries: entries,
      presentCount: 0,
      absentCount: entries.length,
      offlineCount: entries.length,
      lastUpdatedAt: DateTime.now(),
    );
  }

  @override
  Future<DateTime> serverTime() async {
    final now = ServerClock.now();
    ServerClock.syncWithServerTime(now);
    return now;
  }

  @override
  Future<LiveRoster> liveRoster(String sessionId) async {
    final user = _requireUser();
    await autoCloseExpiredSessions();
    final session = _session(sessionId);
    if (user.isTeacher && session.teacherId != user.id) {
      throw const AppException('You do not own this session.');
    }
    final enrolled = _enrollments[session.courseId]?.toList() ?? const [];
    final records = _attendance[sessionId] ?? const {};
    if (_demoAnimatedSessions.contains(sessionId) && session.isOpen) {
      _demoZoneTick++;
      final detMap = _detections[sessionId];
      if (detMap != null) {
        final (w, l) = switch (session.zoneSize ?? ZoneSize.medium) {
          ZoneSize.small => (6.0, 8.0),
          ZoneSize.medium => (10.0, 12.0),
          ZoneSize.large => (15.0, 20.0),
        };
        var idx = 0;
        for (final entry in detMap.entries.toList()) {
          final d = entry.value;
          if (d.computedXM != null &&
              d.computedYM != null &&
              d.presenceState != DevicePresenceState.undetected) {
            final dx = cos(_demoZoneTick * 0.7 + idx) * 0.35;
            final dy = sin(_demoZoneTick * 0.7 + idx) * 0.35;
            detMap[entry.key] = _DemoDetection(
              roomId: d.roomId,
              presenceState: d.presenceState,
              positioningMethod: d.positioningMethod,
              confidenceScore: d.confidenceScore,
              computedXM: (d.computedXM! + dx).clamp(0.8, w - 0.8),
              computedYM: (d.computedYM! + dy).clamp(0.8, l - 0.8),
              detectedAt: DateTime.now(),
            )..teacherDecision = d.teacherDecision;
          }
          idx++;
        }
      }
    }
    final detections = _detections[sessionId] ?? const {};
    final entries = enrolled.map((studentId) {
      final student = _users[studentId]!;
      final detection = detections[studentId];
      // Ensure devices detected in another room are NEVER counted as inside this room
      final inSameRoom =
          detection != null &&
          (session.roomId == null ||
              detection.roomId.isEmpty ||
              detection.roomId == session.roomId);
      final presence = detection == null
          ? DevicePresenceState.offline
          : (inSameRoom
                ? detection.presenceState
                : DevicePresenceState.undetected);
      return RosterEntry(
        studentId: studentId,
        studentCode: student.studentId,
        name: student.fullName,
        status: records[studentId],
        markedAt: _markedAt[sessionId]?[studentId],
        detectedAt: detection?.detectedAt,
        method: _methods[sessionId]?[studentId] ?? '',
        presenceState: presence,
        positioningMethod: detection?.positioningMethod ?? '',
        confidenceScore: detection?.confidenceScore ?? 0,
        teacherDecision: detection?.teacherDecision ?? 'pending',
        isDeviceBound: student.deviceStatus == DeviceStatus.approved,
        computedXM: detection?.computedXM,
        computedYM: detection?.computedYM,
      );
    }).toList()..sort((a, b) => a.studentCode.compareTo(b.studentCode));

    return LiveRoster(
      session: session,
      entries: entries,
      presentCount: entries
          .where((e) => e.status == AttendanceStatus.present)
          .length,
      absentCount: entries
          .where((e) => e.status != AttendanceStatus.present)
          .length,
      detectedCount: entries
          .where((e) => e.presenceState == DevicePresenceState.detected)
          .length,
      uncertainCount: entries
          .where((e) => e.presenceState == DevicePresenceState.uncertain)
          .length,
      undetectedCount: entries
          .where((e) => e.presenceState == DevicePresenceState.undetected)
          .length,
      offlineCount: entries
          .where((e) => e.presenceState == DevicePresenceState.offline)
          .length,
      lastUpdatedAt: DateTime.now(),
    );
  }

  @override
  Future<void> manualMark({
    required String sessionId,
    required String studentId,
    required AttendanceStatus status,
    required String reason,
  }) async {
    _requireTeacher();
    final session = _session(sessionId);
    if (session.teacherId != _requireUser().id) {
      throw const AppException('You do not own this session.');
    }
    if (!_isEnrolled(session.courseId, studentId)) {
      throw const AppException('Student is not enrolled in this course.');
    }
    _attendance.putIfAbsent(sessionId, () => {})[studentId] = status;
    _markedAt.putIfAbsent(sessionId, () => {})[studentId] = DateTime.now();
    _methods.putIfAbsent(sessionId, () => {})[studentId] = 'manual';
    _auditLog(
      'manual_attendance',
      'Marked ${_users[studentId]?.fullName} as ${status.value}. Reason: $reason',
    );
  }

  @override
  Future<void> rollCall({
    required String sessionId,
    required AttendanceStatus defaultStatus,
    Map<String, AttendanceStatus> exceptions = const {},
  }) async {
    _requireTeacher();
    final session = _session(sessionId);
    if (session.teacherId != _requireUser().id) {
      throw const AppException('You do not own this session.');
    }
    final enrolled = _enrollments[session.courseId] ?? const {};
    for (final studentId in enrolled) {
      final status = exceptions[studentId] ?? defaultStatus;
      _attendance.putIfAbsent(sessionId, () => {})[studentId] = status;
      _markedAt.putIfAbsent(sessionId, () => {})[studentId] = DateTime.now();
      _methods.putIfAbsent(sessionId, () => {})[studentId] = 'roll_call';
    }
    _auditLog(
      'roll_call',
      'Roll call set ${enrolled.length} students to ${defaultStatus.value}.',
    );
  }

  @override
  Future<ClassSession> finalizeSession({
    required String sessionId,
    List<String>? confirmedStudentIds,
  }) async {
    _requireTeacher();
    final session = _session(sessionId);
    if (session.teacherId != _requireUser().id) {
      throw const AppException('You do not own this session.');
    }
    final enrolled = _enrollments[session.courseId] ?? const {};
    final detections = _detections[sessionId] ?? {};
    final confirmedSet = confirmedStudentIds?.toSet();

    for (final studentId in enrolled) {
      final existingMethod = _methods[sessionId]?[studentId];
      if (existingMethod == 'manual' || existingMethod == 'roll_call') {
        continue;
      }
      final det = detections[studentId];
      final inSessionRoom =
          det != null &&
          (session.roomId == null ||
              det.roomId.isEmpty ||
              det.roomId == session.roomId);
      AttendanceStatus status;
      if (confirmedSet != null && confirmedSet.contains(studentId)) {
        status = AttendanceStatus.present;
      } else if (confirmedSet == null &&
          inSessionRoom &&
          det.presenceState == DevicePresenceState.detected) {
        status = AttendanceStatus.present;
      } else {
        status = AttendanceStatus.absent;
      }
      _attendance.putIfAbsent(sessionId, () => {})[studentId] = status;
      _markedAt.putIfAbsent(sessionId, () => {})[studentId] = DateTime.now();
      _methods.putIfAbsent(sessionId, () => {})[studentId] =
          det?.positioningMethod.isNotEmpty == true
          ? det!.positioningMethod
          : 'indoor_location';
      if (det != null) {
        det.teacherDecision =
            status == AttendanceStatus.present ? 'confirmed' : 'rejected';
      }
    }
    final now = DateTime.now();
    final closed = session.withStatus('closed', closedAt: now, finalizedAt: now);
    _replaceSession(closed);
    final presentTotal = (_attendance[sessionId]?.values ?? const [])
        .where((s) => s == AttendanceStatus.present)
        .length;
    final absentTotal = (enrolled.length - presentTotal).clamp(0, 9999);
    _auditLog(
      'room_session_finalized',
      'Finalized by ${_requireUser().fullName} · Start ${session.startsAt.toIso8601String()} · '
          'End ${session.endsAt?.toIso8601String() ?? now.toIso8601String()} · '
          'Present $presentTotal, Absent $absentTotal.',
    );
    return _session(sessionId);
  }

  Future<void> _closeSessionInternal(ClassSession session) async {
    final enrolled = _enrollments[session.courseId] ?? const {};
    for (final studentId in enrolled) {
      _attendance
          .putIfAbsent(session.id, () => {})
          .putIfAbsent(studentId, () => AttendanceStatus.absent);
    }
    _replaceSession(session.withStatus('closed', closedAt: DateTime.now()));
  }

  @override
  Future<ClassSession> closeSession(String sessionId) async {
    _requireTeacher();
    final session = _session(sessionId);
    if (session.teacherId != _requireUser().id) {
      throw const AppException('You do not own this session.');
    }
    await _closeSessionInternal(session);
    _auditLog('session_closed', 'Closed attendance session ${session.id}.');
    return _session(sessionId);
  }

  @override
  Future<StudentLookupResult> teacherFindStudent(String studentId) async {
    final caller = _requireUser();
    if (!caller.isTeacher && !caller.isAdmin) {
      throw const AppException(
        'Only teachers or admins can look up students.',
      );
    }
    final code = studentId.trim().toLowerCase();
    if (code.isEmpty) {
      throw const AppException('Enter a student ID to search.');
    }
    final student = _users.values.cast<AppUser?>().firstWhere(
      (u) =>
          u != null &&
          u.isStudent &&
          u.isActive &&
          u.studentId.trim().toLowerCase() == code,
      orElse: () => null,
    );
    if (student == null) {
      throw const AppException('Active student not found.');
    }
    _auditLog(
      'teacher_find_student',
      'Looked up student ${student.studentId}.',
    );
    return StudentLookupResult(
      id: student.id,
      fullName: student.fullName,
      studentId: student.studentId,
      department: student.departmentName,
      semester: student.semesterName,
      status: student.status.value,
    );
  }

  @override
  Future<String> teacherAddStudentToCourse({
    required String courseId,
    required String studentId,
  }) async {
    final caller = _requireUser();
    final course = _course(courseId);
    if (!caller.isAdmin && course.teacherId != caller.id) {
      throw const AppException('You do not own this course.');
    }
    final code = studentId.trim().toLowerCase();
    final student = _users.values.cast<AppUser?>().firstWhere(
      (u) => u != null && u.isStudent && u.studentId.trim().toLowerCase() == code,
      orElse: () => null,
    );
    if (student == null || !student.isActive) {
      throw const AppException(
        'Only active students can be added to a course.',
      );
    }
    final set = _enrollments.putIfAbsent(courseId, () => {});
    final added = set.add(student.id);
    if (added) {
      _enrollmentSource.putIfAbsent(courseId, () => {})[student.id] = 'manual';
      _enrollmentAt.putIfAbsent(courseId, () => {})[student.id] =
          DateTime.now();
    }
    _auditLog(
      'teacher_student_added',
      'Added ${student.studentId} to ${course.code} (manual).',
    );
    return added
        ? '${student.fullName} added to ${course.code}.'
        : '${student.fullName} is already enrolled in ${course.code}.';
  }

  @override
  Future<void> teacherRemoveStudentFromCourse({
    required String courseId,
    required String studentId,
  }) async {
    final caller = _requireUser();
    final course = _course(courseId);
    if (!caller.isAdmin && course.teacherId != caller.id) {
      throw const AppException('You do not own this course.');
    }
    if (!(_enrollments[courseId]?.contains(studentId) ?? false)) {
      throw const AppException('Student is not enrolled in this course.');
    }
    final source = _enrollmentSource[courseId]?[studentId] ?? 'semester';
    if (source != 'manual') {
      throw const AppException('Only manually added students can be removed.');
    }
    final hasHistory = _sessions.any(
      (s) =>
          s.courseId == courseId &&
          _attendance[s.id]?.containsKey(studentId) == true,
    );
    if (hasHistory) {
      throw const AppException(
        'This student has attendance history and cannot be removed.',
      );
    }
    _enrollments[courseId]?.remove(studentId);
    _enrollmentSource[courseId]?.remove(studentId);
    _enrollmentAt[courseId]?.remove(studentId);
    _auditLog(
      'teacher_student_removed',
      'Removed student $studentId from ${course.code}.',
    );
  }

  @override
  Future<List<CourseEnrolledStudent>> teacherCourseStudents(
    String courseId,
  ) async {
    final caller = _requireUser();
    final course = _course(courseId);
    if (!caller.isAdmin && course.teacherId != caller.id) {
      throw const AppException('You do not own this course.');
    }
    final enrolledIds = _enrollments[courseId]?.toList() ?? const <String>[];
    final closed = _sessions
        .where((s) => s.courseId == courseId && !s.isOpen)
        .toList();
    final list = <CourseEnrolledStudent>[];
    for (final sid in enrolledIds) {
      final student = _users[sid];
      if (student == null) continue;
      final source = _enrollmentSource[courseId]?[sid] ?? 'semester';
      final enrolledAt =
          _enrollmentAt[courseId]?[sid] ??
          DateTime.now().subtract(const Duration(days: 60));
      final cutoff = enrolledAt.subtract(const Duration(minutes: 15));
      var total = 0;
      var present = 0;
      for (final s in closed) {
        if (s.startsAt.isBefore(cutoff)) continue;
        total++;
        if (_attendance[s.id]?[sid] == AttendanceStatus.present) present++;
      }
      final hasHistory = _sessions.any(
        (s) =>
            s.courseId == courseId &&
            _attendance[s.id]?.containsKey(sid) == true,
      );
      final pct = total == 0 ? 0.0 : (present / total * 100).clamp(0, 100);
      list.add(
        CourseEnrolledStudent(
          studentId: student.id,
          studentCode: student.studentId,
          fullName: student.fullName,
          department: student.departmentName,
          semester: student.semesterName,
          source: source,
          enrolledAt: enrolledAt,
          totalSessions: total,
          presentCount: present,
          percentage: double.parse(pct.toStringAsFixed(2)),
          hasAttendanceHistory: hasHistory,
          canRemove: source == 'manual' && !hasHistory,
        ),
      );
    }
    list.sort((a, b) => a.studentCode.compareTo(b.studentCode));
    return list;
  }

  @override
  Future<AttendanceSheet> attendanceSheet(String courseId) async {
    final user = _requireUser();
    final course = _course(courseId);
    if (user.isTeacher && course.teacherId != user.id) {
      throw const AppException('You do not own this course.');
    }
    final closed =
        _sessions
            .where((session) => session.courseId == courseId && !session.isOpen)
            .toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final enrolled = _enrollments[courseId]?.toList() ?? const [];
    final rows = <SheetRow>[];
    for (final studentId in enrolled) {
      final student = _users[studentId]!;
      final statuses = <String, AttendanceStatus?>{};
      var present = 0;
      for (final session in closed) {
        final rawStatus = _attendance[session.id]?[studentId];
        final status = rawStatus == AttendanceStatus.present
            ? AttendanceStatus.present
            : AttendanceStatus.absent;
        statuses[session.id] = status;
        if (status == AttendanceStatus.present) present++;
      }
      final total = closed.length;
      final absent = total - present;
      final percentage = total == 0 ? 0.0 : (present / total * 100).clamp(0, 100);
      rows.add(
        SheetRow(
          studentId: studentId,
          studentCode: student.studentId,
          name: student.fullName,
          statuses: statuses,
          presentCount: present,
          absentCount: absent,
          percentage: percentage.toDouble(),
          atRisk: percentage < _indoorConfig.attendanceThreshold,
        ),
      );
    }
    rows.sort((a, b) => a.studentCode.compareTo(b.studentCode));
    return AttendanceSheet(
      course: _withCount(course),
      sessions: closed
          .map(
            (session) => SheetSession(
              id: session.id,
              startsAt: session.startsAt,
              status: session.status,
              shortId: session.shortId,
            ),
          )
          .toList(),
      rows: rows,
      threshold: _indoorConfig.attendanceThreshold,
    );
  }

  @override
  Future<List<StudentOpenSession>> myOpenSessions() async {
    final user = _requireUser();
    if (!user.isStudent) {
      throw const AppException('Active student access is required.');
    }
    await autoCloseExpiredSessions();
    final now = DateTime.now();
    final out = <StudentOpenSession>[];
    for (final course in _courses) {
      if (!_isEnrolled(course.id, user.id)) continue;
      for (final s in _sessions) {
        if (s.courseId != course.id || !s.isOpen) continue;
        if (s.endsAt != null && now.isAfter(s.endsAt!)) continue;
        out.add(
          StudentOpenSession(
            sessionId: s.id,
            courseId: course.id,
            courseCode: course.code,
            courseTitle: course.title,
            zoneSize: s.zoneSize ?? ZoneSize.medium,
            anchorBleId: s.bleBeaconId ?? '',
            startsAt: s.startsAt,
            endsAt: s.endsAt,
          ),
        );
      }
    }
    out.sort((a, b) => b.startsAt.compareTo(a.startsAt));
    return out;
  }

  @override
  Future<OpenSession?> openSession(String courseId) async {
    final user = _requireUser();
    if (!_isEnrolled(courseId, user.id)) {
      throw const AppException('You are not enrolled in this course.');
    }
    final open = _sessions.cast<ClassSession?>().firstWhere(
      (session) => session!.courseId == courseId && session.isOpen,
      orElse: () => null,
    );
    if (open == null) return null;
    final room = (open.roomId ?? '').isEmpty
        ? null
        : _rooms.cast<Room?>().firstWhere(
            (r) => r?.id == open.roomId,
            orElse: () => null,
          );
    return OpenSession(
      session: open,
      course: _withCount(_course(courseId)),
      room: room,
    );
  }

  @override
  Future<PresentResult> submitRawPresenceProbe({
    required Map<String, dynamic> rawPayload,
    required String payloadSignature,
    String? integrityToken,
  }) async {
    final user = _requireUser();
    final sessionId = (rawPayload['session_id'] ?? '').toString();
    final roomId = (rawPayload['room_id'] ?? '').toString();
    final nonce = (rawPayload['nonce'] ?? '').toString().trim();
    final timestampMs = rawPayload['timestamp_ms'];
    final isMock = rawPayload['is_mock_location'] == true;

    if (isMock) {
      throw const AppException('Mock location detected. Check-in rejected.');
    }
    if (nonce.length < 8) {
      throw const AppException('Invalid nonce.');
    }
    if (timestampMs is! num ||
        (DateTime.now().millisecondsSinceEpoch - timestampMs.toInt()).abs() >
            30000) {
      throw const AppException('Stale or invalid probe timestamp (>30s).');
    }
    final lat = rawPayload['latitude'];
    final lon = rawPayload['longitude'];
    if (lat is! num || lon is! num || (lat == 0 && lon == 0)) {
      throw const AppException(
        'Valid GPS coordinates are required for check-in.',
      );
    }

    final session = _session(sessionId);
    if (!session.isOpen) {
      throw const AppException('This attendance session is closed.');
    }
    if (session.endsAt != null && DateTime.now().isAfter(session.endsAt!)) {
      throw const AppException('The attendance detection window has ended.');
    }
    if (!_isEnrolled(session.courseId, user.id)) {
      throw const AppException('You are not enrolled in this course.');
    }
    if (user.deviceStatus != DeviceStatus.approved) {
      throw const AppException(
        'Device is not approved. Bind this phone first.',
      );
    }
    if (session.roomId != null &&
        roomId.isNotEmpty &&
        session.roomId != roomId) {
      throw const AppException(
        'Probe targets a different room than the active session.',
      );
    }

    final secret = _deviceSecrets[user.id];
    if (secret != null) {
      final canonical = canonicalJsonEncode(rawPayload);
      final expectedSig = Hmac(
        sha256,
        utf8.encode(secret),
      ).convert(utf8.encode(canonical)).toString();
      if (expectedSig.toLowerCase() != payloadSignature.toLowerCase()) {
        throw const AppException('Payload HMAC signature is invalid.');
      }
    }

    if (_usedNonces.contains(nonce)) {
      throw const AppException('Replayed nonce rejected.');
    }
    final rateKey = '${user.id}:$sessionId';
    final now = DateTime.now();
    final recent = (_probeRates[rateKey] ?? <DateTime>[])
        .where((t) => now.difference(t).inSeconds < 60)
        .toList();
    if (recent.length >= 6) {
      throw const AppException('Rate limit exceeded. Wait before retrying.');
    }
    recent.add(now);
    _probeRates[rateKey] = recent;
    _usedNonces.add(nonce);

    final targetRoomId = session.roomId ?? roomId;
    final room = _rooms.cast<Room?>().firstWhere(
      (r) => r?.id == targetRoomId,
      orElse: () => null,
    );
    final building = room == null
        ? null
        : _buildings.cast<Building?>().firstWhere(
            (b) => b?.id == room.buildingId,
            orElse: () => null,
          );
    final probe = IndoorProbePayload.fromJson({
      ...rawPayload,
      'captured_at': DateTime.fromMillisecondsSinceEpoch(
        timestampMs.toInt(),
      ).toIso8601String(),
    });

    late final IndoorEvaluationResult eval;
    if (session.isZoneSession &&
        session.anchorLat != null &&
        session.anchorLon != null) {
      eval = _evaluateDemoZoneProbe(
        session: session,
        probe: probe,
        anchorWifi: _sessionAnchorWifi[session.id] ?? const [],
      );
    } else {
      final siblingRooms = room == null
          ? const <Room>[]
          : _rooms
              .where(
                (r) => r.buildingId == room.buildingId && r.floorId == room.floorId,
              )
              .toList();
      final floorAps = room == null
          ? const <RoomAccessPoint>[]
          : _accessPoints.where((ap) => ap.floorId == room.floorId).toList();
      final fpsByRoom = <String, List<RoomWifiFingerprint>>{
        for (final r in siblingRooms) r.id: _fingerprints[r.id] ?? const [],
      };
      eval = room == null
          ? const IndoorEvaluationResult(
              presenceState: DevicePresenceState.uncertain,
              positioningMethod: 'uncalibrated',
              confidenceScore: 0.25,
              explanation: 'Zone anchor not configured.',
            )
          : IndoorLocator.evaluate(
              targetRoom: room,
              building: building,
              siblingRoomsOnFloor: siblingRooms,
              floorAccessPoints: floorAps,
              floorFingerprintsByRoom: fpsByRoom,
              probe: probe,
              config: _indoorConfig,
            );
    }

    final det = _DemoDetection(
      roomId: targetRoomId,
      presenceState: eval.presenceState,
      positioningMethod: eval.positioningMethod,
      confidenceScore: eval.confidenceScore,
      computedXM: eval.computedXM,
      computedYM: eval.computedYM,
    );
    if (eval.presenceState == DevicePresenceState.detected) {
      det.teacherDecision = 'confirmed';
      if (_methods[sessionId]?[user.id] != 'manual') {
        _attendance.putIfAbsent(sessionId, () => {})[user.id] =
            AttendanceStatus.present;
        _markedAt.putIfAbsent(sessionId, () => {})[user.id] = now;
        _methods.putIfAbsent(sessionId, () => {})[user.id] =
            eval.positioningMethod;
      }
    }
    _detections.putIfAbsent(sessionId, () => {})[user.id] = det;

    return PresentResult(
      status: eval.presenceState == DevicePresenceState.detected
          ? AttendanceStatus.present
          : AttendanceStatus.absent,
      presenceState: eval.presenceState,
      confidenceScore: eval.confidenceScore,
      positioningMethod: eval.positioningMethod,
      message: eval.explanation,
    );
  }

  @override
  Future<PresentResult> submitRoomPresenceProbe({
    required String sessionId,
    required String roomId,
    required DevicePresenceState presenceState,
    required String positioningMethod,
    required double confidenceScore,
    double? computedXM,
    double? computedYM,
    double? distanceFromRoomM,
    Map<String, dynamic> signalSummary = const {},
    required String deviceSignature,
    required String clientRequestId,
  }) async {
    final user = _requireUser();
    final session = _session(sessionId);
    if (!session.isOpen) {
      throw const AppException('This attendance session is closed.');
    }
    if (session.endsAt != null && DateTime.now().isAfter(session.endsAt!)) {
      throw const AppException('The attendance detection window has ended.');
    }
    if (!_isEnrolled(session.courseId, user.id)) {
      throw const AppException('You are not enrolled in this course.');
    }
    if (user.deviceStatus != DeviceStatus.approved) {
      throw const AppException(
        'Device is not approved. Bind this phone first.',
      );
    }
    final secret = _deviceSecrets[user.id];
    if (secret != null) {
      final expectedSig = Hmac(
        sha256,
        utf8.encode(secret),
      ).convert(utf8.encode('$sessionId:$roomId:$clientRequestId')).toString();
      if (expectedSig != deviceSignature) {
        throw const AppException('Device signature is invalid.');
      }
    }

    DevicePresenceState verified;
    String message;
    if (session.roomId != null &&
        roomId.isNotEmpty &&
        session.roomId != roomId) {
      verified = DevicePresenceState.undetected;
      message = 'Detected in another room; not counted in selected classroom.';
    } else if ((positioningMethod == 'wifi_rtt' ||
            positioningMethod == 'wifi_fingerprint') &&
        confidenceScore >= _indoorConfig.minConfidenceScore &&
        presenceState == DevicePresenceState.detected) {
      verified = DevicePresenceState.detected;
      message = 'Detected inside selected classroom. Marked Present automatically.';
    } else if (presenceState == DevicePresenceState.undetected) {
      verified = DevicePresenceState.undetected;
      message = 'Outside selected classroom boundary.';
    } else {
      verified = DevicePresenceState.uncertain;
      message = 'Room location unknown or uncertain. Not marked Present.';
    }

    final det = _DemoDetection(
      roomId: roomId,
      presenceState: verified,
      positioningMethod: positioningMethod,
      confidenceScore: confidenceScore,
    );
    if (verified == DevicePresenceState.detected) {
      det.teacherDecision = 'confirmed';
      if (_methods[sessionId]?[user.id] != 'manual') {
        _attendance.putIfAbsent(sessionId, () => {})[user.id] =
            AttendanceStatus.present;
        _markedAt.putIfAbsent(sessionId, () => {})[user.id] = DateTime.now();
        _methods.putIfAbsent(sessionId, () => {})[user.id] = positioningMethod;
      }
    }
    _detections.putIfAbsent(sessionId, () => {})[user.id] = det;

    return PresentResult(
      status: verified == DevicePresenceState.detected
          ? AttendanceStatus.present
          : AttendanceStatus.absent,
      presenceState: verified,
      confidenceScore: confidenceScore,
      positioningMethod: positioningMethod,
      message: message,
    );
  }

  @override
  Future<CourseAttendanceSummary> studentCourseSummary(String courseId) async {
    final user = _requireUser();
    if (!_isEnrolled(courseId, user.id)) {
      throw const AppException('You are not enrolled in this course.');
    }
    final closed =
        _sessions
            .where((session) => session.courseId == courseId && !session.isOpen)
            .toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    var present = 0;
    final sessions = <StudentSessionStatus>[];
    for (final session in closed) {
      final status = _attendance[session.id]?[user.id] ?? AttendanceStatus.absent;
      if (status.isCountedPresent) present++;
      sessions.add(
        StudentSessionStatus(
          sessionId: session.id,
          startsAt: session.startsAt,
          status: status,
          method: _methods[session.id]?[user.id] ?? 'zone_fusion',
          appealReason: _appeals[session.id]?[user.id],
        ),
      );
    }
    final total = closed.length;
    final percentage = total == 0 ? 0.0 : (present / total * 100).clamp(0, 100);
    return CourseAttendanceSummary(
      course: _withCount(_course(courseId)),
      totalSessions: total,
      presentCount: present,
      absentCount: total - present,
      percentage: percentage.toDouble(),
      threshold: _indoorConfig.attendanceThreshold,
      sessions: sessions,
    );
  }

  @override
  Future<List<StudentSessionStatus>> studentCourseRecords(
    String courseId,
  ) async {
    final summary = await studentCourseSummary(courseId);
    return summary.sessions;
  }

  @override
  Future<List<StudentTodayItem>> studentTodayActivity() async {
    final user = _requireUser();
    await autoCloseExpiredSessions();
    final bounds = AppConfig.institutionTodayBoundsUtc();
    final items = <StudentTodayItem>[];
    for (final session in _sessions) {
      if (!_isEnrolled(session.courseId, user.id)) continue;
      final utc = session.startsAt.toUtc();
      if (utc.isBefore(bounds.startUtc) || !utc.isBefore(bounds.endUtc)) {
        continue;
      }
      final course = _course(session.courseId);
      final rawStatus = _attendance[session.id]?[user.id];
      final studentStatus = session.isOpen
          ? rawStatus
          : (rawStatus ?? AttendanceStatus.absent);
      final detection = _detections[session.id]?[user.id];
      final detected = detection?.presenceState == DevicePresenceState.detected;
      items.add(
        StudentTodayItem(
          sessionId: session.id,
          courseId: course.id,
          courseCode: course.code,
          courseTitle: course.title,
          startsAt: session.startsAt,
          endsAt: session.endsAt,
          sessionStatus: session.isOpen ? 'open' : 'closed',
          studentStatus: studentStatus,
          markedAt: _markedAt[session.id]?[user.id],
          detected: detected,
        ),
      );
    }
    items.sort((a, b) => b.startsAt.compareTo(a.startsAt));
    return items;
  }

  @override
  Future<List<TodayPresentRecord>> studentTodayPresent() async {
    final user = _requireUser();
    final bounds = AppConfig.institutionTodayBoundsUtc();
    final items = <TodayPresentRecord>[];
    for (final session in _sessions) {
      final status = _attendance[session.id]?[user.id];
      if (status != AttendanceStatus.present) continue;
      final markedAt = _markedAt[session.id]?[user.id] ?? session.startsAt;
      final utc = markedAt.toUtc();
      if (utc.isBefore(bounds.startUtc) || !utc.isBefore(bounds.endUtc)) {
        continue;
      }
      final course = _course(session.courseId);
      items.add(
        TodayPresentRecord(
          sessionId: session.id,
          courseId: course.id,
          courseCode: course.code,
          courseTitle: course.title,
          markedAt: markedAt,
          method: _methods[session.id]?[user.id] ?? 'zone_fusion',
        ),
      );
    }
    items.sort((a, b) => b.markedAt.compareTo(a.markedAt));
    return items;
  }

  IndoorEvaluationResult _evaluateDemoZoneProbe({
    required ClassSession session,
    required IndoorProbePayload probe,
    required List<Map<String, dynamic>> anchorWifi,
  }) {
    // 1. Fixed zone device RSSI trilateration when >= 3 online devices match
    final onlineDevs = _zoneDevices.where((d) => d.isOnline).toList();
    if (onlineDevs.length >= 3 &&
        (probe.deviceRssi.isNotEmpty || probe.wifiSamples.isNotEmpty)) {
      final rssiById = <String, double>{};
      final rssiByMac = <String, double>{};
      for (final item in probe.deviceRssi) {
        final r = item['rssi'];
        if (r is num && r < 0) {
          final id = item['device_id']?.toString() ?? '';
          final mac = item['mac']?.toString().toLowerCase() ?? '';
          if (id.isNotEmpty) rssiById[id] = r.toDouble();
          if (mac.isNotEmpty) rssiByMac[mac] = r.toDouble();
        }
      }
      for (final s in probe.wifiSamples) {
        rssiByMac.putIfAbsent(s.bssid.toLowerCase(), () => s.rssi.toDouble());
      }
      final anchors = <({double x, double y, double r})>[];
      ZoneLayout? layout;
      for (final dev in onlineDevs) {
        final rssi = rssiById[dev.id] ?? rssiByMac[dev.mac.toLowerCase()];
        if (rssi != null) {
          final rangeM = pow(
            10,
            (dev.txPowerDbm - rssi) / (10 * dev.pathLossN),
          ).toDouble();
          anchors.add((x: dev.xM, y: dev.yM, r: rangeM));
          layout ??= _zoneLayouts.cast<ZoneLayout?>().firstWhere(
            (l) => l?.id == dev.layoutId,
            orElse: () => null,
          );
        }
      }
      if (anchors.length >= 3 && layout != null) {
        final ref = anchors.first;
        double a11 = 0, a12 = 0, a22 = 0, b1 = 0, b2 = 0;
        for (var i = 1; i < anchors.length; i++) {
          final a = anchors[i];
          final r0 = 2 * (a.x - ref.x);
          final r1 = 2 * (a.y - ref.y);
          final rhs =
              (ref.r * ref.r - a.r * a.r) -
              (ref.x * ref.x - a.x * a.x) -
              (ref.y * ref.y - a.y * a.y);
          a11 += r0 * r0;
          a12 += r0 * r1;
          a22 += r1 * r1;
          b1 += r0 * rhs;
          b2 += r1 * rhs;
        }
        final det = a11 * a22 - a12 * a12;
        if (det.abs() > 1e-6) {
          final x = (a22 * b1 - a12 * b2) / det;
          final y = (a11 * b2 - a12 * b1) / det;
          final inside =
              x >= 0 && x <= layout.widthM && y >= 0 && y <= layout.lengthM;
          return IndoorEvaluationResult(
            presenceState: inside
                ? DevicePresenceState.detected
                : DevicePresenceState.undetected,
            positioningMethod: 'zone_fusion',
            confidenceScore: inside ? 0.9 : 0.82,
            computedXM: double.parse(x.toStringAsFixed(2)),
            computedYM: double.parse(y.toStringAsFixed(2)),
            distanceFromRoomM: inside ? 0 : 10,
            explanation: inside
                ? 'Trilaterated inside zone at (${x.toStringAsFixed(1)}m, ${y.toStringAsFixed(1)}m).'
                : 'Trilaterated outside zone at (${x.toStringAsFixed(1)}m, ${y.toStringAsFixed(1)}m).',
          );
        }
      }
    }

    final zoneRadius = session.zoneRadiusM ?? 22.0;
    final gpsDist = IndoorLocator.haversineMeters(
      probe.latitude ?? 0,
      probe.longitude ?? 0,
      session.anchorLat!,
      session.anchorLon!,
    );
    final effRadius = zoneRadius + min((probe.gpsAccuracyM ?? 15) + 10, 25) * 0.5;
    final gpsScore = gpsDist <= effRadius
        ? max(0.6, 1 - gpsDist / max(effRadius * 1.6, 1))
        : (gpsDist <= effRadius * 1.8 ? 0.35 : 0.05);

    double? wifiScore;
    if (anchorWifi.isNotEmpty && probe.wifiSamples.isNotEmpty) {
      final anchorMap = <String, int>{};
      for (final a in anchorWifi) {
        final b = (a['bssid'] ?? '').toString().toLowerCase();
        final r = a['rssi'];
        if (b.isNotEmpty && r is num) anchorMap[b] = r.toInt();
      }
      var overlap = 0;
      var diffSum = 0.0;
      for (final s in probe.wifiSamples) {
        final b = s.bssid.toLowerCase();
        if (anchorMap.containsKey(b)) {
          overlap++;
          diffSum += (s.rssi - anchorMap[b]!).abs();
        }
      }
      if (overlap > 0) {
        final union = anchorMap.length + probe.wifiSamples.length - overlap;
        final jaccard = union > 0 ? overlap / union : 0.0;
        final rssiScore = max(0.0, 1 - (diffSum / overlap) / 30.0);
        wifiScore = (jaccard * 0.45 + rssiScore * 0.55).clamp(0.0, 1.0);
      }
    }

    double? bleScore;
    if (probe.bleRssi != null && probe.bleRssi! < 0) {
      final bleDist = pow(10, (-59 - probe.bleRssi!) / 24.0).toDouble();
      bleScore = bleDist <= zoneRadius
          ? max(0.7, 1 - bleDist / max(zoneRadius * 1.5, 1))
          : (bleDist <= zoneRadius * 1.6 ? 0.4 : 0.1);
    }

    var wSum = 0.4;
    var weighted = gpsScore * 0.4;
    final used = <String>['gps'];
    if (wifiScore != null) {
      wSum += 0.35;
      weighted += wifiScore * 0.35;
      used.add('wifi');
    }
    if (bleScore != null) {
      wSum += 0.35;
      weighted += bleScore * 0.35;
      used.add('ble');
    }
    final fused = (weighted / wSum).clamp(0.0, 1.0);
    final method = used.length >= 2
        ? 'zone_fusion'
        : (bleScore != null
              ? 'teacher_zone_ble'
              : (wifiScore != null ? 'teacher_zone_wifi' : 'teacher_zone_gps'));
    if (fused >= _indoorConfig.minConfidenceScore) {
      return IndoorEvaluationResult(
        presenceState: DevicePresenceState.detected,
        positioningMethod: method,
        confidenceScore: fused,
        distanceFromRoomM: gpsDist,
        explanation:
            'Verified inside teacher zone (${gpsDist.round()}m from anchor · ${used.join('+').toUpperCase()}).',
      );
    }
    if (fused >= 0.42) {
      return IndoorEvaluationResult(
        presenceState: DevicePresenceState.uncertain,
        positioningMethod: method,
        confidenceScore: fused,
        distanceFromRoomM: gpsDist,
        explanation:
            'Near zone boundary (${gpsDist.round()}m from anchor). Routed to teacher review.',
      );
    }
    return IndoorEvaluationResult(
      presenceState: DevicePresenceState.undetected,
      positioningMethod: method,
      confidenceScore: fused,
      distanceFromRoomM: gpsDist,
      explanation: 'Outside teacher zone (${gpsDist.round()}m from anchor).',
    );
  }

  @override
  Future<List<ZoneLayout>> zoneLayouts() async => List.unmodifiable(_zoneLayouts);

  @override
  Future<ZoneLayout> saveZoneLayout({
    String? id,
    required String name,
    required double widthM,
    required double lengthM,
  }) async {
    _requireAdmin();
    final layoutId = (id != null && id.isNotEmpty)
        ? id
        : 'layout-${++_idCounter}';
    final layout = ZoneLayout(
      id: layoutId,
      name: name.trim(),
      widthM: widthM,
      lengthM: lengthM,
    );
    final idx = _zoneLayouts.indexWhere((l) => l.id == layoutId);
    if (idx >= 0) {
      _zoneLayouts[idx] = layout;
    } else {
      _zoneLayouts.add(layout);
    }
    _auditLog('zone_layout_saved', 'Saved zone layout ${layout.name}.');
    return layout;
  }

  @override
  Future<List<ZoneDevice>> zoneDevices({String? layoutId}) async {
    if (layoutId == null || layoutId.isEmpty) {
      return List.unmodifiable(_zoneDevices);
    }
    return _zoneDevices.where((d) => d.layoutId == layoutId).toList();
  }

  @override
  Future<ZoneDevice> saveZoneDevice({
    String? id,
    String? layoutId,
    required String name,
    required String ipAddress,
    required String mac,
    required String kind,
    required double xM,
    required double yM,
    double txPowerDbm = -59.0,
    double pathLossN = 2.4,
    bool isActive = true,
  }) async {
    _requireAdmin();
    final devId = (id != null && id.isNotEmpty) ? id : 'zdev-${++_idCounter}';
    final existingIdx = _zoneDevices.indexWhere((d) => d.id == devId);
    final existingSeen = existingIdx >= 0
        ? _zoneDevices[existingIdx].lastSeenAt
        : DateTime.now();
    final device = ZoneDevice(
      id: devId,
      layoutId: layoutId,
      name: name.trim(),
      ipAddress: ipAddress.trim(),
      mac: mac.trim().toLowerCase(),
      kind: kind,
      xM: xM,
      yM: yM,
      txPowerDbm: txPowerDbm,
      pathLossN: pathLossN,
      lastSeenAt: existingSeen,
      isActive: isActive,
    );
    if (existingIdx >= 0) {
      _zoneDevices[existingIdx] = device;
    } else {
      _zoneDevices.add(device);
    }
    _auditLog('zone_device_saved', 'Saved zone device ${device.name} (${device.ipAddress}).');
    return device;
  }

  @override
  Future<List<String>> campusCidrs() async => List.unmodifiable(_campusCidrs);

  @override
  Future<List<String>> updateCampusCidrs(List<String> cidrs) async {
    _requireAdmin();
    _campusCidrs = cidrs.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    _auditLog('campus_cidrs_updated', 'Updated campus CIDRs (${_campusCidrs.length}).');
    return List.unmodifiable(_campusCidrs);
  }

  @override
  Future<List<PlaceSearchResult>> searchPlaces(String query) async {
    throw const AppException(
      'Google Places search requires Supabase Edge Function and GOOGLE_MAPS_SERVER_KEY.',
    );
  }

  @override
  Future<String> reverseGeocode(double latitude, double longitude) async => '';

  @override
  Future<IndoorLocationConfig> indoorConfig() async => _indoorConfig;

  @override
  Future<IndoorLocationConfig> updateIndoorConfig(
    IndoorLocationConfig config,
  ) async {
    _requireAdmin();
    _indoorConfig = config;
    _auditLog(
      'indoor_config_updated',
      'Updated indoor config mode=${config.preferredMode}.',
    );
    return _indoorConfig;
  }

  @override
  Future<List<Building>> buildings() async => List.unmodifiable(_buildings);

  @override
  Future<Building> saveBuilding({
    String? id,
    required String name,
    required String code,
    required double latitude,
    required double longitude,
    double geofenceRadiusM = 120,
    String address = '',
    String placeId = '',
  }) async {
    _requireAdmin();
    if (name.trim().isEmpty || code.trim().isEmpty) {
      throw const AppException('Building name and code are required.');
    }
    final item = Building(
      id: id ?? _newId('bldg'),
      name: name.trim(),
      code: code.trim().toUpperCase(),
      latitude: latitude,
      longitude: longitude,
      geofenceRadiusM: geofenceRadiusM,
      address: address.trim(),
      placeId: placeId.trim(),
    );
    final idx = _buildings.indexWhere((b) => b.id == item.id);
    if (idx >= 0) {
      _buildings[idx] = item;
    } else {
      _buildings.add(item);
    }
    _auditLog('building_saved', 'Saved building ${item.code}.');
    return item;
  }

  @override
  Future<void> deleteBuilding(String id) async {
    _requireAdmin();
    _buildings.removeWhere((b) => b.id == id);
    _floors.removeWhere((f) => f.buildingId == id);
    _rooms.removeWhere((r) => r.buildingId == id);
    _auditLog('building_deleted', 'Deleted building $id.');
  }

  @override
  Future<List<Floor>> floors(String buildingId) async =>
      _floors.where((f) => f.buildingId == buildingId).toList()
        ..sort((a, b) => a.floorNumber.compareTo(b.floorNumber));

  @override
  Future<Floor> saveFloor({
    String? id,
    required String buildingId,
    required int floorNumber,
    required String name,
    double widthM = 40,
    double lengthM = 30,
    double elevationM = 0,
    List<FloorCorridor> corridors = const [],
  }) async {
    _requireAdmin();
    final item = Floor(
      id: id ?? _newId('floor'),
      buildingId: buildingId,
      floorNumber: floorNumber,
      name: name.trim().isEmpty ? 'Floor $floorNumber' : name.trim(),
      widthM: widthM,
      lengthM: lengthM,
      elevationM: elevationM,
      corridors: corridors,
    );
    final idx = _floors.indexWhere((f) => f.id == item.id);
    if (idx >= 0) {
      _floors[idx] = item;
    } else {
      _floors.add(item);
    }
    _auditLog('floor_saved', 'Saved ${item.name}.');
    return item;
  }

  @override
  Future<void> deleteFloor(String id) async {
    _requireAdmin();
    _floors.removeWhere((f) => f.id == id);
    _rooms.removeWhere((r) => r.floorId == id);
    _auditLog('floor_deleted', 'Deleted floor $id.');
  }

  @override
  Future<List<Room>> rooms({String? buildingId, String? floorId}) async {
    return _rooms.where((r) {
      if (buildingId != null &&
          buildingId.isNotEmpty &&
          r.buildingId != buildingId) {
        return false;
      }
      if (floorId != null && floorId.isNotEmpty && r.floorId != floorId) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Future<Room> saveRoom({
    String? id,
    required String buildingId,
    required String floorId,
    required String code,
    required String name,
    double centerLat = 0,
    double centerLon = 0,
    double widthM = 8,
    double lengthM = 10,
    double heightM = 3.2,
    double originXM = 2,
    double originYM = 2,
    double rotationDeg = 0,
    RoomBoundaryType boundaryType = RoomBoundaryType.rectangle,
    List<RoomPoint> boundaryPoints = const [],
    String positioningMode = 'auto',
    double minConfidenceScore = 0.65,
    int attendanceThreshold = 75,
  }) async {
    _requireAdmin();
    if (code.trim().isEmpty || name.trim().isEmpty) {
      throw const AppException('Room number/code and name are required.');
    }
    final bldg = _buildings.firstWhere(
      (b) => b.id == buildingId,
      orElse: () => throw const AppException('Building not found.'),
    );
    final floor = _floors.firstWhere(
      (f) => f.id == floorId,
      orElse: () => throw const AppException('Floor not found.'),
    );
    final item = Room(
      id: id ?? _newId('room'),
      buildingId: buildingId,
      floorId: floorId,
      buildingName: bldg.name,
      floorName: floor.name,
      code: code.trim().toUpperCase(),
      name: name.trim(),
      centerLat: centerLat,
      centerLon: centerLon,
      widthM: widthM,
      lengthM: lengthM,
      heightM: heightM,
      originXM: originXM,
      originYM: originYM,
      rotationDeg: rotationDeg,
      boundaryType: boundaryType,
      boundaryPoints: boundaryPoints,
      positioningMode: positioningMode,
      minConfidenceScore: minConfidenceScore,
      attendanceThreshold: attendanceThreshold,
    );
    final validationError = IndoorLocator.validateRoomPlacement(
      floor: floor,
      candidate: item,
      existingRooms: _rooms,
    );
    if (validationError != null) {
      throw AppException(validationError);
    }
    final idx = _rooms.indexWhere((r) => r.id == item.id);
    if (idx >= 0) {
      _rooms[idx] = item;
    } else {
      _rooms.add(item);
    }
    _auditLog('room_saved', 'Saved room ${item.code}.');
    return item;
  }

  @override
  Future<void> deleteRoom(String id) async {
    _requireAdmin();
    _rooms.removeWhere((r) => r.id == id);
    _auditLog('room_deleted', 'Deleted room $id.');
  }

  @override
  Future<List<RoomAccessPoint>> roomAccessPoints(String floorId) async =>
      _accessPoints.where((ap) => ap.floorId == floorId).toList();

  @override
  Future<RoomAccessPoint> saveRoomAccessPoint({
    required String buildingId,
    required String floorId,
    String? roomId,
    required String bssid,
    String ssid = '',
    double posXM = 0,
    double posYM = 0,
    bool supportsRtt = false,
  }) async {
    _requireAdmin();
    final item = RoomAccessPoint(
      id: _newId('ap'),
      buildingId: buildingId,
      floorId: floorId,
      roomId: roomId,
      bssid: bssid.toLowerCase(),
      ssid: ssid,
      posXM: posXM,
      posYM: posYM,
      supportsRtt: supportsRtt,
    );
    _accessPoints.removeWhere(
      (ap) => ap.floorId == floorId && ap.bssid == item.bssid,
    );
    _accessPoints.add(item);
    return item;
  }

  @override
  Future<List<RoomWifiFingerprint>> roomFingerprints(String roomId) async =>
      List.unmodifiable(_fingerprints[roomId] ?? const []);

  @override
  Future<RoomWifiFingerprint> recordRoomFingerprint({
    required String roomId,
    required List<WifiSignalSample> samples,
    String deviceModel = '',
  }) async {
    _requireAdmin();
    final fp = RoomWifiFingerprint(
      id: _newId('fp'),
      roomId: roomId,
      samples: samples,
      deviceModel: deviceModel,
      createdAt: DateTime.now(),
    );
    _fingerprints.putIfAbsent(roomId, () => []).insert(0, fp);
    _auditLog('room_fingerprint_captured', 'Recorded fingerprint for $roomId.');
    return fp;
  }

  @override
  Future<List<RoomAssignment>> roomAssignments(String roomId) async =>
      List.unmodifiable(_roomAssignments[roomId] ?? const []);

  @override
  Future<void> assignRoomUsers({
    required String roomId,
    required List<String> teacherIds,
    required List<String> studentIds,
  }) async {
    _requireAdmin();
    final list = <RoomAssignment>[];
    for (final uid in teacherIds) {
      final user = _users[uid];
      if (user != null) {
        list.add(
          RoomAssignment(
            id: _newId('assign'),
            roomId: roomId,
            userId: uid,
            role: UserRole.teacher,
            userName: user.fullName,
            identifier: user.identifier,
          ),
        );
      }
    }
    for (final uid in studentIds) {
      final user = _users[uid];
      if (user != null) {
        list.add(
          RoomAssignment(
            id: _newId('assign'),
            roomId: roomId,
            userId: uid,
            role: UserRole.student,
            userName: user.fullName,
            identifier: user.identifier,
          ),
        );
      }
    }
    _roomAssignments[roomId] = list;
    _auditLog('room_assignments_updated', 'Updated assignments for $roomId.');
  }

  @override
  Future<List<AppUser>> allUsers() async {
    _requireAdmin();
    return _users.values.toList()
      ..sort((a, b) => a.role.index.compareTo(b.role.index));
  }

  @override
  Future<List<AppUser>> pendingUsers() async {
    _requireAdmin();
    return _users.values
        .where((user) => user.status == AccountStatus.pending)
        .toList()
      ..sort((a, b) => a.fullName.compareTo(b.fullName));
  }

  @override
  Future<void> approveUser(String userId) async {
    _requireAdmin();
    final user = _users[userId];
    if (user == null) throw const AppException('User not found.');
    _users[userId] = user.copyWith(status: AccountStatus.active);
    _auditLog('user_approved', 'Approved ${user.fullName}.');
  }

  @override
  Future<void> rejectUser(String userId) async {
    _requireAdmin();
    final user = _users[userId];
    if (user == null) throw const AppException('User not found.');
    _users[userId] = user.copyWith(status: AccountStatus.rejected);
    _auditLog('user_rejected', 'Rejected ${user.fullName}.');
  }

  @override
  Future<CsvImportResult> importValidStudentIds({
    required String departmentId,
    required String semesterId,
    required List<ParsedStudentId> rows,
  }) async {
    _requireAdmin();
    var inserted = 0;
    var skipped = 0;
    for (final row in rows) {
      if (_validStudentIds.add(row.studentId)) {
        inserted++;
      } else {
        skipped++;
      }
      final pending = _users.values.cast<AppUser?>().firstWhere(
        (user) =>
            user!.studentId == row.studentId &&
            user.status == AccountStatus.pending,
        orElse: () => null,
      );
      if (pending != null) {
        _users[pending.id] = pending.copyWith(status: AccountStatus.active);
        for (final course in _courses) {
          if (course.departmentId == pending.departmentId &&
              course.semesterId == pending.semesterId) {
            _enrollments.putIfAbsent(course.id, () => {}).add(pending.id);
          }
        }
      }
    }
    _auditLog(
      'valid_ids_imported',
      'Imported $inserted valid student IDs for ${_departments.firstWhere((d) => d.id == departmentId).code}.',
    );
    return CsvImportResult(
      inserted: inserted,
      updated: 0,
      skipped: skipped,
      errors: const [],
    );
  }

  @override
  Future<PromotionPreview> previewPromotion({
    required String departmentId,
    required String fromSemesterId,
    required String toSemesterId,
  }) async {
    _requireAdmin();
    final from = _semesters.firstWhere((s) => s.id == fromSemesterId);
    final items =
        _users.values
            .where(
              (user) =>
                  user.isStudent &&
                  user.departmentId == departmentId &&
                  user.semesterId == fromSemesterId,
            )
            .map(
              (user) => PromotionCandidate(
                studentId: user.studentId,
                name: user.fullName,
                currentSemester: from.name,
              ),
            )
            .toList()
          ..sort((a, b) => a.studentId.compareTo(b.studentId));
    return PromotionPreview(count: items.length, items: items);
  }

  @override
  Future<int> promoteStudents({
    required String departmentId,
    required String fromSemesterId,
    required String toSemesterId,
  }) async {
    _requireAdmin();
    final to = _semesters.firstWhere((s) => s.id == toSemesterId);
    var count = 0;
    for (final user in _users.values.toList()) {
      if (user.isStudent &&
          user.isActive &&
          user.departmentId == departmentId &&
          user.semesterId == fromSemesterId) {
        _users[user.id] = user.copyWith(
          semesterId: to.id,
          semesterName: to.name,
        );
        // Cleanly move old-semester 'semester' enrollments that have no attendance history;
        // preserve 'manual' enrollments and any enrollment with history.
        for (final course in _courses.where(
          (c) => c.semesterId == fromSemesterId,
        )) {
          final src = _enrollmentSource[course.id]?[user.id] ?? 'semester';
          if (src == 'manual') continue;
          final hasHistory = _sessions.any(
            (s) =>
                s.courseId == course.id &&
                _attendance[s.id]?.containsKey(user.id) == true,
          );
          if (!hasHistory) {
            _enrollments[course.id]?.remove(user.id);
            _enrollmentSource[course.id]?.remove(user.id);
            _enrollmentAt[course.id]?.remove(user.id);
          }
        }
        // Enroll promoted student into new semester's active courses
        for (final course in _courses.where(
          (c) => c.departmentId == departmentId && c.semesterId == to.id,
        )) {
          _enrollments.putIfAbsent(course.id, () => {}).add(user.id);
        }
        count++;
      }
    }
    _auditLog(
      'promotion',
      'Promoted $count students to ${to.name}. Historical enrollments unchanged.',
    );
    return count;
  }

  @override
  Future<List<DeviceRequest>> deviceRequests() async {
    _requireAdmin();
    return List.unmodifiable(_deviceRequests);
  }

  @override
  Future<void> approveDevice(String deviceId) async {
    _requireAdmin();
    final index = _deviceRequests.indexWhere((item) => item.id == deviceId);
    if (index < 0) throw const AppException('Device request not found.');
    final request = _deviceRequests[index];
    _deviceRequests[index] = DeviceRequest(
      id: request.id,
      userId: request.userId,
      userName: request.userName,
      studentId: request.studentId,
      fingerprintHash: request.fingerprintHash,
      platform: request.platform,
      model: request.model,
      status: 'approved',
      requestedAt: request.requestedAt,
    );
    final user = _users[request.userId];
    if (user != null) {
      _users[user.id] = user.copyWith(deviceStatus: DeviceStatus.approved);
      _boundFingerprints[user.id] = request.fingerprintHash;
    }
    _auditLog('device_approved', 'Approved device for ${request.userName}.');
  }

  @override
  Future<void> revokeDevice(String deviceId) async {
    _requireAdmin();
    final index = _deviceRequests.indexWhere((item) => item.id == deviceId);
    if (index < 0) throw const AppException('Device request not found.');
    final request = _deviceRequests[index];
    final user = _users[request.userId];
    if (user != null) {
      _users[user.id] = user.copyWith(deviceStatus: DeviceStatus.revoked);
      _boundFingerprints.remove(user.id);
      _deviceSecrets.remove(user.id);
    }
    _auditLog('device_revoked', 'Revoked device for ${request.userName}.');
  }

  @override
  Future<List<AuditEntry>> auditLogs() async {
    _requireAdmin();
    return List.unmodifiable(_audit);
  }

  @override
  Future<AdminDashboardStats> adminDashboardStats() async {
    _requireAdmin();
    final bounds = AppConfig.institutionTodayBoundsUtc();
    final pendingApprovals = _users.values
        .where((u) => u.status == AccountStatus.pending)
        .length;
    final pendingPhones = _deviceRequests
        .where((r) => r.status == 'pending')
        .length;
    final activeStudents = _users.values
        .where((u) => u.isStudent && u.isActive)
        .length;
    final teachers = _users.values
        .where((u) => u.isTeacher && u.isActive)
        .length;
    final activeCourses = _courses.where((c) => c.isActive).length;
    final todaySess = _sessions.where((s) {
      final utc = s.startsAt.toUtc();
      return !utc.isBefore(bounds.startUtc) && utc.isBefore(bounds.endUtc);
    }).toList();
    var todayPresent = 0;
    var todayTotal = 0;
    for (final s in todaySess) {
      final recs = _attendance[s.id];
      if (recs != null) {
        todayTotal += recs.length;
        todayPresent += recs.values
            .where((st) => st == AttendanceStatus.present)
            .length;
      }
    }
    final pct = todayTotal == 0
        ? 0.0
        : double.parse(((todayPresent / todayTotal) * 100).toStringAsFixed(1));
    return AdminDashboardStats(
      pendingApprovals: pendingApprovals,
      pendingPhoneRequests: pendingPhones,
      activeStudents: activeStudents,
      teachers: teachers,
      activeCourses: activeCourses,
      todaySessions: todaySess.length,
      todayAttendancePct: pct,
    );
  }

  @override
  Future<AppSettings> appSettings() async => _appSettings;

  @override
  Future<AppSettings> updateAppSettings(AppSettings settings) async {
    _requireAdmin();
    if (settings.attendanceThreshold < 0 || settings.attendanceThreshold > 100) {
      throw const AppException(
        'Attendance threshold must be between 0 and 100.',
      );
    }
    if (settings.defaultSessionMinutes < 5 ||
        settings.defaultSessionMinutes > 240) {
      throw const AppException(
        'Default session duration must be between 5 and 240 minutes.',
      );
    }
    if (settings.offlineGraceSeconds < 30 ||
        settings.offlineGraceSeconds > 3600) {
      throw const AppException(
        'Offline grace period must be between 30 and 3600 seconds.',
      );
    }
    _appSettings = settings;
    _indoorConfig = IndoorLocationConfig(
      attendanceThreshold: settings.attendanceThreshold,
      offlineGraceSeconds: settings.offlineGraceSeconds,
      preferredMode: _indoorConfig.preferredMode,
      minConfidenceScore: _indoorConfig.minConfidenceScore,
      rssiMatchToleranceDb: _indoorConfig.rssiMatchToleranceDb,
      requireBuildingGeofence: _indoorConfig.requireBuildingGeofence,
      allowUncertainForReview: _indoorConfig.allowUncertainForReview,
    );
    _auditLog(
      'admin_settings_updated',
      'Updated threshold=${settings.attendanceThreshold}%, session=${settings.defaultSessionMinutes}m, grace=${settings.offlineGraceSeconds}s.',
    );
    return _appSettings;
  }

  @override
  Future<List<Course>> adminAllCourses() async {
    _requireAdmin();
    return _courses.map(_withCount).toList();
  }

  @override
  Future<Course> setCourseActive({
    required String courseId,
    required bool isActive,
  }) async {
    final user = _requireUser();
    final idx = _courses.indexWhere((c) => c.id == courseId);
    if (idx < 0) throw const AppException('Course not found.');
    final c = _courses[idx];
    if (!user.isAdmin && c.teacherId != user.id) {
      throw const AppException('You do not own this course.');
    }
    final updated = Course(
      id: c.id,
      teacherId: c.teacherId,
      code: c.code,
      title: c.title,
      departmentId: c.departmentId,
      semesterId: c.semesterId,
      termId: c.termId,
      section: c.section,
      room: c.room,
      roomId: c.roomId,
      schedule: c.schedule,
      studentCount: c.studentCount,
      teacherName: c.teacherName,
      departmentName: c.departmentName,
      semesterName: c.semesterName,
      termName: c.termName,
      isActive: isActive,
    );
    _courses[idx] = updated;
    _auditLog(
      isActive ? 'course_reopened' : 'course_closed',
      '${c.code} set is_active=$isActive.',
    );
    return _withCount(updated);
  }
}
