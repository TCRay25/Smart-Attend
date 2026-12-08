import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import '../core/app_exception.dart';
import '../core/csv_parser.dart';
import '../core/server_clock.dart';
import '../models/domain.dart';
import 'app_repository.dart';

class SupabaseRepository implements AppRepository {
  SupabaseRepository(this._client);

  final SupabaseClient _client;

  @override
  bool get isDemo => false;

  Map<String, dynamic> _map(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    throw const AppException('Unexpected server response.');
  }

  List<Map<String, dynamic>> _list(Object? value) {
    if (value is List) {
      return value.map((item) => _map(item)).toList();
    }
    if (value == null) return const [];
    return [_map(value)];
  }

  AppException _wrap(Object error) {
    if (error is AppException) return error;
    if (error is AuthException) {
      final msg = error.message.toLowerCase();
      if (msg.contains('invalid login credentials')) {
        return const AppException('Invalid ID/email or password.');
      }
      if (msg.contains('email not confirmed')) {
        return const AppException(
          'Your email is not confirmed yet. Contact an administrator.',
        );
      }
      if (msg.contains('expired') || msg.contains('refresh_token')) {
        return const AppException(
          'Your session has expired. Please sign in again.',
        );
      }
      if (msg.contains('rate limit') || msg.contains('too many')) {
        return const AppException(
          'Too many attempts. Please wait a moment and try again.',
        );
      }
      return AppException(error.message);
    }
    if (error is PostgrestException) {
      return AppException(error.message, code: error.code ?? '');
    }
    if (error is FunctionException) {
      return AppException(
        error.details?.toString() ?? 'Server function failed.',
      );
    }
    final raw = error.toString();
    if (raw.contains('SocketException') || raw.contains('Failed host lookup')) {
      return const AppException(
        'Network error. Check your internet connection and try again.',
      );
    }
    return AppException(raw);
  }

  Future<AppUser> _profile() async {
    final result = await _client.rpc('get_my_profile');
    if (result == null) {
      throw const AppException('Profile not found. Contact an administrator.');
    }
    return AppUser.fromJson(_map(result));
  }

  @override
  Future<AppUser?> restoreSession() async {
    final session = _client.auth.currentSession;
    if (session == null || _client.auth.currentUser == null) return null;
    try {
      if (session.isExpired) {
        await _client.auth.refreshSession();
      }
      final user = await _profile();
      if (user.status != AccountStatus.active) {
        await _client.auth.signOut();
        return null;
      }
      return user;
    } catch (_) {
      await _client.auth.signOut();
      return null;
    }
  }

  Future<AppUser> _signIn(String email, String password) async {
    await _client.auth.signInWithPassword(email: email, password: password);
    final user = await _profile();
    if (user.status != AccountStatus.active) {
      await _client.auth.signOut();
      switch (user.status) {
        case AccountStatus.pending:
          throw const AppException('Your account is awaiting admin approval.');
        case AccountStatus.suspended:
          throw const AppException(
            'This account has been suspended. Contact an administrator.',
          );
        case AccountStatus.rejected:
          throw const AppException(
            'This registration request was rejected. Contact an administrator.',
          );
        case AccountStatus.active:
          break;
      }
    }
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
    try {
      await _client.auth.resetPasswordForEmail(trimmed);
      return 'If an account exists for $trimmed, a password reset link has been sent.';
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<AppUser> login({
    required String identifier,
    required String password,
  }) async {
    final trimmed = identifier.trim();
    try {
      if (trimmed.contains('@')) {
        return await _signIn(trimmed, password);
      }
      try {
        return await _signIn('$trimmed@students.gstu.internal', password);
      } on AuthException {
        return await _signIn('$trimmed@teachers.gstu.internal', password);
      }
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> logout() async {
    await _client.auth.signOut();
  }

  @override
  Future<RegistrationOptions> registrationOptions() async {
    try {
      final results = await Future.wait([
        _client.from('departments').select().order('name'),
        _client.from('semesters').select().order('number'),
        _client.from('academic_terms').select().order('name'),
      ]);
      return RegistrationOptions(
        departments: _list(results[0]).map(Department.fromJson).toList(),
        semesters: _list(results[1]).map(Semester.fromJson).toList(),
        terms: _list(results[2]).map(AcademicTerm.fromJson).toList(),
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  Future<RegistrationResult> _register({
    required String email,
    required String password,
    required String rpc,
    required Map<String, dynamic> params,
  }) async {
    final response = await _client.auth.signUp(
      email: email,
      password: password,
    );
    if (response.session == null) {
      throw const AppException(
        'Account created, but email confirmation is enabled. '
        'Ask the administrator to confirm the account.',
      );
    }
    try {
      final result = await _client.rpc(rpc, params: params);
      return RegistrationResult.fromJson(_map(result));
    } catch (error) {
      await _client.auth.signOut();
      rethrow;
    }
  }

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
    try {
      return await _register(
        email: '$studentId@students.gstu.internal',
        password: password,
        rpc: 'register_student',
        params: {
          'p_full_name': fullName,
          'p_student_id': studentId,
          'p_department_id': departmentId,
          'p_semester_id': semesterId,
          'p_session_label': sessionLabel,
          'p_contact_email': email,
        },
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<RegistrationResult> registerTeacher({
    required String fullName,
    required String teacherId,
    required String departmentId,
    required String email,
    required String password,
  }) async {
    try {
      return await _register(
        email: email,
        password: password,
        rpc: 'register_teacher',
        params: {
          'p_full_name': fullName,
          'p_teacher_id': teacherId,
          'p_department_id': departmentId,
        },
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<AppUser> updateProfile({
    required String fullName,
    String fullNameBn = '',
    String phone = '',
    String email = '',
  }) async {
    try {
      final result = await _client.rpc(
        'update_my_profile',
        params: {
          'p_full_name': fullName,
          'p_full_name_bn': fullNameBn,
          'p_phone': phone,
          'p_email': email,
        },
      );
      return AppUser.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<DateTime> recordLocationConsent() async {
    try {
      final result = await _client.rpc('record_location_consent');
      return DateTime.tryParse(result.toString())?.toLocal() ?? DateTime.now();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<DeviceStatus> bindDevice(
    DeviceProfile profile, {
    String? integrityToken,
  }) async {
    try {
      if (AppConfig.hasPlayIntegrity && integrityToken != null) {
        final response = await _client.functions.invoke(
          'verify-integrity',
          body: {...profile.toJson(), 'integrity_token': integrityToken},
        );
        final data = _map(response.data);
        return DeviceStatus.parse(data['status']?.toString());
      }
      final result = await _client.rpc('bind_device', params: profile.toJson());
      final data = _map(result);
      return DeviceStatus.parse(data['status']?.toString());
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<Course>> myCourses() async {
    try {
      final result = await _client
          .from('courses')
          .select(
            '*, departments(name), semesters(name), academic_terms(name), '
            'users(full_name)',
          )
          .order('code');
      return _list(result).map(Course.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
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
    try {
      final result = await _client.rpc(
        'create_course',
        params: {
          'p_code': code,
          'p_title': title,
          'p_department_id': departmentId,
          'p_semester_id': semesterId,
          'p_term_id': termId,
          'p_section': section,
          'p_room': room,
          'p_schedule': schedule,
          'p_room_id': roomId,
        },
      );
      return Course.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<ClassSession>> courseSessions(String courseId) async {
    try {
      final result = await _client
          .from('class_sessions')
          .select('*, courses(code, title, room)')
          .eq('course_id', courseId)
          .order('starts_at', ascending: false);
      return _list(result).map(ClassSession.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<ClassSession> startSession(
    String courseId, {
    String? roomId,
    DateTime? startsAt,
    DateTime? endsAt,
  }) async {
    try {
      final result = await _client.rpc(
        'start_room_session',
        params: {
          'p_course_id': courseId,
          'p_room_id': roomId,
          'p_starts_at': startsAt?.toUtc().toIso8601String(),
          'p_ends_at': endsAt?.toUtc().toIso8601String(),
        },
      );
      return ClassSession.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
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
    try {
      final result = await _client.rpc(
        'start_zone_session',
        params: {
          'p_course_id': courseId,
          'p_zone_size': zoneSize.value,
          'p_anchor': anchor,
          'p_room_id': ?roomId,
          if (startsAt != null) 'p_starts_at': startsAt.toUtc().toIso8601String(),
          if (endsAt != null) 'p_ends_at': endsAt.toUtc().toIso8601String(),
        },
      );
      return ClassSession.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<DateTime> refreshSessionAnchor({
    required String sessionId,
    required Map<String, dynamic> anchor,
  }) async {
    try {
      final result = await _client.rpc(
        'refresh_session_anchor',
        params: {
          'p_session_id': sessionId,
          'p_anchor': anchor,
        },
      );
      final map = _map(result);
      final raw = map['anchor_updated_at']?.toString();
      return (raw != null ? DateTime.tryParse(raw)?.toLocal() : null) ??
          DateTime.now();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<DateTime> serverTime() async {
    try {
      final result = await _client.rpc('server_now');
      final parsed = DateTime.tryParse(result.toString())?.toLocal();
      if (parsed != null) {
        ServerClock.syncWithServerTime(parsed);
        return parsed;
      }
      return ServerClock.now();
    } catch (_) {
      return ServerClock.now();
    }
  }

  @override
  Future<ClassSession> extendSession({
    required String sessionId,
    required int extraMinutes,
  }) async {
    try {
      final result = await _client.rpc(
        'extend_session',
        params: {
          'p_session_id': sessionId,
          'p_extra_minutes': extraMinutes,
        },
      );
      return ClassSession.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> submitAttendanceAppeal({
    required String sessionId,
    required String reason,
  }) async {
    try {
      await _client.rpc(
        'submit_attendance_appeal',
        params: {
          'p_session_id': sessionId,
          'p_reason': reason,
        },
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<LiveRoster> roomPreviewRoster(String courseId, String roomId) async {
    try {
      final existing = await openSession(courseId);
      if (existing != null && existing.session.roomId == roomId) {
        return await liveRoster(existing.session.id);
      }
      final enrolled = await _client
          .from('course_enrollments')
          .select('student_id, users(full_name, student_id)')
          .eq('course_id', courseId);
      final entries = _list(enrolled).map((row) {
        final user = _map(row['users']);
        return RosterEntry(
          studentId: row['student_id'].toString(),
          studentCode: (user['student_id'] ?? '').toString(),
          name: (user['full_name'] ?? '').toString(),
          presenceState: DevicePresenceState.offline,
        );
      }).toList()..sort((a, b) => a.studentCode.compareTo(b.studentCode));

      return LiveRoster(
        session: ClassSession(
          id: '',
          courseId: courseId,
          teacherId: '',
          shortId: 0,
          startsAt: DateTime.now(),
          status: 'preview',
          roomId: roomId,
        ),
        entries: entries,
        presentCount: 0,
        absentCount: entries.length,
        offlineCount: entries.length,
        lastUpdatedAt: DateTime.now(),
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<LiveRoster> liveRoster(String sessionId) async {
    try {
      final result = await _client.rpc(
        'get_session_detection_roster',
        params: {'p_session_id': sessionId},
      );
      return LiveRoster.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> manualMark({
    required String sessionId,
    required String studentId,
    required AttendanceStatus status,
    required String reason,
  }) async {
    try {
      await _client.rpc(
        'manual_attendance',
        params: {
          'p_session_id': sessionId,
          'p_student_id': studentId,
          'p_status': status.value,
          'p_reason': reason,
        },
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> rollCall({
    required String sessionId,
    required AttendanceStatus defaultStatus,
    Map<String, AttendanceStatus> exceptions = const {},
  }) async {
    try {
      await _client.rpc(
        'roll_call',
        params: {
          'p_session_id': sessionId,
          'p_default_status': defaultStatus.value,
          'p_exceptions': exceptions.map(
            (key, value) => MapEntry(key, value.value),
          ),
        },
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<ClassSession> finalizeSession({
    required String sessionId,
    List<String>? confirmedStudentIds,
  }) async {
    try {
      final result = await _client.rpc(
        'finalize_room_session',
        params: {
          'p_session_id': sessionId,
          'p_confirmed_student_ids': confirmedStudentIds,
        },
      );
      return ClassSession.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<ClassSession> closeSession(String sessionId) async {
    try {
      final result = await _client.rpc(
        'close_session',
        params: {'p_session_id': sessionId},
      );
      return ClassSession.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<PresentResult> submitRawPresenceProbe({
    required Map<String, dynamic> rawPayload,
    required String payloadSignature,
    String? integrityToken,
  }) async {
    try {
      final response = await _client.functions.invoke(
        'submit-presence',
        body: {
          'payload': rawPayload,
          'signature': payloadSignature,
          if (integrityToken != null && integrityToken.isNotEmpty)
            'integrity_token': integrityToken,
        },
      );
      final data = _map(response.data);
      if (data['error'] != null) {
        throw AppException(data['error'].toString());
      }
      return PresentResult.fromJson(data);
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<AttendanceSheet> attendanceSheet(String courseId) async {
    try {
      final result = await _client.rpc(
        'get_attendance_sheet',
        params: {'p_course_id': courseId},
      );
      return AttendanceSheet.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<StudentLookupResult> teacherFindStudent(String studentId) async {
    try {
      final result = await _client.rpc(
        'teacher_find_student',
        params: {'p_student_id': studentId.trim()},
      );
      return StudentLookupResult.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<String> teacherAddStudentToCourse({
    required String courseId,
    required String studentId,
  }) async {
    try {
      final result = await _client.rpc(
        'teacher_add_student_to_course',
        params: {
          'p_course_id': courseId,
          'p_student_id': studentId.trim(),
        },
      );
      final data = _map(result);
      return (data['message'] ?? 'Student added to course.').toString();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> teacherRemoveStudentFromCourse({
    required String courseId,
    required String studentId,
  }) async {
    try {
      await _client.rpc(
        'teacher_remove_student_from_course',
        params: {
          'p_course_id': courseId,
          'p_student_id': studentId,
        },
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<CourseEnrolledStudent>> teacherCourseStudents(
    String courseId,
  ) async {
    try {
      final result = await _client.rpc(
        'teacher_course_students',
        params: {'p_course_id': courseId},
      );
      return _list(result).map(CourseEnrolledStudent.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<StudentOpenSession>> myOpenSessions() async {
    try {
      final result = await _client.rpc('get_my_open_sessions');
      if (result is! List) return const [];
      return result
          .map((row) => StudentOpenSession.fromJson(_map(row)))
          .toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<OpenSession?> openSession(String courseId) async {
    try {
      final result = await _client.rpc(
        'get_open_session',
        params: {'p_course_id': courseId},
      );
      if (result == null) return null;
      final open = OpenSession.fromJson(_map(result));
      if (open.room == null && (open.session.roomId ?? '').isNotEmpty) {
        final roomRow = await _client
            .from('rooms')
            .select('*, buildings(name), floors(name)')
            .eq('id', open.session.roomId!)
            .maybeSingle();
        if (roomRow != null) {
          return OpenSession(
            session: open.session,
            course: open.course,
            room: Room.fromJson(roomRow),
          );
        }
      }
      return open;
    } catch (error) {
      throw _wrap(error);
    }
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
    try {
      final result = await _client.rpc(
        'submit_room_presence_probe',
        params: {
          'p_session_id': sessionId,
          'p_room_id': roomId.isEmpty ? null : roomId,
          'p_presence_state': presenceState.value,
          'p_positioning_method': positioningMethod,
          'p_confidence_score': confidenceScore,
          'p_computed_x_m': computedXM,
          'p_computed_y_m': computedYM,
          'p_distance_from_room_m': distanceFromRoomM,
          'p_signal_summary': signalSummary,
          'p_device_signature': deviceSignature,
          'p_client_request_id': clientRequestId,
        },
      );
      return PresentResult.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<CourseAttendanceSummary> studentCourseSummary(String courseId) async {
    try {
      final result = await _client.rpc(
        'get_student_course_summary',
        params: {'p_course_id': courseId},
      );
      return CourseAttendanceSummary.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<StudentSessionStatus>> studentCourseRecords(
    String courseId,
  ) async {
    try {
      final uid = _client.auth.currentUser?.id;
      if (uid == null) return const [];
      final rows = await _client
          .from('attendance_records')
          .select(
            'status, marked_at, method, class_sessions!inner(id, course_id, starts_at)',
          )
          .eq('student_id', uid)
          .eq('class_sessions.course_id', courseId);

      final records = _list(rows).map((row) {
        final session = _map(row['class_sessions']);
        return StudentSessionStatus(
          sessionId: (session['id'] ?? '').toString(),
          startsAt:
              DateTime.tryParse(session['starts_at']?.toString() ?? '')
                  ?.toLocal() ??
              DateTime.now(),
          status: AttendanceStatus.parse(row['status']?.toString()),
          method: (row['method'] ?? '').toString(),
        );
      }).toList()..sort((a, b) => a.startsAt.compareTo(b.startsAt));
      return records;
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<StudentTodayItem>> studentTodayActivity() async {
    try {
      final result = await _client.rpc('get_student_today_activity');
      return _list(result).map(StudentTodayItem.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<TodayPresentRecord>> studentTodayPresent() async {
    try {
      final uid = _client.auth.currentUser?.id;
      if (uid == null) return const [];
      final bounds = AppConfig.institutionTodayBoundsUtc();
      final rows = await _client
          .from('attendance_records')
          .select(
            'marked_at, method, status, class_sessions!inner(id, course_id, courses!inner(id, code, title))',
          )
          .eq('student_id', uid)
          .eq('status', 'present')
          .gte('marked_at', bounds.startUtc.toIso8601String())
          .lt('marked_at', bounds.endUtc.toIso8601String())
          .order('marked_at', ascending: false);

      return _list(rows).map((row) {
        final session = _map(row['class_sessions']);
        final course = _map(session['courses']);
        return TodayPresentRecord(
          sessionId: (session['id'] ?? '').toString(),
          courseId: (course['id'] ?? session['course_id'] ?? '').toString(),
          courseCode: (course['code'] ?? '').toString(),
          courseTitle: (course['title'] ?? '').toString(),
          markedAt:
              DateTime.tryParse(row['marked_at']?.toString() ?? '')
                  ?.toLocal() ??
              DateTime.now(),
          method: (row['method'] ?? '').toString(),
        );
      }).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<ZoneLayout>> zoneLayouts() async {
    try {
      final rows = await _client
          .from('zone_layouts')
          .select()
          .order('created_at', ascending: true);
      return _list(rows).map(ZoneLayout.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<ZoneLayout> saveZoneLayout({
    String? id,
    required String name,
    required double widthM,
    required double lengthM,
  }) async {
    try {
      final payload = {
        'id': ?id,
        'name': name.trim(),
        'width_m': widthM,
        'length_m': lengthM,
      };
      final row = await _client
          .from('zone_layouts')
          .upsert(payload)
          .select()
          .single();
      return ZoneLayout.fromJson(_map(row));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<ZoneDevice>> zoneDevices({String? layoutId}) async {
    try {
      var query = _client.from('zone_devices').select();
      if (layoutId != null && layoutId.isNotEmpty) {
        query = query.eq('layout_id', layoutId);
      }
      final rows = await query.order('name', ascending: true);
      return _list(rows).map(ZoneDevice.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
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
    try {
      final payload = <String, dynamic>{
        'id': ?id,
        'layout_id': layoutId,
        'name': name.trim(),
        'ip_address': ipAddress.trim().isEmpty ? null : ipAddress.trim(),
        'mac': mac.trim().toLowerCase(),
        'kind': kind,
        'x_m': xM,
        'y_m': yM,
        'tx_power_dbm': txPowerDbm,
        'path_loss_n': pathLossN,
        'is_active': isActive,
      };
      final row = await _client
          .from('zone_devices')
          .upsert(payload)
          .select()
          .single();
      return ZoneDevice.fromJson(_map(row));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<String>> campusCidrs() async {
    try {
      final row = await _client
          .from('settings')
          .select('allowed_campus_cidrs')
          .eq('id', 1)
          .maybeSingle();
      final raw = row?['allowed_campus_cidrs'];
      if (raw is List) {
        return raw.map((e) => e.toString()).toList();
      }
      return const [];
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<String>> updateCampusCidrs(List<String> cidrs) async {
    try {
      final cleaned = cidrs
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      await _client
          .from('settings')
          .update({'allowed_campus_cidrs': cleaned})
          .eq('id', 1);
      return cleaned;
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<PlaceSearchResult>> searchPlaces(String query) async {
    try {
      final response = await _client.functions.invoke(
        'maps-places',
        body: {'action': 'search', 'query': query},
      );
      final data = _map(response.data);
      return _list(data['results']).map(PlaceSearchResult.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<String> reverseGeocode(double latitude, double longitude) async {
    try {
      final response = await _client.functions.invoke(
        'maps-places',
        body: {'action': 'reverse', 'lat': latitude, 'lon': longitude},
      );
      final data = _map(response.data);
      return data['address']?.toString() ?? '';
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<IndoorLocationConfig> indoorConfig() async {
    try {
      final result = await _client
          .from('settings')
          .select()
          .eq('id', 1)
          .maybeSingle();
      if (result == null) {
        return const IndoorLocationConfig();
      }
      return IndoorLocationConfig.fromJson(result);
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<IndoorLocationConfig> updateIndoorConfig(
    IndoorLocationConfig config,
  ) async {
    try {
      final result = await _client.rpc(
        'admin_update_indoor_config',
        params: {
          'p_attendance_threshold': config.attendanceThreshold,
          'p_late_after_minutes': 0,
          'p_offline_grace_seconds': config.offlineGraceSeconds,
          'p_preferred_mode': config.preferredMode,
          'p_min_confidence_score': config.minConfidenceScore,
          'p_rssi_match_tolerance_db': config.rssiMatchToleranceDb,
          'p_require_building_geofence': config.requireBuildingGeofence,
          'p_allow_uncertain_for_review': config.allowUncertainForReview,
        },
      );
      return IndoorLocationConfig.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<Building>> buildings() async {
    try {
      final result = await _client.from('buildings').select().order('code');
      return _list(result).map(Building.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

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
    try {
      final result = await _client.rpc(
        'admin_upsert_building',
        params: {
          'p_id': id,
          'p_name': name,
          'p_code': code,
          'p_latitude': latitude,
          'p_longitude': longitude,
          'p_geofence_radius_m': geofenceRadiusM,
          'p_address': address,
          'p_place_id': placeId,
        },
      );
      return Building.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> deleteBuilding(String id) async {
    try {
      await _client.rpc('admin_delete_building', params: {'p_id': id});
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<Floor>> floors(String buildingId) async {
    try {
      final result = await _client
          .from('floors')
          .select()
          .eq('building_id', buildingId)
          .order('floor_number');
      return _list(result).map(Floor.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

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
    try {
      final result = await _client.rpc(
        'admin_upsert_floor',
        params: {
          'p_id': id,
          'p_building_id': buildingId,
          'p_floor_number': floorNumber,
          'p_name': name,
          'p_width_m': widthM,
          'p_length_m': lengthM,
          'p_elevation_m': elevationM,
          'p_corridors': corridors.map((c) => c.toJson()).toList(),
        },
      );
      return Floor.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> deleteFloor(String id) async {
    try {
      await _client.rpc('admin_delete_floor', params: {'p_id': id});
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<Room>> rooms({String? buildingId, String? floorId}) async {
    try {
      var query = _client
          .from('rooms')
          .select('*, buildings(name), floors(name)');
      if (buildingId != null && buildingId.isNotEmpty) {
        query = query.eq('building_id', buildingId);
      }
      if (floorId != null && floorId.isNotEmpty) {
        query = query.eq('floor_id', floorId);
      }
      final result = await query.order('code');
      return _list(result).map(Room.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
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
    try {
      final result = await _client.rpc(
        'admin_upsert_room',
        params: {
          'p_id': id,
          'p_building_id': buildingId,
          'p_floor_id': floorId,
          'p_code': code,
          'p_name': name,
          'p_center_lat': centerLat,
          'p_center_lon': centerLon,
          'p_width_m': widthM,
          'p_length_m': lengthM,
          'p_height_m': heightM,
          'p_origin_x_m': originXM,
          'p_origin_y_m': originYM,
          'p_rotation_deg': rotationDeg,
          'p_boundary_type': boundaryType.value,
          'p_boundary_points': boundaryPoints.map((p) => p.toJson()).toList(),
          'p_positioning_mode': positioningMode,
          'p_min_confidence_score': minConfidenceScore,
          'p_late_after_minutes': 0,
          'p_attendance_threshold': attendanceThreshold,
        },
      );
      return Room.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> deleteRoom(String id) async {
    try {
      await _client.rpc('admin_delete_room', params: {'p_id': id});
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<RoomAccessPoint>> roomAccessPoints(String floorId) async {
    try {
      final result = await _client
          .from('room_access_points')
          .select()
          .eq('floor_id', floorId);
      return _list(result).map(RoomAccessPoint.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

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
    try {
      final result = await _client.rpc(
        'admin_upsert_room_ap',
        params: {
          'p_building_id': buildingId,
          'p_floor_id': floorId,
          'p_room_id': roomId,
          'p_bssid': bssid,
          'p_ssid': ssid,
          'p_pos_x_m': posXM,
          'p_pos_y_m': posYM,
          'p_supports_rtt': supportsRtt,
        },
      );
      return RoomAccessPoint.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<RoomWifiFingerprint>> roomFingerprints(String roomId) async {
    try {
      final result = await _client
          .from('room_wifi_fingerprints')
          .select()
          .eq('room_id', roomId)
          .order('created_at', ascending: false);
      return _list(result).map(RoomWifiFingerprint.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<RoomWifiFingerprint> recordRoomFingerprint({
    required String roomId,
    required List<WifiSignalSample> samples,
    String deviceModel = '',
  }) async {
    try {
      final result = await _client.rpc(
        'admin_record_room_fingerprint',
        params: {
          'p_room_id': roomId,
          'p_samples': samples.map((s) => s.toJson()).toList(),
          'p_device_model': deviceModel,
        },
      );
      return RoomWifiFingerprint.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<RoomAssignment>> roomAssignments(String roomId) async {
    try {
      final result = await _client
          .from('room_assignments')
          .select('*, users(full_name, student_id, teacher_id)')
          .eq('room_id', roomId);
      return _list(result).map(RoomAssignment.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> assignRoomUsers({
    required String roomId,
    required List<String> teacherIds,
    required List<String> studentIds,
  }) async {
    try {
      await _client.rpc(
        'admin_assign_room_users',
        params: {
          'p_room_id': roomId,
          'p_teacher_ids': teacherIds,
          'p_student_ids': studentIds,
        },
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<AppUser>> allUsers() async {
    try {
      final result = await _client.rpc('admin_list_users');
      return _list(result).map(AppUser.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<AppUser>> pendingUsers() async {
    try {
      final result = await _client
          .from('users')
          .select('*, departments(name), semesters(name)')
          .eq('status', 'pending')
          .order('full_name');
      return _list(result).map(AppUser.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> approveUser(String userId) async {
    try {
      await _client.rpc('admin_approve_user', params: {'p_user_id': userId});
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> rejectUser(String userId) async {
    try {
      await _client.rpc('admin_reject_user', params: {'p_user_id': userId});
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<CsvImportResult> importValidStudentIds({
    required String departmentId,
    required String semesterId,
    required List<ParsedStudentId> rows,
  }) async {
    try {
      var inserted = 0;
      var updated = 0;
      var skipped = 0;
      final errors = <String>[];
      const chunkSize = 500;
      for (var start = 0; start < rows.length; start += chunkSize) {
        final end = (start + chunkSize).clamp(0, rows.length).toInt();
        final chunk = rows.sublist(start, end);
        final result = await _client.rpc(
          'admin_import_valid_ids',
          params: {
            'p_department_id': departmentId,
            'p_semester_id': semesterId,
            'p_rows': chunk
                .map(
                  (row) => {
                    'student_id': row.studentId,
                    'full_name': row.fullName,
                    'session_label': row.sessionLabel,
                  },
                )
                .toList(),
          },
        );
        final data = _map(result);
        inserted += (data['inserted'] as num?)?.toInt() ?? 0;
        updated += (data['updated'] as num?)?.toInt() ?? 0;
        skipped += (data['skipped'] as num?)?.toInt() ?? 0;
        errors.addAll(
          (data['errors'] as List? ?? const []).map((e) => e.toString()),
        );
      }
      return CsvImportResult(
        inserted: inserted,
        updated: updated,
        skipped: skipped,
        errors: errors,
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<PromotionPreview> previewPromotion({
    required String departmentId,
    required String fromSemesterId,
    required String toSemesterId,
  }) async {
    try {
      final result = await _client.rpc(
        'admin_preview_promotion',
        params: {
          'p_department_id': departmentId,
          'p_from_semester_id': fromSemesterId,
          'p_to_semester_id': toSemesterId,
        },
      );
      return PromotionPreview.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<int> promoteStudents({
    required String departmentId,
    required String fromSemesterId,
    required String toSemesterId,
  }) async {
    try {
      final result = await _client.rpc(
        'admin_promote_students',
        params: {
          'p_department_id': departmentId,
          'p_from_semester_id': fromSemesterId,
          'p_to_semester_id': toSemesterId,
        },
      );
      if (result is num) return result.toInt();
      if (result is Map) {
        return (result['count'] as num?)?.toInt() ?? 0;
      }
      return 0;
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<DeviceRequest>> deviceRequests() async {
    try {
      final result = await _client.rpc('admin_device_requests');
      return _list(result).map(DeviceRequest.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> approveDevice(String deviceId) async {
    try {
      await _client.rpc(
        'admin_approve_device',
        params: {'p_device_id': deviceId},
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> revokeDevice(String deviceId) async {
    try {
      await _client.rpc(
        'admin_revoke_device',
        params: {'p_device_id': deviceId},
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<AuditEntry>> auditLogs() async {
    try {
      final result = await _client
          .from('audit_logs')
          .select('*, users(full_name)')
          .order('created_at', ascending: false)
          .limit(200);
      return _list(result).map(AuditEntry.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<AdminDashboardStats> adminDashboardStats() async {
    try {
      final result = await _client.rpc('admin_dashboard_stats');
      return AdminDashboardStats.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<AppSettings> appSettings() async {
    try {
      final row = await _client
          .from('settings')
          .select(
            'attendance_threshold, default_session_minutes, offline_grace_seconds',
          )
          .eq('id', 1)
          .maybeSingle();
      return row == null ? const AppSettings() : AppSettings.fromJson(_map(row));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<AppSettings> updateAppSettings(AppSettings settings) async {
    try {
      final result = await _client.rpc(
        'admin_update_settings',
        params: {
          'p_attendance_threshold': settings.attendanceThreshold,
          'p_default_session_minutes': settings.defaultSessionMinutes,
          'p_offline_grace_seconds': settings.offlineGraceSeconds,
        },
      );
      return AppSettings.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<Course>> adminAllCourses() async {
    try {
      final result = await _client.rpc('admin_list_courses');
      return _list(result).map(Course.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<Course> setCourseActive({
    required String courseId,
    required bool isActive,
  }) async {
    try {
      final result = await _client.rpc(
        'set_course_active',
        params: {
          'p_course_id': courseId,
          'p_active': isActive,
        },
      );
      return Course.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }
}
