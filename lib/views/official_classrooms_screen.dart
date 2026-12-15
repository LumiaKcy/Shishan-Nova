import 'components.dart';
import 'loading_views.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../controllers/campus_controller.dart';
import '../models/models.dart';
import '../services/official_classrooms.dart';
import '../services/school_calendar.dart';
import 'official_links.dart';
import 'school_sync_viewport.dart';
import 'service_components.dart';

class OfficialClassroomsScreen extends StatefulWidget {
  final CampusController controller;
  const OfficialClassroomsScreen({super.key, required this.controller});

  @override
  State<OfficialClassroomsScreen> createState() =>
      _OfficialClassroomsScreenState();
}

class _OfficialClassroomsScreenState extends State<OfficialClassroomsScreen> {
  static const buildings = {'一教': 'A1', '二教': 'A2', '三教': 'A3', '四教': 'A4'};
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  String _building = '三教';
  final _periods = <int>{1, 2};
  List<Map<String, dynamic>>? _rows;
  String? _error;

  Future<void> _search(Term term, int week) async {
    final result = await Navigator.of(context).push<List<Map<String, dynamic>>>(
      MaterialPageRoute(
        builder: (_) => _ClassroomSync(
          term: term,
          week: week,
          day: _date.weekday,
          periods: _periods.toList()..sort(),
          building: buildings[_building]!,
        ),
      ),
    );
    if (mounted && result != null) setState(() => _rows = result);
  }

  void _change(VoidCallback change) => setState(() {
    change();
    _rows = null;
    _error = null;
  });

  @override
  Widget build(BuildContext context) {
    final term = Term.current(_date);
    final snapshot = widget.controller.state.snapshot;
    final start =
        (snapshot?.term == term ? snapshot?.startDate : null) ??
        recommendedTeachingStart(term);
    final week = currentWeek(start, _date);
    final periods = _periods.toList()..sort();
    return ServiceFrame(
      title: '空教室',
      demo: false,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.calendar_month_rounded),
            label: Text(
              MaterialLocalizations.of(context).formatFullDate(_date),
            ),
            onPressed: () async {
              final date = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (date != null && mounted) _change(() => _date = date);
            },
          ),
          const SizedBox(height: 12),
          ServiceChoice(
            label: '教学楼',
            value: _building,
            options: buildings.keys.toList(),
            onChanged: (value) => _change(() => _building = value),
          ),
          const SizedBox(height: 12),
          Text(week == null ? term.label : '${term.label} · 第 $week 周'),
          const SizedBox(height: 8),
          Text('节次筛选', style: Theme.of(context).textTheme.titleMedium),
          Wrap(
            spacing: 6,
            children: [
              for (var i = 1; i <= 12; i++)
                FilterChip(
                  label: Text('第 $i 节'),
                  selected: _periods.contains(i),
                  onSelected: (selected) => _change(() {
                    if (selected) {
                      _periods.add(i);
                    } else {
                      _periods.remove(i);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            icon: const Icon(Icons.search_rounded),
            onPressed: _periods.isEmpty
                ? null
                : () {
                    if (week == null) {
                      setState(() => _error = '日期无法换算成教学周，请核对课表开学日期或选择学期内日期。');
                      return;
                    }
                    _search(term, week);
                  },
            label: const Text('查询空教室'),
          ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (_rows case final rows?) ...[
            const SizedBox(height: 16),
            Text('第 ${periods.join('、')} 节均空闲 · ${rows.length} 间'),
            for (final room in rows)
              Card.filled(
                child: ListTile(
                  leading: const Icon(Icons.meeting_room_outlined),
                  title: Text(room['name'] as String),
                  subtitle: Text(
                    [
                      if ((room['floor'] as String).isNotEmpty)
                        '${room['floor']} 楼',
                      if ((room['seats'] as String).isNotEmpty)
                        '${room['seats']} 个排课座位',
                    ].join(' · '),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 16),
          const Text('结果来自学校空闲教室查询，显示本部且当前账号可查询的场地。'),
          TextButton(
            onPressed: () => openOfficialLink(
              context,
              'https://bksy.hzau.edu.cn/info/1237/12764.htm',
            ),
            child: const Text('查看学校查询说明'),
          ),
        ],
      ),
    );
  }
}

class _ClassroomSync extends StatefulWidget {
  final Term term;
  final int week, day;
  final List<int> periods;
  final String building;

  const _ClassroomSync({
    required this.term,
    required this.week,
    required this.day,
    required this.periods,
    required this.building,
  });

  @override
  State<_ClassroomSync> createState() => _ClassroomSyncState();
}

class _ClassroomSyncState extends State<_ClassroomSync> {
  WebViewController? _web;
  Timer? _timer;
  String _url = '';
  bool _loading = true, _checking = false, _showPage = false;
  String? _error;
  int _navigation = 0;
  final _elapsed = Stopwatch()..start();

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      final web = WebViewController();
      await web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await web.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null || uri.userInfo.isNotEmpty) {
              return NavigationDecision.prevent;
            }
            final allowed =
                (uri.host == OfficialClassrooms.host &&
                    (uri.scheme == 'http' || uri.scheme == 'https')) ||
                (uri.scheme == 'https' &&
                    const {
                      'cas.hzau.edu.cn',
                      'cas-paas.hzau.edu.cn',
                      'authx-service.hzau.edu.cn',
                    }.contains(uri.host));
            return allowed
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onPageStarted: (_) {
            _navigation++;
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (url) {
            if (!mounted) return;
            setState(() {
              _url = url;
              _loading = false;
            });
            unawaited(_read(web));
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              _stop('学校空教室页面未能打开，请返回后重试');
            }
          },
        ),
      );
      if (!mounted) return;
      setState(() => _web = web);
      await web.loadRequest(Uri.parse(OfficialClassrooms.entryUrl));
      if (!mounted || _error != null) return;
      _timer = Timer.periodic(
        const Duration(milliseconds: 600),
        (_) => unawaited(_read(web)),
      );
    } catch (_) {
      if (mounted) _stop('无法打开学校空教室查询');
    }
  }

  void _stop(String message) {
    _timer?.cancel();
    setState(() => _error = message);
  }

  Future<void> _read(WebViewController web) async {
    if (!mounted || _error != null) return;
    if (!_loading && isSchoolAuthenticationPage(_url)) {
      _elapsed.reset();
      return;
    }
    if (!_loading && !_checking && await isSchoolFirewallBlock(web)) {
      if (mounted && _error == null) _stop(schoolFirewallBlockedMessage);
      return;
    }
    if (_elapsed.elapsed >= const Duration(seconds: 55)) {
      _stop('学校空教室查询超时，请返回后重试');
      return;
    }
    if (_checking ||
        _loading ||
        Uri.tryParse(_url)?.path != OfficialClassrooms.path) {
      return;
    }
    _checking = true;
    final navigation = _navigation;
    try {
      Object? raw = await web.runJavaScriptReturningResult(
        OfficialClassrooms.script(
          term: '${widget.term.year}-${widget.term.semester == 1 ? '3' : '12'}',
          week: widget.week,
          weekday: widget.day,
          periods: widget.periods,
          building: widget.building,
        ),
      );
      for (var i = 0; i < 2 && raw is String; i++) {
        raw = jsonDecode(raw);
      }
      if (!mounted ||
          navigation != _navigation ||
          _error != null ||
          raw is! Map ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final data = raw;
      if (data['state'] == 'error' && data['message'] is String) {
        _stop(data['message'] as String);
      } else if (data['state'] == 'done' && data['rows'] is List) {
        final seen = <String>{};
        final rooms = <Map<String, dynamic>>[];
        for (final row in data['rows'] as List) {
          if (row is! Map<String, dynamic> ||
              [
                'name',
                'code',
                'floor',
                'seats',
                'building',
              ].any((key) => row[key] is! String) ||
              (row['name'] as String).isEmpty ||
              (row['code'] as String).isEmpty ||
              !seen.add(row['code'] as String)) {
            _stop('学校返回的教室编号或字段不完整');
            return;
          }
          rooms.add(row);
        }
        _timer?.cancel();
        Navigator.of(context).pop(rooms);
      }
    } catch (_) {
      // The school's page can still be loading; bounded polling retries.
    } finally {
      _checking = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('学校空教室查询')),
    body: _error != null
        ? ListView(
            padding: const EdgeInsets.all(16),
            children: [
              EmptyState(
                icon: Icons.cloud_off_rounded,
                title: '这次没查到',
                subtitle: _error!,
                action: FilledButton.tonal(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('返回修改条件'),
                ),
              ),
            ],
          )
        : _web == null
        ? SyncProgressPanel(status: '正在查询第 ${widget.week} 周的空教室')
        : SchoolSyncViewport(
            controller: _web!,
            showPage: _showPage || isSchoolAuthenticationPage(_url),
            pageUrl: _url,
            pageLoading: _loading,
            preferNativeLogin: !_showPage,
            status: '正在查询第 ${widget.week} 周的空教室',
            onOpenPage: () => setState(() => _showPage = true),
          ),
  );
}
