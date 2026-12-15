import 'package:flutter/material.dart';

import '../theme/theme.dart';

import 'package:intl/intl.dart';

import '../controllers/campus_controller.dart';
import '../models/models.dart';
import '../models/sports_scores.dart';
import '../services/secure_storage.dart';
import 'components.dart';
import 'sports_import_screen.dart';

class SportsScoresSection extends StatefulWidget {
  final CampusController controller;
  const SportsScoresSection({super.key, required this.controller});
  @override
  State<SportsScoresSection> createState() => _SportsScoresSectionState();
}

class _SportsScoresSectionState extends State<SportsScoresSection> {
  SportsReport? _report;
  String? _account, _term;
  int? _at;
  int _generation = 0;
  bool _busy = false;
  String? _error;
  String? get _user =>
      widget.controller.state.demo ? 'demo' : widget.controller.accountUsername;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _account = _user;
    _restore();
  }

  void _changed() {
    if (_account == _user) return;
    setState(() {
      _account = _user;
      _report = null;
      _term = null;
      _at = null;
      _error = null;
    });
    _restore();
  }

  Future<void> _restore() async {
    final generation = ++_generation, user = _account;
    if (user == null || user == 'demo') return;
    try {
      final saved = await StorageService.loadServiceData('sports', user);
      if (!mounted || generation != _generation || saved == null) return;
      final report = SportsReport.parse(
        Map<String, dynamic>.from(saved['data'] as Map),
        user,
      );
      setState(() {
        _report = report;
        _at = saved['at'] as int?;
      });
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() => _error = '本机体育成绩未能恢复，可重新查询。');
      }
    }
  }

  Future<void> _query() async {
    if (_busy || widget.controller.state.busy) return;
    if (widget.controller.state.demo) {
      setState(() {
        _report = demoSportsReport;
        _at = null;
      });
      return;
    }
    final user = _account, generation = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final raw = await Navigator.of(context).push<Map<String, dynamic>>(
        MaterialPageRoute(builder: (_) => const SportsImportScreen()),
      );
      if (!mounted ||
          generation != _generation ||
          _account != user ||
          raw == null) {
        return;
      }
      final report = await widget.controller.saveSportsImport(raw);
      if (!mounted || generation != _generation || _account != user) return;
      setState(() {
        _report = report;
        _term = null;
        _at = DateTime.now().millisecondsSinceEpoch;
      });
    } catch (e) {
      if (mounted && generation == _generation) {
        setState(
          () => _error = e is ApiException ? e.message : '体育成绩未能保存，请重新查询。',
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
  Widget build(BuildContext context) {
    final courses =
        _report?.courses
            .where((c) => _term == null || c.termLabel == _term)
            .toList() ??
        [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('体育课分项', '健康云 · 专项、理论、体测、环湖跑'),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48))
              .copyWith(shape: AppTheme.buttonShape(16)),
          onPressed: _busy || widget.controller.state.busy ? null : _query,
          icon: const Icon(Icons.sports_score_rounded),
          label: Text(
            _busy
                ? '正在查询…'
                : _report == null
                ? '查询健康云体育成绩'
                : '更新健康云体育成绩',
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            '最新课程可能只录入了体测折算分，不代表体育课最终总评；专项、理论和环湖跑以平台实际录入为准。',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_at != null)
          Text(
            '本机缓存 · ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.fromMillisecondsSinceEpoch(_at!))}',
            style: const TextStyle(fontSize: 12),
          ),
        if (_report != null) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey('${_term}_${_report.hashCode}'),
            initialValue: _term ?? '',
            isExpanded: true,
            decoration: InputDecoration(
              filled: true,
              fillColor: Theme.of(context).colorScheme.surfaceContainerLow,
              prefixIcon: const Icon(Icons.filter_list_rounded),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
            items: [
              const DropdownMenuItem(value: '', child: Text('全部学期')),
              for (final t in _report!.courses.map((c) => c.termLabel).toSet())
                DropdownMenuItem(value: t, child: Text(t)),
            ],
            onChanged: (t) => setState(() => _term = t == '' ? null : t),
          ),
          for (final course in courses) SportsScoreCard(course: course),
        ],
      ],
    );
  }
}

class SportsScoreCard extends StatelessWidget {
  final SportsCourseScore course;
  const SportsScoreCard({super.key, required this.course});
  @override
  Widget build(BuildContext context) => Card.filled(
    // 与页面其他圆角列表左右对齐，不用卡片默认的四周外边距。
    margin: const EdgeInsets.only(top: 8),
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    clipBehavior: Clip.antiAlias,
    child: ExpansionTile(
      shape: const Border(),
      collapsedShape: const Border(),
      key: PageStorageKey(
        'sports:${course.year}:${course.semester}:${course.course}',
      ),
      title: Text(course.course),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(course.termLabel),
          Text(
            course.onlyFitness ? '仅含体测折算分 · 非最终总评' : '平台当前成绩 · 以最终公布为准',
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            '${course.onlyFitness ? '当前折算阶段分' : '平台学期得分'}：${course.termScore.isEmpty ? '未提供' : course.termScore}',
          ),
        ],
      ),
      childrenPadding: const EdgeInsets.all(16),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (course.teacher.isNotEmpty) Text('教师：${course.teacher}'),
        const SizedBox(height: 8),
        for (final item in course.items)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name, style: Theme.of(context).textTheme.titleSmall),
                Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    for (final f in [
                      ('成绩', item.result),
                      ('得分', item.score),
                      ('折合分', item.converted),
                      ('补考成绩', item.makeupResult),
                      ('补考得分', item.makeupScore),
                    ])
                      Text('${f.$1}：${f.$2.isEmpty ? '未提供' : f.$2}'),
                  ],
                ),
                if (item.recordedAt.isNotEmpty)
                  Text(
                    '录入：${item.recordedAt}',
                    style: const TextStyle(fontSize: 12),
                  ),
              ],
            ),
          ),
        ExpansionTile(
          key: PageStorageKey(
            'sports-raw:${course.year}:${course.semester}:${course.course}',
          ),
          title: const Text('平台原始汇总字段'),
          subtitle: course.onlyFitness ? const Text('阶段值的等级不能用作最终通过结论') : null,
          children: [
            Text(
              '实际得分：${course.actualScore.isEmpty ? '未提供' : course.actualScore}；实际等级：${course.actualGrade.isEmpty ? '未提供' : course.actualGrade}',
            ),
            Text(
              '学期得分：${course.termScore.isEmpty ? '未提供' : course.termScore}；学期等级：${course.termGrade.isEmpty ? '未提供' : course.termGrade}',
            ),
            if (course.special.isNotEmpty) Text('特殊情况：${course.special}'),
          ],
        ),
      ],
    ),
  );
}
