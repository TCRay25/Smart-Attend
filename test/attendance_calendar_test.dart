import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/core/localization.dart';
import 'package:gstu_attendence/core/theme.dart';
import 'package:gstu_attendence/models/domain.dart';
import 'package:gstu_attendence/screens/student/attendance_calendar.dart';

void main() {
  BoxDecoration? decorationForDay(WidgetTester tester, String dayText) {
    final dayFinder = find.text(dayText);
    for (final element in dayFinder.evaluate()) {
      final container = find
          .ancestor(of: find.byWidget(element.widget), matching: find.byType(Container))
          .evaluate()
          .map((e) => e.widget as Container)
          .firstWhere(
            (c) => c.decoration is BoxDecoration,
            orElse: () => Container(),
          );
      final dec = container.decoration;
      if (dec is BoxDecoration) return dec;
    }
    return null;
  }

  testWidgets('AttendanceCalendar colors present, absent, mixed, and empty days accurately', (
    tester,
  ) async {
    // Fixed reference date: 15 Dec 2026 (Asia/Dhaka)
    final nowDhaka = DateTime.utc(2026, 12, 15, 6, 0);
    final sessions = [
      // Day 5: Present only -> Blue
      StudentSessionStatus(
        sessionId: 's-1',
        startsAt: DateTime.utc(2026, 12, 5, 3, 0), // 9:00 AM Dhaka
        status: AttendanceStatus.present,
      ),
      // Day 8: Absent only -> Red
      StudentSessionStatus(
        sessionId: 's-2',
        startsAt: DateTime.utc(2026, 12, 8, 4, 0), // 10:00 AM Dhaka
        status: AttendanceStatus.absent,
      ),
      // Day 10: One Present + One Absent -> Red
      StudentSessionStatus(
        sessionId: 's-3',
        startsAt: DateTime.utc(2026, 12, 10, 3, 0),
        status: AttendanceStatus.present,
      ),
      StudentSessionStatus(
        sessionId: 's-4',
        startsAt: DateTime.utc(2026, 12, 10, 8, 0),
        status: AttendanceStatus.absent,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: AttendanceCalendar(
              sessions: sessions,
              language: AppLanguage.en,
              nowOverride: nowDhaka,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Month summary line
    expect(find.text('2 present · 2 absent this month'), findsOneWidget);

    // Day 5: Blue
    expect(decorationForDay(tester, '5')?.color, AppColors.calendarPresent);
    // Day 8: Red
    expect(decorationForDay(tester, '8')?.color, AppColors.calendarAbsent);
    // Day 10 (1 Present + 1 Absent): Red
    expect(decorationForDay(tester, '10')?.color, AppColors.calendarAbsent);
    // Day 12 (no class): transparent
    expect(decorationForDay(tester, '12')?.color, Colors.transparent);

    // Next-month button disabled on current month
    final nextBtn = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.chevron_right_rounded),
    );
    expect(nextBtn.onPressed, isNull);

    // Only Present / Absent labels appear (no Late / Partial / Excused / Under review)
    expect(find.text('Present'), findsOneWidget);
    expect(find.text('Absent'), findsOneWidget);
    expect(find.text('Late'), findsNothing);
    expect(find.text('Partial'), findsNothing);
    expect(find.text('Excused'), findsNothing);
    expect(find.text('Under review'), findsNothing);

    // Tapping a coloured day (Day 5) shows inline detail
    await tester.tap(find.text('5'));
    await tester.pumpAndSettle();
    expect(find.text('05 Dec 2026'), findsOneWidget);
    expect(find.text('Present'), findsNWidgets(2)); // legend + inline pill

    // Tapping the same day again hides it
    await tester.tap(find.text('5'));
    await tester.pumpAndSettle();
    expect(find.text('05 Dec 2026'), findsNothing);
  });
}
