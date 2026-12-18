// ignore_for_file: depend_on_referenced_packages
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shishan_campus/services/school_portal.dart';
import 'package:shishan_campus/services/secure_storage.dart';
import 'package:shishan_campus/views/school_account_screen.dart';
import 'package:shishan_campus/views/school_password_form.dart';
import 'package:shishan_campus/views/school_sync_viewport.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

/// 只回答登录脚本的假网页。
class _FakePlatform extends WebViewPlatform {
  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) => _FakeController(params);
  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) => _FakeWidget(params);
}

String _status = 'waiting';
final _scripts = <String>[];

class _FakeController extends PlatformWebViewController {
  _FakeController(super.params) : super.implementation();
  @override
  Future<void> loadRequest(LoadRequestParams params) async {}
  @override
  Future<Object> runJavaScriptReturningResult(String javaScript) async {
    _scripts.add(javaScript);
    if (javaScript.contains('fill(username')) return '"filled"';
    if (javaScript.contains('"20260001"')) return '"submitted"';
    return '"$_status"';
  }
}

class _FakeWidget extends PlatformWebViewWidget {
  _FakeWidget(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const Text('学校网页');
}

class _Portal extends SchoolPortal {
  @override
  Future<void> start({bool retry = false}) async {}

  void go(PortalPhase next, String address, {required bool busy}) {
    web ??= WebViewController();
    phase = next;
    url = address;
    loading = busy;
    notifyListeners();
  }
}

const _login =
    'https://cas-paas.hzau.edu.cn/cas/login?service=https%3A%2F%2Fjyjx.hzau.edu.cn%2F';

void main() {
  late WebViewController web;
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    WebViewPlatform.instance = _FakePlatform();
    web = WebViewController();
    _status = 'waiting';
    _scripts.clear();
  });

  Future<void> show(
    WidgetTester tester, {
    String url = _login,
    bool showPage = true,
    bool loading = false,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SchoolSyncViewport(
          controller: web,
          showPage: showPage,
          status: '同步中',
          pageUrl: url,
          pageLoading: loading,
          earlyForm: true,
        ),
      ),
    ),
  );
  Future<void> type(WidgetTester tester) async {
    await tester.enterText(find.byType(TextFormField).at(0), '20260001');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret');
  }

  List<String> typed(WidgetTester tester) => [
    for (final e in tester.widgetList<EditableText>(find.byType(EditableText)))
      e.controller.text,
  ];

  testWidgets('typing is not interrupted and survives a rebuilt form', (
    tester,
  ) async {
    await show(tester);
    // 网页迟迟没就绪：只填了学号也不换页面。
    await tester.enterText(find.byType(TextFormField).at(0), '20260001');
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.byType(SchoolPasswordForm), findsOneWidget);
    await type(tester);
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.byType(SchoolPasswordForm), findsOneWidget);
    await show(tester, showPage: false);
    expect(find.byType(SchoolPasswordForm), findsNothing);
    await show(tester);
    expect(typed(tester), ['20260001', 'secret']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('captcha page receives what was already typed', (tester) async {
    await show(tester);
    await type(tester);
    _status = 'challenge';
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.byType(SchoolPasswordForm), findsNothing);
    final fill = _scripts.singleWhere((s) => s.contains('fill(username'));
    expect(fill, contains('["20260001","secret"]'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('rejected login keeps input, success remembers account only', (
    tester,
  ) async {
    _status = 'ready';
    await show(tester);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await type(tester);
    await tester.tap(find.text('登录'));
    await tester.pump();
    _status = 'rejected:用户名或密码错误';
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text('用户名或密码错误'), findsOneWidget);
    expect(typed(tester), ['20260001', 'secret']);
    expect(await StorageService.loadSchoolAccount(), isNull);

    await tester.tap(find.text('登录'));
    await tester.pump();
    expect(find.text('用户名或密码错误'), findsNothing);
    await show(tester, url: 'https://jyjx.hzau.edu.cn/');
    await tester.pump();
    expect(await StorageService.loadSchoolAccount(), '20260001');
    expect(
      (await const FlutterSecureStorage().readAll()).values.join(),
      isNot(contains('secret')),
    );
    // 下次打开预填学号，密码留空。
    await tester.pumpWidget(const SizedBox());
    await show(tester);
    await tester.pump();
    expect(typed(tester), ['20260001', '']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('form and focus stay put while the school redirects', (
    tester,
  ) async {
    final portal = _Portal();
    await tester.pumpWidget(
      MaterialApp(home: SchoolAccountScreen(portal: portal)),
    );
    const middle = 'https://authx-service.hzau.edu.cn/authorize';
    portal.go(PortalPhase.checking, 'https://jyjx.hzau.edu.cn/', busy: true);
    await tester.pump();
    await tester.enterText(find.byType(TextFormField).at(0), '20260001');
    for (final (url, busy) in [
      (middle, true),
      (middle, false),
      (_login, true),
      (_login, false),
    ]) {
      portal.go(PortalPhase.login, url, busy: busy);
      await tester.pump(const Duration(milliseconds: 500));
      expect(typed(tester), ['20260001', ''], reason: '$url $busy');
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .focusNode
            .hasFocus,
        isTrue,
        reason: '$url $busy',
      );
    }
    await tester.pumpWidget(const SizedBox());
    portal.dispose();
  });

  testWidgets('a page that stops elsewhere is handed to the user', (
    tester,
  ) async {
    final portal = _Portal();
    await tester.pumpWidget(
      MaterialApp(home: SchoolAccountScreen(portal: portal)),
    );
    portal.go(
      PortalPhase.login,
      'https://authx-service.hzau.edu.cn/sms',
      busy: false,
    );
    await tester.pump();
    expect(find.byType(SchoolPasswordForm), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.byType(SchoolPasswordForm), findsNothing);
    await tester.pumpWidget(const SizedBox());
    portal.dispose();
  });
}
