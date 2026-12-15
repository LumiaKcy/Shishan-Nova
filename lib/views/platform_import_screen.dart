import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../controllers/campus_controller.dart';
import '../models/models.dart';
import '../services/official_timetable_reader.dart';
import '../services/teaching_platform.dart';

import 'school_sync_viewport.dart';

class PlatformImportScreen extends StatefulWidget {
  final CampusController controller;
  const PlatformImportScreen({super.key, required this.controller});

  @override
  State<PlatformImportScreen> createState() => _PlatformImportScreenState();
}

class _PlatformImportScreenState extends State<PlatformImportScreen> {
  WebViewController? _web;
  Timer? _timer;
  bool _connecting = false, _loading = false, _working = false;
  bool _openedTimetable = false, _reading = false, _manual = false;
  bool _showManually = false;
  String _finishedUrl = '';
  bool get _showPage =>
      _showManually || _manual || isSchoolAuthenticationPage(_finishedUrl);
  int _navigation = 0;
  int _rounds = 0;
  String? _message;
  late final Term? _term = widget.controller.state.snapshot?.term;
  late final String? _account = widget.controller.accountUsername;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_connect());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _navigation++;
    super.dispose();
  }

  Future<void> _connect() async {
    if (_connecting) return;
    if (_term == null || _account == null) {
      setState(() => _message = '请先导入官方课表以确认本机账号和学期。');
      return;
    }
    _timer?.cancel();
    setState(() {
      _connecting = true;
      _message = null;
      _openedTimetable = false;
      _reading = false;
      _manual = false;
      _showManually = false;
      _finishedUrl = '';
    });
    try {
      final web = WebViewController();
      await web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await web.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            const httpsHosts = {
              'jyjx.hzau.edu.cn',
              TeachingPlatform.host,
              'cas-paas.hzau.edu.cn',
              'cas.hzau.edu.cn',
              'authx-service.hzau.edu.cn',
            };
            final allowed =
                uri != null &&
                uri.userInfo.isEmpty &&
                ((uri.scheme == 'https' && httpsHosts.contains(uri.host)) ||
                    (uri.scheme == 'http' &&
                        uri.host == TeachingPlatform.host));
            return allowed
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onPageStarted: (_) {
            _navigation++;
            if (mounted) {
              setState(() {
                _loading = true;
                _reading = false;
              });
            }
          },
          onPageFinished: (url) {
            if (mounted) {
              setState(() {
                _finishedUrl = url;
                _loading = false;
              });
            }
          },
          onWebResourceError: (error) {
            if (mounted && error.isForMainFrame == true) {
              _stop('学校页面未能打开，请检查校园网后重试。');
            }
          },
        ),
      );
      if (!mounted) return;
      setState(() => _web = web);
      await web.loadRequest(Uri.parse(OfficialTimetableReader.portalUrl));
      if (!mounted) return;
      _timer = Timer.periodic(const Duration(milliseconds: 850), (_) {
        unawaited(_advance(web));
      });
    } catch (_) {
      if (mounted) _stop('暂时无法连接本研平台，请重试。');
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  void _stop(String message) {
    setState(() {
      _message = message;
      _reading = false;
      _loading = false;
      _manual = true;
    });
  }

  Future<void> _advance(WebViewController web) async {
    if (!mounted || _loading || _working || _manual || _term == null) return;
    final navigation = _navigation;
    bool stillCurrent() =>
        mounted && _web == web && navigation == _navigation && !_manual;
    _working = true;
    try {
      if (await isSchoolFirewallBlock(web)) {
        if (stillCurrent()) _stop(schoolFirewallBlockedMessage);
        return;
      }
      final current = Uri.tryParse(await web.currentUrl() ?? '');
      if (!stillCurrent() || current == null) return;
      if (!_openedTimetable &&
          current.scheme == 'https' &&
          current.host == 'jyjx.hzau.edu.cn') {
        final ready = await web.runJavaScriptReturningResult(r'''
          document.title.includes('个人中心') &&
          (document.body?.textContent ?? '').includes('我的服务')
        ''');
        if (!stillCurrent() || ready.toString() != 'true') return;
        _openedTimetable = true;
        await web.loadRequest(Uri.parse(OfficialTimetableReader.entryUrl));
        return;
      }
      if (current.host != TeachingPlatform.host ||
          current.path != TeachingPlatform.timetablePath) {
        return;
      }
      if (!_reading) {
        final ready = await web.runJavaScriptReturningResult(
          'Boolean(document.querySelector("#xnm") && document.querySelector("#xqm"))',
        );
        if (!stillCurrent() || ready.toString() != 'true') return;
        setState(() {
          _reading = true;
          _rounds = 0;
        });
        await web.runJavaScript(TeachingPlatform.extractionScript(_term));
        return;
      }
      if (++_rounds > 28) {
        _stop('本研平台读取超时，请重试。');
        return;
      }
      Object? result = await web.runJavaScriptReturningResult(
        'window.__campusCourseImport ? JSON.stringify(window.__campusCourseImport) : ""',
      );
      if (!stillCurrent()) return;
      for (var i = 0; i < 2 && result is String; i++) {
        if (result.isEmpty) return;
        if (result.length > 300000) throw const FormatException();
        result = jsonDecode(result);
      }
      if (result is! Map) return;
      if (result['error'] != null) {
        _stop(result['error'].toString());
        return;
      }
      final controller = widget.controller;
      if (controller.accountUsername != _account ||
          controller.state.snapshot?.term != _term) {
        _stop('本机账号或学期已变化，请重新同步。');
        return;
      }
      final message = await controller.applyPlatformImport(
        Map<String, dynamic>.from(result),
      );
      if (!mounted || !stillCurrent()) return;
      if (message.startsWith('读取到') &&
          ModalRoute.of(context)?.isCurrent == true) {
        _timer?.cancel();
        Navigator.of(context).pop(message);
      } else {
        _stop(message);
      }
    } catch (_) {
      if (stillCurrent()) _stop('未能读取本研平台课程，请重试。');
    } finally {
      _working = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('同步考核方式与学分')),
    body: SafeArea(
      top: false,
      child: Column(
        children: [
          if (_web == null || _showPage)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _message ?? '正在同步 ${_term?.label ?? '本学期'}课程。若出现学校登录页，请完成认证。',
              ),
            ),
          if ((_web == null || _showPage) &&
              (_connecting || _loading || _reading))
            const LinearProgressIndicator(),
          if (_manual || (_web == null && !_connecting))
            TextButton(
              onPressed: _term == null || _account == null || _connecting
                  ? null
                  : _connect,
              child: const Text('重新同步'),
            ),
          if (_web != null)
            Expanded(
              child: SchoolSyncViewport(
                controller: _web!,
                showPage: _showPage,
                status: '正在同步考核方式与学分',
                pageUrl: _finishedUrl,
                pageLoading: _loading,
                preferNativeLogin: !_showManually,
                onOpenPage: () => setState(() => _showManually = true),
              ),
            ),
        ],
      ),
    ),
  );
}

Future<void> openPlatformImport(
  BuildContext context,
  CampusController controller,
) async {
  final result = await Navigator.of(context).push<String>(
    MaterialPageRoute(
      builder: (_) => PlatformImportScreen(controller: controller),
    ),
  );
  if (result != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result)));
  }
}
