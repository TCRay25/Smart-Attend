import 'dart:convert';
import 'dart:math' as math;

enum UserRole {
  admin,
  teacher,
  student;

  static UserRole parse(String? value) {
    switch (value?.toLowerCase()) {
      case 'admin':
        return UserRole.admin;
      case 'teacher':
        return UserRole.teacher;
      default:
        return UserRole.student;
    }
  }

  String get value => name;
}

enum AccountStatus {
  pending,
  active,
  suspended,
  rejected;

  static AccountStatus parse(String? value) {
    switch (value?.toLowerCase()) {
      case 'active':
        return AccountStatus.active;
      case 'suspended':
        return AccountStatus.suspended;
      case 'rejected':
        return AccountStatus.rejected;
      default:
        return AccountStatus.pending;
    }
  }

  String get value => name;
}

enum ZoneSize {
  small,
  medium,
  large;

  static ZoneSize parse(String? value) {
    switch (value?.toLowerCase()) {
      case 'small':
        return ZoneSize.small;
      case 'large':
        return ZoneSize.large;
      default:
        return ZoneSize.medium;
    }
  }

  String get value => name;

  double get defaultRadiusM {
    switch (this) {
      case ZoneSize.small:
        return 12.0;
      case ZoneSize.medium:
        return 22.0;
      case ZoneSize.large:
        return 38.0;
    }
  }
}

enum AttendanceStatus {
  present,
  absent;

  static AttendanceStatus? parse(String? value) {
    switch (value?.toLowerCase()) {
      case 'present':
      case 'late':
      case 'excused':
        return AttendanceStatus.present;
      case 'absent':
      case 'partial':
      case 'under_review':
      case 'underreview':
        return AttendanceStatus.absent;
      default:
        return null;
    }
  }

  String get value => name;

  bool get isCountedPresent => this == AttendanceStatus.present;

  String get shortLabel => this == AttendanceStatus.present ? 'P' : 'A';
}

enum DeviceStatus {
  none,
  pending,
  approved,
  rejected,
  revoked;

  static DeviceStatus parse(String? value) {
    switch (value?.toLowerCase()) {
      case 'pending':
        return DeviceStatus.pending;
      case 'approved':
        return DeviceStatus.approved;
      case 'rejected':
        return DeviceStatus.rejected;
      case 'revoked':
        return DeviceStatus.revoked;
      default:
        return DeviceStatus.none;
    }
  }

  String get value => name;
}

enum DevicePresenceState {
  detected,
  undetected,
  offline,
  uncertain;

  static DevicePresenceState parse(String? value) {
    switch (value?.toLowerCase()) {
      case 'detected':
        return DevicePresenceState.detected;
      case 'undetected':
        return DevicePresenceState.undetected;
      case 'uncertain':
        return DevicePresenceState.uncertain;
      default:
        return DevicePresenceState.offline;
    }
  }

  bool get isInsideRoom => this == DevicePresenceState.detected;
  bool get isOutsideOrUnknown => this != DevicePresenceState.detected;

  String get value => name;
}

enum RoomBoundaryType {
  rectangle,
  polygon;

  static RoomBoundaryType parse(String? value) {
    switch (value?.toLowerCase()) {
      case 'polygon':
        return RoomBoundaryType.polygon;
      default:
        return RoomBoundaryType.rectangle;
    }
  }

  String get value => name;
}

String _str(Object? value, [String fallback = '']) =>
    value == null ? fallback : value.toString();

int _int(Object? value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

double _double(Object? value, [double fallback = 0]) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? fallback;
}

bool _bool(Object? value, [bool fallback = false]) {
  if (value is bool) return value;
  if (value is String) {
    if (value.toLowerCase() == 'true') return true;
    if (value.toLowerCase() == 'false') return false;
  }
  return fallback;
}

DateTime? _date(Object? value) {
  if (value is DateTime) return value;
  final raw = value?.toString();
  return raw == null ? null : DateTime.tryParse(raw)?.toLocal();
}

Map<String, dynamic> _map(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return <String, dynamic>{};
}

class Department {
  const Department({required this.id, required this.name, required this.code});

  final String id;
  final String name;
  final String code;

  factory Department.fromJson(Map<String, dynamic> json) => Department(
    id: _str(json['id']),
    name: _str(json['name']),
    code: _str(json['code']),
  );
}

class Semester {
  const Semester({required this.id, required this.number, required this.name});

  final String id;
  final int number;
  final String name;

  factory Semester.fromJson(Map<String, dynamic> json) => Semester(
    id: _str(json['id']),
    number: _int(json['number']),
    name: _str(json['name'], 'Semester ${_int(json['number'])}'),
  );
}

class AcademicTerm {
  const AcademicTerm({required this.id, required this.name});

  final String id;
  final String name;

  factory AcademicTerm.fromJson(Map<String, dynamic> json) =>
      AcademicTerm(id: _str(json['id']), name: _str(json['name']));
}

enum DeviceBindingState { bound, pendingApproval, failed }

class AppUser {
  const AppUser({
    required this.id,
    required this.role,
    required this.status,
    required this.fullName,
    this.fullNameBn = '',
    this.studentId = '',
    this.teacherId = '',
    this.departmentId = '',
    this.departmentName = '',
    this.semesterId = '',
    this.semesterName = '',
    this.sessionLabel = '',
    this.email = '',
    this.phone = '',
    this.deviceStatus = DeviceStatus.none,
    this.locationConsentAt,
  });

  final String id;
  final UserRole role;
  final AccountStatus status;
  final String fullName;
  final String fullNameBn;
  final String studentId;
  final String teacherId;
  final String departmentId;
  final String departmentName;
  final String semesterId;
  final String semesterName;
  final String sessionLabel;
  final String email;
  final String phone;
  final DeviceStatus deviceStatus;
  final DateTime? locationConsentAt;

  bool get isAdmin => role == UserRole.admin;
  bool get isTeacher => role == UserRole.teacher;
  bool get isStudent => role == UserRole.student;
  bool get isActive => status == AccountStatus.active;
  String get identifier => studentId.isNotEmpty ? studentId : teacherId;

  AppUser copyWith({
    AccountStatus? status,
    DeviceStatus? deviceStatus,
    String? fullName,
    String? fullNameBn,
    String? email,
    String? phone,
    String? semesterId,
    String? semesterName,
    DateTime? locationConsentAt,
  }) {
    return AppUser(
      id: id,
      role: role,
      status: status ?? this.status,
      fullName: fullName ?? this.fullName,
      fullNameBn: fullNameBn ?? this.fullNameBn,
      studentId: studentId,
      teacherId: teacherId,
      departmentId: departmentId,
      departmentName: departmentName,
      semesterId: semesterId ?? this.semesterId,
      semesterName: semesterName ?? this.semesterName,
      sessionLabel: sessionLabel,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      deviceStatus: deviceStatus ?? this.deviceStatus,
      locationConsentAt: locationConsentAt ?? this.locationConsentAt,
    );
  }

  factory AppUser.fromJson(Map<String, dynamic> json) {
    final department = _map(json['departments']);
    final semester = _map(json['semesters']);
    final device = _map(json['devices']);
    return AppUser(
      id: _str(json['id']),
      role: UserRole.parse(_str(json['role'], 'student')),
      status: AccountStatus.parse(_str(json['status'], 'pending')),
      fullName: _str(json['full_name'], 'Unnamed user'),
      fullNameBn: _str(json['full_name_bn']),
      studentId: _str(json['student_id']),
      teacherId: _str(json['teacher_id']),
      departmentId: _str(json['department_id']),
      departmentName: _str(department['name']),
      semesterId: _str(json['current_semester_id']),
      semesterName: _str(semester['name']),
      sessionLabel: _str(json['session_label']),
      email: _str(json['email']),
      phone: _str(json['phone']),
      deviceStatus: DeviceStatus.parse(_str(device['status'])),
      locationConsentAt: _date(json['location_consent_at']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'role': role.value,
    'status': status.value,
    'full_name': fullName,
    'full_name_bn': fullNameBn,
    'student_id': studentId,
    'teacher_id': teacherId,
    'department_id': departmentId,
    'current_semester_id': semesterId,
    'session_label': sessionLabel,
    'email': email,
    'phone': phone,
  };
}

class Building {
  const Building({
    required this.id,
    required this.name,
    required this.code,
    required this.latitude,
    required this.longitude,
    this.geofenceRadiusM = 120,
    this.address = '',
    this.placeId = '',
  });

  final String id;
  final String name;
  final String code;
  final double latitude;
  final double longitude;
  final double geofenceRadiusM;
  final String address;
  final String placeId;

  factory Building.fromJson(Map<String, dynamic> json) => Building(
    id: _str(json['id']),
    name: _str(json['name']),
    code: _str(json['code']),
    latitude: _double(json['latitude']),
    longitude: _double(json['longitude']),
    geofenceRadiusM: _double(json['geofence_radius_m'], 120),
    address: _str(json['address']),
    placeId: _str(json['place_id']),
  );
}

class PlaceSearchResult {
  const PlaceSearchResult({
    required this.name,
    required this.address,
    required this.placeId,
    required this.latitude,
    required this.longitude,
  });

  final String name;
  final String address;
  final String placeId;
  final double latitude;
  final double longitude;

  factory PlaceSearchResult.fromJson(Map<String, dynamic> json) =>
      PlaceSearchResult(
        name: _str(json['name']),
        address: _str(json['address']),
        placeId: _str(json['place_id']),
        latitude: _double(json['latitude']),
        longitude: _double(json['longitude']),
      );
}

class FloorCorridor {
  const FloorCorridor({
    required this.id,
    required this.label,
    required this.x,
    required this.y,
    required this.width,
    required this.length,
  });

  final String id;
  final String label;
  final double x;
  final double y;
  final double width;
  final double length;

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'x': x,
    'y': y,
    'width': width,
    'length': length,
  };

  factory FloorCorridor.fromJson(Map<String, dynamic> json) => FloorCorridor(
    id: _str(json['id']),
    label: _str(json['label'], 'Corridor'),
    x: _double(json['x']),
    y: _double(json['y']),
    width: _double(json['width'], 10),
    length: _double(json['length'], 3),
  );
}

class Floor {
  const Floor({
    required this.id,
    required this.buildingId,
    required this.floorNumber,
    required this.name,
    this.widthM = 40,
    this.lengthM = 30,
    this.elevationM = 0,
    this.corridors = const [],
  });

  final String id;
  final String buildingId;
  final int floorNumber;
  final String name;
  final double widthM;
  final double lengthM;
  final double elevationM;
  final List<FloorCorridor> corridors;

  factory Floor.fromJson(Map<String, dynamic> json) => Floor(
    id: _str(json['id']),
    buildingId: _str(json['building_id']),
    floorNumber: _int(json['floor_number'], 1),
    name: _str(json['name'], 'Floor ${_int(json['floor_number'], 1)}'),
    widthM: _double(json['width_m'], 40),
    lengthM: _double(json['length_m'], 30),
    elevationM: _double(json['elevation_m'], 0),
    corridors: (json['corridors'] as List? ?? const [])
        .map((c) => FloorCorridor.fromJson(_map(c)))
        .toList(),
  );
}

class RoomPoint {
  const RoomPoint({required this.x, required this.y});

  final double x;
  final double y;

  Map<String, dynamic> toJson() => {'x': x, 'y': y};

  factory RoomPoint.fromJson(Map<String, dynamic> json) =>
      RoomPoint(x: _double(json['x']), y: _double(json['y']));
}

class Room {
  const Room({
    required this.id,
    required this.buildingId,
    required this.floorId,
    required this.code,
    required this.name,
    this.buildingName = '',
    this.floorName = '',
    this.centerLat = 0,
    this.centerLon = 0,
    this.widthM = 8,
    this.lengthM = 10,
    this.heightM = 3.2,
    this.originXM = 2,
    this.originYM = 2,
    this.rotationDeg = 0,
    this.boundaryType = RoomBoundaryType.rectangle,
    this.boundaryPoints = const [],
    this.positioningMode = 'auto',
    this.minConfidenceScore = 0.65,
    this.attendanceThreshold = 75,
    this.isActive = true,
  });

  final String id;
  final String buildingId;
  final String floorId;
  final String buildingName;
  final String floorName;
  final String code;
  final String name;
  final double centerLat;
  final double centerLon;
  final double widthM;
  final double lengthM;
  final double heightM;
  final double originXM;
  final double originYM;
  final double rotationDeg;
  final RoomBoundaryType boundaryType;
  final List<RoomPoint> boundaryPoints;
  final String positioningMode;
  final double minConfidenceScore;
  final int attendanceThreshold;
  final bool isActive;

  String get displayLabel =>
      code.toLowerCase().startsWith('room') ? code : 'Room $code';

  List<RoomPoint> effectivePolygon() {
    if (boundaryType == RoomBoundaryType.polygon &&
        boundaryPoints.length >= 3) {
      return boundaryPoints;
    }
    final cx = originXM + widthM / 2;
    final cy = originYM + lengthM / 2;
    final rad = rotationDeg * math.pi / 180.0;
    final cosA = math.cos(rad);
    final sinA = math.sin(rad);
    final localCorners = [
      RoomPoint(x: -widthM / 2, y: -lengthM / 2),
      RoomPoint(x: widthM / 2, y: -lengthM / 2),
      RoomPoint(x: widthM / 2, y: lengthM / 2),
      RoomPoint(x: -widthM / 2, y: lengthM / 2),
    ];
    return localCorners
        .map(
          (p) => RoomPoint(
            x: cx + p.x * cosA - p.y * sinA,
            y: cy + p.x * sinA + p.y * cosA,
          ),
        )
        .toList();
  }

  Room copyWith({
    String? code,
    String? name,
    double? centerLat,
    double? centerLon,
    double? widthM,
    double? lengthM,
    double? heightM,
    double? originXM,
    double? originYM,
    double? rotationDeg,
    RoomBoundaryType? boundaryType,
    List<RoomPoint>? boundaryPoints,
    String? positioningMode,
    double? minConfidenceScore,
    int? attendanceThreshold,
  }) {
    return Room(
      id: id,
      buildingId: buildingId,
      floorId: floorId,
      buildingName: buildingName,
      floorName: floorName,
      code: code ?? this.code,
      name: name ?? this.name,
      centerLat: centerLat ?? this.centerLat,
      centerLon: centerLon ?? this.centerLon,
      widthM: widthM ?? this.widthM,
      lengthM: lengthM ?? this.lengthM,
      heightM: heightM ?? this.heightM,
      originXM: originXM ?? this.originXM,
      originYM: originYM ?? this.originYM,
      rotationDeg: rotationDeg ?? this.rotationDeg,
      boundaryType: boundaryType ?? this.boundaryType,
      boundaryPoints: boundaryPoints ?? this.boundaryPoints,
      positioningMode: positioningMode ?? this.positioningMode,
      minConfidenceScore: minConfidenceScore ?? this.minConfidenceScore,
      attendanceThreshold: attendanceThreshold ?? this.attendanceThreshold,
      isActive: isActive,
    );
  }

  factory Room.fromJson(Map<String, dynamic> json) {
    final building = _map(json['buildings']);
    final floor = _map(json['floors']);
    final rawPoints = json['boundary_points'] as List? ?? const [];
    return Room(
      id: _str(json['id']),
      buildingId: _str(json['building_id']),
      floorId: _str(json['floor_id']),
      buildingName: _str(building['name']),
      floorName: _str(floor['name']),
      code: _str(json['code']),
      name: _str(json['name']),
      centerLat: _double(json['center_lat']),
      centerLon: _double(json['center_lon']),
      widthM: _double(json['width_m'], 8),
      lengthM: _double(json['length_m'], 10),
      heightM: _double(json['height_m'], 3.2),
      originXM: _double(json['origin_x_m'], 2),
      originYM: _double(json['origin_y_m'], 2),
      rotationDeg: _double(json['rotation_deg']),
      boundaryType: RoomBoundaryType.parse(_str(json['boundary_type'])),
      boundaryPoints: rawPoints
          .map((item) => RoomPoint.fromJson(_map(item)))
          .toList(),
      positioningMode: _str(json['positioning_mode'], 'auto'),
      minConfidenceScore: _double(json['min_confidence_score'], 0.65),
      attendanceThreshold: _int(json['attendance_threshold'], 75),
      isActive: _bool(json['is_active'], true),
    );
  }
}

class RoomAccessPoint {
  const RoomAccessPoint({
    required this.id,
    required this.buildingId,
    required this.floorId,
    this.roomId,
    required this.bssid,
    this.ssid = '',
    this.posXM = 0,
    this.posYM = 0,
    this.posZM = 2.5,
    this.supportsRtt = false,
  });

  final String id;
  final String buildingId;
  final String floorId;
  final String? roomId;
  final String bssid;
  final String ssid;
  final double posXM;
  final double posYM;
  final double posZM;
  final bool supportsRtt;

  factory RoomAccessPoint.fromJson(Map<String, dynamic> json) =>
      RoomAccessPoint(
        id: _str(json['id']),
        buildingId: _str(json['building_id']),
        floorId: _str(json['floor_id']),
        roomId: json['room_id']?.toString(),
        bssid: _str(json['bssid']).toLowerCase(),
        ssid: _str(json['ssid']),
        posXM: _double(json['pos_x_m']),
        posYM: _double(json['pos_y_m']),
        posZM: _double(json['pos_z_m'], 2.5),
        supportsRtt: _bool(json['supports_rtt']),
      );
}

class WifiSignalSample {
  const WifiSignalSample({
    required this.bssid,
    required this.rssi,
    this.ssid = '',
    this.frequencyMhz = 2412,
    this.is80211mcResponder = false,
    this.rttDistanceMm,
    this.rttStdDevMm,
  });

  final String bssid;
  final int rssi;
  final String ssid;
  final int frequencyMhz;
  final bool is80211mcResponder;
  final int? rttDistanceMm;
  final int? rttStdDevMm;

  Map<String, dynamic> toJson() => {
    'bssid': bssid.toLowerCase(),
    'rssi': rssi,
    'ssid': ssid,
    'frequency_mhz': frequencyMhz,
    'is_80211mc_responder': is80211mcResponder,
    if (rttDistanceMm != null) 'rtt_distance_mm': rttDistanceMm,
    if (rttStdDevMm != null) 'rtt_std_dev_mm': rttStdDevMm,
  };

  factory WifiSignalSample.fromJson(Map<String, dynamic> json) =>
      WifiSignalSample(
        bssid: _str(json['bssid']).toLowerCase(),
        rssi: _int(json['rssi'], -95),
        ssid: _str(json['ssid']),
        frequencyMhz: _int(json['frequency_mhz'], 2412),
        is80211mcResponder: _bool(json['is_80211mc_responder']),
        rttDistanceMm: json['rtt_distance_mm'] == null
            ? null
            : _int(json['rtt_distance_mm']),
        rttStdDevMm: json['rtt_std_dev_mm'] == null
            ? null
            : _int(json['rtt_std_dev_mm']),
      );
}

class RoomWifiFingerprint {
  const RoomWifiFingerprint({
    required this.id,
    required this.roomId,
    required this.samples,
    this.deviceModel = '',
    required this.createdAt,
  });

  final String id;
  final String roomId;
  final List<WifiSignalSample> samples;
  final String deviceModel;
  final DateTime createdAt;

  factory RoomWifiFingerprint.fromJson(Map<String, dynamic> json) {
    final rawSamples = json['samples'] as List? ?? const [];
    return RoomWifiFingerprint(
      id: _str(json['id']),
      roomId: _str(json['room_id']),
      samples: rawSamples
          .map((item) => WifiSignalSample.fromJson(_map(item)))
          .toList(),
      deviceModel: _str(json['device_model']),
      createdAt: _date(json['created_at']) ?? DateTime.now(),
    );
  }
}

class RoomAssignment {
  const RoomAssignment({
    required this.id,
    required this.roomId,
    required this.userId,
    required this.role,
    this.userName = '',
    this.identifier = '',
  });

  final String id;
  final String roomId;
  final String userId;
  final UserRole role;
  final String userName;
  final String identifier;

  factory RoomAssignment.fromJson(Map<String, dynamic> json) {
    final user = _map(json['users']);
    final studentId = _str(user['student_id']);
    final teacherId = _str(user['teacher_id']);
    return RoomAssignment(
      id: _str(json['id']),
      roomId: _str(json['room_id']),
      userId: _str(json['user_id']),
      role: UserRole.parse(_str(json['assignment_role'], 'student')),
      userName: _str(user['full_name']),
      identifier: studentId.isNotEmpty ? studentId : teacherId,
    );
  }
}

class HardwareCapabilities {
  const HardwareCapabilities({
    required this.platform,
    required this.wifiSupported,
    required this.wifiEnabled,
    required this.rttSupported,
    required this.locationSupported,
    required this.locationEnabled,
    required this.locationPermissionGranted,
    required this.nearbyWifiPermissionGranted,
    this.bluetoothScanPermissionGranted = true,
    required this.barometerSupported,
    this.limitationReason = '',
  });

  final String platform;
  final bool wifiSupported;
  final bool wifiEnabled;
  final bool rttSupported;
  final bool locationSupported;
  final bool locationEnabled;
  final bool locationPermissionGranted;
  final bool nearbyWifiPermissionGranted;
  final bool bluetoothScanPermissionGranted;
  final bool barometerSupported;
  final String limitationReason;

  factory HardwareCapabilities.fromJson(Map<String, dynamic> json) =>
      HardwareCapabilities(
        platform: _str(json['platform'], 'unknown'),
        wifiSupported: _bool(json['wifi_supported']),
        wifiEnabled: _bool(json['wifi_enabled']),
        rttSupported: _bool(json['rtt_supported']),
        locationSupported: _bool(json['location_supported']),
        locationEnabled: _bool(json['location_enabled']),
        locationPermissionGranted: _bool(json['location_permission_granted']),
        nearbyWifiPermissionGranted: _bool(
          json['nearby_wifi_permission_granted'],
        ),
        bluetoothScanPermissionGranted:
            json['bluetooth_scan_permission_granted'] == null
                ? true
                : _bool(json['bluetooth_scan_permission_granted']),
        barometerSupported: _bool(json['barometer_supported']),
        limitationReason: _str(json['limitation_reason']),
      );
}

class IndoorProbePayload {
  const IndoorProbePayload({
    required this.capturedAt,
    this.latitude,
    this.longitude,
    this.gpsAccuracyM,
    this.isMockLocation = false,
    this.pressureHpa,
    this.connectedBssid = '',
    this.connectedSsid = '',
    this.connectedRssi,
    this.wifiSamples = const [],
    this.bleRssi,
    this.bleBeaconId,
    this.deviceRssi = const [],
    this.limitationNote = '',
  });

  final DateTime capturedAt;
  final double? latitude;
  final double? longitude;
  final double? gpsAccuracyM;
  final bool isMockLocation;
  final double? pressureHpa;
  final String connectedBssid;
  final String connectedSsid;
  final int? connectedRssi;
  final List<WifiSignalSample> wifiSamples;
  final int? bleRssi;
  final String? bleBeaconId;
  final List<Map<String, dynamic>> deviceRssi;
  final String limitationNote;

  Map<String, dynamic> toJson() => {
    'captured_at': capturedAt.toIso8601String(),
    if (latitude != null) 'latitude': latitude,
    if (longitude != null) 'longitude': longitude,
    if (gpsAccuracyM != null) 'gps_accuracy_m': gpsAccuracyM,
    'is_mock_location': isMockLocation,
    if (pressureHpa != null) 'pressure_hpa': pressureHpa,
    'connected_bssid': connectedBssid,
    'connected_ssid': connectedSsid,
    if (connectedRssi != null) 'connected_rssi': connectedRssi,
    'wifi_samples': wifiSamples.map((s) => s.toJson()).toList(),
    if (bleRssi != null) 'ble_rssi': bleRssi,
    if (bleBeaconId != null && bleBeaconId!.isNotEmpty)
      'ble_beacon_id': bleBeaconId,
    if (deviceRssi.isNotEmpty) 'device_rssi': deviceRssi,
    'limitation_note': limitationNote,
  };

  factory IndoorProbePayload.fromJson(Map<String, dynamic> json) =>
      IndoorProbePayload(
        capturedAt: _date(json['captured_at']) ?? DateTime.now(),
        latitude: json['latitude'] == null ? null : _double(json['latitude']),
        longitude: json['longitude'] == null
            ? null
            : _double(json['longitude']),
        gpsAccuracyM: json['gps_accuracy_m'] == null
            ? null
            : _double(json['gps_accuracy_m']),
        isMockLocation: json['is_mock_location'] == true,
        pressureHpa: json['pressure_hpa'] == null
            ? null
            : _double(json['pressure_hpa']),
        connectedBssid: _str(json['connected_bssid']),
        connectedSsid: _str(json['connected_ssid']),
        connectedRssi: json['connected_rssi'] == null
            ? null
            : _int(json['connected_rssi']),
        wifiSamples: (json['wifi_samples'] as List? ?? const [])
            .map((e) => WifiSignalSample.fromJson(_map(e)))
            .toList(),
        bleRssi: json['ble_rssi'] == null ? null : _int(json['ble_rssi']),
        bleBeaconId: json['ble_beacon_id']?.toString(),
        deviceRssi: (json['device_rssi'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(),
        limitationNote: _str(json['limitation_note']),
      );
}

class Course {
  const Course({
    required this.id,
    required this.teacherId,
    required this.code,
    required this.title,
    required this.departmentId,
    required this.semesterId,
    required this.termId,
    required this.section,
    required this.room,
    this.roomId,
    required this.schedule,
    required this.studentCount,
    this.teacherName = '',
    this.departmentName = '',
    this.semesterName = '',
    this.termName = '',
    this.isActive = true,
  });

  final String id;
  final String teacherId;
  final String code;
  final String title;
  final String departmentId;
  final String semesterId;
  final String termId;
  final String section;
  final String room;
  final String? roomId;
  final String schedule;
  final int studentCount;
  final String teacherName;
  final String departmentName;
  final String semesterName;
  final String termName;
  final bool isActive;

  factory Course.fromJson(Map<String, dynamic> json) {
    final department = _map(json['departments']);
    final semester = _map(json['semesters']);
    final term = _map(json['academic_terms']);
    return Course(
      id: _str(json['id']),
      teacherId: _str(json['teacher_id']),
      code: _str(json['code']),
      title: _str(json['title']),
      departmentId: _str(json['department_id']),
      semesterId: _str(json['semester_id']),
      termId: _str(json['term_id']),
      section: _str(json['section'], 'A'),
      room: _str(json['room']),
      roomId: json['room_id']?.toString(),
      schedule: _str(json['schedule']),
      studentCount: _int(json['student_count']),
      teacherName: _str(_map(json['users'])['full_name']),
      departmentName: _str(department['name']),
      semesterName: _str(semester['name']),
      termName: _str(term['name']),
      isActive: json['is_active'] != false,
    );
  }
}

class ClassSession {
  const ClassSession({
    required this.id,
    required this.courseId,
    required this.teacherId,
    required this.shortId,
    required this.startsAt,
    this.endsAt,
    this.closedAt,
    this.finalizedAt,
    required this.status,
    this.roomId,
    this.roomCode = '',
    this.courseCode = '',
    this.courseTitle = '',
    this.presentCount = 0,
    this.absentCount = 0,
    this.enrolledCount = 0,
    this.anchorLat,
    this.anchorLon,
    this.anchorAccuracyM,
    this.zoneSize,
    this.zoneRadiusM,
    this.anchorUpdatedAt,
    this.bleBeaconId,
  });

  final String id;
  final String courseId;
  final String teacherId;
  final int shortId;
  final DateTime startsAt;
  final DateTime? endsAt;
  final DateTime? closedAt;
  final DateTime? finalizedAt;
  final String status;
  final String? roomId;
  final String roomCode;
  final String courseCode;
  final String courseTitle;
  final int presentCount;
  final int absentCount;
  final int enrolledCount;
  final double? anchorLat;
  final double? anchorLon;
  final double? anchorAccuracyM;
  final ZoneSize? zoneSize;
  final double? zoneRadiusM;
  final DateTime? anchorUpdatedAt;
  final String? bleBeaconId;

  bool get isOpen => status.toLowerCase() == 'open';
  bool get isZoneSession =>
      zoneSize != null || (anchorLat != null && anchorLon != null);

  factory ClassSession.fromJson(Map<String, dynamic> json) {
    final course = _map(json['courses']);
    return ClassSession(
      id: _str(json['id']),
      courseId: _str(json['course_id']),
      teacherId: _str(json['teacher_id']),
      shortId: _int(json['short_id']),
      startsAt: _date(json['starts_at']) ?? DateTime.now(),
      endsAt: _date(json['ends_at']),
      closedAt: _date(json['closed_at']),
      finalizedAt: _date(json['finalized_at']),
      status: _str(json['status'], 'open'),
      roomId: json['room_id']?.toString(),
      roomCode: _str(course['room']),
      courseCode: _str(course['code']),
      courseTitle: _str(course['title']),
      presentCount: _int(json['present_count']),
      absentCount: _int(json['absent_count']),
      enrolledCount: _int(json['enrolled_count']),
      anchorLat: json['anchor_lat'] == null ? null : _double(json['anchor_lat']),
      anchorLon: json['anchor_lon'] == null ? null : _double(json['anchor_lon']),
      anchorAccuracyM: json['anchor_accuracy_m'] == null
          ? null
          : _double(json['anchor_accuracy_m']),
      zoneSize: json['zone_size'] == null
          ? null
          : ZoneSize.parse(json['zone_size']?.toString()),
      zoneRadiusM: json['zone_radius_m'] == null
          ? null
          : _double(json['zone_radius_m']),
      anchorUpdatedAt: _date(json['anchor_updated_at']),
      bleBeaconId: json['ble_beacon_id']?.toString(),
    );
  }
}

class AttendanceRecord {
  const AttendanceRecord({
    required this.id,
    required this.sessionId,
    required this.studentId,
    required this.status,
    required this.markedAt,
    this.studentName = '',
    this.studentCode = '',
    this.method = 'indoor_location',
    this.isManual = false,
    this.overrideReason = '',
  });

  final String id;
  final String sessionId;
  final String studentId;
  final AttendanceStatus status;
  final DateTime markedAt;
  final String studentName;
  final String studentCode;
  final String method;
  final bool isManual;
  final String overrideReason;

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) {
    final user = _map(json['users']);
    return AttendanceRecord(
      id: _str(json['id']),
      sessionId: _str(json['session_id']),
      studentId: _str(json['student_id']),
      status:
          AttendanceStatus.parse(_str(json['status'])) ??
          AttendanceStatus.absent,
      markedAt: _date(json['marked_at']) ?? DateTime.now(),
      studentName: _str(user['full_name']),
      studentCode: _str(user['student_id']),
      method: _str(json['method'], 'indoor_location'),
      isManual: json['is_manual'] == true,
      overrideReason: _str(json['override_reason']),
    );
  }
}

class RosterEntry {
  const RosterEntry({
    required this.studentId,
    required this.studentCode,
    required this.name,
    this.status,
    this.markedAt,
    this.detectedAt,
    this.method = '',
    this.presenceState = DevicePresenceState.offline,
    this.positioningMethod = '',
    this.confidenceScore = 0,
    this.teacherDecision = 'pending',
    this.isDeviceBound = false,
    this.detectedRoomId = '',
    this.detectedRoomLabel = '',
    this.computedXM,
    this.computedYM,
  });

  final String studentId;
  final String studentCode;
  final String name;
  final AttendanceStatus? status;
  final DateTime? markedAt;
  final DateTime? detectedAt;
  final String method;
  final DevicePresenceState presenceState;
  final String positioningMethod;
  final double confidenceScore;
  final String teacherDecision;
  final bool isDeviceBound;
  final String detectedRoomId;
  final String detectedRoomLabel;
  final double? computedXM;
  final double? computedYM;

  bool get isInsideSelectedRoom =>
      presenceState == DevicePresenceState.detected;
  bool get isInOtherRoom => !isInsideSelectedRoom && detectedRoomId.isNotEmpty;
  bool get isOutsidePerimeter =>
      !isInsideSelectedRoom &&
      !isInOtherRoom &&
      presenceState == DevicePresenceState.undetected;
  bool get isUnknownOrOffline =>
      !isInsideSelectedRoom && !isInOtherRoom && !isOutsidePerimeter;

  factory RosterEntry.fromJson(Map<String, dynamic> json) => RosterEntry(
    studentId: _str(json['student_id']),
    studentCode: _str(json['student_code']),
    name: _str(json['full_name']),
    status: AttendanceStatus.parse(_str(json['status'])),
    markedAt: _date(json['marked_at']),
    detectedAt: _date(json['detected_at']),
    method: _str(json['method']),
    presenceState: DevicePresenceState.parse(_str(json['presence_state'])),
    positioningMethod: _str(json['positioning_method']),
    confidenceScore: _double(json['confidence_score']),
    teacherDecision: _str(json['teacher_decision'], 'pending'),
    isDeviceBound: _bool(json['is_device_bound']),
    detectedRoomId: _str(json['detected_room_id']),
    detectedRoomLabel: _str(json['detected_room_label']),
    computedXM: json['computed_x_m'] == null
        ? null
        : _double(json['computed_x_m']),
    computedYM: json['computed_y_m'] == null
        ? null
        : _double(json['computed_y_m']),
  );
}

class LiveRoster {
  const LiveRoster({
    required this.session,
    required this.entries,
    required this.presentCount,
    required this.absentCount,
    this.detectedCount = 0,
    this.uncertainCount = 0,
    this.undetectedCount = 0,
    this.offlineCount = 0,
    this.lastUpdatedAt,
  });

  final ClassSession session;
  final List<RosterEntry> entries;
  final int presentCount;
  final int absentCount;
  final int detectedCount;
  final int uncertainCount;
  final int undetectedCount;
  final int offlineCount;
  final DateTime? lastUpdatedAt;

  int get insideCount => detectedCount;
  int get outsideOrUnknownCount => uncertainCount + undetectedCount + offlineCount;

  factory LiveRoster.fromJson(Map<String, dynamic> json) {
    final session = _map(json['session']);
    final entries = (json['entries'] as List? ?? const [])
        .map((item) => RosterEntry.fromJson(_map(item)))
        .toList();
    return LiveRoster(
      session: ClassSession.fromJson(session),
      entries: entries,
      presentCount: _int(json['present_count']),
      absentCount: _int(json['absent_count']),
      detectedCount: _int(json['detected_count']),
      uncertainCount: _int(json['uncertain_count']),
      undetectedCount: _int(json['undetected_count']),
      offlineCount: _int(json['offline_count']),
      lastUpdatedAt: DateTime.now(),
    );
  }
}

class SheetSession {
  const SheetSession({
    required this.id,
    required this.startsAt,
    required this.status,
    required this.shortId,
  });

  final String id;
  final DateTime startsAt;
  final String status;
  final int shortId;

  factory SheetSession.fromJson(Map<String, dynamic> json) => SheetSession(
    id: _str(json['id']),
    startsAt: _date(json['starts_at']) ?? DateTime.now(),
    status: _str(json['status'], 'open'),
    shortId: _int(json['short_id']),
  );
}

class SheetRow {
  const SheetRow({
    required this.studentId,
    required this.studentCode,
    required this.name,
    required this.statuses,
    required this.presentCount,
    required this.absentCount,
    required this.percentage,
    required this.atRisk,
  });

  final String studentId;
  final String studentCode;
  final String name;
  final Map<String, AttendanceStatus?> statuses;
  final int presentCount;
  final int absentCount;
  final double percentage;
  final bool atRisk;

  int get totalSessions => presentCount + absentCount;

  factory SheetRow.fromJson(Map<String, dynamic> json) {
    final rawStatuses = _map(json['statuses']);
    final statuses = <String, AttendanceStatus?>{};
    rawStatuses.forEach((key, value) {
      statuses[key] = AttendanceStatus.parse(value?.toString());
    });
    return SheetRow(
      studentId: _str(json['student_id']),
      studentCode: _str(json['student_code']),
      name: _str(json['full_name']),
      statuses: statuses,
      presentCount: _int(json['present_count']),
      absentCount: _int(json['absent_count']),
      percentage: _double(json['percentage']),
      atRisk: json['at_risk'] == true,
    );
  }
}

class AttendanceSheet {
  const AttendanceSheet({
    required this.course,
    required this.sessions,
    required this.rows,
    required this.threshold,
  });

  final Course course;
  final List<SheetSession> sessions;
  final List<SheetRow> rows;
  final int threshold;

  factory AttendanceSheet.fromJson(Map<String, dynamic> json) {
    return AttendanceSheet(
      course: Course.fromJson(_map(json['course'])),
      sessions: (json['sessions'] as List? ?? const [])
          .map((item) => SheetSession.fromJson(_map(item)))
          .toList(),
      rows: (json['rows'] as List? ?? const [])
          .map((item) => SheetRow.fromJson(_map(item)))
          .toList(),
      threshold: _int(json['threshold'], 75),
    );
  }
}

class OpenSession {
  const OpenSession({required this.session, required this.course, this.room});

  final ClassSession session;
  final Course course;
  final Room? room;

  factory OpenSession.fromJson(Map<String, dynamic> json) => OpenSession(
    session: ClassSession.fromJson(_map(json['session'])),
    course: Course.fromJson(_map(json['course'])),
    room: json['room'] == null ? null : Room.fromJson(_map(json['room'])),
  );
}

class PendingProof {
  const PendingProof({
    required this.id,
    required this.sessionId,
    required this.roomId,
    required this.presenceState,
    required this.positioningMethod,
    required this.confidenceScore,
    this.computedXM,
    this.computedYM,
    this.distanceFromRoomM,
    this.signalSummary = const {},
    required this.deviceSignature,
    required this.createdAt,
    this.attempts = 0,
    this.lastError = '',
    this.rawPayload,
    this.integrityToken,
  });

  final String id;
  final String sessionId;
  final String roomId;
  final DevicePresenceState presenceState;
  final String positioningMethod;
  final double confidenceScore;
  final double? computedXM;
  final double? computedYM;
  final double? distanceFromRoomM;
  final Map<String, dynamic> signalSummary;
  final String deviceSignature;
  final DateTime createdAt;
  final int attempts;
  final String lastError;
  final Map<String, dynamic>? rawPayload;
  final String? integrityToken;

  bool get isRawProbe => rawPayload != null;

  PendingProof copyWith({int? attempts, String? lastError}) => PendingProof(
    id: id,
    sessionId: sessionId,
    roomId: roomId,
    presenceState: presenceState,
    positioningMethod: positioningMethod,
    confidenceScore: confidenceScore,
    computedXM: computedXM,
    computedYM: computedYM,
    distanceFromRoomM: distanceFromRoomM,
    signalSummary: signalSummary,
    deviceSignature: deviceSignature,
    createdAt: createdAt,
    attempts: attempts ?? this.attempts,
    lastError: lastError ?? this.lastError,
    rawPayload: rawPayload,
    integrityToken: integrityToken,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'session_id': sessionId,
    'room_id': roomId,
    'presence_state': presenceState.value,
    'positioning_method': positioningMethod,
    'confidence_score': confidenceScore,
    if (computedXM != null) 'computed_x_m': computedXM,
    if (computedYM != null) 'computed_y_m': computedYM,
    if (distanceFromRoomM != null) 'distance_from_room_m': distanceFromRoomM,
    'signal_summary': signalSummary,
    'device_signature': deviceSignature,
    'created_at': createdAt.toIso8601String(),
    'attempts': attempts,
    'last_error': lastError,
    if (rawPayload != null) 'raw_payload': rawPayload,
    if (integrityToken != null) 'integrity_token': integrityToken,
  };

  factory PendingProof.fromJson(Map<String, dynamic> json) => PendingProof(
    id: _str(json['id']),
    sessionId: _str(json['session_id']),
    roomId: _str(json['room_id']),
    presenceState: DevicePresenceState.parse(_str(json['presence_state'])),
    positioningMethod: _str(json['positioning_method'], 'uncalibrated'),
    confidenceScore: _double(json['confidence_score']),
    computedXM: json['computed_x_m'] == null
        ? null
        : _double(json['computed_x_m']),
    computedYM: json['computed_y_m'] == null
        ? null
        : _double(json['computed_y_m']),
    distanceFromRoomM: json['distance_from_room_m'] == null
        ? null
        : _double(json['distance_from_room_m']),
    signalSummary: _map(json['signal_summary']),
    deviceSignature: _str(json['device_signature']),
    createdAt: _date(json['created_at']) ?? DateTime.now(),
    attempts: _int(json['attempts']),
    lastError: _str(json['last_error']),
    rawPayload: json['raw_payload'] is Map
        ? Map<String, dynamic>.from(json['raw_payload'] as Map)
        : null,
    integrityToken: json['integrity_token']?.toString(),
  );
}

class StudentOpenSession {
  const StudentOpenSession({
    required this.sessionId,
    required this.courseId,
    required this.courseCode,
    required this.courseTitle,
    required this.zoneSize,
    required this.anchorBleId,
    required this.startsAt,
    this.endsAt,
  });

  final String sessionId;
  final String courseId;
  final String courseCode;
  final String courseTitle;
  final ZoneSize zoneSize;
  final String anchorBleId;
  final DateTime startsAt;
  final DateTime? endsAt;

  bool get isExpired => endsAt != null && DateTime.now().isAfter(endsAt!);

  factory StudentOpenSession.fromJson(Map<String, dynamic> json) =>
      StudentOpenSession(
        sessionId: _str(json['session_id']),
        courseId: _str(json['course_id']),
        courseCode: _str(json['course_code']),
        courseTitle: _str(json['course_title']),
        zoneSize: ZoneSize.parse(_str(json['zone_size'], 'medium')),
        anchorBleId: _str(json['anchor_ble_id']),
        startsAt: _date(json['starts_at']) ?? DateTime.now(),
        endsAt: _date(json['ends_at']),
      );
}

class DeviceProfile {
  const DeviceProfile({
    required this.fingerprintHash,
    required this.platform,
    required this.model,
    required this.osVersion,
    required this.secret,
  });

  final String fingerprintHash;
  final String platform;
  final String model;
  final String osVersion;
  final String secret;

  Map<String, dynamic> toJson() => {
    'fingerprint_hash': fingerprintHash,
    'platform': platform,
    'model': model,
    'os_version': osVersion,
    'device_secret': secret,
  };
}

class RegistrationResult {
  const RegistrationResult({required this.status, required this.message});

  final AccountStatus status;
  final String message;

  factory RegistrationResult.fromJson(Map<String, dynamic> json) =>
      RegistrationResult(
        status: AccountStatus.parse(_str(json['status'])),
        message: _str(json['message']),
      );
}

class PresentResult {
  const PresentResult({
    required this.status,
    required this.message,
    this.presenceState = DevicePresenceState.uncertain,
    this.confidenceScore = 0,
    this.positioningMethod = 'uncalibrated',
    this.duplicate = false,
    this.queued = false,
  });

  final AttendanceStatus status;
  final String message;
  final DevicePresenceState presenceState;
  final double confidenceScore;
  final String positioningMethod;
  final bool duplicate;
  final bool queued;

  factory PresentResult.fromJson(Map<String, dynamic> json) => PresentResult(
    status:
        AttendanceStatus.parse(_str(json['status'])) ?? AttendanceStatus.absent,
    message: _str(json['message']),
    presenceState: DevicePresenceState.parse(_str(json['presence_state'])),
    confidenceScore: _double(json['confidence_score']),
    positioningMethod: _str(json['positioning_method'], 'uncalibrated'),
    duplicate: json['duplicate'] == true,
    queued: json['queued'] == true,
  );
}

class CsvImportResult {
  const CsvImportResult({
    required this.inserted,
    required this.updated,
    required this.skipped,
    required this.errors,
  });

  final int inserted;
  final int updated;
  final int skipped;
  final List<String> errors;

  factory CsvImportResult.fromJson(Map<String, dynamic> json) =>
      CsvImportResult(
        inserted: _int(json['inserted']),
        updated: _int(json['updated']),
        skipped: _int(json['skipped']),
        errors: (json['errors'] as List? ?? const [])
            .map((item) => item.toString())
            .toList(),
      );
}

class PromotionCandidate {
  const PromotionCandidate({
    required this.studentId,
    required this.name,
    required this.currentSemester,
  });

  final String studentId;
  final String name;
  final String currentSemester;

  factory PromotionCandidate.fromJson(Map<String, dynamic> json) =>
      PromotionCandidate(
        studentId: _str(json['student_id']),
        name: _str(json['full_name']),
        currentSemester: _str(json['current_semester']),
      );
}

class PromotionPreview {
  const PromotionPreview({required this.count, required this.items});

  final int count;
  final List<PromotionCandidate> items;

  factory PromotionPreview.fromJson(Map<String, dynamic> json) =>
      PromotionPreview(
        count: _int(json['count']),
        items: (json['items'] as List? ?? const [])
            .map((item) => PromotionCandidate.fromJson(_map(item)))
            .toList(),
      );
}

class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.action,
    required this.actorName,
    required this.details,
    required this.createdAt,
  });

  final String id;
  final String action;
  final String actorName;
  final String details;
  final DateTime createdAt;

  factory AuditEntry.fromJson(Map<String, dynamic> json) {
    final actor = _map(json['users']);
    final details = json['details'];
    return AuditEntry(
      id: _str(json['id']),
      action: _str(json['action']),
      actorName: _str(actor['full_name'], 'System'),
      details: details is String ? details : jsonEncode(details ?? {}),
      createdAt: _date(json['created_at']) ?? DateTime.now(),
    );
  }
}

class DeviceRequest {
  const DeviceRequest({
    required this.id,
    required this.userId,
    required this.userName,
    required this.studentId,
    required this.fingerprintHash,
    required this.platform,
    required this.model,
    required this.status,
    required this.requestedAt,
  });

  final String id;
  final String userId;
  final String userName;
  final String studentId;
  final String fingerprintHash;
  final String platform;
  final String model;
  final String status;
  final DateTime requestedAt;

  factory DeviceRequest.fromJson(Map<String, dynamic> json) {
    final user = _map(json['users']);
    return DeviceRequest(
      id: _str(json['id']),
      userId: _str(json['user_id']),
      userName: _str(user['full_name']),
      studentId: _str(user['student_id']),
      fingerprintHash: _str(json['fingerprint_hash']),
      platform: _str(json['platform']),
      model: _str(json['model']),
      status: _str(json['status']),
      requestedAt: _date(json['requested_at']) ?? DateTime.now(),
    );
  }
}

class IndoorLocationConfig {
  const IndoorLocationConfig({
    this.attendanceThreshold = 75,
    this.offlineGraceSeconds = 300,
    this.preferredMode = 'auto',
    this.minConfidenceScore = 0.65,
    this.rssiMatchToleranceDb = 12,
    this.requireBuildingGeofence = true,
    this.allowUncertainForReview = true,
  });

  final int attendanceThreshold;
  final int offlineGraceSeconds;
  final String preferredMode;
  final double minConfidenceScore;
  final int rssiMatchToleranceDb;
  final bool requireBuildingGeofence;
  final bool allowUncertainForReview;

  String get calculationRuleText =>
      'Score = (Present ÷ Total Sessions) × 100% · Target ≥ $attendanceThreshold%';

  factory IndoorLocationConfig.fromJson(Map<String, dynamic> json) =>
      IndoorLocationConfig(
        attendanceThreshold: _int(json['attendance_threshold'], 75),
        offlineGraceSeconds: _int(json['offline_grace_seconds'], 300),
        preferredMode: _str(json['preferred_mode'], 'auto'),
        minConfidenceScore: _double(json['min_confidence_score'], 0.65),
        rssiMatchToleranceDb: _int(json['rssi_match_tolerance_db'], 12),
        requireBuildingGeofence: _bool(json['require_building_geofence'], true),
        allowUncertainForReview: _bool(
          json['allow_uncertain_for_review'],
          true,
        ),
      );
}

class RegistrationOptions {
  const RegistrationOptions({
    required this.departments,
    required this.semesters,
    required this.terms,
  });

  final List<Department> departments;
  final List<Semester> semesters;
  final List<AcademicTerm> terms;
}

class StudentSessionStatus {
  const StudentSessionStatus({
    required this.sessionId,
    required this.startsAt,
    required this.status,
    this.method = '',
    this.appealReason,
  });

  final String sessionId;
  final DateTime startsAt;
  final AttendanceStatus? status;
  final String method;
  final String? appealReason;

  factory StudentSessionStatus.fromJson(Map<String, dynamic> json) =>
      StudentSessionStatus(
        sessionId: _str(json['session_id']),
        startsAt: _date(json['starts_at']) ?? DateTime.now(),
        status: AttendanceStatus.parse(_str(json['status'])),
        method: _str(json['method']),
        appealReason: json['appeal_reason']?.toString(),
      );
}

class AdminDashboardStats {
  const AdminDashboardStats({
    required this.pendingApprovals,
    this.pendingPhoneRequests = 0,
    required this.activeStudents,
    required this.teachers,
    required this.activeCourses,
    required this.todaySessions,
    required this.todayAttendancePct,
  });

  final int pendingApprovals;
  final int pendingPhoneRequests;
  final int activeStudents;
  final int teachers;
  final int activeCourses;
  final int todaySessions;
  final double todayAttendancePct;

  factory AdminDashboardStats.fromJson(Map<String, dynamic> json) =>
      AdminDashboardStats(
        pendingApprovals: _int(json['pending_approvals']),
        pendingPhoneRequests: _int(json['pending_phone_requests']),
        activeStudents: _int(json['active_students']),
        teachers: _int(json['teachers']),
        activeCourses: _int(json['active_courses']),
        todaySessions: _int(json['today_sessions']),
        todayAttendancePct: _double(json['today_attendance_pct']),
      );
}

class AppSettings {
  const AppSettings({
    this.attendanceThreshold = 75,
    this.defaultSessionMinutes = 50,
    this.offlineGraceSeconds = 300,
  });

  final int attendanceThreshold;
  final int defaultSessionMinutes;
  final int offlineGraceSeconds;

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
    attendanceThreshold: _int(json['attendance_threshold'], 75),
    defaultSessionMinutes: _int(json['default_session_minutes'], 50),
    offlineGraceSeconds: _int(json['offline_grace_seconds'], 300),
  );
}

class StudentLookupResult {
  const StudentLookupResult({
    required this.id,
    required this.fullName,
    required this.studentId,
    this.department = '',
    this.semester = '',
    this.status = 'active',
  });

  final String id;
  final String fullName;
  final String studentId;
  final String department;
  final String semester;
  final String status;

  factory StudentLookupResult.fromJson(Map<String, dynamic> json) =>
      StudentLookupResult(
        id: _str(json['id']),
        fullName: _str(json['full_name']),
        studentId: _str(json['student_id']),
        department: _str(json['department']),
        semester: _str(json['semester']),
        status: _str(json['status'], 'active'),
      );
}

class CourseEnrolledStudent {
  const CourseEnrolledStudent({
    required this.studentId,
    required this.studentCode,
    required this.fullName,
    this.department = '',
    this.semester = '',
    this.source = 'semester',
    required this.enrolledAt,
    this.totalSessions = 0,
    this.presentCount = 0,
    this.percentage = 0,
    this.hasAttendanceHistory = false,
    this.canRemove = false,
  });

  final String studentId;
  final String studentCode;
  final String fullName;
  final String department;
  final String semester;
  final String source; // 'semester' | 'manual'
  final DateTime enrolledAt;
  final int totalSessions;
  final int presentCount;
  final double percentage;
  final bool hasAttendanceHistory;
  final bool canRemove;

  bool get isManual => source == 'manual';

  factory CourseEnrolledStudent.fromJson(Map<String, dynamic> json) =>
      CourseEnrolledStudent(
        studentId: _str(json['student_id']),
        studentCode: _str(json['student_code']),
        fullName: _str(json['full_name']),
        department: _str(json['department']),
        semester: _str(json['semester']),
        source: _str(json['source'], 'semester'),
        enrolledAt: _date(json['enrolled_at']) ?? DateTime.now(),
        totalSessions: _int(json['total_sessions']),
        presentCount: _int(json['present_count']),
        percentage: _double(json['percentage']),
        hasAttendanceHistory: _bool(json['has_attendance_history']),
        canRemove: _bool(json['can_remove']),
      );
}

class TodayPresentRecord {
  const TodayPresentRecord({
    required this.sessionId,
    required this.courseId,
    required this.courseCode,
    required this.courseTitle,
    required this.markedAt,
    this.method = '',
  });

  final String sessionId;
  final String courseId;
  final String courseCode;
  final String courseTitle;
  final DateTime markedAt;
  final String method;
}

class StudentTodayItem {
  const StudentTodayItem({
    required this.sessionId,
    required this.courseId,
    required this.courseCode,
    required this.courseTitle,
    required this.startsAt,
    this.endsAt,
    required this.sessionStatus,
    this.studentStatus,
    this.markedAt,
    this.detected = false,
  });

  final String sessionId;
  final String courseId;
  final String courseCode;
  final String courseTitle;
  final DateTime startsAt;
  final DateTime? endsAt;
  final String sessionStatus;
  final AttendanceStatus? studentStatus;
  final DateTime? markedAt;
  final bool detected;

  bool get isOpen => sessionStatus.toLowerCase() == 'open';

  factory StudentTodayItem.fromJson(Map<String, dynamic> json) {
    final sessionStatus =
        _str(json['session_status'], 'closed').toLowerCase() == 'open'
        ? 'open'
        : 'closed';
    final rawStatus = json['student_status']?.toString().trim();
    AttendanceStatus? mappedStatus;
    if (rawStatus != null && rawStatus.isNotEmpty) {
      mappedStatus = rawStatus.toLowerCase() == 'present'
          ? AttendanceStatus.present
          : AttendanceStatus.absent;
    } else if (sessionStatus == 'closed') {
      mappedStatus = AttendanceStatus.absent;
    }
    return StudentTodayItem(
      sessionId: _str(json['session_id']),
      courseId: _str(json['course_id']),
      courseCode: _str(json['course_code']),
      courseTitle: _str(json['course_title']),
      startsAt: _date(json['starts_at']) ?? DateTime.now(),
      endsAt: _date(json['ends_at']),
      sessionStatus: sessionStatus,
      studentStatus: mappedStatus,
      markedAt: _date(json['marked_at']),
      detected: _bool(json['detected']),
    );
  }
}

class ZoneLayout {
  const ZoneLayout({
    required this.id,
    required this.name,
    this.widthM = 12.0,
    this.lengthM = 14.0,
  });

  final String id;
  final String name;
  final double widthM;
  final double lengthM;

  factory ZoneLayout.fromJson(Map<String, dynamic> json) => ZoneLayout(
    id: _str(json['id']),
    name: _str(json['name'], 'Default Zone'),
    widthM: _double(json['width_m'], 12.0),
    lengthM: _double(json['length_m'], 14.0),
  );

  Map<String, dynamic> toJson() => {
    if (id.isNotEmpty) 'id': id,
    'name': name,
    'width_m': widthM,
    'length_m': lengthM,
  };
}

class ZoneDevice {
  const ZoneDevice({
    required this.id,
    this.layoutId,
    required this.name,
    this.ipAddress = '',
    this.mac = '',
    this.kind = 'ble',
    this.xM = 0.0,
    this.yM = 0.0,
    this.txPowerDbm = -59.0,
    this.pathLossN = 2.4,
    this.lastSeenAt,
    this.isActive = true,
  });

  final String id;
  final String? layoutId;
  final String name;
  final String ipAddress;
  final String mac;
  final String kind; // 'ble' | 'wifi'
  final double xM;
  final double yM;
  final double txPowerDbm;
  final double pathLossN;
  final DateTime? lastSeenAt;
  final bool isActive;

  bool get isOnline {
    if (!isActive || lastSeenAt == null) return false;
    return DateTime.now().difference(lastSeenAt!).inMinutes < 5;
  }

  factory ZoneDevice.fromJson(Map<String, dynamic> json) => ZoneDevice(
    id: _str(json['id']),
    layoutId: json['layout_id']?.toString(),
    name: _str(json['name']),
    ipAddress: _str(json['ip_address']),
    mac: _str(json['mac']),
    kind: _str(json['kind'], 'ble'),
    xM: _double(json['x_m']),
    yM: _double(json['y_m']),
    txPowerDbm: _double(json['tx_power_dbm'], -59.0),
    pathLossN: _double(json['path_loss_n'], 2.4),
    lastSeenAt: _date(json['last_seen_at']),
    isActive: json['is_active'] != false,
  );
}

class CourseAttendanceSummary {
  const CourseAttendanceSummary({
    required this.course,
    required this.totalSessions,
    required this.presentCount,
    required this.absentCount,
    required this.percentage,
    required this.threshold,
    required this.sessions,
  });

  final Course course;
  final int totalSessions;
  final int presentCount;
  final int absentCount;
  final double percentage;
  final int threshold;
  final List<StudentSessionStatus> sessions;

  bool get atRisk => totalSessions > 0 && percentage < threshold;
  bool get examEligible => totalSessions == 0 || percentage >= threshold;

  static double overallPercentage(
    Iterable<CourseAttendanceSummary?> summaries,
  ) {
    final list = summaries.toList();
    if (list.isEmpty) return 0.0;
    final sum = list.fold<double>(0.0, (acc, s) => acc + (s?.percentage ?? 0.0));
    return sum / list.length;
  }

  /// How many upcoming classes the student can miss while staying >= threshold%.
  int get safeMissesRemaining {
    if (threshold <= 0) return 0;
    if (totalSessions == 0) return 0;
    // presentCount / (totalSessions + m) >= threshold / 100
    final maxTotal = (presentCount * 100) ~/ threshold;
    return math.max(0, maxTotal - totalSessions);
  }

  /// How many consecutive classes must be attended to reach >= threshold%.
  int get classesNeededForEligibility {
    if (examEligible || threshold >= 100) return 0;
    // (present + n) / (total + n) >= threshold / 100
    final num = threshold * totalSessions - 100 * presentCount;
    final den = 100 - threshold;
    return math.max(0, (num + den - 1) ~/ den);
  }

  factory CourseAttendanceSummary.fromJson(Map<String, dynamic> json) {
    return CourseAttendanceSummary(
      course: Course.fromJson(_map(json['course'])),
      totalSessions: _int(json['total_sessions']),
      presentCount: _int(json['present_count']),
      absentCount: _int(json['absent_count']),
      percentage: _double(json['percentage']),
      threshold: _int(json['threshold'], 75),
      sessions: (json['sessions'] as List? ?? const [])
          .map((item) => StudentSessionStatus.fromJson(_map(item)))
          .toList(),
    );
  }
}

extension CourseCopy on Course {
  Course withStudentCount(int count) => Course(
    id: id,
    teacherId: teacherId,
    code: code,
    title: title,
    departmentId: departmentId,
    semesterId: semesterId,
    termId: termId,
    section: section,
    room: room,
    roomId: roomId,
    schedule: schedule,
    studentCount: count,
    teacherName: teacherName,
    departmentName: departmentName,
    semesterName: semesterName,
    termName: termName,
    isActive: isActive,
  );
}

extension SessionCopy on ClassSession {
  ClassSession withStatus(
    String value, {
    DateTime? closedAt,
    DateTime? finalizedAt,
  }) => ClassSession(
    id: id,
    courseId: courseId,
    teacherId: teacherId,
    shortId: shortId,
    startsAt: startsAt,
    endsAt: endsAt,
    closedAt: closedAt ?? this.closedAt,
    finalizedAt: finalizedAt ?? this.finalizedAt,
    status: value,
    roomId: roomId,
    roomCode: roomCode,
    courseCode: courseCode,
    courseTitle: courseTitle,
    presentCount: presentCount,
    absentCount: absentCount,
    enrolledCount: enrolledCount,
    anchorLat: anchorLat,
    anchorLon: anchorLon,
    anchorAccuracyM: anchorAccuracyM,
    zoneSize: zoneSize,
    zoneRadiusM: zoneRadiusM,
    anchorUpdatedAt: anchorUpdatedAt,
    bleBeaconId: bleBeaconId,
  );
}
