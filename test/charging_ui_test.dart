import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shishan_campus/views/charging.dart';

void main() {
  for (final w in [360.0, 960.0]) {
    testWidgets('charging groups, filters and sockets $w', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(w, 880);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          theme: w > 600 ? ThemeData.dark() : ThemeData.light(),
          home: Charging(
            fetch: () async => {
              'server_time': 1000,
              'devices': [
                for (final n in [1, 2, 3])
                  {
                    'name': '设备$n',
                    'group': n == 3 ? '博园8栋' : '荟园1栋',
                    'count': 10,
                    'ports': [
                      {
                        'number': n + 6,
                        'status': n == 3 ? 'busy' : 'free',
                        'checked_at': 980,
                      },
                    ],
                  },
              ],
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('2 个地点  ·  3 台设备'), findsOneWidget);
      await tester.tap(find.text('荟园1栋'));
      await tester.pumpAndSettle();
      expect(find.text('7'), findsOneWidget);
      expect(find.text('8'), findsOneWidget);
      await tester.tap(find.text('只看有空位'));
      await tester.pumpAndSettle();
      expect(find.text('博园8栋'), findsNothing);
      await tester.tap(find.text('博园'));
      await tester.pumpAndSettle();
      expect(find.text('清除筛选'), findsOneWidget);
      await tester.tap(find.text('清除筛选'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '设备3');
      await tester.pumpAndSettle();
      expect(find.text('博园8栋'), findsOneWidget);
      expect(find.text('荟园1栋'), findsNothing);
    });
  }
}
