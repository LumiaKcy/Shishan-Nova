import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shishan_campus/controllers/service_request.dart';
import 'package:shishan_campus/views/loading_views.dart';
import 'package:shishan_campus/views/service_components.dart';

void main() {
  testWidgets('first load shows skeleton, refresh keeps results with a bar', (
    tester,
  ) async {
    final request = ServiceRequest<int>()..busy = true;
    Widget app() => MaterialApp(
      home: Scaffold(
        body: ServiceFeedback(
          request: request,
          retry: () {},
          loadingLabel: '正在加载测试',
        ),
      ),
    );
    await tester.pumpWidget(app());
    expect(find.byType(SkeletonList), findsOneWidget);
    expect(find.text('正在加载测试'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    request.value = 1;
    await tester.pumpWidget(app());
    expect(find.byType(SkeletonList), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sync panel marks steps and explains a slow school system', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SyncProgressPanel(
          status: '正在读取课表',
          steps: ['连接', '打开', '读取'],
          step: 1,
        ),
      ),
    );
    expect(find.text('正在读取课表'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_checked_rounded), findsOneWidget);
    expect(find.textContaining('学校系统响应较慢'), findsNothing);
    await tester.pump(const Duration(seconds: 11));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('学校系统响应较慢'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
