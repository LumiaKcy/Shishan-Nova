import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/school_password_login.dart';
import 'loading_views.dart';
import 'school_password_form.dart';

bool isSchoolAuthenticationPage(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  return const {
        'cas-paas.hzau.edu.cn',
        'cas.hzau.edu.cn',
        'authx-service.hzau.edu.cn',
      }.contains(uri.host) ||
      uri.pathSegments.any(
        (segment) =>
            const {'login', 'login.html'}.contains(segment.toLowerCase()),
      );
}

/// Shown when the school's web firewall answered with its block page instead of
/// the requested service. Retrying immediately tends to extend the block.
const schoolFirewallBlockedMessage =
    '学校网站的安全防护拦截了这次访问，不是你的账号问题。'
    '请连上校园网或稍等几分钟再试，短时间内反复重试可能延长拦截。';

/// True when the current document is the school WAF block page
/// ("您的请求可能存在威胁，已被拦截"). Read-only text check, no navigation.
Future<bool> isSchoolFirewallBlock(WebViewController web) async {
  try {
    final r = await web.runJavaScriptReturningResult(r'''(() => {
      const t = (document.title || '') + ' ' +
        ((document.body && document.body.innerText) || '').slice(0, 2000);
      return /请求已被阻断|已被拦截/.test(t) && /EventID|拦截时间/i.test(t);
    })()''');
    return r.toString() == 'true';
  } catch (_) {
    return false;
  }
}

/// Keep the official page attached while syncing, but present native progress
/// and exclude the covered page from gestures and accessibility.
class SchoolSyncViewport extends StatefulWidget {
  const SchoolSyncViewport({
    super.key,
    required this.controller,
    required this.showPage,
    required this.status,
    this.onOpenPage,
    this.pageUrl = '',
    this.pageLoading = false,
    this.preferNativeLogin = true,
    this.prepareLogin = false,
    this.earlyForm = false,
    this.onSubmitted,
    this.steps = const [],
    this.step = 0,
  });

  /// Optional named phases shown as a checklist under the status.
  final List<String> steps;
  final int step;

  final WebViewController? controller;
  final bool prepareLogin;
  final bool earlyForm;
  final VoidCallback? onSubmitted;
  final bool showPage;
  final String status;
  final VoidCallback? onOpenPage;
  final String pageUrl;
  final bool pageLoading;
  final bool preferNativeLogin;

  @override
  State<SchoolSyncViewport> createState() => _SchoolSyncViewportState();
}

class _SchoolSyncViewportState extends State<SchoolSyncViewport> {
  Timer? _poll;
  int _revision = 0;
  bool _ready = false, _submitting = false, _showSchoolLogin = false;

  bool get _nativeLogin =>
      widget.preferNativeLogin &&
      widget.showPage &&
      !_showSchoolLogin &&
      supportsSchoolPasswordLogin(widget.pageUrl);

  @override
  void initState() {
    super.initState();
    _observeLogin();
  }

  @override
  void didUpdateWidget(SchoolSyncViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller ||
        widget.pageUrl != oldWidget.pageUrl ||
        widget.showPage != oldWidget.showPage ||
        widget.preferNativeLogin != oldWidget.preferNativeLogin) {
      _poll?.cancel();
      _revision++;
      _ready = _submitting = false;
      if (widget.controller != oldWidget.controller ||
          !widget.prepareLogin &&
              !supportsSchoolPasswordLogin(widget.pageUrl)) {
        _showSchoolLogin = false;
      }
      _observeLogin();
    } else if (!widget.preferNativeLogin) {
      _poll?.cancel();
      _revision++;
    }
  }

  void _openSchoolLogin() {
    _poll?.cancel();
    _revision++;
    setState(() => _showSchoolLogin = true);
  }

  void _observeLogin() {
    if (!_nativeLogin) return;
    _poll?.cancel();
    final revision = ++_revision;
    final deadline = Stopwatch()..start();
    var checking = false;
    _poll = Timer.periodic(const Duration(milliseconds: 300), (_) async {
      if (revision != _revision || !_nativeLogin) return;
      if (deadline.elapsed >= const Duration(seconds: 12)) {
        _openSchoolLogin();
        return;
      }
      if (checking || widget.controller == null) return;
      checking = true;
      try {
        final result = await widget.controller!.runJavaScriptReturningResult(
          schoolPasswordLoginStatus(widget.pageUrl),
        );
        if (!mounted || revision != _revision) return;
        final status = result.toString().replaceAll('"', '');
        switch (status) {
          case 'ready':
            if (!_submitting) {
              _poll?.cancel();
              setState(() => _ready = true);
            }
          case 'challenge' || 'unavailable':
            _openSchoolLogin();
        }
      } catch (_) {
        // A redirect can interrupt JavaScript while a page is changing.
      } finally {
        checking = false;
      }
    });
  }

  Future<void> _submit(String account, String password) async {
    if (!_nativeLogin || !_ready || _submitting) return;
    widget.onSubmitted?.call();
    setState(() => _submitting = true);
    final revision = _revision;
    try {
      final result = await widget.controller!.runJavaScriptReturningResult(
        schoolPasswordLoginSubmit(widget.pageUrl, account, password),
      );
      if (!mounted || revision != _revision) return;
      if (result.toString().replaceAll('"', '') == 'submitted') {
        _observeLogin();
      } else {
        _openSchoolLogin();
      }
    } catch (_) {
      if (mounted && revision == _revision) _openSchoolLogin();
    }
  }

  @override
  void dispose() {
    _revision++;
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A CAS redirect during a sync often resolves without user input.
    final waiting =
        _nativeLogin && !widget.earlyForm && (!_ready || widget.pageLoading);
    final form =
        (_nativeLogin && !waiting) ||
        (widget.prepareLogin && !_showSchoolLogin);
    final showPage =
        widget.showPage && !waiting && !form && widget.controller != null;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (widget.controller != null)
          ExcludeSemantics(
            excluding: !showPage,
            child: IgnorePointer(
              ignoring: !showPage,
              child: WebViewWidget(controller: widget.controller!),
            ),
          ),
        if (form)
          SchoolPasswordForm(
            key: const ValueKey('school-form'),
            ready:
                _ready &&
                _nativeLogin &&
                (widget.earlyForm || !widget.pageLoading),
            submitting: _submitting,
            onSubmit: _submit,
            onOpenPage: widget.controller == null ? null : _openSchoolLogin,
          )
        else if (!showPage)
          SyncProgressPanel(
            status: widget.status,
            steps: widget.steps,
            step: widget.step,
            onOpenPage: widget.onOpenPage,
          ),
      ],
    );
  }
}
