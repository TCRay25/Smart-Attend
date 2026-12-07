import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/core/theme.dart';
import 'package:gstu_attendence/data/demo_repository.dart';
import 'package:gstu_attendence/models/domain.dart';
import 'package:gstu_attendence/screens/common/profile_screen.dart';
import 'package:gstu_attendence/screens/student/permission_intro_screen.dart';
import 'package:gstu_attendence/screens/student/student_checkin_screen.dart';
import 'package:gstu_attendence/screens/student/student_home_screen.dart';
import 'package:gstu_attendence/services/app_state.dart';
import 'package:gstu_attendence/services/device_identity_service.dart';
import 'package:gstu_attendence/services/indoor_positioning_service.dart';
import 'package:gstu_attendence/services/integrity_service.dart';
import 'package:gstu_attendence/services/offline_queue.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ConfigurableBindingRepo extends DemoRepository {
  int failCountBeforeSuccess = 0;
  int bindCalls = 0;
  DeviceStatus nextStatus = DeviceStatus.approved;

  @override
  Future<DeviceStatus> bindDevice(
    DeviceProfile profile, {
    String? integrityToken,
  }) async {
    bindCalls++;
    if (bindCalls <= failCountBeforeSuccess) {
      throw Exception('Transient network error');
    }
    return nextStatus;
  }
}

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

class _FakeIndoorService extends IndoorPositioningService {
  bool permissionGranted = true;
  bool locationEnabled = true;
  bool permanentlyDenied = false;
  bool openedAppSettings = false;
  bool openedLocationSettings = false;

  @override
  Future<HardwareCapabilities> getCapabilities() async => HardwareCapabilities(
        platform: 'android',
        wifiSupported: true,
        wifiEnabled: true,
        rttSupported: false,
        locationSupported: true,
        locationEnabled: locationEnabled,
        locationPermissionGranted: permissionGranted,
        nearbyWifiPermissionGranted: permissionGranted,
        barometerSupported: false,
      );

  @override
  Future<HardwareCapabilities> requestPermissions() => getCapabilities();

  @override
  Future<bool> isLocationPermanentlyDenied() async => permanentlyDenied;

  @override
  Future<bool> openAppPermissionSettings() async {
    openedAppSettings = true;
    return true;
  }

  @override
  Future<void> openLocationSettings() async {
    openedLocationSettings = true;
  }
}

Future<AppState> _buildState({
  _ConfigurableBindingRepo? repo,
  _FakeIndoorService? indoor,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final state = AppState(
    repository: repo ?? _ConfigurableBindingRepo(),
    identity: _FakeDeviceIdentity(),
    integrity: IntegrityService(),
    offlineQueue: OfflineQueue(prefs),
    preferences: prefs,
    indoorPositioning: indoor ?? _FakeIndoorService(),
    bindingRetryDelays: const [Duration.zero, Duration.zero, Duration.zero],
  );
  await state.initialize();
  return state;
}

void main() {
  test('AppState retries transient binding failures up to 3 times and tracks states', () async {
    // 1. Succeeds on 3rd attempt (after 2 transient failures)
    final repoRetryOk = _ConfigurableBindingRepo()
      ..failCountBeforeSuccess = 2
      ..nextStatus = DeviceStatus.approved;
    final stateOk = await _buildState(repo: repoRetryOk);
    await stateOk.login(identifier: '2021001', password: 'student123');
    expect(repoRetryOk.bindCalls, 3);
    expect(stateOk.deviceBindingState, DeviceBindingState.bound);
    expect(stateOk.canCheckIn, isTrue);

    // 2. Pending approval keeps canCheckIn false
    final repoPending = _ConfigurableBindingRepo()
      ..nextStatus = DeviceStatus.pending;
    final statePending = await _buildState(repo: repoPending);
    await statePending.login(identifier: '2021001', password: 'student123');
    expect(statePending.deviceBindingState, DeviceBindingState.pendingApproval);
    expect(statePending.canCheckIn, isFalse);

    // 3. Exhausts all 4 attempts -> failed state, canCheckIn false
    final repoFail = _ConfigurableBindingRepo()..failCountBeforeSuccess = 10;
    final stateFail = await _buildState(repo: repoFail);
    await stateFail.login(identifier: '2021001', password: 'student123');
    expect(repoFail.bindCalls, 4);
    expect(stateFail.deviceBindingState, DeviceBindingState.failed);
    expect(stateFail.canCheckIn, isFalse);
  });

  test('Demo mode shows PermissionIntroScreen once on first student login', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = AppState(
      repository: DemoRepository(),
      identity: _FakeDeviceIdentity(),
      integrity: IntegrityService(),
      offlineQueue: OfflineQueue(prefs),
      preferences: prefs,
      indoorPositioning: _FakeIndoorService(),
      bindingRetryDelays: const [Duration.zero, Duration.zero, Duration.zero],
    );
    await state.initialize();
    await state.login(identifier: '2021001', password: 'student123');

    expect(state.shouldShowPermissionIntro, isTrue);
    await state.recordLocationConsent();
    expect(state.shouldShowPermissionIntro, isFalse);
    expect(state.hasLocationConsent, isTrue);
  });

  testWidgets('PermissionIntroScreen handles granted, denied once, permanently denied, and location off', (
    tester,
  ) async {
    // Granted
    final indoorGranted = _FakeIndoorService()
      ..permissionGranted = true
      ..locationEnabled = true;
    final stateGranted = await _buildState(indoor: indoorGranted);
    await stateGranted.login(identifier: '2021001', password: 'student123');
    var onGrantedCalled = false;

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: stateGranted,
        child: MaterialApp(
          theme: AppTheme.light,
          home: PermissionIntroScreen(onGranted: () => onGrantedCalled = true),
        ),
      ),
    );
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(onGrantedCalled, isTrue);
    expect(stateGranted.hasLocationConsent, isTrue);

    // Denied once -> Try again
    final indoorDenied = _FakeIndoorService()
      ..permissionGranted = false
      ..permanentlyDenied = false;
    final stateDenied = await _buildState(indoor: indoorDenied);
    await stateDenied.login(identifier: '2021001', password: 'student123');

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: stateDenied,
        child: MaterialApp(
          theme: AppTheme.light,
          home: PermissionIntroScreen(key: UniqueKey()),
        ),
      ),
    );
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);

    // Permanently denied -> Open settings
    final indoorPerm = _FakeIndoorService()
      ..permissionGranted = false
      ..permanentlyDenied = true;
    final statePerm = await _buildState(indoor: indoorPerm);
    await statePerm.login(identifier: '2021001', password: 'student123');

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: statePerm,
        child: MaterialApp(
          theme: AppTheme.light,
          home: PermissionIntroScreen(key: UniqueKey()),
        ),
      ),
    );
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(find.text('Open settings'), findsOneWidget);
    await tester.tap(find.text('Open settings'));
    await tester.pump();
    expect(indoorPerm.openedAppSettings, isTrue);

    // Location switch off -> Turn on location
    final indoorOff = _FakeIndoorService()
      ..permissionGranted = true
      ..locationEnabled = false;
    final stateOff = await _buildState(indoor: indoorOff);
    await stateOff.login(identifier: '2021001', password: 'student123');

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: stateOff,
        child: MaterialApp(
          theme: AppTheme.light,
          home: PermissionIntroScreen(key: UniqueKey()),
        ),
      ),
    );
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(find.text('Turn on location'), findsOneWidget);
    await tester.tap(find.text('Turn on location'));
    await tester.pump();
    expect(indoorOff.openedLocationSettings, isTrue);
  });

  testWidgets('Student screens show pending/failed banners and never show a Bind button', (
    tester,
  ) async {
    // Pending approval on StudentHomeScreen
    final repoPending = _ConfigurableBindingRepo()
      ..nextStatus = DeviceStatus.pending;
    final statePending = await _buildState(repo: repoPending);
    await statePending.login(identifier: '2021001', password: 'student123');

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: statePending,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const StudentHomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'This account is linked to another phone. Your request to use this phone has been sent to the admin.',
      ),
      findsOneWidget,
    );
    expect(find.text('Bind'), findsNothing);
    expect(find.text('Bind this device'), findsNothing);

    // Failed binding on StudentHomeScreen -> Retry button, no Bind button
    final repoFail = _ConfigurableBindingRepo()..failCountBeforeSuccess = 10;
    final stateFail = await _buildState(repo: repoFail);
    await stateFail.login(identifier: '2021001', password: 'student123');

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: stateFail,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const StudentHomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Could not register this phone.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Bind'), findsNothing);

    // Check-in screen & Profile screen never show Bind button
    final courses = await stateFail.repository.myCourses();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: stateFail,
        child: MaterialApp(
          theme: AppTheme.light,
          home: StudentCheckInScreen(course: courses.first),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bind'), findsNothing);
    expect(find.text('Could not register this phone.'), findsOneWidget);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: stateFail,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: ProfileBody()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bind this device'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Could not register this phone.'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Could not register this phone.'), findsOneWidget);
  });
}
