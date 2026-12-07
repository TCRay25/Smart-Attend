import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/core/formatters.dart';
import 'package:gstu_attendence/core/localization.dart';
import 'package:gstu_attendence/core/theme.dart';
import 'package:gstu_attendence/data/demo_repository.dart';
import 'package:gstu_attendence/models/domain.dart';
import 'package:gstu_attendence/screens/student/student_home_screen.dart';
import 'package:gstu_attendence/screens/student/student_recent_tab.dart';
import 'package:gstu_attendence/services/app_state.dart';
import 'package:gstu_attendence/services/device_identity_service.dart';
import 'package:gstu_attendence/services/indoor_positioning_service.dart';
import 'package:gstu_attendence/services/integrity_service.dart';
import 'package:gstu_attendence/services/offline_queue.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SpyDemoRepository extends DemoRepository {
  int todayActivityCalls = 0;

  @override
  Future<List<StudentTodayItem>> studentTodayActivity() {
    todayActivityCalls++;
    return super.studentTodayActivity();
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

void main() {
  test('DemoRepository.studentTodayActivity returns 1 open and 2 closed today sessions', () async {
    final repo = DemoRepository();
    await repo.login(identifier: '2021001', password: 'student123');

    final items = await repo.studentTodayActivity();
    final openItems = items.where((i) => i.isOpen).toList();
    final closedItems = items.where((i) => !i.isOpen).toList();

    expect(openItems, hasLength(1));
    expect(closedItems.length, greaterThanOrEqualTo(2));
    expect(
      closedItems.any((i) => i.studentStatus == AttendanceStatus.present),
      isTrue,
    );
    expect(
      closedItems.any((i) => i.studentStatus == AttendanceStatus.absent),
      isTrue,
    );
  });

  testWidgets('StudentRecentTab renders present, absent, open detected, and open not detected items', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 7, 14, 0);
    final markedTime = DateTime(2026, 12, 7, 10, 5);
    final items = [
      StudentTodayItem(
        sessionId: 's-present',
        courseId: 'c-1',
        courseCode: 'CSE-301',
        courseTitle: 'Algorithms',
        startsAt: DateTime(2026, 12, 7, 10, 0),
        sessionStatus: 'closed',
        studentStatus: AttendanceStatus.present,
        markedAt: markedTime,
      ),
      StudentTodayItem(
        sessionId: 's-absent',
        courseId: 'c-2',
        courseCode: 'CSE-302',
        courseTitle: 'Operating Systems',
        startsAt: DateTime(2026, 12, 7, 11, 0),
        sessionStatus: 'closed',
        studentStatus: AttendanceStatus.absent,
      ),
      StudentTodayItem(
        sessionId: 's-open-det',
        courseId: 'c-3',
        courseCode: 'CSE-303',
        courseTitle: 'Networks',
        startsAt: DateTime(2026, 12, 7, 13, 0),
        sessionStatus: 'open',
        detected: true,
      ),
      StudentTodayItem(
        sessionId: 's-open-nodet',
        courseId: 'c-4',
        courseCode: 'CSE-304',
        courseTitle: 'Databases',
        startsAt: DateTime(2026, 12, 7, 13, 30),
        sessionStatus: 'open',
        detected: false,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: StudentRecentTab(
            items: items,
            language: AppLanguage.en,
            onRefresh: () async {},
            nowOverride: now,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('1 present · 1 absent today'), findsOneWidget);

    expect(
      find.text(
        'You were marked Present in CSE-301 at ${Fmt.time(markedTime)}',
      ),
      findsOneWidget,
    );
    final presentIcon = tester.widget<Icon>(
      find.byIcon(Icons.check_circle_rounded),
    );
    expect(presentIcon.color, AppColors.calendarPresent);

    expect(find.text('You were marked Absent in CSE-302'), findsOneWidget);
    final absentIcon = tester.widget<Icon>(find.byIcon(Icons.cancel_rounded));
    expect(absentIcon.color, AppColors.calendarAbsent);

    expect(
      find.text(
        'You are detected in class - CSE-303. You will be marked Present when the class ends.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Class in progress - CSE-304. Not detected yet.'),
      findsOneWidget,
    );
    expect(
      find.text('Open Check-in if you are in the classroom'),
      findsOneWidget,
    );

    expect(find.text('Late'), findsNothing);
    expect(find.text('Partial'), findsNothing);
    expect(find.text('Excused'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('StudentRecentTab renders empty state when no classes today', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: StudentRecentTab(
            items: const [],
            language: AppLanguage.en,
            onRefresh: () async {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('No classes today'), findsOneWidget);
  });

  testWidgets('Recent tab 15s timer runs only while Recent tab is visible', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final spyRepo = _SpyDemoRepository();
    final state = AppState(
      repository: spyRepo,
      identity: _FakeDeviceIdentity(),
      integrity: IntegrityService(),
      offlineQueue: OfflineQueue(prefs),
      preferences: prefs,
      indoorPositioning: IndoorPositioningService(),
    );
    await state.initialize();
    await state.login(identifier: '2021001', password: 'student123');

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const StudentHomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final callsAfterInit = spyRepo.todayActivityCalls;
    // Wait 16 seconds while on "My courses" tab -> timer must NOT fire
    await tester.pump(const Duration(seconds: 16));
    expect(spyRepo.todayActivityCalls, callsAfterInit);

    // Switch to "Recent" tab -> loads immediately and starts 15s timer
    await tester.tap(find.text('Recent').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final callsAfterTabSwitch = spyRepo.todayActivityCalls;
    expect(callsAfterTabSwitch, greaterThan(callsAfterInit));

    await tester.pump(const Duration(seconds: 16));
    expect(spyRepo.todayActivityCalls, greaterThan(callsAfterTabSwitch));

    // Switch back to "My courses" -> timer stops
    await tester.tap(find.text('My courses').last);
    await tester.pump();
    final callsAfterLeaving = spyRepo.todayActivityCalls;
    await tester.pump(const Duration(seconds: 16));
    expect(spyRepo.todayActivityCalls, callsAfterLeaving);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
