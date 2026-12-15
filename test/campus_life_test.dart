import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/models/exams.dart';
import 'package:shishan_campus/services/reminders.dart';
import 'package:shishan_campus/views/balance_history.dart';
import 'package:shishan_campus/views/charging.dart';

class FakeCampus extends Fake implements CampusController {
  @override
  UiState state = UiState(
    restoring: false,
    snapshot: Snapshot(
      term: const Term(2099, 1),
      startDate: DateTime(2099, 1, 5),
      courses: List.filled(
        2,
        const Course(name: '数学', day: 1, start: 1, length: 2, weeks: [1]),
      ),
    ),
  );
  @override
  ExamResult? examResult = const ExamResult(ExamScope(2099, 1), [
    Exam(course: '英语', time: '2099-01-06 09:00-11:00'),
  ], 1);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('fresh charging sockets only', () {
    final d = {
      'server_time': 1000,
      'devices': [
        {
          'name': '南苑',
          'ports': [
            for (final t in [300, 990])
              {'number': t, 'status': 'free', 'checked_at': t},
            {'number': 2, 'status': 'busy', 'checked_at': 999},
          ],
        },
      ],
    };
    expect(chargers(d, '南', true).single['available'], [990]);
    expect(chargers(d, '博', false), isEmpty);
  });
  test('balance ignores midnight digit', () {
    expect(readBalance('截止今日0点余额： -2.15元'), -2.15);
    expect(readBalance('截止今日0点余额未知'), isNull);
  });
  test('deduplicate courses and clear on logout', () async {
    SharedPreferences.setMockInitialValues({
      'courseAlerts': true,
      'examAlerts': true,
    });
    List events = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(alerts, (call) async {
          events = jsonDecode(call.arguments);
          return null;
        });
    final c = FakeCampus();
    await syncAlerts(c);
    expect(events.map((e) => e['at']), [
      DateTime(2099, 1, 5, 7, 45).millisecondsSinceEpoch,
      DateTime(2099, 1, 6, 8).millisecondsSinceEpoch,
    ]);
    c.state = const UiState(restoring: false);
    c.examResult = null;
    await syncAlerts(c);
    expect(events, isEmpty);
  });
}
