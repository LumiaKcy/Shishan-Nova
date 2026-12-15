import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shishan_campus/services/academic_query.dart';
import 'package:shishan_campus/services/official_academic_reader.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/views/official_timetable_screen.dart';

void main() {
  testWidgets('empty grades dismiss progress without opening web fallback', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      AcademicQuery.channel,
      (call) async => '{"items":[],"totalResult":0,"currentPage":1}',
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(AcademicQuery.channel, null),
    );
    Map? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.push<Map<String, dynamic>>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const OfficialTimetableScreen(
                      term: Term(2026, 1),
                      academic: OfficialAcademicPage.scores,
                    ),
                  ),
                );
              },
              child: const Text('查询'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('查询'));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
    expect(find.text('暂未查到成绩'), findsOneWidget);
    expect(find.text(const Term(2026, 1).label), findsOneWidget);
    await tester.tap(find.text('重新查询'));
    await tester.pumpAndSettle();
    expect(find.text('暂未查到成绩'), findsOneWidget);
    await tester.tap(find.text('返回成绩页'));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.byType(OfficialTimetableScreen), findsNothing);
  });
}
