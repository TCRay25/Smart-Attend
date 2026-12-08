import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/core/app_exception.dart';
import 'package:gstu_attendence/core/localization.dart';
import 'package:gstu_attendence/core/theme.dart';
import 'package:gstu_attendence/data/demo_repository.dart';
import 'package:gstu_attendence/models/domain.dart';
import 'package:gstu_attendence/screens/admin/admin_advanced_screen.dart';
import 'package:gstu_attendence/screens/admin/admin_home_screen.dart';
import 'package:gstu_attendence/screens/admin/admin_settings_screen.dart';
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

Future<AppState> _signedInAdminState() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final state = AppState(
    repository: DemoRepository(),
    identity: _FakeDeviceIdentityService(),
    integrity: IntegrityService(),
    offlineQueue: OfflineQueue(prefs),
    preferences: prefs,
    indoorPositioning: IndoorPositioningService(),
  );
  await state.initialize();
  await state.login(
    identifier: 'admin@smartattend.edu',
    password: 'admin123',
  );
  return state;
}

Widget _wrapWithApp(AppState state, Widget home) {
  return ChangeNotifierProvider<AppState>.value(
    value: state,
    child: MaterialApp(
      theme: AppTheme.light,
      home: home,
    ),
  );
}

void main() {
  group('Part 8 - Admin dashboard, settings & hidden Advanced screen', () {
    testWidgets('4-tab navigation, counters render, legacy menus hidden on Home',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final state = await _signedInAdminState();
      await tester.pumpWidget(_wrapWithApp(state, const AdminHomeScreen()));
      await tester.pumpAndSettle();

      // 4 bottom nav tabs exist.
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Users'), findsOneWidget);
      expect(find.text('Semesters'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);

      // Dashboard counters render from demo data.
      expect(find.text('Pending approvals'), findsOneWidget);
      expect(find.text('Active students'), findsOneWidget);
      expect(find.text('Teachers'), findsOneWidget);
      expect(find.text('Active courses'), findsOneWidget);
      expect(find.text("Today's sessions"), findsOneWidget);
      expect(find.text("Today's attendance"), findsOneWidget);

      // Shortcut cards visible; legacy room/floor/indoor shortcuts hidden.
      expect(find.text('Campus location'), findsOneWidget);
      expect(find.text(L10n.t('import_csv', AppLanguage.en)), findsOneWidget);
      expect(find.text(L10n.t('audit_logs', AppLanguage.en)), findsOneWidget);
      expect(find.text(L10n.t('settings', AppLanguage.en)), findsOneWidget);
      expect(find.text(L10n.t('room_management', AppLanguage.en)), findsNothing);
      expect(find.text(L10n.t('indoor_config', AppLanguage.en)), findsNothing);

      // Navigate to Users tab.
      await tester.tap(find.text('Users'));
      await tester.pumpAndSettle();
      expect(find.text('Phone requests'), findsOneWidget);

      // Navigate to Semesters tab.
      await tester.tap(find.text('Semesters'));
      await tester.pumpAndSettle();
      expect(find.text(L10n.t('promotion', AppLanguage.en)), findsOneWidget);
      expect(find.text('Close course'), findsWidgets);

      // Navigate to Profile tab.
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app-version-label')), findsOneWidget);
    });

    testWidgets('Advanced screen opens ONLY via long-press on version label',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final state = await _signedInAdminState();
      await tester.pumpWidget(_wrapWithApp(state, const AdminHomeScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();

      final versionFinder = find.byKey(const Key('app-version-label'));
      await tester.ensureVisible(versionFinder);
      await tester.pumpAndSettle();

      // Normal tap must NOT open Advanced screen.
      await tester.tap(versionFinder);
      await tester.pumpAndSettle();
      expect(find.byType(AdminAdvancedScreen), findsNothing);

      // Long press opens Advanced screen.
      await tester.longPress(versionFinder);
      await tester.pumpAndSettle();
      expect(find.byType(AdminAdvancedScreen), findsOneWidget);
      expect(
        find.text(L10n.t('room_management', AppLanguage.en)),
        findsOneWidget,
      );
      expect(
        find.text(L10n.t('indoor_config', AppLanguage.en)),
        findsOneWidget,
      );
    });

    testWidgets('Settings screen validates threshold range and saves valid values',
        (tester) async {
      final state = await _signedInAdminState();
      await tester.pumpWidget(_wrapWithApp(state, const AdminSettingsScreen()));
      await tester.pumpAndSettle();

      // Enter invalid threshold (> 100).
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), '105');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        find.text('Enter a whole number between 0 and 100'),
        findsOneWidget,
      );

      // Enter valid values and save.
      await tester.enterText(fields.at(0), '80');
      await tester.enterText(fields.at(1), '60');
      await tester.enterText(fields.at(2), '240');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final updated = await state.repository.appSettings();
      expect(updated.attendanceThreshold, 80);
      expect(updated.defaultSessionMinutes, 60);
      expect(updated.offlineGraceSeconds, 240);
    });

    test('Non-admin cannot call adminDashboardStats or updateAppSettings',
        () async {
      final repo = DemoRepository();

      // Teacher cannot call admin RPCs.
      await repo.login(
        identifier: 'teacher@smartattend.edu',
        password: 'teacher123',
      );
      await expectLater(
        () => repo.adminDashboardStats(),
        throwsA(isA<AppException>()),
      );
      await expectLater(
        () => repo.updateAppSettings(
          const AppSettings(
            attendanceThreshold: 80,
            defaultSessionMinutes: 50,
            offlineGraceSeconds: 300,
          ),
        ),
        throwsA(isA<AppException>()),
      );

      // Student cannot call admin RPCs.
      await repo.login(
        identifier: '2021001',
        password: 'student123',
      );
      await expectLater(
        () => repo.adminDashboardStats(),
        throwsA(isA<AppException>()),
      );
      await expectLater(
        () => repo.adminAllCourses(),
        throwsA(isA<AppException>()),
      );
    });

    test('Admin updateAppSettings rejects out-of-range threshold', () async {
      final repo = DemoRepository();
      await repo.login(
        identifier: 'admin@smartattend.edu',
        password: 'admin123',
      );

      await expectLater(
        () => repo.updateAppSettings(
          const AppSettings(
            attendanceThreshold: 101,
            defaultSessionMinutes: 50,
            offlineGraceSeconds: 300,
          ),
        ),
        throwsA(isA<AppException>()),
      );

      await expectLater(
        () => repo.updateAppSettings(
          const AppSettings(
            attendanceThreshold: -1,
            defaultSessionMinutes: 50,
            offlineGraceSeconds: 300,
          ),
        ),
        throwsA(isA<AppException>()),
      );
    });
  });
}
