import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shishan_campus/views/course_glyph.dart';

void main() {
  test('keywords pick a subject icon, specific rules first', () {
    expect(courseIcon('高等数学 A'), Icons.functions_rounded);
    expect(courseIcon('大学英语'), Icons.translate_rounded);
    expect(courseIcon('植物学（示例）'), Icons.grass_rounded);
    expect(courseIcon('Python程序设计'), Icons.code_rounded);
    expect(courseIcon('python 入门'), Icons.code_rounded);
    expect(courseIcon('大学物理实验'), Icons.science_rounded);
    expect(courseIcon('大学物理'), Icons.electric_bolt_rounded);
    expect(courseIcon('体育经济学'), Icons.directions_run_rounded);
    expect(courseIcon('形势与政策'), Icons.account_balance_rounded);
    expect(courseIcon('茶艺鉴赏'), isNull);
  });

  test('initial skips punctuation and digits', () {
    expect(courseInitial('茶艺鉴赏'), '茶');
    expect(courseInitial('《红楼梦》导读'), '红');
    expect(courseInitial('3d打印入门'), 'D');
    expect(courseInitial('123'), isNull);
  });

  testWidgets('glyph shows icon, initial, override or fallback book', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Row(
          children: [
            CourseGlyph('高等数学'),
            CourseGlyph('茶艺鉴赏'),
            CourseGlyph('茶艺鉴赏', icon: Icons.assignment_rounded),
            CourseGlyph('123'),
          ],
        ),
      ),
    );
    expect(find.byIcon(Icons.functions_rounded), findsOneWidget);
    expect(find.text('茶'), findsOneWidget);
    expect(find.byIcon(Icons.assignment_rounded), findsOneWidget);
    expect(find.byIcon(Icons.menu_book_rounded), findsOneWidget);
  });
}
