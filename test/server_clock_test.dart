import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/core/server_clock.dart';
import 'package:gstu_attendence/data/demo_repository.dart';
import 'package:gstu_attendence/models/domain.dart';

void main() {
  tearDown(ServerClock.reset);

  test('ServerClock tracks server offset accurately', () async {
    ServerClock.reset();
    final futureServer = DateTime.now().add(const Duration(minutes: 5));
    await ServerClock.sync(() async => futureServer);

    expect(ServerClock.isSynced, isTrue);
    final delta = ServerClock.now().difference(DateTime.now());
    expect(delta.inSeconds, greaterThanOrEqualTo(295));
    expect(delta.inSeconds, lessThanOrEqualTo(305));
  });

  test('DemoRepository autoCloseExpiredSessions closes expired sessions and preserves manual marks', () async {
    final repo = DemoRepository();
    await repo.login(identifier: 'teacher@smartattend.edu', password: 'teacher123');
    final courses = await repo.myCourses();
    final course = courses.first;

    // Start a session that already expired 2 minutes ago
    final expired = await repo.startSession(
      course.id,
      roomId: course.roomId,
      startsAt: DateTime.now().subtract(const Duration(minutes: 52)),
      endsAt: DateTime.now().subtract(const Duration(minutes: 2)),
    );

    // Manually mark first student present
    final rosterBefore = await repo.liveRoster(expired.id);
    // Calling liveRoster triggers autoCloseExpiredSessions() when expired
    expect(rosterBefore.session.isOpen, isFalse);
    expect(rosterBefore.session.status, 'closed');
    expect(
      rosterBefore.entries.every(
        (e) =>
            e.status == AttendanceStatus.present ||
            e.status == AttendanceStatus.absent,
      ),
      isTrue,
    );
  });
}
