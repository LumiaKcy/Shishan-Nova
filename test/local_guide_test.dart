import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shishan_campus/controllers/guide_controller.dart';
import 'package:shishan_campus/views/guide_screen.dart';
import 'package:shishan_campus/views/local_guide_article.dart';

void main() {
  for (final width in [390.0, 1280.0]) {
    testWidgets('local guide available offline at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = GuideController();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: ListenableBuilder(
            listenable: c,
            builder: (context, _) =>
                Scaffold(body: GuideScreen(controller: c, isDemo: true)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('校园资源'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(aiCampusGuide.name));
      await tester.tap(find.text(aiCampusGuide.name));
      await tester.pumpAndSettle();
      expect(find.byType(LocalGuideArticle), findsOneWidget);
      expect(find.text('智慧狮山人工智能广场'), findsOneWidget);
      c.closeArticle();

      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(aiCampusGuide.name),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(aiCampusGuide.name), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    });
  }
}
