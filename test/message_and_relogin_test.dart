import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/controllers/campus_controller.dart';
import 'package:shishan_campus/controllers/guide_controller.dart';
import 'package:shishan_campus/models/models.dart';

import 'package:shishan_campus/services/secure_storage.dart';
import 'package:shishan_campus/views/main_scaffold.dart';

Future<void> until(bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  expect(done(), isTrue);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  testWidgets(
    'rebuilds do not stack dialogs and dismissed messages stay consumed',
    (tester) async {
      final controller = CampusController();
      final guide = GuideController();
      await tester.pumpWidget(
        MaterialApp(
          home: MainScaffold(controller: controller, guideController: guide),
        ),
      );
      await tester.pumpAndSettle();
      controller.state = const UiState(
        restoring: false,
        message: '账号已连接，可以导入课表了',
      );
      controller.notifyListeners();
      await tester.pumpAndSettle();
      for (var i = 0; i < 4; i++) {
        controller.notifyListeners();
        guide.notifyListeners();
        await tester.pump();
      }
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(controller.state.message, isNull);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      controller.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      controller.state = controller.state.copyWith(message: '第一条');
      controller.notifyListeners();
      await tester.pumpAndSettle();
      controller.state = controller.state.copyWith(message: '第二条');
      controller.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.text('第一条'), findsOneWidget);
      await tester.tap(find.text('知道了'));
      await tester.pumpAndSettle();
      expect(find.text('第二条'), findsOneWidget);
      await tester.tap(find.text('知道了'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      guide.dispose();
    },
  );
  test(
    'upgrade retains profile, timetable and teaching date, drops legacy token',
    () async {
      final date = DateTime(2026, 9, 7);
      FlutterSecureStorage.setMockInitialValues({
        'campus_session': '{"username":"20260001","portal":"obsolete"}',
      });
      await StorageService.saveSnapshot(Demo.snapshot());
      await StorageService.saveStartDate(date);
      for (var i = 0; i < 2; i++) {
        final c = CampusController();
        await until(() => !c.state.restoring);
        expect(c.accountUsername, '20260001');
        expect(c.state.snapshot!.courses, isNotEmpty);
        expect(c.state.snapshot!.startDate, date);
        expect(
          await const FlutterSecureStorage().read(key: 'campus_session'),
          isNull,
        );
        c.dispose();
      }
    },
  );
}
