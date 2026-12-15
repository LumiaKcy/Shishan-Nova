import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/models/sports_scores.dart';
import 'package:shishan_campus/services/secure_storage.dart';
import 'package:shishan_campus/views/sports_scores_section.dart';

Map<String, dynamic> payload() => {
  'studentId': 'fixture',
  'courses': [
    {
      'year': '2026-2027',
      'semester': 1,
      'course': '羽毛球（测试）',
      'actualScore': '10',
      'actualGrade': '不及格',
      'termScore': '10',
      'termGrade': '不及格',
      'items': [
        {'name': '立定跳远(导入)', 'result': '168', 'score': '0.0', 'converted': '0'},
        {
          'name': '引体/仰卧(导入)',
          'result': '10',
          'score': '75.0',
          'converted': '3.7',
        },
        {
          'name': '50米(导入)',
          'result': '8.3',
          'score': '72.0',
          'converted': '3.6',
        },
        {
          'name': '800/1000米(导入)',
          'result': '4.55',
          'score': '50.0',
          'converted': '2.5',
        },
      ],
    },
    {
      'year': '2025-2026',
      'semester': 1,
      'course': '篮球（测试）',
      'termScore': '82',
      'termGrade': '良',
      'items': [
        {
          'name': '篮球专项(导入)',
          'result': '90',
          'score': '90.0',
          'converted': '49.5',
        },
        {'name': '在线理论', 'result': '80', 'score': '80.0', 'converted': '4'},
      ],
    },
    {
      'year': '2025-2026',
      'semester': 2,
      'course': '游泳（测试）',
      'termScore': '85',
      'termGrade': '良',
      'items': [
        {'name': '游泳专项', 'result': '93', 'score': '93.0', 'converted': '51.1'},
      ],
    },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  test('fitness-only course remains a stage score; retain official rounded total and blanks', () {
    final report = SportsReport.parse(payload(), 'fixture');
    expect(report.courses.map((c) => '${c.year}:${c.semester}'), [
      '2026-2027:1',
      '2025-2026:2',
      '2025-2026:1',
    ]);
    final latest = report.courses.first;
    expect(latest.onlyFitness, isTrue);
    expect(latest.termScore, '10'); // Do not replace with the sum 9.8.
    expect(latest.items.first.converted, '0');
    expect(latest.items.first.makeupScore, '');
    expect(report.courses.last.onlyFitness, isFalse);
    expect(
      SportsReport.parse(report.toJson(), 'fixture').courses.first.items.length,
      4,
    );
  });
  test(
    'reject other accounts, incomplete details, duplicates and malformed terms',
    () {
      expect(
        () => SportsReport.parse(payload(), 'someone-else'),
        throwsA(isA<ApiException>()),
      );
      final noDetails = payload();
      (noDetails['courses'] as List).first['items'] = [];
      expect(
        () => SportsReport.parse(noDetails, 'fixture'),
        throwsA(isA<ApiException>()),
      );
      final duplicate = payload();
      (duplicate['courses'] as List).add((duplicate['courses'] as List).first);
      expect(
        () => SportsReport.parse(duplicate, 'fixture'),
        throwsA(isA<ApiException>()),
      );
      final wrongTerm = payload();
      (wrongTerm['courses'] as List).first['semester'] = 1.0;
      expect(
        () => SportsReport.parse(wrongTerm, 'fixture'),
        throwsA(isA<ApiException>()),
      );
    },
  );
  testWidgets(
    'save health-cloud results only for current account and clear on logout',
    (tester) async {
      final c = CampusController();
      await tester.pumpAndSettle();
      c.localUsername = 'fixture';
      c.state = const UiState(restoring: false);
      final report = await c.saveSportsImport(payload());
      expect(report.courses.length, 3);
      expect(await StorageService.loadServiceData('sports', 'another'), isNull);
      expect(
        await StorageService.loadServiceData('sports', 'fixture'),
        isNotNull,
      );

      c.localUsername = 'another';
      await expectLater(
        c.saveSportsImport(payload()),
        throwsA(isA<ApiException>()),
      );
      await StorageService.clearPrivateServices();
      expect(await StorageService.loadServiceData('sports', 'fixture'), isNull);
      c.dispose();
    },
  );
  for (final width in [390.0, 1280.0]) {
    testWidgets('partial grade never appears as final failure at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1100);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final course = SportsReport.parse(payload(), 'fixture').courses.first;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: Scaffold(
            body: ListView(children: [SportsScoreCard(course: course)]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('仅含体测折算分 · 非最终总评'), findsOneWidget);
      expect(find.textContaining('不及格'), findsNothing);
      await tester.tap(find.text(course.course));
      await tester.pumpAndSettle();
      expect(find.text('立定跳远(导入)'), findsOneWidget);
      expect(find.textContaining('不及格'), findsNothing);
      expect(find.textContaining('未提供'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
}
