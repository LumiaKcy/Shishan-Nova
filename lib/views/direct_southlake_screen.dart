import '../services/running_reader.dart';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../controllers/campus_controller.dart';
import '../models/models.dart';
import '../models/direct_running.dart';
import '../models/campus_services.dart';
import '../services/secure_storage.dart';
import 'adaptive_layout.dart';
import 'components.dart';
import 'service_components.dart';
import 'sports_import_screen.dart';

class SouthLakeScreen extends StatefulWidget {
  final CampusController controller;
  const SouthLakeScreen({super.key, required this.controller});
  @override
  State<SouthLakeScreen> createState() => _SouthLakeScreenState();
}

class _SouthLakeScreenState extends State<SouthLakeScreen> {
  DirectRunningReport? _report;
  SouthLakeRecords? _legacy;
  String? _account, _filter, _error;
  int? _at;
  int _generation = 0, _page = 0;
  bool _busy = false, _restoring = true;
  DateTime _date = DateTime.now();
  Term _term = Term.current();
  String? get _user =>
      widget.controller.state.demo ? 'demo' : widget.controller.accountUsername;
  RunningQuery get _query => RunningQuery(
    _term.year,
    _term.semester,
    DateFormat('yyyy-MM-dd').format(_date),
  );
  @override
  void initState() {
    super.initState();
    _account = _user;
    widget.controller.addListener(_changed);
    _restore();
  }

  void _changed() {
    if (_account == _user) return;
    setState(() {
      _account = _user;
      _report = null;
      _legacy = null;
      _at = null;
      _filter = null;
      _error = null;
      _restoring = true;
      _page = 0;
    });
    _restore();
  }

  Future<void> _restore() async {
    final generation = ++_generation, user = _account;
    try {
      if (user == null || user == 'demo') return;
      final saved = await StorageService.loadServiceData(
        'southlake_direct',
        user,
      );
      final legacy = saved == null
          ? await StorageService.loadServiceData('southlake', user)
          : null;
      if (!mounted || generation != _generation) return;
      if (saved != null) {
        final report = DirectRunningReport.parse(
          Map<String, dynamic>.from(saved['data'] as Map),
          user,
        );
        setState(() {
          _report = report;
          _at = saved['at'] as int?;
        });
      } else if (legacy != null) {
        setState(
          () =>
              _legacy = SouthLakeRecords.fromResponse({'data': legacy['data']}),
        );
      }
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() => _error = '本机跑步记录未能恢复，可重新连接健康云查询。');
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _restoring = false);
      }
    }
  }

  Future<void> _load() async {
    if (_busy || _restoring || widget.controller.state.busy) return;
    final query = _query;
    if (widget.controller.state.demo) {
      setState(() {
        _report = demoRunningReport(query);
        _filter = null;
        _page = 0;
        _error = null;
      });
      return;
    }
    final generation = ++_generation, user = _account;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      bool active() => mounted && generation == _generation && user == _account;
      final direct = await RunningReader.read(query, user, active);
      if (!mounted || !active()) return;
      final raw =
          direct ??
          await Navigator.of(context).push<Map<String, dynamic>>(
            MaterialPageRoute(
              builder: (_) =>
                  SportsImportScreen(runningQuery: query, account: user),
            ),
          );
      if (!mounted ||
          generation != _generation ||
          user != _account ||
          raw == null) {
        return;
      }
      final report = await widget.controller.saveRunningImport(raw, query);
      if (!mounted || generation != _generation || user != _account) return;
      setState(() {
        _report = report;
        _legacy = null;
        _filter = null;
        _page = 0;
        _at = DateTime.now().millisecondsSinceEpoch;
      });
    } catch (e) {
      if (mounted && generation == _generation) {
        setState(
          () => _error = e is ApiException ? e.message : '官方跑步记录未能保存，已保留上次数据。',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _generation++;
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final locked = _busy || _restoring || widget.controller.state.busy,
          report = _report,
          day = _report?.day;
      final terms =
          report?.terms
              .where((t) => _filter == null || t.label == _filter)
              .toList() ??
          [];
      final changed =
          day != null &&
          (day.query.year != _query.year ||
              day.query.semester != _query.semester ||
              day.query.date != _query.date);
      Widget value(String label, String raw) =>
          Text('$label：${raw.isEmpty ? '平台未提供' : raw}');
      return ServiceFrame(
        title: '南湖跑',
        demo: widget.controller.state.demo,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text('健康云的学期累计次数与每日考勤流水分开展示。'),
            const SizedBox(height: 12),
            ListTile(
              title: const Text('考勤学期'),
              subtitle: Text(_term.label),
              trailing: const Icon(Icons.arrow_drop_down_rounded),
              onTap: locked
                  ? null
                  : () => showDialog(
                      context: context,
                      builder: (_) => TermPickerDialog(
                        currentTerm: _term,
                        onSelect: (t) => setState(() => _term = t),
                      ),
                    ),
            ),
            ListTile(
              title: const Text('考勤日期'),
              subtitle: Text(_query.date),
              trailing: const Icon(Icons.calendar_month_rounded),
              onTap: locked
                  ? null
                  : () async {
                      final selected = await showDatePicker(
                        context: context,
                        initialDate: _date,
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now(),
                      );
                      if (mounted && selected != null) {
                        setState(() => _date = selected);
                      }
                    },
            ),
            FilledButton.icon(
              onPressed: locked ? null : _load,
              icon: const Icon(Icons.directions_run_rounded),
              label: Text(_busy ? '正在查询…' : '查询南湖跑记录'),
            ),
            if (_restoring || _busy) const LinearProgressIndicator(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (_at != null)
              Text(
                '官方数据本机缓存 · ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.fromMillisecondsSinceEpoch(_at!))}',
                style: const TextStyle(fontSize: 12),
              ),
            if (report != null) ...[
              const SizedBox(height: 20),
              Text(
                [
                  report.name,
                  report.college,
                  report.className,
                ].where((s) => s.isNotEmpty).join(' · '),
              ),
              const SectionHeader('学期累计次数', '官方统计原值'),
              DropdownButtonFormField<String>(
                key: ValueKey('direct-run:$_filter:${report.hashCode}'),
                initialValue: _filter ?? '',
                isExpanded: true,
                decoration: const InputDecoration(labelText: '学期统计筛选'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('全部学期')),
                  for (final t in report.terms)
                    DropdownMenuItem(value: t.label, child: Text(t.label)),
                ],
                onChanged: (v) => setState(() => _filter = v == '' ? null : v),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, c) {
                  final columns = c.maxWidth >= expandedWindowWidth
                      ? 3
                      : c.maxWidth >= mediumWindowWidth
                      ? 2
                      : 1;
                  final width = (c.maxWidth - (columns - 1) * 12) / columns;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final t in terms)
                        SizedBox(
                          width: width,
                          child: Card.filled(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(t.label),
                                  const SizedBox(height: 12),
                                  Text(
                                    t.count,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineLarge,
                                  ),
                                  const Text('环湖跑（801）/ 次'),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  '当前官方统计页未提供减免、未减免字段，不将其补零，也不自行推算。',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ],
            if (day != null) ...[
              const SizedBox(height: 12),
              SectionHeader('按日期考勤', day.query.date),
              Text(day.query.termLabel),
              if (changed)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('筛选已更改，下方仍是上次日期和学期的记录，请点击查询更新。'),
                ),
              Text('官方返回 ${day.total} 条流水。流水条数、刷卡次数均不直接换算为环湖跑圈数。'),
              if (day.rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('该日期官方未返回考勤流水；请留意数据同步情况。'),
                ),
              for (final row in day.rows.skip(_page * 20).take(20))
                Card.filled(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.validity(day.kind, day.property),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (day.kind == 'app') ...[
                          value('日期', row.value('dates')),
                          value('距离（km）', row.value('distances')),
                          value('配速（min/km）', row.value('runspeed')),
                        ] else ...[
                          value('项目', row.value('eventname')),
                          value('打卡时间', row.value('swaptime')),
                          value('刷卡次数', row.value('times')),
                          value('刷卡地点', row.value('location')),
                          value('区域', row.value('distrname')),
                          value('跑步时间', row.duration),
                          if (row.value('notmarkreason').isNotEmpty &&
                              row.value('nomark') == '0')
                            value('无效原因', row.value('notmarkreason')),
                        ],
                      ],
                    ),
                  ),
                ),
              if (day.rows.length > 20)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: _page > 0
                          ? () => setState(() => _page--)
                          : null,
                      child: const Text('上一页'),
                    ),
                    Text('第 ${_page + 1} / ${(day.rows.length / 20).ceil()} 页'),
                    TextButton(
                      onPressed: (_page + 1) * 20 < day.rows.length
                          ? () => setState(() => _page++)
                          : null,
                      child: const Text('下一页'),
                    ),
                  ],
                ),
              if (day.truncated) Text('已读取前 ${day.rows.length} 条；其余请到官方页面查看。'),
            ],
            if (report == null && _legacy == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text('连接官方健康云后读取各学期次数，以及所选日期的考勤流水。'),
              ),
            if (_legacy != null)
              Card.filled(
                child: ExpansionTile(
                  title: const Text('历史离线数据（仅供参考）'),
                  subtitle: const Text('同步后显示健康云最新记录'),
                  children: [
                    for (final r in _legacy!.records)
                      ListTile(
                        title: Text(r.term),
                        subtitle: Text('旧来源次数：${r.count}'),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            const Text(
              '查询时自动连接健康云。记录按本机档案加密保存，退出账号时清理。',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      );
    },
  );
}
