import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/core/theme.dart';
import 'package:gstu_attendence/data/demo_repository.dart';
import 'package:gstu_attendence/models/domain.dart';
import 'package:gstu_attendence/screens/admin/admin_campus_location_screen.dart';
import 'package:gstu_attendence/screens/admin/admin_floor_plan_screen.dart';
import 'package:gstu_attendence/screens/admin/admin_home_screen.dart';
import 'package:gstu_attendence/screens/auth/login_screen.dart';
import 'package:gstu_attendence/screens/common/app_logo.dart';
import 'package:gstu_attendence/screens/student/student_home_screen.dart';
import 'package:gstu_attendence/screens/teacher/teacher_home_screen.dart';
import 'package:gstu_attendence/screens/teacher/teacher_session_screen.dart';
import 'package:gstu_attendence/services/app_state.dart';
import 'package:gstu_attendence/services/device_identity_service.dart';
import 'package:gstu_attendence/services/indoor_positioning_service.dart';
import 'package:gstu_attendence/services/integrity_service.dart';
import 'package:gstu_attendence/services/offline_queue.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDeviceIdentityService extends DeviceIdentityService {
  @override
  Future<String> getOrCreateSecret() async => 'test-device-secret';

  @override
  Future<DeviceProfile> profile() async => const DeviceProfile(
        fingerprintHash: 'test-fingerprint-hash',
        platform: 'android',
        model: 'Test Phone',
        osVersion: 'Android 14',
        secret: 'test-device-secret',
      );

  @override
  Future<String> sign(String payload) async => 'signed:$payload';

  @override
  Future<int?> androidSdkInt() async => 34;
}

Future<AppState> _createState(String identifier, String password) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final identity = _FakeDeviceIdentityService();
  final state = AppState(
    repository: DemoRepository(),
    identity: identity,
    integrity: IntegrityService(),
    offlineQueue: OfflineQueue(prefs),
    preferences: prefs,
    indoorPositioning: IndoorPositioningService(),
  );
  await state.initialize();
  await state.login(identifier: identifier, password: password);
  return state;
}

Widget _wrap(AppState state, Widget home) {
  return ChangeNotifierProvider.value(
    value: state,
    child: MaterialApp(theme: AppTheme.light, home: home),
  );
}

void main() {
  testWidgets('Admin panel has room management, no Settings, and Edit Profile', (
    tester,
  ) async {
    final state = await tester.runAsync(
      () => _createState('admin@smartattend.edu', 'admin123'),
    );
    await tester.pumpWidget(_wrap(state!, const AdminHomeScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsNothing);
    expect(find.textContaining('GSTU'), findsNothing);
    expect(find.text('Campus & Rooms'), findsWidgets);

    await tester.tap(find.text('Manage').last);
    await tester.pumpAndSettle();
    expect(find.text('Campus & Building Location'), findsOneWidget);
    expect(find.text('Indoor & Attendance Rules'), findsOneWidget);
    expect(find.text('Users & Roles'), findsOneWidget);

    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsNothing);
    expect(find.text('Edit Profile'), findsWidgets);
    expect(find.text('System Administrator'), findsWidgets);
  });

  testWidgets('Teacher panel has Take Attendance, Room blueprint, and Edit Profile', (
    tester,
  ) async {
    final state = await tester.runAsync(
      () => _createState('teacher@smartattend.edu', 'teacher123'),
    );
    await tester.pumpWidget(_wrap(state!, const TeacherHomeScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsNothing);
    expect(find.textContaining('GSTU'), findsNothing);
    expect(find.text('Take Attendance'), findsWidgets);

    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsNothing);
    expect(find.text('Edit Profile'), findsWidgets);
    expect(find.text('Dr. Mahmudur Rahman'), findsWidgets);
    expect(find.text('T-1001'), findsOneWidget);
  });

  testWidgets('Student panel has Check in, no Settings, and Edit Profile', (
    tester,
  ) async {
    final state = await tester.runAsync(
      () => _createState('2021001', 'student123'),
    );
    await tester.pumpWidget(_wrap(state!, const StudentHomeScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsNothing);
    expect(find.textContaining('GSTU'), findsNothing);
    expect(find.text('My courses'), findsWidgets);
    expect(find.text('Recent'), findsWidgets);
    expect(find.text('Check in'), findsWidgets);

    await tester.tap(find.text('Recent').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('1 present · 1 absent today'), findsOneWidget);

    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsNothing);
    expect(find.text('Edit Profile'), findsWidgets);
    expect(find.text('Ayesha Siddika'), findsWidgets);
    expect(find.text('2021001'), findsOneWidget);

    await tester.tap(find.text('Edit Profile').first);
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
  });

  testWidgets('Teacher room session displays room blueprint and Inside vs Outside separation', (
    tester,
  ) async {
    final state = await tester.runAsync(
      () => _createState('teacher@smartattend.edu', 'teacher123'),
    );
    final courses = await state!.repository.myCourses();
    final rooms = await state.repository.rooms();
    final course = courses.first;
    final room = rooms.first;

    await tester.pumpWidget(
      _wrap(
        state,
        TeacherSessionScreen(course: course, initialRoom: room),
      ),
    );
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.byType(Scrollable).evaluate().isNotEmpty) break;
    }

    expect(find.textContaining('Room 301'), findsWidgets);
    await tester.drag(find.byType(ListView), const Offset(0, -340));
    await tester.pump();
    expect(find.text('Attendance Window'), findsOneWidget);
    expect(find.text('Activate Attendance'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -250));
    await tester.pump();
    expect(find.text('Inside Room 301'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -350));
    await tester.pump();
    expect(find.text('Detected in Other Rooms'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pump();
    expect(find.text('Outside Room / Perimeter'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -250));
    await tester.pump();
    expect(find.text('Unknown / Position Unavailable'), findsOneWidget);
    expect(find.text('Late'), findsNothing);
    expect(find.textContaining('GSTU'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('Admin Campus & Building Location and Floor Plan Editor render interactively', (
    tester,
  ) async {
    final state = await tester.runAsync(
      () => _createState('admin@smartattend.edu', 'admin123'),
    );
    await tester.pumpWidget(_wrap(state!, const AdminCampusLocationScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Campus & Building Location'), findsOneWidget);
    expect(find.text('Saved Campus Buildings'), findsOneWidget);
    expect(find.textContaining('Location'), findsWidgets);

    final buildings = await tester.runAsync(
      () => state.repository.buildings(),
    );
    final floors = await tester.runAsync(
      () => state.repository.floors(buildings!.first.id),
    );
    await tester.pumpWidget(
      _wrap(
        state,
        AdminFloorPlanScreen(building: buildings!.first, floor: floors!.first),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add Room'), findsOneWidget);
    expect(find.text('Add Corridor'), findsOneWidget);
    expect(find.byIcon(Icons.zoom_in_rounded), findsOneWidget);
    expect(find.byIcon(Icons.zoom_out_rounded), findsOneWidget);
  });

  testWidgets('LoginScreen horizontally centers AppLogo on phone and tablet widths', (
    tester,
  ) async {
    final state = await tester.runAsync(
      () => _createState('admin@smartattend.edu', 'admin123'),
    );
    await state!.logout();

    for (final size in const [Size(360, 780), Size(800, 1024)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_wrap(state, const LoginScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Smart Attend'), findsOneWidget);
      final logoCenter = tester.getCenter(find.byType(AppLogo));
      expect(logoCenter.dx, closeTo(size.width / 2, 1.0));
    }
  });
}
