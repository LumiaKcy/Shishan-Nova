import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/sports.dart';
import '../services/running_reader.dart';
import '../services/sports_platform.dart';
import '../services/direct_running_platform.dart';
import '../models/direct_running.dart';

/// 官方登录由用户完成；只读成绩 DOM，不提取密码、Cookie 或认证票据。
import 'school_sync_viewport.dart';

class SportsImportScreen extends StatefulWidget {
  final RunningQuery? runningQuery;
  final String? account;
  const SportsImportScreen({super.key, this.runningQuery, this.account});
  @override
  State<SportsImportScreen> createState() => _SportsImportScreenState();
}

class _SportsImportScreenState extends State<SportsImportScreen> {
  WebViewController? _web;
  Timer? _poll, _deadline;
  int _attempt = 0;

  void _watch(int attempt) {
    _deadline?.cancel();
    _deadline = Timer(const Duration(seconds: 25), () {
      if (!mounted || attempt != _attempt || _reading || _showManually) return;
      setState(() {
        _loading = false;
        _message = '健康云响应较慢，可重新连接或在学校页面进入对应栏目。';
      });
    });
  }

  int _generation = 0;
  bool _openedResult = false;
  bool _autoReadStarted = false;
  bool _showManually = false;
  String _finishedUrl = '';
  bool get _showPage =>
      _showManually ||
      isSchoolAuthenticationPage(_finishedUrl) ||
      (!_reading && !_loading && _message.isNotEmpty);

  String get _resultTitle =>
      widget.runningQuery == null ? 'stu_pe_score' : 'stu_sun_score';
  String get _resultUrl =>
      widget.runningQuery == null ? sportsScorePageUrl : runningPageUrl;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_connect());
    });
  }

  bool _connecting = false, _loading = false, _reading = false;
  String _url = '', _message = '';

  bool get _onGrades {
    final uri = Uri.tryParse(_url);
    return uri?.scheme == 'https' &&
        uri?.host == 'tygl.hzau.edu.cn' &&
        uri?.path == '/main.php' &&
        uri?.queryParameters['title'] == _resultTitle;
  }

  Future<void> _connect() async {
    if (_connecting) return;
    final attempt = ++_attempt;
    _generation++;
    _poll?.cancel();
    _watch(attempt);
    _openedResult = false;
    _autoReadStarted = false;
    _showManually = false;
    _finishedUrl = '';
    setState(() {
      _connecting = true;
      _message = '';
    });
    try {
      if (!mounted) return;
      final web = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(
          NavigationDelegate(
            onNavigationRequest: (r) {
              final uri = Uri.tryParse(r.url);
              const hosts = {
                'tygl.hzau.edu.cn',
                'cas-paas.hzau.edu.cn',
                'cas.hzau.edu.cn',
                'authx-service.hzau.edu.cn',
              };
              if (uri?.scheme == 'https' &&
                  hosts.contains(uri?.host) &&
                  uri?.userInfo.isEmpty == true) {
                return NavigationDecision.navigate;
              }
              if (mounted) setState(() => _message = '请在学校 HTTPS 登录页使用校园账号登录。');
              return NavigationDecision.prevent;
            },
            onPageStarted: (url) {
              if (!mounted || attempt != _attempt) return;
              _watch(attempt);
              _generation++;
              _poll?.cancel();
              if (mounted) {
                setState(() {
                  _url = url;
                  _loading = true;
                  _reading = false;
                });
              }
            },
            onPageFinished: (url) {
              if (!mounted || attempt != _attempt) return;
              if (isSchoolAuthenticationPage(url)) _deadline?.cancel();
              if (mounted) {
                setState(() {
                  _url = url;
                  _finishedUrl = url;
                  _loading = false;
                });
              }
              if (!mounted) return;
              if (_onGrades && !_autoReadStarted) {
                _autoReadStarted = true;
                unawaited(_read());
                return;
              }
              final uri = Uri.tryParse(url);
              if (!_openedResult &&
                  uri?.scheme == 'https' &&
                  uri?.host == 'tygl.hzau.edu.cn' &&
                  (uri?.path == '/' ||
                      uri?.path == '/index.php' ||
                      uri?.path == '/main.php')) {
                _openedResult = true;
                unawaited(_afterLogin(attempt));
              }
            },
            onWebResourceError: (error) {
              if (mounted &&
                  attempt == _attempt &&
                  error.isForMainFrame == true) {
                setState(() {
                  _loading = false;
                  _message = '学校页面未能打开，请检查校园网连接后重试。';
                });
              }
            },
          ),
        );
      _web = web;
      await web.loadRequest(Uri.parse(sportsLoginUrl));
    } catch (_) {
      if (mounted) {
        setState(() {
          _web = null;
          _message = '登录页面暂时无法打开，请稍后重试。';
        });
      }
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _afterLogin(int attempt) async {
    final query = widget.runningQuery;
    bool active() =>
        mounted && attempt == _attempt && !_showManually && !_autoReadStarted;
    if (query != null) {
      final result = await RunningReader.read(query, widget.account, active);
      if (!mounted || !active()) return;
      if (result != null && ModalRoute.of(context)?.isCurrent == true) {
        _autoReadStarted = true;
        Navigator.of(context).pop(result);
        return;
      }
    }
    if (active()) await _openResult();
  }

  Future<void> _openResult() async {
    try {
      await _web?.loadRequest(Uri.parse(_resultUrl));
    } catch (_) {
      if (mounted) setState(() => _message = '暂时无法打开健康云结果页，请重试。');
    }
  }

  Future<void> _read() async {
    if (_web == null || !_onGrades || _reading || _loading) return;
    final generation = ++_generation;
    setState(() {
      _reading = true;
      _message = widget.runningQuery == null
          ? '正在读取课程与分项，请保持页面打开…'
          : '正在读取学期次数与所选日期的考勤明细…';
    });
    try {
      await _web!.runJavaScript(
        widget.runningQuery == null
            ? sportsExtractionScript
            : runningExtractionScript(widget.runningQuery!),
      );
      if (!mounted || generation != _generation) return;
      var rounds = 0;
      var polling = false;
      _poll = Timer.periodic(const Duration(milliseconds: 600), (timer) async {
        if (!mounted || generation != _generation) {
          timer.cancel();
          return;
        }
        if (polling) return;
        polling = true;
        try {
          if (++rounds > 110) throw const FormatException('timeout');
          final raw = await _web!.runJavaScriptReturningResult(
            'window.__campusSportsRead ? JSON.stringify(window.__campusSportsRead) : ""',
          );
          if (!mounted || generation != _generation) {
            timer.cancel();
            return;
          }
          dynamic parsed = raw;
          if (parsed is String && parsed.isEmpty) return;
          if (parsed is String && parsed.length > 600000) {
            throw const FormatException('too large');
          }
          if (parsed is String) parsed = jsonDecode(parsed);
          if (parsed is String && parsed.isEmpty) return;
          if (parsed is String) parsed = jsonDecode(parsed);
          if (parsed is! Map) return;
          final data = Map<String, dynamic>.from(parsed);
          timer.cancel();
          if (data['error'] is String) {
            setState(() {
              _reading = false;
              _message = data['error'] as String;
            });
            return;
          }
          if (mounted && generation == _generation) {
            Navigator.of(context).pop(data);
          }
        } catch (_) {
          timer.cancel();
          if (mounted) {
            setState(() {
              _reading = false;
              _message = widget.runningQuery == null
                  ? '读取未完成，请确认成绩页可以展开明细后重试。'
                  : '跑步记录读取未完成，请确认课外锻炼页面已打开后重试。';
            });
          }
        } finally {
          polling = false;
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _reading = false;
          _message = '页面未准备好，请稍后重试。';
        });
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    _poll?.cancel();
    _deadline?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.runningQuery == null ? '查询健康云体育成绩' : '查询健康云南湖跑'),
      actions: [
        IconButton(
          tooltip: '重新连接',
          onPressed: _reading || _connecting ? null : _connect,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: Column(
        children: [
          if (_web == null || _showPage)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.runningQuery == null
                        ? '自动同步健康云体育成绩。若出现学校登录页，请完成认证。'
                        : '自动同步 ${widget.runningQuery!.termLabel}、${widget.runningQuery!.date} 的考勤流水。若出现学校登录页，请完成认证。',
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: _web == null
                        ? (_connecting ? null : _connect)
                        : (_onGrades && !_reading && !_loading ? _read : null),
                    icon: Icon(
                      _web == null
                          ? Icons.login_rounded
                          : Icons.download_rounded,
                    ),
                    label: Text(
                      _web == null
                          ? '连接健康云'
                          : _reading
                          ? '正在读取…'
                          : widget.runningQuery == null
                          ? '读取体育成绩'
                          : '读取次数与当日考勤',
                    ),
                  ),
                  if (_message.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_message),
                    ),
                  const SizedBox(height: 4),
                  const Text(
                    '学校登录状态在应用内复用。读取的成绩按当前账号加密保存在本机。',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          if ((_web == null || _showPage) &&
              (_loading || _connecting || _reading))
            const LinearProgressIndicator(),
          Expanded(
            child: _web == null
                ? const Center(child: Text('登录由学校官方页面处理'))
                : SchoolSyncViewport(
                    controller: _web!,
                    showPage: _showPage,
                    pageUrl: _finishedUrl,
                    pageLoading: _loading,
                    preferNativeLogin: !_showManually,
                    status: widget.runningQuery == null
                        ? '正在同步健康云体育成绩'
                        : '正在同步南湖跑记录',
                    steps: widget.runningQuery == null
                        ? const ['连接健康云', '打开成绩记录', '读取并保存']
                        : const ['连接健康云', '打开课外测试', '读取次数与考勤'],
                    step: _reading || _autoReadStarted
                        ? 2
                        : _openedResult
                        ? 1
                        : 0,
                    onOpenPage: () => setState(() => _showManually = true),
                  ),
          ),
        ],
      ),
    ),
  );
}
