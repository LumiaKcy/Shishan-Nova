import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shishan_campus/theme/theme.dart';
import 'package:shishan_campus/views/components.dart';

void main() {
  testWidgets('hero glyph sits bottom right, scales down and stays silent', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    for (final height in [60.0, 200.0]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Align(
            alignment: Alignment.topLeft,
            child: HeroCard(
              glyph: Icons.bolt_rounded,
              child: SizedBox(height: height, child: const Text('内容')),
            ),
          ),
        ),
      );
      final card = tester.getRect(find.byType(HeroCard));
      final glyph = tester.getRect(find.byIcon(Icons.bolt_rounded));
      expect(card.height, height + 40);
      expect(glyph.height, lessThanOrEqualTo(158));
      expect(glyph.top, greaterThan(card.top));
      expect(glyph.right, greaterThan(card.right));
      expect(glyph.bottom, greaterThan(card.bottom));
      expect(find.semantics.byLabel('内容'), findsOne);
    }
    handle.dispose();
  });
}
