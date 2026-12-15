import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/services/academic_query.dart';
import 'package:shishan_campus/views/score_screen.dart';
import 'package:shishan_campus/views/official_timetable_screen.dart';
import 'package:shishan_campus/services/official_academic_reader.dart';
import 'package:shishan_campus/models/models.dart';

void main() {
  const term = Term(2025, 2);
  const response =
      '{"items":[{"xh":"20251111","xnmmc":"2025-2026","xqmmc":"2","kcmc":"英语","cj":"91","xf":2}],"totalResult":1,"currentPage":1}';
  testWidgets('instant previous term result saves and shows feedback twice', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(AcademicQuery.channel, (call) async {
      expect(call.arguments['year'], 2025);
      expect(call.arguments['semester'], 2);
      return response;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(AcademicQuery.channel, null),
    );
    final c = CampusController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: c,
            builder: (_, _) => ScoreScreen(controller: c),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('学期'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(term.label).last);
    await tester.pumpAndSettle();
    expect(c.state.snapshot?.scores.single.value, '91');
    expect(find.textContaining('已同步 1 门成绩'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查询所选学期成绩'));
    await tester.pumpAndSettle();
    expect(find.textContaining('已同步 1 门成绩'), findsOneWidget);
    expect(find.textContaining('官方教务 · 1 门'), findsOneWidget);
  });
  testWidgets('failed save stays on screen', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      AcademicQuery.channel,
      (call) async => response,
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(AcademicQuery.channel, null),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: OfficialTimetableScreen(
          term: term,
          academic: OfficialAcademicPage.scores,
          saveScores: (_) async => throw ApiException('写入失败'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('成绩未保存'), findsOneWidget);
    expect(find.text('写入失败'), findsOneWidget);
  });
}
