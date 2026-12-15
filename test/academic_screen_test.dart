import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/controllers/guide_controller.dart';
import 'package:shishan_campus/models/exams.dart';
import 'package:shishan_campus/views/navigation_icon.dart';
import 'package:shishan_campus/views/academic_screen.dart';
import 'package:shishan_campus/views/exam_screen.dart';
import 'package:shishan_campus/views/main_scaffold.dart';
import 'package:shishan_campus/theme/theme.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  for (final width in [390.0, 840.0, 1280.0]) {
    testWidgets(
      'academic sections retain results, scope, search and details at width $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 900);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final c = CampusController();
        final g = GuideController();
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: MainScaffold(controller: c, guideController: g),
          ),
        );
        await tester.pumpAndSettle();
        c.demo();
        await tester.pumpAndSettle();
        final result = c.examResult;
        await tester.tap(find.byIcon(NavSymbols.academics));
        await tester.pumpAndSettle();
        expect(find.byType(SegmentedButton<AcademicSection>), findsOneWidget);
        await tester.enterText(find.byType(TextField).first, '植物');
        await tester.pumpAndSettle();
        final scoreTerm = c.state.snapshot!.scoreTerm;
        await tester.tap(find.text('考试').first);
        await tester.pumpAndSettle();
        c.selectExamScope(const ExamScope(0, 0));
        await tester.pumpAndSettle();
        await tester.tap(find.text('成绩').first);
        await tester.pumpAndSettle();
        expect(find.text('植物'), findsOneWidget);
        expect(c.state.snapshot!.scoreTerm, scoreTerm);
        await tester.tap(find.text('考试').first);
        await tester.pumpAndSettle();
        expect(c.examScope, const ExamScope(0, 0));
        expect(identical(result, c.examResult), true);
        expect(c.state.message, null);
        c.selectExamScope(result!.scope);
        await tester.pumpAndSettle();
        await tester.tap(find.text('植物学（示例）').first);
        await tester.pumpAndSettle();
        expect(find.byType(ExamDetails), findsOneWidget);
        await tester.tap(find.text('成绩').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('考试').first);
        await tester.pumpAndSettle();
        expect(find.byType(ExamDetails), findsOneWidget);
        if (width < 1000) {
          expect(find.text('返回考试列表'), findsOneWidget);
          await tester.tap(find.text('返回考试列表'));
          await tester.pumpAndSettle();
          expect(find.byType(ExamDetails), findsNothing);
        }
        expect(find.byType(Scaffold), findsOneWidget);
        expect(tester.takeException(), null);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
        g.dispose();
      },
    );
  }
  testWidgets(
    'recent exam opens academic exams and supports switching to grades',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = CampusController();
      final g = GuideController();
      await tester.pumpWidget(
        MaterialApp(
          home: MainScaffold(controller: c, guideController: g),
        ),
      );
      await tester.pumpAndSettle();
      c.demo();
      await tester.pumpAndSettle();
      c.selectExamScope(const ExamScope(2025, 2));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('植物学（示例）'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('植物学（示例）').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('植物学（示例）').first);
      await tester.pumpAndSettle();
      expect(find.byType(AcademicScreen), findsOneWidget);
      expect(c.examScope, c.examResult!.scope);
      expect(find.text('查询考试'), findsOneWidget);
      await tester.tap(find.text('成绩').first);
      await tester.pumpAndSettle();
      expect(find.text('查询所选学期成绩'), findsOneWidget);
      expect(c.state.message, null);
      expect(tester.takeException(), null);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
      g.dispose();
    },
  );
}
