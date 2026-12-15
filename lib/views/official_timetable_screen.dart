import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/models.dart';
import '../services/official_timetable_reader.dart';
import '../services/official_academic_reader.dart';
import '../services/official_query_form.dart';

import 'school_sync_viewport.dart';
import 'loading_views.dart';
import '../services/academic_query.dart';

class OfficialTimetableScreen extends StatefulWidget {
  final Term term;
  final String? account;
  final OfficialAcademicPage? academic;
  final Future<void> Function(Map<String, dynamic>)? saveScores;
  const OfficialTimetableScreen({
    super.key,
    required this.term,
    this.account,
    this.academic,
    this.saveScores,
  });
  @override
  State<OfficialTimetableScreen> createState() =>
      _OfficialTimetableScreenState();
}

class _OfficialTimetableScreenState extends State<OfficialTimetableScreen> {
  WebViewController? _web;
  bool _connecting = false, _loading = false, _reading = false;
  int _generation = 0;
  Timer? _automation;
  bool _automating = false, _attemptActive = false;
  bool _openedQueryPage = false, _queried = false, _completed = false;
  bool _expandedPage = false;
  bool _showManually = false;
  bool _directEntry = false;
  bool _native = true, _retried = false;
  bool _noScores = false;

  String? _saveError;
  bool _saving = false;
  Future<void> _finish(Map<String, dynamic> result) async {
    if (_completed) return;
    _completed = true;
    _automation?.cancel();
    if (widget.academic == OfficialAcademicPage.scores &&
        result['noScores'] == true) {
      setState(() {
        _noScores = true;
        _automating = false;
        _web = null;
      });
      return;
    }
    final save = widget.saveScores;
    if (save != null && widget.academic == OfficialAcademicPage.scores) {
      setState(() {
        _saving = true;
        _web = null;
        _automating = false;
      });
      try {
        await save(result);
      } catch (error) {
        if (mounted) {
          setState(() {
            _saving = false;
            _saveError = error is ApiException
                ? error.message
                : '本机保存失败，请检查存储空间后重试。';
          });
        }
        return;
      }
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    }
    Navigator.of(context).pop(result);
  }

  void _retryScores() {
    _generation++;
    setState(() {
      _noScores = false;
      _saveError = null;
      _native = true;
      _completed = false;
      _reading = false;
      _loading = false;
      _retried = false;
      _attemptActive = false;
    });
    unawaited(_start());
  }

  Future<bool> _queryNative() async {
    final generation = _generation;
    bool active() =>
        mounted &&
        generation == _generation &&
        !_completed &&
        !_showManually &&
        ModalRoute.of(context)?.isCurrent == true;
    final result = await AcademicQuery.read(
      widget.academic,
      widget.term,
      widget.account,
      active,
    );
    if (!mounted || !active()) return false;
    debugPrint(
      'AcademicSync ${widget.academic?.name ?? "timetable"} ${result == null ? "fallback" : "native"}',
    );
    if (result == null) return false;
    await _finish(result);
    return true;
  }

  Future<void> _start() async {
    if (await _queryNative() || !mounted) return;
    setState(() => _native = false);
    await _connect();
  }

  String? _lastReadError;
  String _finishedUrl = '';
  final Stopwatch _phaseTime = Stopwatch();
  bool _onResultPhase = false;
  bool get _blocked => _message == schoolFirewallBlockedMessage;
  bool get _showPage =>
      _showManually || !_automating || isSchoolAuthenticationPage(_finishedUrl);

  // The public grade system redirects to this registered HTTPS CAS
  // service. Its landing page is the dashboard, not the results grid.
  static const _gradeCas =
      'https://cas.hzau.edu.cn/cas//login?service=http%3A%2F%2Fjwgl.hzau.edu.cn%2Fsso%2Fhnyyxyiotlogin%3FtargetUrl%3D%7Bbase64%7DaHR0cDovL2p3Z2wuaHphdS5lZHUuY24vc3NvL3Nzby9pbmRleC5qc3A%3D';
  String get _entryUrl => widget.academic == OfficialAcademicPage.scores
      ? _gradeCas
      : widget.academic?.entryUrl ?? OfficialTimetableReader.entryUrl;
  String get _targetPath =>
      widget.academic?.path ?? OfficialTimetableReader.path;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_start());
    });
  }

  String _url = '', _message = '';
  String get _label => widget.academic?.label ?? '课表';
  String get _host => widget.academic?.host ?? OfficialTimetableReader.host;
  bool get _onTable {
    final uri = Uri.tryParse(_url);
    return uri?.host == _host && uri?.path == _targetPath;
  }

  Future<void> _connect() async {
    if (_connecting) return;
    _automation?.cancel();
    _retried = false;
    setState(() {
      _connecting = true;
      _automating = true;
      _directEntry =
          widget.account != null ||
          widget.academic == OfficialAcademicPage.exams;
      _openedQueryPage = _directEntry;
      _queried = false;
      _expandedPage = false;
      _showManually = false;
      _web = null;
      _url = '';
      _finishedUrl = '';
      _onResultPhase = false;
      _lastReadError = null;
      _message = '';
    });
    _phaseTime
      ..reset()
      ..start();
    try {
      if (!mounted) return;
      final web = WebViewController();
      await web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await web.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) {
            final uri = Uri.tryParse(r.url);
            final allowed =
                uri != null &&
                uri.userInfo.isEmpty &&
                ((uri.scheme == 'https' &&
                        const {
                          'jyjx.hzau.edu.cn',
                          'byjxyt.hzau.edu.cn',
                          'jwgl.hzau.edu.cn',
                          'cas-paas.hzau.edu.cn',
                          'cas.hzau.edu.cn',
                          'authx-service.hzau.edu.cn',
                        }.contains(uri.host)) ||
                    (uri.scheme == 'http' && uri.host == _host));
            if (!allowed && mounted) {
              setState(() => _message = '请在学校页面登录并进入官方查询。');
            }
            return allowed
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onPageStarted: (url) {
            if (!mounted || _web != web) return;
            _generation++;
            setState(() {
              _url = url;
              _loading = true;
              _reading = false;
            });
          },
          onPageFinished: (url) {
            if (!mounted || _web != web) return;
            setState(() {
              _url = url;
              _finishedUrl = url;
              _loading = false;
            });
            unawaited(_advance(web));
          },
          onUrlChange: (change) {
            if (mounted && _web == web && change.url != null) {
              _url = change.url!;
            }
          },
          onWebResourceError: (e) {
            if (mounted && _web == web && e.isForMainFrame == true) {
              unawaited(_recoverConnection(web, '学校页面未能打开，请检查校园网后重试。'));
            }
          },
        ),
      );
      if (!mounted) return;
      setState(() => _web = web);
      await web.loadRequest(
        Uri.parse(_directEntry ? _entryUrl : OfficialTimetableReader.portalUrl),
      );
      if (!mounted) return;
      _automation = Timer.periodic(
        const Duration(milliseconds: 500),
        (_) => unawaited(_advance(web)),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _web = null;
          _automating = false;
          _message = '官方页面暂时无法连接，请稍后重试。';
        });
      }
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _recoverConnection(WebViewController web, String message) async {
    if (!_automating || !_directEntry || _onResultPhase) {
      _automation?.cancel();
      setState(() {
        _loading = false;
        _automating = false;
        _message = message;
      });
      return;
    }
    _phaseTime.reset();
    _generation++;
    setState(() {
      _directEntry = false;
      _openedQueryPage = false;
      _url = '';
      _finishedUrl = '';
      _showManually = false;
      _loading = true;
    });
    try {
      await web.loadRequest(Uri.parse(OfficialTimetableReader.portalUrl));
    } catch (_) {
      if (mounted && _web == web) {
        await _recoverConnection(web, '官方页面暂时无法连接，请稍后重试。');
      }
    }
  }

  Future<void> _advance(WebViewController web) async {
    if (!mounted || !_automating || _completed || _web != web) {
      return;
    }
    if (!_loading && isSchoolAuthenticationPage(_finishedUrl)) {
      _phaseTime.reset();
      return;
    }
    if (_phaseTime.elapsed >=
        Duration(seconds: _directEntry && !_onResultPhase ? 10 : 30)) {
      await _recoverConnection(web, '连接学校教务超时，请重试。');
      return;
    }
    if (_attemptActive ||
        (_loading && !(widget.academic != null && _onTable))) {
      return;
    }
    _attemptActive = true;
    try {
      if (!_loading && await isSchoolFirewallBlock(web)) {
        if (!mounted || !_automating || _web != web) return;
        _automation?.cancel();
        setState(() {
          _automating = false;
          _message = schoolFirewallBlockedMessage;
        });
        return;
      }
      final uri = Uri.tryParse(await web.currentUrl() ?? '');
      if (!mounted || !_automating || _web != web || uri == null) return;
      _url = uri.toString();
      if (uri.scheme == 'https' &&
          uri.host == 'jyjx.hzau.edu.cn' &&
          !_openedQueryPage) {
        final content = await web.runJavaScriptReturningResult(r'''(() => {
          if (location.origin !== 'https://jyjx.hzau.edu.cn') return false;
          const text = document.body?.textContent ?? '';
          return document.title.includes('个人中心') &&
            (text.includes('我的服务') || text.includes('我的课表'));
        })()''');
        if (!mounted || !_automating || _web != web) return;
        if (content.toString() == 'true') {
          _openedQueryPage = true;
          _phaseTime.reset();
          await web.loadRequest(Uri.parse(_entryUrl));
        }
        return;
      }
      if (!_onTable &&
          widget.academic == OfficialAcademicPage.scores &&
          uri.host == _host &&
          !_retried &&
          !_loading &&
          !uri.path.contains('login_slogin')) {
        _retried = true;
        if (await _queryNative() || !mounted || !_automating || _showManually) {
          return;
        }
        _phaseTime.reset();
        await web.loadRequest(
          Uri.parse(
            'http://jwgl.hzau.edu.cn/cjcx/cjcx_cxDgXscj.html?gnmkdm=N305005&layout=default',
          ),
        );
        return;
      }
      if (!_onTable) return;
      if (!_onResultPhase) {
        _onResultPhase = true;
        _phaseTime.reset();
      }
      if (_phaseTime.elapsed >= const Duration(seconds: 24)) {
        _automation?.cancel();
        setState(() {
          _automating = false;
          _message = _lastReadError ?? '自动读取未完成。可在学校页面查询后手动读取。';
        });
        return;
      }
      if (!_retried) {
        _retried = true;
        if (await _queryNative() ||
            !mounted ||
            !_automating ||
            !_onTable ||
            _showManually) {
          return;
        }
        _phaseTime.reset();
      }
      if (!_queried) {
        final status = await web.runJavaScriptReturningResult(
          officialQueryFormScript(
            host: _host,
            path: _targetPath,
            term: widget.term,
            exams: widget.academic == OfficialAcademicPage.exams,
          ),
        );
        if (!mounted || !_automating || _web != web) return;
        final value = status.toString().replaceAll('"', '');
        if (value == 'missing') {
          setState(() {
            _automating = false;
            _message = '官方页面没有开放所选学期。';
          });
        }
        _queried = value == 'queried';
        return;
      }
      if (widget.academic != null && !_expandedPage) {
        final result = await web.runJavaScriptReturningResult(
          expandOfficialResultPage(_host, _targetPath),
        );
        if (!mounted || !_automating || _web != web) return;
        _expandedPage = result.toString() == 'true';
        if (_expandedPage) return;
      }
      await _read(automatic: true);
    } catch (_) {
      // Navigation may interrupt a read. Try again once the page settles.
    } finally {
      _attemptActive = false;
    }
  }

  Future<void> _read({bool automatic = false}) async {
    if (!_onTable || (!automatic && _loading) || _reading || _web == null) {
      return;
    }
    final generation = ++_generation;
    setState(() {
      _reading = true;
      _message = '';
    });
    try {
      Object raw = await _web!.runJavaScriptReturningResult(
        widget.academic?.script(widget.term) ??
            OfficialTimetableReader.script(widget.term),
      );
      for (var i = 0; i < 2 && raw is String; i++) {
        if (raw.length > 500000) throw ApiException('课表数据过大，未覆盖旧课表');
        raw = jsonDecode(raw);
      }
      if (!mounted || generation != _generation) return;
      if (raw is! Map) throw ApiException('课表内容未加载完整，请先查询后再读取');
      final data = Map<String, dynamic>.from(raw);
      final academic = widget.academic;
      if (academic != null) {
        if (academic == OfficialAcademicPage.scores) {
          if (data['noScores'] != true &&
              academic.parseScores(data, widget.term, widget.account).isEmpty) {
            data['noScores'] = true;
          }
        } else {
          academic.rows(data, widget.term, widget.account);
        }
      }
      final result = academic == null
          ? OfficialTimetableReader.normalize(data, widget.term, widget.account)
          : data;
      if (mounted &&
          generation == _generation &&
          ModalRoute.of(context)?.isCurrent == true) {
        await _finish(result);
      }
    } catch (e) {
      if (mounted && generation == _generation) {
        if (e is! ApiException) {
          debugPrint('Official query result read failed: ${e.runtimeType}');
        }
        final message = e is ApiException ? e.message : '读取未完成，已保留原数据，请查询后重试。';
        _lastReadError = message;
        setState(() => _message = automatic ? '' : message);
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _reading = false);
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    _automation?.cancel();
    super.dispose();
  }

  Widget _controls() => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.term.label, style: Theme.of(context).textTheme.titleMedium),
        if (_message.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 20,
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _message,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        Text(
          _automating
              ? '正在连接学校并查询。若出现学校登录页，请完成认证。'
              : '可在学校页面查询后手动读取。如有多页，请调大每页条数。',
        ),
        const SizedBox(height: 12),
        if (_web == null)
          FilledButton.icon(
            onPressed: _connecting ? null : _connect,
            icon: const Icon(Icons.login_rounded),
            label: Text(_connecting ? '正在连接…' : '连接官方教务'),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: _reading || _loading
                    ? null
                    : () => _web!.loadRequest(Uri.parse(_entryUrl)),
                child: Text(widget.academic == null ? '进入学生课表' : '进入$_label查询'),
              ),
              if (!_automating)
                OutlinedButton(
                  onPressed: _connecting ? null : _connect,
                  child: const Text('重新同步'),
                ),
              // Only offered once the official result page is open; a greyed
              // button elsewhere only raises "why can't I tap this".
              if (_onTable)
                FilledButton.icon(
                  onPressed: !_loading && !_reading ? () => _read() : null,
                  icon: const Icon(Icons.download_rounded),
                  label: Text(_reading ? '正在读取…' : '读取所选学期$_label'),
                ),
            ],
          ),
        if (_web == null) ...[
          const SizedBox(height: 20),
          if (widget.academic == null)
            const Text('读取课程、教师、教室、节次、周次、考核方式、学分及其他课程。无固定时间课程放在学期课程清单，不挤入周课表。'),
          const SizedBox(height: 12),
          const Text(
            '学校查询页目前使用 HTTP，请在可信校园网络操作。登录由学校处理。应用内的官方页面可复用登录状态，退出账号时清理。',
          ),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('从官方教务导入$_label')),
    body: SafeArea(
      top: false,
      // A firewall block page carries nothing the student can act on; keep the
      // explanation full-width and offer the page only on request.
      child: _saving
          ? const SyncProgressPanel(status: '正在保存成绩')
          : _noScores || _saveError != null
          ? Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.school_outlined,
                      size: 48,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 16),
                    Text(widget.term.label),
                    const SizedBox(height: 8),
                    Text(
                      _saveError == null ? '暂未查到成绩' : '成绩未保存',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _saveError ?? '本次查询返回 0 条记录，之前的成绩已保留。请核对学期后重试。',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: _retryScores,
                      icon: const Icon(Icons.refresh),
                      label: const Text('重新查询'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('返回成绩页'),
                    ),
                  ],
                ),
              ),
            )
          : _native
          ? SyncProgressPanel(status: '正在查询$_label · ${widget.term.label}')
          : _web == null || (_blocked && !_showManually)
          ? ListView(
              children: [
                _controls(),
                if (_web != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => setState(() => _showManually = true),
                        child: const Text('查看学校返回的页面'),
                      ),
                    ),
                  ),
              ],
            )
          : LayoutBuilder(
              builder: (context, c) => Column(
                children: [
                  if (_showPage &&
                      !(_automating &&
                          !_showManually &&
                          isSchoolAuthenticationPage(_finishedUrl)))
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: c.maxHeight * .45),
                      child: SingleChildScrollView(child: _controls()),
                    ),
                  if (_showPage && (_loading || _reading))
                    const LinearProgressIndicator(),
                  Expanded(
                    child: SchoolSyncViewport(
                      controller: _web!,
                      showPage: _showPage,
                      status: _onTable
                          ? '正在读取 $_label · ${widget.term.label}'
                          : '正在连接学校教务',
                      steps: [
                        '连接学校教务',
                        '打开$_label查询页',
                        '选择 ${widget.term.label}',
                        '读取并核对$_label',
                      ],
                      step: _queried
                          ? 3
                          : _onTable
                          ? 2
                          : _openedQueryPage
                          ? 1
                          : 0,
                      pageUrl: _finishedUrl,
                      pageLoading: _loading,
                      preferNativeLogin: !_showManually,
                      onOpenPage: () => setState(() => _showManually = true),
                    ),
                  ),
                ],
              ),
            ),
    ),
  );
}
