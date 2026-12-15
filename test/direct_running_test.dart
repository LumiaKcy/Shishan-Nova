import 'package:flutter/services.dart';
import 'package:shishan_campus/services/running_reader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/models/direct_running.dart';
import 'package:shishan_campus/models/models.dart';

import 'package:shishan_campus/services/secure_storage.dart';
import 'package:shishan_campus/views/southlake_screen.dart';
import 'package:shishan_campus/views/sports_import_screen.dart';

const query = RunningQuery(2026, 1, '2026-11-16');
Map<String, dynamic> fixture({String user = '20260001', int total = 1}) => {
  'studentId': user,
  'terms': [
    {'year': '2025-2026', 'semester': 1, 'count': '40.0'},
    {'year': '2026-2027', 'semester': 1, 'count': '53.0'},
    {'year': '2025-2026', 'semester': 2, 'count': '60'},
  ],
  'day': {
    ...query.toJson(),
    'total': total,
    'kind': 'attendance',
    'property': 0,
    'rows': List.generate(
      total > 200 ? 200 : total,
      (i) => {
        'id': '$i',
        'swaptime': '${query.date} 18:00:00',
        'times': '3',
        'mark': '1',
        'nomark': '0',
        'costtime': '600',
        'studentname': 'not retained',
      },
    ),
  },
};

void main() {
  const source =
      '<table><tr><td>学号</td><td>20260001</td></tr></table>'
      '<table><tr><th>学年</th><th>学期</th><th>环湖跑(801)/次</th></tr>'
      '<tr><td>2026-2027</td><td>1</td><td>42 (查看明细)</td></tr></table>';
  test(
    'direct reader checks account before fetching and rejects login HTML',
    () async {
      for (final page in [source, '<input type=password>']) {
        await expectLater(
          RunningReader.parse(
            page,
            query,
            '20260002',
            (_) async => fail('unexpected request'),
          ),
          throwsFormatException,
        );
      }
    },
  );
  test('direct reader merges pages and rejects a changed total', () async {
    for (final changed in [false, true]) {
      final result = RunningReader.parse(
        source,
        query,
        '20260001',
        (page) async => {
          'status': 1,
          'count': changed && page == 2 ? 22 : 21,
          'infoList': List.generate(
            page == 1 ? 20 : 1,
            (i) => {
              'id': '$page-$i',
              'swaptime': '2026-11-16 11:00',
              'extra': 'private',
            },
          ),
        },
      );
      if (changed) {
        await expectLater(result, throwsFormatException);
        continue;
      }
      final data = await result;
      expect(data['terms'].single['count'], '42');
      expect(data['day']['rows'], hasLength(21));
      expect(data.toString(), isNot(contains('private')));
    }
  });
  testWidgets(
    'running connects without a saved profile and passes selected filters directly',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(RunningReader.channel, (call) async {
        calls.add(call);
        if (call.method == 'summary') return source;
        return '{"status":1,"count":0,"infoList":""}';
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(RunningReader.channel, null),
      );
      final result = await RunningReader.read(query, null, () => true);
      expect(result?['studentId'], '20260001');
      expect(calls.map((c) => c.method), ['summary', 'attendance']);
      expect(calls.last.arguments, {
        'studentId': '20260001',
        'term': '2026-2027-1',
        'date': '2026-11-16',
        'page': 1,
      });
      expect(await RunningReader.read(query, '20260002', () => true), isNull);
      expect(calls.last.method, 'summary');
    },
  );
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  test(
    'strict query calendar, raw counts, term order and no lap inference',
    () {
      expect(query.valid, isTrue);
      expect(const RunningQuery(2026, 1, '2026-02-30').valid, isFalse);
      expect(const RunningQuery(2026, 3, '2026-11-16').valid, isFalse);
      final r = DirectRunningReport.parse(
        fixture(),
        '20260001',
        expected: query,
      );
      expect(r.terms.map((t) => t.count), ['53.0', '60', '40.0']);
      expect(r.day.rows.single.value('times'), '3');
      expect(r.day.total, 1);
      expect(r.day.rows.single.duration, '0时10分0秒');
      expect(r.day.rows.single.toJson().containsKey('studentname'), isFalse);
      expect(r.terms.first.toJson().containsKey('concession'), isFalse);
      expect(DirectRunningReport.parse(r.toJson(), '20260001').day.total, 1);
    },
  );
  test('empty days and capped complete pagination retain honest totals', () {
    expect(
      DirectRunningReport.parse(fixture(total: 0), '20260001').day.rows,
      isEmpty,
    );
    final day = DirectRunningReport.parse(fixture(total: 205), '20260001').day;
    expect(day.rows.length, 200);
    expect(day.total, 205);
    expect(day.truncated, isTrue);
    final partial = fixture(total: 22);
    (partial['day']['rows'] as List).removeLast();
    expect(
      () => DirectRunningReport.parse(partial, '20260001'),
      throwsA(isA<ApiException>()),
    );
  });
  test('wrong account, scope, row date and duplicate pages are rejected', () {
    expect(
      () => DirectRunningReport.parse(fixture(), '20260002'),
      throwsA(isA<ApiException>()),
    );
    expect(
      () => DirectRunningReport.parse(
        fixture(),
        '20260001',
        expected: const RunningQuery(2026, 2, '2026-11-16'),
      ),
      throwsA(isA<ApiException>()),
    );
    final wrongDate = fixture();
    wrongDate['day']['rows'][0]['swaptime'] = '2026-11-15 18:00:00';
    expect(
      () => DirectRunningReport.parse(wrongDate, '20260001'),
      throwsA(isA<ApiException>()),
    );
    final duplicate = fixture(total: 2);
    duplicate['day']['rows'][1]['id'] = '0';
    expect(
      () => DirectRunningReport.parse(duplicate, '20260001'),
      throwsA(isA<ApiException>()),
    );
  });
  test('validity follows official attendance and app rules', () {
    RunAttendance row(String mark, String reason, {String forced = '0'}) =>
        RunAttendance({
          'mark': mark,
          'notmarkreason': reason,
          'nomark': forced,
        });
    expect(row('0', '').validity('attendance', 0), '有效');
    expect(row('0', '').validity('attendance', 1), '无效');
    expect(row('0', '路线不足').validity('attendance', 0), '无效');
    expect(row('1', '', forced: '1').validity('attendance', 1), '强制有效');
    expect(row('', '').validity('attendance', 0), '未提供');
    expect(
      const RunAttendance({'servresp': 'success'}).validity('app', null),
      '有效',
    );
  });
  testWidgets(
    'direct import establishes identity, isolates cache and never calls original API',
    (tester) async {
      final c = CampusController();
      await tester.pumpAndSettle();
      await c.enterApp();
      await c.saveRunningImport(fixture(), query);
      expect(c.accountUsername, '20260001');

      final saved = await StorageService.loadServiceData(
        'southlake_direct',
        '20260001',
      );
      expect(saved, isNotNull);
      await expectLater(
        c.saveRunningImport(fixture(user: '20260002'), query),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        c.saveRunningImport(
          fixture(),
          const RunningQuery(2026, 1, '2026-11-15'),
        ),
        throwsA(isA<ApiException>()),
      );
      expect(
        await StorageService.loadServiceData('southlake_direct', '20260002'),
        isNull,
      );
      expect(
        await StorageService.loadServiceData('southlake_direct', '20260001'),
        saved,
      );
      final restarted = CampusController();
      await tester.pumpAndSettle();
      expect(restarted.accountUsername, '20260001');

      c.logout();
      await tester.pumpAndSettle();
      expect(
        await StorageService.loadServiceData('southlake_direct', '20260001'),
        isNull,
      );
      c.dispose();
      restarted.dispose();
    },
  );
  for (final width in [390.0, 1280.0]) {
    testWidgets('native running import and stale date label at width $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1100);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = CampusController();
      await tester.pumpAndSettle();
      await c.enterApp();
      await tester.pumpWidget(
        MaterialApp(home: SouthLakeScreen(controller: c)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('查询南湖跑记录'));
      await tester.pumpAndSettle();
      final screen = tester.widget<SportsImportScreen>(
        find.byType(SportsImportScreen),
      );
      final q = screen.runningQuery!;
      final raw = fixture();
      raw['day'] = {
        ...q.toJson(),
        'total': 0,
        'kind': 'attendance',
        'property': 0,
        'rows': [],
      };
      Navigator.of(tester.element(find.byType(SportsImportScreen))).pop(raw);
      await tester.pumpAndSettle();
      expect(c.accountUsername, '20260001');
      await tester.ensureVisible(find.text('53.0'));
      expect(find.text('53.0'), findsOneWidget);
      await tester.ensureVisible(find.text('该日期官方未返回考勤流水；请留意数据同步情况。'));
      expect(find.text('该日期官方未返回考勤流水；请留意数据同步情况。'), findsOneWidget);
      await tester.ensureVisible(find.text('考勤日期'));
      await tester.tap(find.text('考勤日期'));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(DatePickerDialog)))
          .pop(DateTime(2025, 11, 1));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.textContaining('筛选已更改'));
      expect(find.textContaining('筛选已更改'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    });
  }
}
