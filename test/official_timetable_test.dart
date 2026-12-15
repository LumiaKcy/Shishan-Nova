import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/models/official_timetable.dart';

import 'package:shishan_campus/services/secure_storage.dart';
import 'package:shishan_campus/views/schedule_screen.dart';
import 'package:shishan_campus/views/official_timetable_screen.dart';

const term = Term(2026, 1);
const official = Course(
  name: '数学',
  day: 2,
  start: 3,
  length: 2,
  weeks: [1, 3, 5],
  credit: 3,
  assessment: '考试',
);
const manual = Course(
  name: '本机课程',
  day: 1,
  start: 1,
  length: 2,
  weeks: [1, 2],
  manual: true,
);
Map<String, dynamic> payload() => {
  'complete': true,
  'studentId': '20260001',
  ...term.toJson(),
  'courses': [official.toJson()],
  'unscheduled': [
    const UnscheduledCourse(name: '社会实践', credit: 2, assessment: '考查').toJson(),
  ],
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'official timetable UI import, preserve and cancel at width $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1100);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final c = CampusController();
        await tester.pumpAndSettle();
        await c.enterApp();
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(width < 600 ? 1.6 : 1)),
              child: child!,
            ),
            home: Scaffold(
              body: ListenableBuilder(
                listenable: c,
                builder: (context, _) => ScheduleScreen(controller: c),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('导入所选学期课表'));
        await tester.pumpAndSettle();
        final reader = tester.widget<OfficialTimetableScreen>(
          find.byType(OfficialTimetableScreen),
        );
        expect(find.text('连接官方教务'), findsOneWidget);
        final input = {...payload(), ...reader.term.toJson()};
        Navigator.of(tester.element(find.byType(OfficialTimetableScreen)))
            .pop(input);
        await tester.pumpAndSettle();
        expect(c.state.snapshot!.tableSource, 'official');

        await c.addManualCourses([manual], term: reader.term);
        final now = DateTime.now();
        final start = DateTime(now.year, now.month, now.day - now.weekday - 13);
        c.setTeachingStart(start);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byTooltip('刷新课表'));
        await tester.tap(find.byTooltip('刷新课表'));
        await tester.pumpAndSettle();
        Navigator.of(tester.element(find.byType(OfficialTimetableScreen)))
            .pop(input);
        await tester.pumpAndSettle();
        expect(c.state.snapshot!.courses.where((e) => e.manual).length, 1);
        expect(c.state.snapshot!.startDate, start);
        expect(find.text('第 3 周'), findsOneWidget);
        await tester.ensureVisible(find.byTooltip('刷新课表'));
        await tester.tap(find.byTooltip('刷新课表'));
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byType(OfficialTimetableScreen), findsNothing);
        expect(c.state.snapshot!.courses.length, 2);

        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
    );
  }
  test(
    'old snapshots retain legacy provenance and new source survives round trip',
    () {
      final old = Snapshot.fromJson({'term': term.toJson()});
      expect(old.tableSource, 'legacy');
      final r = Snapshot.fromJson(
        old.copyWith(tableSource: 'official').toJson(),
      );
      expect(r.tableSource, 'official');
      expect(r.scoreSource, 'legacy');
    },
  );
  test('normalized import rejects foreign identity, term, unknown weeks and partial data', () {
    expect(
      () => OfficialTimetable.parse(payload(), term, '20260002'),
      throwsA(isA<ApiException>()),
    );
    expect(
      () => OfficialTimetable.parse(payload(), const Term(2026, 2), null),
      throwsA(isA<ApiException>()),
    );
    final noWeeks = payload();
    noWeeks['courses'][0]['weeks'] = [];
    expect(
      () => OfficialTimetable.parse(noWeeks, term, null),
      throwsA(isA<ApiException>()),
    );
    final partial = payload()..remove('unscheduled');
    expect(
      () => OfficialTimetable.parse(partial, term, null),
      throwsA(isA<ApiException>()),
    );
    final invalid = payload();
    invalid['courses'][0]['start'] = 24;
    expect(
      () => OfficialTimetable.parse(invalid, term, null),
      throwsA(isA<ApiException>()),
    );
  });
  test('same-term reimport retains start date and manual courses unless explicitly overwritten', () {
    final report = OfficialTimetable.parse(payload(), term, null);
    final start = DateTime(2026, 9, 7);
    final old = Snapshot(
      term: term,
      startDate: start,
      courses: [manual],
      scoresAt: 9,
      scoreTerm: const Term(2025, 2),
    );
    final retained = report.merge(old, overwriteManual: false, now: 42);
    expect(retained.startDate, start);
    expect(retained.courses, [official, manual]);
    expect(retained.tableSource, 'official');
    expect(retained.scoresAt, 9);
    expect(retained.scoreTerm, const Term(2025, 2));
    expect(retained.unscheduledCourses.single.assessment, '考查');
    expect(report.merge(old, overwriteManual: true, now: 43).courses, [
      official,
    ]);
    final switched = report.merge(
      const Snapshot(term: Term(2025, 2), courses: [manual]),
      overwriteManual: false,
      savedStart: start,
      now: 44,
    );
    expect(switched.startDate, isNull);
    expect(switched.courses, [official]);
  });
  test('empty data needs explicit confirmation and missing timing is never defaulted', () {
    final empty = {
      ...payload(),
      'courses': <Map<String, dynamic>>[],
      'unscheduled': <Map<String, dynamic>>[],
    };
    expect(
      () => OfficialTimetable.parse(empty, term, null),
      throwsA(isA<ApiException>()),
    );
    expect(
      OfficialTimetable.parse(
        {...empty, 'emptyConfirmed': true},
        term,
        null,
      ).courses,
      isEmpty,
    );
    final missing = payload();
    (missing['courses'][0] as Map).remove('day');
    expect(
      () => OfficialTimetable.parse(missing, term, null),
      throwsA(isA<ApiException>()),
    );
  });
  testWidgets(
    'independent normalized import persists without original session or requests; failures retain cache',
    (tester) async {
      final c = CampusController();
      await tester.pumpAndSettle();
      await c.enterApp();
      await c.addManualCourses([manual], term: term);
      c.setTeachingStart(DateTime(2026, 9, 7));
      await tester.pumpAndSettle();
      await c.saveOfficialTimetable(payload(), term);

      expect(c.accountUsername, '20260001');
      expect(c.state.snapshot!.courses, [official, manual]);
      expect(c.state.snapshot!.startDate, DateTime(2026, 9, 7));
      final beforeMetadata = c.state.snapshot!.toJson();
      final denied = await c.applyPlatformImport({
        'studentId': '20260002',
        ...term.toJson(),
        'courses': [
          {'name': '数学', 'assessment': '考查'},
        ],
      });
      expect(denied, contains('不一致'));
      expect(c.state.snapshot!.toJson(), beforeMetadata);
      final saved = await StorageService.loadSnapshot();
      await expectLater(
        c.saveOfficialTimetable({...payload(), 'studentId': '20260002'}, term),
        throwsA(isA<ApiException>()),
      );
      expect((await StorageService.loadSnapshot())!.toJson(), saved!.toJson());
      final restarted = CampusController();
      await tester.pumpAndSettle();
      expect(restarted.accountUsername, '20260001');
      expect(restarted.state.snapshot!.tableSource, 'official');
      expect(restarted.state.snapshot!.startDate, DateTime(2026, 9, 7));

      c.dispose();
      restarted.dispose();
    },
  );
}
