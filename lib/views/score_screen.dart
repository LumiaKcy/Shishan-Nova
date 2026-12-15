import '../services/official_academic_reader.dart';
import 'official_academic_import.dart';

import 'package:flutter/material.dart';

import '../theme/theme.dart';

import 'adaptive_layout.dart';

import 'package:intl/intl.dart';

import '../controllers/campus_controller.dart';
import '../controllers/score_controller.dart';
import '../models/models.dart';
import '../theme/motion.dart';
import 'components.dart';

class ScoreScreen extends StatelessWidget {
  final CampusController controller;

  const ScoreScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final state = controller.state;
    final snapshot = state.snapshot;
    final scores = snapshot?.scores ?? [];
    final tools = controller.scoreTools;
    final visible = filterScores(scores, tools);
    final summary = scoresForSummary(scores, tools);
    final gpa = weightedGpa(summary);
    final totalCredits = summary.fold<double>(
      0.0,
      (acc, s) => acc + (s.credit ?? 0.0),
    );
    final categories =
        scores
            .map((s) => s.category.trim())
            .where((c) => c.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    final cs = Theme.of(context).colorScheme;

    final term = snapshot?.scoreTerm ?? Term.latestGraded();
    final hasScores = snapshot != null && snapshot.scoresAt != 0;

    return ListView(
      padding: withBottomInset(
        context,
        const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
      children: [
        if (state.demo)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: StatusPill('演示成绩 · 示例数据，不代表真实成绩', tone: Tone.tertiary),
          ),

        // ─── Term Picker ───
        Material(
          // 描边画在自己的 Material 上：画在页面 Material 上时，上方内容变高后描边会留在旧位置。
          type: MaterialType.transparency,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: cs.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            title: const Text('学期'),
            subtitle: Text(term.label),
            trailing: const Icon(Icons.arrow_drop_down_rounded),
            onTap: () {
              showDialog(
                context: context,
                builder: (context) => TermPickerDialog(
                  currentTerm: term,
                  onSelect: (t) => openOfficialAcademicImport(
                    context,
                    controller,
                    OfficialAcademicPage.scores,
                    t,
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),

        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48))
              .copyWith(shape: AppTheme.buttonShape(16)),
          onPressed: state.busy
              ? null
              : () => openOfficialAcademicImport(
                  context,
                  controller,
                  OfficialAcademicPage.scores,
                  term,
                ),
          icon: const Icon(Icons.search_rounded),
          label: Text(state.busy ? '正在查询…' : '查询所选学期成绩'),
        ),
        const SizedBox(height: 16),

        if (hasScores) ...[
          if (!state.demo)
            Text(
              snapshot.scoreSource == 'official'
                  ? '官方教务 · ${scores.length} 门 · ${DateFormat('MM-dd HH:mm:ss').format(DateTime.fromMillisecondsSinceEpoch(snapshot.scoresAt))} 同步'
                  : '历史离线数据',
            ),

          // ─── GPA Hero Card ───
          HeroCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tools.manual ? '所选课程 · 学分加权绩点' : '筛选结果 · 学分加权绩点',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: RollingNumber(
                        value: gpa,
                        style: const TextStyle(
                          fontSize: 48,
                          fontWeight: FontWeight.w900,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: cs.onPrimaryContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        children: [
                          Text(
                            '${summary.length}',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: cs.primaryContainer,
                            ),
                          ),
                          Text(
                            '门课程',
                            style: TextStyle(
                              fontSize: 10,
                              color: cs.primaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${totalCredits.toStringAsFixed(1)} 学分 · 按接口返回的绩点与学分加权；缺少数据的课程不计入，仅供参考。',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ─── Filter & Search Panel ───
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KeywordField(
                  query: tools.query,
                  hintText: '搜索课程名称',
                  fillColor: cs.surface,
                  onChanged: (val) =>
                      controller.updateScoreTools(tools.copyWith(query: val)),
                ),
                const SizedBox(height: 12),

                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _MenuFilterChip<String>(
                      tooltip: '按课程性质筛选',
                      // 菜单把 null 当作取消，「全部」用空字符串表示。
                      value: tools.category ?? '',
                      active: tools.category != null,
                      options: {'': '全部课程性质', for (final c in categories) c: c},
                      onSelected: (cat) => controller.updateScoreTools(
                        tools.copyWith(
                          category: cat,
                          clearCategory: cat.isEmpty,
                        ),
                      ),
                    ),
                    _MenuFilterChip<ScoreStatus>(
                      tooltip: '按成绩状态筛选',
                      value: tools.status,
                      active: tools.status != ScoreStatus.all,
                      options: {for (final s in ScoreStatus.values) s: s.label},
                      onSelected: (st) => controller.updateScoreTools(
                        tools.copyWith(status: st),
                      ),
                    ),
                    _MenuFilterChip<ScoreSort>(
                      tooltip: '选择排序方式',
                      value: tools.sort,
                      active: tools.sort != ScoreSort.original,
                      options: {for (final s in ScoreSort.values) s: s.label},
                      onSelected: (srt) => controller.updateScoreTools(
                        tools.copyWith(sort: srt),
                      ),
                    ),

                    if (tools.hasFilters)
                      ActionChip(
                        avatar: const Icon(Icons.restart_alt_rounded, size: 16),
                        label: const Text('重置筛选'),
                        onPressed: () =>
                            controller.updateScoreTools(tools.resetFilters()),
                      ),
                  ],
                ),
                const Divider(height: 24),

                // Manual Selection Toggle
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '手动选择统计课程',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          tools.manual
                              ? '已选 ${scores.where((s) => tools.selected.contains(scores.indexOf(s))).length} 门'
                              : '默认统计当前筛选结果',
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    Switch(
                      value: tools.manual,
                      onChanged: (enabled) {
                        controller.updateScoreTools(
                          tools.copyWith(
                            manual: enabled,
                            selected: enabled
                                ? visible.map((e) => e.index).toSet()
                                : const {},
                          ),
                        );
                      },
                    ),
                  ],
                ),

                if (tools.manual) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      OutlinedButton(
                        onPressed: () {
                          controller.updateScoreTools(
                            tools.copyWith(
                              selected: {
                                ...tools.selected,
                                ...visible.map((e) => e.index),
                              },
                            ),
                          );
                        },
                        child: const Text('选中当前结果'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () {
                          controller.updateScoreTools(
                            tools.copyWith(selected: const {}),
                          );
                        },
                        child: const Text('清空所选'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ─── Score List Header ───
          SectionHeader('课程成绩', '显示 ${visible.length} / ${scores.length} 门'),

          if (scores.isEmpty)
            const EmptyState(
              icon: Icons.hourglass_empty_rounded,
              title: '成绩还没有出现',
              subtitle: '本次查询成功，但所选学期没有成绩数据。',
            )
          else if (visible.isEmpty)
            EmptyState(
              icon: Icons.search_off_rounded,
              title: '没有符合条件的课程',
              subtitle: '试试调整课程名称、性质或成绩条件。',
              action: FilledButton.tonal(
                onPressed: () =>
                    controller.updateScoreTools(tools.resetFilters()),
                child: const Text('重置筛选，查看全部'),
              ),
            )
          else
            ...visible.asMap().entries.map((entry) {
              final item = entry.value;
              final score = item.score;
              final failed = ScoreStatus.failed.matches(score);
              final isChecked = tools.selected.contains(item.index);

              return SegmentItem(
                index: entry.key,
                count: visible.length,
                color: (tools.manual && isChecked)
                    ? cs.secondaryContainer
                    : null,
                onClick: tools.manual
                    ? () {
                        final next = Set<int>.from(tools.selected);
                        if (next.contains(item.index)) {
                          next.remove(item.index);
                        } else {
                          next.add(item.index);
                        }
                        controller.updateScoreTools(
                          tools.copyWith(selected: next),
                        );
                      }
                    : null,
                child: Row(
                  children: [
                    if (tools.manual)
                      Checkbox(
                        value: isChecked,
                        onChanged: (_) {
                          final next = Set<int>.from(tools.selected);
                          if (next.contains(item.index)) {
                            next.remove(item.index);
                          } else {
                            next.add(item.index);
                          }
                          controller.updateScoreTools(
                            tools.copyWith(selected: next),
                          );
                        },
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            score.name,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${score.category.isNotEmpty ? score.category : "未标注性质"} · ${score.credit != null ? "${score.credit} 学分" : "—"} · 绩点 ${score.gpa ?? "—"}',
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: failed ? cs.errorContainer : cs.primaryContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        score.value,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: failed
                              ? cs.onErrorContainer
                              : cs.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),

          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              '更新于 ${DateFormat('MM.dd HH:mm').format(DateTime.fromMillisecondsSinceEpoch(snapshot.scoresAt))}',
              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ),
        ] else
          const EmptyState(
            icon: Icons.grade_rounded,
            title: '看看这一学期的收获',
            subtitle: '选择学期，查询课程成绩和学分加权绩点。',
          ),
      ],
    );
  }
}

/// 点开菜单选一项的筛选标签。标签只负责外观，点击、焦点都交给外层菜单按钮，
/// 否则标签会先接住点击，菜单打不开。
class _MenuFilterChip<T> extends StatelessWidget {
  final String tooltip;
  final T value;
  final bool active;
  final Map<T, String> options;
  final ValueChanged<T> onSelected;

  const _MenuFilterChip({
    required this.tooltip,
    required this.value,
    required this.active,
    required this.options,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
    tooltip: tooltip,
    initialValue: value,
    borderRadius: BorderRadius.circular(50),
    onSelected: onSelected,
    itemBuilder: (_) => [
      for (final e in options.entries)
        PopupMenuItem(value: e.key, child: Text(e.value)),
    ],
    child: ExcludeFocus(
      child: IgnorePointer(
        child: FilterChip(
          selected: active,
          label: Text(options[value] ?? '$value'),
          onSelected: (_) {},
        ),
      ),
    ),
  );
}
