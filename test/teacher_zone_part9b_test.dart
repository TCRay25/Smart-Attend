import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/core/localization.dart';
import 'package:gstu_attendence/core/theme.dart';
import 'package:gstu_attendence/data/demo_repository.dart';
import 'package:gstu_attendence/models/domain.dart';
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
  Future<String> getOrCreateSecret() async => 'test-secret';

  @override
  Future<DeviceProfile> profile() async => const DeviceProfile(
        fingerprintHash: 'fp-teacher-test',
        platform: 'android',
        model: 'Test Phone',
        osVersion: 'Android 14',
        secret: 'test-secret',
      );

  @override
  Future<String> sign(String payload) async => 'sig:$payload';

  @override
  Future<int?> androidSdkInt() async => 34;
}

Future<AppState> _teacherState() async {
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
    identifier: 'teacher@smartattend.edu',
    password: 'teacher123',
  );
  return state;
}

RosterEntry _entry({
  required String id,
  required String code,
  required String name,
  required DevicePresenceState presence,
  AttendanceStatus? status,
  double? x,
  double? y,
}) {
  return RosterEntry(
    studentId: id,
    studentCode: code,
    name: name,
    status: status,
    presenceState: presence,
    positioningMethod: 'zone_anchor',
    confidenceScore: presence == DevicePresenceState.detected ? 0.88 : 0.52,
    computedXM: x,
    computedYM: y,
  );
}

void main() {
  group('Part 9B - LiveZoneMapCard & TeacherSessionScreen', () {
    testWidgets(
      'dot colours (detected glowing, uncertain grey, undetected hidden) and counter',
      (tester) async {
        final entries = [
          _entry(
            id: 'stu-1',
            code: '2021001',
            name: 'Alice',
            presence: DevicePresenceState.detected,
            status: AttendanceStatus.present,
            x: 4.0,
            y: 5.0,
          ),
          _entry(
            id: 'stu-2',
            code: '2021002',
            name: 'Bob',
            presence: DevicePresenceState.uncertain,
            x: 8.0,
            y: 9.0,
          ),
          _entry(
            id: 'stu-3',
            code: '2021003',
            name: 'Charlie',
            presence: DevicePresenceState.undetected,
          ),
        ];

        RosterEntry? tapped;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: LiveZoneMapCard(
                zoneSize: ZoneSize.medium,
                entries: entries,
                confirmedPresentIds: const {'stu-1'},
                isOpen: true,
                lang: AppLanguage.en,
                onTapStudent: (e) => tapped = e,
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));

        // Exact coordinates provided -> NO "Approximate positions" label.
        expect(find.byKey(const Key('approximate-positions-badge')), findsNothing);

        // Counter renders "Present 1 / Total 3".
        expect(find.text('Present 1 / Total 3'), findsOneWidget);

        // Detected and uncertain dots exist; undetected dot is hidden.
        final detectedDot = find.byKey(const Key('zone-dot-stu-1'));
        final uncertainDot = find.byKey(const Key('zone-dot-stu-2'));
        final undetectedDot = find.byKey(const Key('zone-dot-stu-3'));
        expect(detectedDot, findsOneWidget);
        expect(uncertainDot, findsOneWidget);
        expect(undetectedDot, findsNothing);

        // Check dot colors & glow shadow.
        final tokens = AppTheme.light.extension<AppThemeTokens>()!;
        final detectedBox = tester
            .widget<Container>(
              find.descendant(of: detectedDot, matching: find.byType(Container)),
            )
            .decoration! as BoxDecoration;
        final uncertainBox = tester
            .widget<Container>(
              find.descendant(of: uncertainDot, matching: find.byType(Container)),
            )
            .decoration! as BoxDecoration;

        expect(detectedBox.color, tokens.present);
        expect(detectedBox.boxShadow, isNotNull);
        expect(uncertainBox.color, tokens.muted);
        expect(uncertainBox.boxShadow, isNull);

        // Tapping a dot invokes callback with that student.
        await tester.tap(detectedDot);
        await tester.pump();
        expect(tapped?.studentId, 'stu-1');
      },
    );

    testWidgets(
      'ring-layout fallback shows Approximate positions when x/y coordinates are null',
      (tester) async {
        final entries = [
          _entry(
            id: 'stu-1',
            code: '2021001',
            name: 'Alice',
            presence: DevicePresenceState.detected,
          ),
          _entry(
            id: 'stu-2',
            code: '2021002',
            name: 'Bob',
            presence: DevicePresenceState.uncertain,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: LiveZoneMapCard(
                zoneSize: ZoneSize.small,
                entries: entries,
                confirmedPresentIds: const {'stu-1'},
                isOpen: true,
                lang: AppLanguage.en,
                onTapStudent: (_) {},
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        expect(
          find.byKey(const Key('approximate-positions-badge')),
          findsOneWidget,
        );
        expect(find.text('Approximate positions'), findsWidgets);
        expect(find.byKey(const Key('zone-dot-stu-1')), findsOneWidget);
        expect(find.byKey(const Key('zone-dot-stu-2')), findsOneWidget);
      },
    );

    testWidgets(
      'TeacherSessionScreen shows zone size cards, starts class with moving demo dots, and supports one-tap toggle',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final state = await _teacherState();
        final courses = await state.repository.myCourses();
        final course = courses.first;

        await tester.pumpWidget(
          ChangeNotifierProvider<AppState>.value(
            value: state,
            child: MaterialApp(
              theme: AppTheme.light,
              home: TeacherSessionScreen(course: course),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Start screen shows 3 zone size cards (no room picker) and Start class button.
        expect(find.byKey(const Key('zone-card-small')), findsOneWidget);
        expect(find.byKey(const Key('zone-card-medium')), findsOneWidget);
        expect(find.byKey(const Key('zone-card-large')), findsOneWidget);
        expect(find.text('~6×8 m'), findsOneWidget);
        expect(find.text('~10×12 m'), findsOneWidget);
        expect(find.text('~15×20 m'), findsOneWidget);

        // Select Small zone and start class.
        await tester.tap(find.byKey(const Key('zone-card-small')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('start-class-button')));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));

        // Live view shows Keep screen open note, countdown + extend buttons, and zone map.
        expect(
          find.text('Keep this screen open during the class'),
          findsOneWidget,
        );
        expect(find.text('+5 min'), findsOneWidget);
        expect(find.text('+10 min'), findsOneWidget);
        expect(find.byKey(const Key('live-zone-rectangle')), findsOneWidget);
        expect(find.byKey(const Key('zone-present-counter')), findsOneWidget);

        // Tap a live dot to open quick sheet and toggle Absent with one tap (no extra dialog).
        final firstDot = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('zone-dot-'),
        );
        expect(firstDot, findsWidgets);
        await tester.tap(firstDot.first);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Mark Absent'), findsOneWidget);

        final beforeCounter = tester
            .widget<Text>(find.byKey(const Key('zone-present-counter')))
            .data;
        await tester.tap(find.text('Mark Absent'));
        await tester.pump(const Duration(milliseconds: 400));
        final afterCounter = tester
            .widget<Text>(find.byKey(const Key('zone-present-counter')))
            .data;
        expect(afterCounter, isNot(equals(beforeCounter)));
      },
    );
  });
}
