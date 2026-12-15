import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/controllers/guide_controller.dart';
import 'package:shishan_campus/models/models.dart';
import 'package:shishan_campus/models/sports.dart';

import 'package:shishan_campus/views/navigation_icon.dart';
import 'package:shishan_campus/views/sports_screen.dart';
import 'package:shishan_campus/views/main_scaffold.dart';
import 'package:shishan_campus/views/southlake_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  test('sports course matching excludes unrelated sports theory and biology courses', () {
    expect(isSportsCourse(const Score(name: '大学体育（二）', value: '86')), isTrue);
    expect(isSportsCourse(const Score(name: '球类B（足球）', value: '90')), isTrue);
    expect(
      isSportsCourse(const Score(name: '健身指导', value: '90', category: '体育类')),
      isTrue,
    );
    expect(isSportsCourse(const Score(name: '体育经济学', value: '90')), isFalse);
    expect(isSportsCourse(const Score(name: '运动生理学', value: '90')), isFalse);
  });
  testWidgets(
    'sports course query uses official scores without leaking unrelated courses',
    (tester) async {
      final c = CampusController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SportsScreen(controller: c, onOpenAcademics: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      c.state = UiState(
        restoring: false,
        snapshot: Snapshot(
          term: Term.current(),
          scoreTerm: Term.current(),
          scoresAt: 1,
          scores: const [
            Score(name: '大学体育（二）', value: '86'),
            Score(name: '高等数学', value: '91'),
          ],
        ),
      );
      c.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.text('查询学期'), findsNothing);
      expect(find.text('大学体育（二）'), findsOneWidget);
      expect(find.text('86'), findsOneWidget);
      expect(find.text('高等数学'), findsNothing);
      expect(c.state.snapshot!.scores.length, 2);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );
  for (final size in [const Size(390, 1000), const Size(1280, 900)]) {
    testWidgets('sports destination and running entry at $size', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = CampusController(), g = GuideController();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: MainScaffold(controller: c, guideController: g),
        ),
      );
      await tester.pumpAndSettle();
      c.demo();
      await tester.pumpAndSettle();
      expect(find.text('体育'), findsNothing);
      await tester.tap(find.byIcon(NavSymbols.academics));
      await tester.pumpAndSettle();
      await tester.tap(find.text('体育').last);
      await tester.pumpAndSettle();
      expect(find.text('体育课总评'), findsOneWidget);
      await tester.ensureVisible(find.text('南湖跑'));
      await tester.tap(find.text('南湖跑'));
      await tester.pumpAndSettle();
      expect(find.byType(SouthLakeScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('年度体测与预约'));
      await tester.tap(find.text('年度体测与预约'));
      await tester.pumpAndSettle();
      expect(find.byType(SportsOfficialScreen), findsOneWidget);
      expect(find.textContaining('年度体质测试及预约在官方页面查看'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
      g.dispose();
    });
  }
}
