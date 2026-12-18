import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'official_timetable_reader.dart';

enum PortalPhase { idle, checking, login, connected, failed }

/// One portal navigation for both background verification and foreground login.
class SchoolPortal extends ChangeNotifier {
  static const _hosts = {
    'jyjx.hzau.edu.cn',
    'cas-paas.hzau.edu.cn',
    'cas.hzau.edu.cn',
    'authx-service.hzau.edu.cn',
  };
  static bool allowed(Uri? uri) =>
      uri != null &&
      uri.scheme == 'https' &&
      uri.port == 443 &&
      uri.userInfo.isEmpty &&
      _hosts.contains(uri.host);

  WebViewController? web;
  PortalPhase phase = PortalPhase.idle;
  String url = '', error = '';
  bool loading = false;
  Timer? _check, _timeout;
  int _epoch = 0, _navigation = 0;
  final _elapsed = Stopwatch();
  bool _closed = false;
  bool foreground = false;

  void _trace(String event) {
    if (kDebugMode) {
      debugPrint('SchoolPortal $event ${_elapsed.elapsedMilliseconds}ms');
    }
  }

  void _stop() {
    _check?.cancel();
    _timeout?.cancel();
  }

  void reset({bool notify = true}) {
    _epoch++;
    _stop();
    final old = web;
    web = null;
    if (old != null &&
        (phase == PortalPhase.checking || phase == PortalPhase.login)) {
      unawaited(old.loadRequest(Uri.parse('about:blank')).catchError((_) {}));
    }
    phase = PortalPhase.idle;
    url = error = '';
    loading = false;
    if (notify && !_closed) notifyListeners();
  }

  void confirm() {
    _trace('verified');
    _stop();
    _epoch++;
    web = null;
    phase = PortalPhase.connected;
    loading = false;
    url = error = '';
    notifyListeners();
    unawaited(_persistSession());
  }

  /// 系统隔一段时间才把登录状态写入存储，刚登录就划掉应用会丢，这里立即写入。
  Future<void> _persistSession() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await const MethodChannel('dev.shishan.campus/official_session')
          .invokeMethod<void>('flush');
    } catch (_) {
      // 写入失败时，系统仍会稍后自行保存。
    }
  }

  Future<void> start({bool retry = false}) async {
    if (_closed ||
        (!retry &&
            (phase == PortalPhase.checking || phase == PortalPhase.login))) {
      return;
    }
    reset(notify: false);
    final epoch = _epoch;
    bool active() => !_closed && epoch == _epoch;
    _elapsed
      ..reset()
      ..start();
    phase = PortalPhase.checking;
    loading = true;
    notifyListeners();
    void fail(String message) {
      if (!active()) return;
      _stop();
      _epoch++;
      _trace('failed');
      phase = PortalPhase.failed;
      error = message;
      loading = false;
      web = null;
      notifyListeners();
    }

    void arm() {
      _timeout?.cancel();
      _timeout = Timer(
        Duration(seconds: foreground ? 25 : 14),
        () => fail('暂时无法确认学校登录状态，请检查网络后重试。'),
      );
    }

    arm();
    try {
      final w = WebViewController();
      await w.setJavaScriptMode(JavaScriptMode.unrestricted);
      void navigate(String address, bool finished) {
        if (!active()) return;
        final uri = Uri.tryParse(address);
        if (!allowed(uri)) return;
        final nav = ++_navigation;
        _check?.cancel();
        url = address;
        loading = !finished;
        final portal = uri!.host == 'jyjx.hzau.edu.cn';
        phase = portal ? PortalPhase.checking : PortalPhase.login;
        _trace(portal ? 'portal' : 'authentication');
        if (!portal && finished) {
          _timeout?.cancel();
          if (!foreground) {
            reset();
            return;
          }
        } else {
          arm();
        }
        notifyListeners();
        if (!portal) return;
        Future<void> probe() async {
          if (!active() || nav != _navigation) return;
          try {
            final result = await w.runJavaScriptReturningResult(r'''(() => {
              if (location.origin !== 'https://jyjx.hzau.edu.cn' ||
                  document.querySelector('input[type="password"]')) return false;
              const content = (document.body?.textContent ?? '').replace(/\s+/g, '');
              return document.title.includes('个人中心') &&
                (content.includes('我的服务') || content.includes('我的课表'));
            })()''');
            if (!active() || nav != _navigation) return;
            if (result.toString() == 'true') {
              confirm();
              return;
            }
          } catch (_) {
            /* document changing */
          }
          if (active() && nav == _navigation) {
            _check = Timer(const Duration(milliseconds: 350), probe);
          }
        }

        unawaited(probe());
      }

      await w.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) {
            if (!active()) return NavigationDecision.prevent;
            if (allowed(Uri.tryParse(r.url))) {
              return NavigationDecision.navigate;
            }
            if (r.isMainFrame) fail('请使用学校账号或短信认证。');
            return NavigationDecision.prevent;
          },
          onPageStarted: (s) => navigate(s, false),
          onPageFinished: (s) async {
            if (!active()) return;
            final nav = _navigation;
            try {
              final current = await w.currentUrl();
              if (active() && nav == _navigation && current != null) {
                navigate(current, true);
              }
            } catch (_) {
              /* bounded by timeout */
            }
          },
          onWebResourceError: (e) {
            if (e.isForMainFrame == true) fail('学校登录页未能打开，请检查网络后重试。');
          },
        ),
      );
      if (!active()) return;
      web = w;
      notifyListeners();
      await w.loadRequest(Uri.parse(OfficialTimetableReader.portalUrl));
    } catch (_) {
      fail('学校登录页未能打开，请稍后重试。');
    }
  }

  @override
  void dispose() {
    _closed = true;
    reset(notify: false);
    super.dispose();
  }
}
