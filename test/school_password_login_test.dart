import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shishan_campus/services/official_academic_reader.dart';
import 'package:shishan_campus/services/school_password_login.dart';
import 'package:shishan_campus/views/school_password_form.dart';

void main() {
  test(
    'native credentials require the school CAS origin and registered service',
    () {
      final portal = Uri.encodeQueryComponent('https://jyjx.hzau.edu.cn/');
      final exam = Uri.encodeQueryComponent(
        OfficialAcademicPage.exams.entryUrl,
      );
      const login = 'https://cas-paas.hzau.edu.cn/cas/login';
      expect(supportsSchoolPasswordLogin('$login?service=$portal'), isTrue);
      expect(supportsSchoolPasswordLogin('$login?service=$exam'), isTrue);
      for (final url in [
        '$login?service=$portal&service=$exam',
        '$login?service=https%3A%2F%2Fexample.org',
        '$login?service=https%3A%2F%2Fjyjx.hzau.edu.cn%2Fother',
        'http://cas-paas.hzau.edu.cn/cas/login?service=$portal',
        'https://cas-paas.hzau.edu.cn:9443/cas/login?service=$portal',
        'https://cas-paas.hzau.edu.cn.example.org/cas/login?service=$portal',
        'https://cas-paas.hzau.edu.cn/cas/other?service=$portal',
      ]) {
        expect(supportsSchoolPasswordLogin(url), isFalse, reason: url);
      }
    },
  );

  testWidgets('native form submits once per action and keeps what was typed', (
    tester,
  ) async {
    final submitted = <(String, String)>[];
    final account = TextEditingController();
    final password = TextEditingController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SchoolPasswordForm(
            account: account,
            password: password,
            ready: true,
            submitting: false,
            onSubmit: (account, password) => submitted.add((account, password)),
            onOpenPage: () {},
          ),
        ),
      ),
    );
    await tester.tap(find.text('登录'));
    await tester.pump();
    expect(submitted, isEmpty);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '  example  ');
    await tester.enterText(fields.at(1), ' Test password ');
    await tester.tap(find.text('登录'));
    await tester.pump();
    expect(submitted, [('example', ' Test password ')]);
    // 登录没通过时要能直接改，不能让人重填。
    expect(account.text, '  example  ');
    expect(password.text, ' Test password ');
    await tester.pumpWidget(const SizedBox());
    account.dispose();
    password.dispose();
  });
}
