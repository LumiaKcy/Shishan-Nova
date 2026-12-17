import 'package:flutter/material.dart';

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
    // 晚到的提醒只补发到上课或开考前。
    expect(events.map((e) => e['until']), [
      DateTime(2099, 1, 5, 8).millisecondsSinceEpoch,
      DateTime(2099, 1, 6, 9).millisecondsSinceEpoch,
    ]);
    c.state = const UiState(restoring: false);
    c.examResult = null;
    await syncAlerts(c);
    expect(events, isEmpty);
  });

  testWidgets('reminder page shows delivery status and sends a test', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(alerts, (call) async {
          calls.add(call.method);
          return switch (call.method) {
            'status' => {'exact': false, 'unrestricted': false},
            'enable' => true,
            _ => null,
          };
        });
    await tester.pumpWidget(MaterialApp(home: ReminderPage(FakeCampus())));
    await tester.pumpAndSettle();
    expect(find.text('准点提醒未启用'), findsOneWidget);
    expect(find.text('后台可能受省电限制'), findsOneWidget);
    await tester.tap(find.text('测试提醒'));
    await tester.pump();
    expect(calls, containsAllInOrder(['status', 'enable', 'test']));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a custom lead time is validated, saved and rescheduled', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'courseAlerts': true});
    List events = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(alerts, (call) async {
          if (call.method == 'schedule') events = jsonDecode(call.arguments);
          return call.method == 'status'
              ? {'exact': true, 'unrestricted': true}
              : null;
        });
    await tester.pumpWidget(MaterialApp(home: ReminderPage(FakeCampus())));
    await tester.pumpAndSettle();
    expect(find.text('上课前 15 分钟'), findsOneWidget);
    expect(find.text('考试前 1 小时'), findsOneWidget);
    await tester.tap(find.text('上课前 15 分钟'));
    await tester.pumpAndSettle();
    FilledButton save() =>
        tester.widget(find.widgetWithText(FilledButton, '保存'));
    for (final bad in ['', '0', '181']) {
      await tester.enterText(find.byType(TextField), bad);
      await tester.pump();
      expect(save().onPressed, isNull, reason: bad);
    }
    await tester.enterText(find.byType(TextField), '25');
    await tester.pump();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('上课前 25 分钟'), findsOneWidget);
    expect(
      events.single['at'],
      DateTime(2099, 1, 5, 7, 35).millisecondsSinceEpoch,
    );
    expect(tester.takeException(), isNull);
  });

  test('lead labels read naturally', () {
    expect([15, 60, 90, 1440, 1501].map(leadLabel), [
      '15 分钟',
      '1 小时',
      '1 小时 30 分钟',
      '1 天',
      '1 天 1 小时 1 分钟',
    ]);
  });
}
