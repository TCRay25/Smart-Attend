import '../core/csv_parser.dart';
import '../models/domain.dart';

abstract class AppRepository {
  bool get isDemo;

  Future<AppUser?> restoreSession();
  Future<AppUser> login({required String identifier, required String password});
  Future<String> requestPasswordReset(String identifier);
  Future<void> logout();

  Future<RegistrationOptions> registrationOptions();
  Future<RegistrationResult> registerStudent({
    required String fullName,
    required String studentId,
    required String departmentId,
    required String semesterId,
    required String sessionLabel,
    required String email,
    required String password,
  });
  Future<RegistrationResult> registerTeacher({
    required String fullName,
    required String teacherId,
    required String departmentId,
    required String email,
    required String password,
  });

  Future<AppUser> updateProfile({
    required String fullName,
    String fullNameBn = '',
    String phone = '',
    String email = '',
  });

  Future<DeviceStatus> bindDevice(
    DeviceProfile profile, {
    String? integrityToken,
  });
  Future<DateTime> recordLocationConsent();

  Future<List<Course>> myCourses();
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
  });
  Future<List<ClassSession>> courseSessions(String courseId);
  Future<ClassSession> startSession(
    String courseId, {
    String? roomId,
    DateTime? startsAt,
    DateTime? endsAt,
  });
  Future<ClassSession> startZoneSession({
    required String courseId,
    required ZoneSize zoneSize,
    required Map<String, dynamic> anchor,
    String? roomId,
    DateTime? startsAt,
    DateTime? endsAt,
  });
  Future<DateTime> refreshSessionAnchor({
    required String sessionId,
    required Map<String, dynamic> anchor,
  });
  Future<ClassSession> extendSession({
    required String sessionId,
    required int extraMinutes,
  });
  Future<DateTime> serverTime();
  Future<void> submitAttendanceAppeal({
    required String sessionId,
    required String reason,
  });
  Future<LiveRoster> roomPreviewRoster(String courseId, String roomId);
  Future<LiveRoster> liveRoster(String sessionId);
  Future<void> manualMark({
    required String sessionId,
    required String studentId,
    required AttendanceStatus status,
    required String reason,
  });
  Future<void> rollCall({
    required String sessionId,
    required AttendanceStatus defaultStatus,
    Map<String, AttendanceStatus> exceptions = const {},
  });
  Future<ClassSession> finalizeSession({
    required String sessionId,
    List<String>? confirmedStudentIds,
  });
  Future<ClassSession> closeSession(String sessionId);
  Future<AttendanceSheet> attendanceSheet(String courseId);
  Future<StudentLookupResult> teacherFindStudent(String studentId);
  Future<String> teacherAddStudentToCourse({
    required String courseId,
    required String studentId,
  });
  Future<void> teacherRemoveStudentFromCourse({
    required String courseId,
    required String studentId,
  });
  Future<List<CourseEnrolledStudent>> teacherCourseStudents(String courseId);

  Future<OpenSession?> openSession(String courseId);
  Future<List<StudentOpenSession>> myOpenSessions();
  Future<PresentResult> submitRawPresenceProbe({
    required Map<String, dynamic> rawPayload,
    required String payloadSignature,
    String? integrityToken,
  });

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
  });
  Future<CourseAttendanceSummary> studentCourseSummary(String courseId);
  Future<List<StudentSessionStatus>> studentCourseRecords(String courseId);
  Future<List<TodayPresentRecord>> studentTodayPresent();
  Future<List<StudentTodayItem>> studentTodayActivity();

  // Fixed zone layouts & devices (Admin / Teacher / Student)
  Future<List<ZoneLayout>> zoneLayouts();
  Future<ZoneLayout> saveZoneLayout({
    String? id,
    required String name,
    required double widthM,
    required double lengthM,
  });
  Future<List<ZoneDevice>> zoneDevices({String? layoutId});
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
  });
  Future<List<String>> campusCidrs();
  Future<List<String>> updateCampusCidrs(List<String> cidrs);

  // Google Places / Geocoding proxy (Admin)
  Future<List<PlaceSearchResult>> searchPlaces(String query);
  Future<String> reverseGeocode(double latitude, double longitude);

  // Room, building, floor & indoor positioning management (Admin)
  Future<IndoorLocationConfig> indoorConfig();
  Future<IndoorLocationConfig> updateIndoorConfig(IndoorLocationConfig config);

  Future<List<Building>> buildings();
  Future<Building> saveBuilding({
    String? id,
    required String name,
    required String code,
    required double latitude,
    required double longitude,
    double geofenceRadiusM = 120,
    String address = '',
    String placeId = '',
  });
  Future<void> deleteBuilding(String id);

  Future<List<Floor>> floors(String buildingId);
  Future<Floor> saveFloor({
    String? id,
    required String buildingId,
    required int floorNumber,
    required String name,
    double widthM = 40,
    double lengthM = 30,
    double elevationM = 0,
    List<FloorCorridor> corridors = const [],
  });
  Future<void> deleteFloor(String id);

  Future<List<Room>> rooms({String? buildingId, String? floorId});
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
  });
  Future<void> deleteRoom(String id);

  Future<List<RoomAccessPoint>> roomAccessPoints(String floorId);
  Future<RoomAccessPoint> saveRoomAccessPoint({
    required String buildingId,
    required String floorId,
    String? roomId,
    required String bssid,
    String ssid = '',
    double posXM = 0,
    double posYM = 0,
    bool supportsRtt = false,
  });

  Future<List<RoomWifiFingerprint>> roomFingerprints(String roomId);
  Future<RoomWifiFingerprint> recordRoomFingerprint({
    required String roomId,
    required List<WifiSignalSample> samples,
    String deviceModel = '',
  });

  Future<List<RoomAssignment>> roomAssignments(String roomId);
  Future<void> assignRoomUsers({
    required String roomId,
    required List<String> teacherIds,
    required List<String> studentIds,
  });

  // Admin user & security operations
  Future<List<AppUser>> allUsers();
  Future<List<AppUser>> pendingUsers();
  Future<void> approveUser(String userId);
  Future<void> rejectUser(String userId);
  Future<CsvImportResult> importValidStudentIds({
    required String departmentId,
    required String semesterId,
    required List<ParsedStudentId> rows,
  });
  Future<PromotionPreview> previewPromotion({
    required String departmentId,
    required String fromSemesterId,
    required String toSemesterId,
  });
  Future<int> promoteStudents({
    required String departmentId,
    required String fromSemesterId,
    required String toSemesterId,
  });
  Future<List<DeviceRequest>> deviceRequests();
  Future<void> approveDevice(String deviceId);
  Future<void> revokeDevice(String deviceId);
  Future<List<AuditEntry>> auditLogs();
  Future<AdminDashboardStats> adminDashboardStats();
  Future<AppSettings> appSettings();
  Future<AppSettings> updateAppSettings(AppSettings settings);
  Future<List<Course>> adminAllCourses();
  Future<Course> setCourseActive({
    required String courseId,
    required bool isActive,
  });
}
