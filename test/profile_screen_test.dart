import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/core/theme.dart';
import 'package:gstu_attendence/data/demo_repository.dart';
import 'package:gstu_attendence/models/domain.dart';
import 'package:gstu_attendence/screens/common/profile_screen.dart';
import 'package:gstu_attendence/services/app_state.dart';
import 'package:gstu_attendence/services/device_identity_service.dart';
import 'package:gstu_attendence/services/indoor_positioning_service.dart';
import 'package:gstu_attendence/services/integrity_service.dart';
import 'package:gstu_attendence/services/offline_queue.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDeviceIdentity extends DeviceIdentityService {
  @override
  Future<String> getOrCreateSecret() async => 'test-secret';

  @override
  Future<DeviceProfile> profile() async => const DeviceProfile(
        fingerprintHash: 'test-fp',
        platform: 'android',
        model: 'Test Phone',
        osVersion: 'Android 14',
        secret: 'test-secret',
      );
}

Future<AppState> _createState(String identifier, String password) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final state = AppState(
    repository: DemoRepository(),
    identity: _FakeDeviceIdentity(),
    integrity: IntegrityService(),
    offlineQueue: OfflineQueue(prefs),
    preferences: prefs,
    indoorPositioning: IndoorPositioningService(),
    bindingRetryDelays: const [Duration.zero],
  );
  await state.initialize();
  await state.login(identifier: identifier, password: password);
  return state;
}

void main() {
  testWidgets('Student Profile shows initials, header status chip, summary rings, confirmation dialog, and Bangla switch', (
    tester,
  ) async {
    final state = await tester.runAsync(
      () => _createState('2021001', 'student123'),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state!,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: ProfileBody()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Initials avatar for Ayesha Siddika -> AS
    expect(find.text('AS'), findsOneWidget);
    // Header has Role & Status chips; no separate Account status row
    expect(find.text('Student'), findsOneWidget);
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text('Account status'), findsNothing);
    // Empty phone row hidden
    expect(find.text('Phone'), findsNothing);

    // Scroll to Overall attendance & course rings
    await tester.scrollUntilVisible(
      find.text('Overall attendance'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Overall attendance'), findsOneWidget);
    expect(find.text('CSE-3101'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('This device'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('This device'), findsOneWidget);

    // Never show Late / Partial / Excused
    expect(find.text('Late'), findsNothing);
    expect(find.text('Partial'), findsNothing);
    expect(find.text('Excused'), findsNothing);

    // Switch language to Bangla -> text & Bangla digits update
    await tester.scrollUntilVisible(
      find.text('বাংলা'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('বাংলা'));
    await tester.pumpAndSettle();
    expect(find.text('এই ডিভাইস'), findsOneWidget);

    // Switch back to English and test logout confirmation dialog
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Sign out'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('Teacher and Admin Profiles do not show student attendance summary card', (
    tester,
  ) async {
    final teacherState = await tester.runAsync(
      () => _createState('teacher@smartattend.edu', 'teacher123'),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: teacherState!,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: ProfileBody()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Overall attendance'), findsNothing);
    expect(find.text('My courses'), findsOneWidget);
    expect(find.text('Sessions this month'), findsOneWidget);
    expect(find.text('Approved'), findsOneWidget);

    final adminState = await tester.runAsync(
      () => _createState('admin@smartattend.edu', 'admin123'),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: adminState!,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: ProfileBody()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Overall attendance'), findsNothing);
    expect(find.text('My courses'), findsNothing);
    expect(find.text('Admin'), findsOneWidget);
    expect(find.text('Approved'), findsOneWidget);
  });
}
