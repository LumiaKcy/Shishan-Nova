import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/campus_controller.dart';

import '../services/school_password_login.dart';
import '../services/school_portal.dart';
import 'school_sync_viewport.dart';

Future<void> openSchoolAccount(
  BuildContext context,
  CampusController controller,
) async {
  if (controller.state.busy || controller.state.demo) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final connected = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => SchoolAccountScreen(portal: controller.portal),
    ),
  );
  if (!context.mounted || connected != true) return;
  controller.markSchoolPortalConnected();
  await controller.enterApp();
  if (messenger?.mounted == true) {
    messenger!.showSnackBar(
      const SnackBar(content: Text('已连接学校门户，查询时可复用登录状态')),
    );
  }
}

class SchoolAccountScreen extends StatefulWidget {
  final SchoolPortal portal;
  const SchoolAccountScreen({super.key, required this.portal});

  @override
  State<SchoolAccountScreen> createState() => _SchoolAccountScreenState();
}

class _SchoolAccountScreenState extends State<SchoolAccountScreen> {
  SchoolPortal get portal => widget.portal;
  bool _returning = false;
  late bool _checkingExisting;
  bool _submitted = false;

  // 学校登录会先经过几个中间页。停稳之前一直保留表单，
  // 否则用户填到一半表单会被撤掉、键盘收起。
  bool _settled = false;
  Timer? _settle;

  void _trackRedirects() {
    if (portal.phase != PortalPhase.login) {
      _settle?.cancel();
      if (portal.phase == PortalPhase.failed) _settled = false;
      return;
    }
    if (_settled) return;
    _settle?.cancel();
    if (portal.loading) return;
    if (supportsSchoolPasswordLogin(portal.url)) {
      _settled = true;
    } else {
      // 真停在别的认证页（如短信验证）时，才把网页交给用户。
      _settle = Timer(const Duration(milliseconds: 2500), () {
        if (mounted) setState(() => _settled = true);
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _checkingExisting =
        portal.phase == PortalPhase.connected ||
        portal.phase == PortalPhase.checking;
    portal.foreground = true;
    portal.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(portal.start());
    });
  }

  void _changed() {
    if (!mounted || _returning) return;
    _trackRedirects();
    if (portal.phase == PortalPhase.login && !portal.loading) {
      _checkingExisting = false;
    }
    if (portal.phase == PortalPhase.connected &&
        ModalRoute.of(context)?.isCurrent == true) {
      _returning = true;
      Navigator.of(context).pop(true);
    } else {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _settle?.cancel();
    portal.removeListener(_changed);
    portal.foreground = false;
    if (!_returning && portal.phase != PortalPhase.connected) {
      portal.reset(notify: false);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final checking =
        portal.phase == PortalPhase.checking &&
        (_checkingExisting || _submitted);
    final failed = portal.phase == PortalPhase.failed;
    return Scaffold(
      appBar: AppBar(title: const Text('连接学校账号')),
      body: SafeArea(
        child: Column(
          children: [
            if (failed)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(portal.error),
              ),
            if (failed)
              TextButton(
                onPressed: () => portal.start(retry: true),
                child: const Text('重试'),
              ),
            Expanded(
              child: SchoolSyncViewport(
                controller: portal.web,
                showPage: !checking,
                earlyForm: !_checkingExisting,
                onSubmitted: () {
                  _submitted = true;
                },
                prepareLogin:
                    !checking &&
                    (portal.phase != PortalPhase.login ||
                        !_settled && !_submitted),
                status: _submitted ? '正在确认登录结果' : '正在核验已有登录状态',
                pageUrl: portal.url,
                pageLoading: portal.loading,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
