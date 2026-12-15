import 'package:flutter/material.dart';

import '../theme/theme.dart';

import '../controllers/campus_controller.dart';
import '../models/models.dart';
import '../theme/motion.dart';
import '../models/home_layout.dart';
import '../services/calendar_export.dart';
import 'components.dart';
import 'adaptive_layout.dart';
import 'live_time.dart';
import 'service_catalog_view.dart';

class TodayScreen extends StatelessWidget {
  final CampusController controller;
  final VoidCallback onOpenSchedule;
  final VoidCallback? onOpenSports;
  final VoidCallback onOpenScores;
  final VoidCallback onOpenGuides;
  final VoidCallback onOpenCatalog;
  final VoidCallback onOpenServices;
  final VoidCallback onOpenExams;
  final VoidCallback onOpenUpcomingExam;

  const TodayScreen({
    super.key,
    required this.controller,
    required this.onOpenSchedule,
    this.onOpenSports,
    required this.onOpenScores,
    required this.onOpenGuides,
    required this.onOpenCatalog,
    required this.onOpenServices,
    required this.onOpenExams,
    required this.onOpenUpcomingExam,
  });

  /// 每 30 秒重绘一次，让“正在上 / 下一节 / 已上完”随时间变化。

  @override
  Widget build(BuildContext context) {
    return LiveTimeBuilder(builder: _build);
  }

  Widget _build(BuildContext context, DateTime now) {
    final state = controller.state;
    final nextExam = controller.examResult?.next(now);
    final snapshot = state.snapshot;
    final week = currentWeek(snapshot?.startDate, now);
    final imported = snapshot != null && snapshot.tableAt != 0;

    final todayCourses =
        (snapshot?.courses ?? [])
            .where(
              (c) => c.day == now.weekday && (week == null || c.active(week)),
            )
            .toList()
          ..sort((a, b) => a.start.compareTo(b.start));

    // ─── 按当前时间划分：已结束 / 进行中 / 待上 ───
    DateTime at(String hm) {
      final p = hm.split(':');
      return DateTime(
        now.year,
        now.month,
        now.day,
        int.parse(p[0]),
        int.parse(p[1]),
      );
    }

    final spans = todayCourses.map((c) {
      final t = courseTime(c);
      return t == null ? null : (at(t[0]), at(t[1]));
    }).toList();
    bool isDone(int i) => spans[i] != null && !now.isBefore(spans[i]!.$2);
    bool isLive(int i) =>
        spans[i] != null &&
        !now.isBefore(spans[i]!.$1) &&
        now.isBefore(spans[i]!.$2);
    final remaining = [
      for (var i = 0; i < todayCourses.length; i++)
        if (!isDone(i)) i,
    ];
    final liveIdx = [
      for (var i = 0; i < todayCourses.length; i++)
        if (isLive(i)) i,
    ].firstOrNull;
    final nextIdx = [
      for (var i = 0; i < todayCourses.length; i++)
        if (spans[i] != null && now.isBefore(spans[i]!.$1)) i,
    ].firstOrNull;
    final waitingCount = remaining.where((i) => !isLive(i)).length;
    final allDone = todayCourses.isNotEmpty && remaining.isEmpty;

    final tomorrow = now.add(const Duration(days: 1));
    final tomorrowWeek = currentWeek(snapshot?.startDate, tomorrow);
    final tomorrowCourses = tomorrowWeek == null
        ? <Course>[]
        : ((snapshot?.courses ?? [])
              .where((c) => c.day == tomorrow.weekday && c.active(tomorrowWeek))
              .toList()
            ..sort((a, b) => a.start.compareTo(b.start)));

    String where(Course c) => c.room.isNotEmpty ? ' · ${c.room}' : '';
    final heroTitle = allDone
        ? '今天的课\n都上完了'
        : liveIdx != null
        ? '正在上课\n${todayCourses[liveIdx].name}'
        : (nextIdx != null && nextIdx == 0)
        ? '堂课待上\n${spans[0]!.$1.hour.toString().padLeft(2, '0')}:${spans[0]!.$1.minute.toString().padLeft(2, '0')} 开始第一堂'
        : nextIdx != null
        ? '堂课待上\n下一堂 ${courseTime(todayCourses[nextIdx])![0]}'
        : '堂课待上\n按自己的节奏来';
    final heroDetail = allDone
        ? (tomorrowCourses.isEmpty
              ? '明天没有课，好好休息。'
              : '明天 ${tomorrowCourses.length} 堂课 · 第一堂 ${courseTime(tomorrowCourses.first)?[0] ?? '第 ${tomorrowCourses.first.start} 节'} ${tomorrowCourses.first.name}')
        : liveIdx != null
        ? '${courseTime(todayCourses[liveIdx])![1]} 下课${where(todayCourses[liveIdx])} · ${waitingCount > 0 ? '之后还有 $waitingCount 堂课' : '今天最后一堂课'}'
        : nextIdx != null
        ? '${todayCourses[nextIdx].name}${where(todayCourses[nextIdx])}'
        : '课程、地点与时间，出门前看一眼。';

    final overview = HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('今日课程', style: TextStyle(fontSize: 14)),
              StatusPill(
                week != null
                    ? '第 $week 周'
                    : (!imported
                          ? '学期待导入'
                          : (snapshot.startDate == null ? '日期待设置' : '非教学周')),
                tone: Tone.secondary,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (imported &&
                  week != null &&
                  todayCourses.isNotEmpty &&
                  liveIdx == null)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: allDone
                      ? const Icon(Icons.task_alt_rounded, size: 52)
                      : Text(
                          '${remaining.length}',
                          style: const TextStyle(
                            fontSize: 48,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    !imported
                        ? '你的课表，\n还在等你'
                        : snapshot.startDate == null
                        ? '尚未设置\n开学日期'
                        : week == null
                        ? '当前不在\n教学周内'
                        : todayCourses.isEmpty
                        ? '今天没有\n安排课程'
                        : heroTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      height: 1.2,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            !imported
                ? '从学校教务导入一次，之后离线也能看今天的课。'
                : snapshot.startDate == null
                ? '设置第 1 教学周的周一日期后，启用今天课程与自动定位。'
                : week == null
                ? '可手动切换周次查看课表。'
                : todayCourses.isEmpty
                ? (tomorrowCourses.isEmpty
                      ? '明天也没有课，好好休息。'
                      : '明天 ${tomorrowCourses.length} 堂课 · 第一堂 ${courseTime(tomorrowCourses.first)?[0] ?? ''} ${tomorrowCourses.first.name}')
                : heroDetail,
            style: const TextStyle(fontSize: 14),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
              foregroundColor: Theme.of(context).colorScheme.primaryContainer,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ).copyWith(shape: AppTheme.buttonShape(16)),
            onPressed: () {
              if (imported && snapshot.startDate == null) {
                showDialog(
                  context: context,
                  builder: (context) => TeachingStartDialog(
                    term: snapshot.term,
                    currentDate: snapshot.startDate,
                    onSave: (date) => controller.setTeachingStart(date),
                  ),
                );
              } else {
                onOpenSchedule();
              }
            },
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: Text(
              !imported
                  ? '去导入课表'
                  : snapshot.startDate == null
                  ? '设置开学日期'
                  : '查看我的课表',
            ),
          ),
        ],
      ),
    );
    final arrangements = <Widget>[
      if (todayCourses.isNotEmpty && week != null) ...[
        const SectionHeader('今天的安排', '按节次排序'),
        ...todayCourses.asMap().entries.map((entry) {
          final c = entry.value;
          final times = courseTime(c);
          final done = isDone(entry.key);
          final live = isLive(entry.key);
          return SegmentItem(
            index: entry.key,
            count: todayCourses.length,
            child: Opacity(
              opacity: done ? 0.7 : 1,
              child: Row(
                children: [
                  Container(
                    width: 60,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: done
                          ? Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest
                          : Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(live ? 20 : 12),
                    ),
                    child: Column(
                      children: [
                        Text(
                          '${c.start}',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: done
                                ? Theme.of(context).colorScheme.onSurfaceVariant
                                : Theme.of(context)
                                      .colorScheme
                                      .onPrimaryContainer,
                          ),
                        ),
                        Text(
                          '至 ${c.start + c.length - 1} 节',
                          style: TextStyle(
                            fontSize: 10,
                            color: done
                                ? Theme.of(context).colorScheme.onSurfaceVariant
                                : Theme.of(context)
                                      .colorScheme
                                      .onPrimaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                c.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            if (live || done) ...[
                              const SizedBox(width: 8),
                              StatusPill(
                                live ? '进行中' : '已结束',
                                tone: live ? Tone.primary : Tone.surface,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(
                              Icons.place_rounded,
                              size: 14,
                              color: Colors.grey,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                c.room.isNotEmpty ? c.room : '教室待定',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Colors.grey,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        if (times != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '${times[0]} - ${times[1]}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ),
                        if (c.teacher.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.person_rounded,
                                  size: 14,
                                  color: Colors.grey,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  c.teacher,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    ];
    final exams = <Widget>[
      if (nextExam != null) ...[
        SectionHeader(
          nextExam.inProgress(now) ? '正在考试' : '最近考试',
          '还有 ${controller.examResult!.remaining(now)} 场',
        ),
        SegmentItem(
          index: 0,
          count: 1,
          onClick: onOpenUpcomingExam,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      nextExam.course,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (nextExam.countdown(now) case final label?) ...[
                    const SizedBox(width: 8),
                    StatusPill(
                      label,
                      tone: nextExam.inProgress(now)
                          ? Tone.primary
                          : Tone.secondary,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Text(nextExam.time),
              Text(
                [
                  nextExam.room.isEmpty ? '地点暂未提供' : nextExam.room,
                  if (nextExam.seat.isNotEmpty) '座位 ${nextExam.seat}',
                ].join(' · '),
              ),
              const SizedBox(height: 6),
              const Text('来自上次查询 · 点击核对完整安排', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ],
    ];
    final unscheduled = <Widget>[
      if (snapshot?.unscheduledCourses.isNotEmpty == true)
        Card.filled(
          child: ListTile(
            title: const Text('无固定时间课程'),
            trailing: const Icon(Icons.chevron_right),
            subtitle: Text(
              '${snapshot!.unscheduledCourses.length} 门 · 查看学期课程清单',
            ),
            onTap: onOpenCatalog,
          ),
        ),
    ];
    final banner = <Widget>[
      if (state.demo) ...[
        HeroCard(
          tone: Tone.tertiary,
          onClick: () => controller.leaveDemo(),
          child: const Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '喜欢这样的日常？',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      '退出演示，连接校园账号，换成你的课表与成绩。',
                      style: TextStyle(fontSize: 13),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_rounded),
            ],
          ),
        ),
      ],
    ];
    final actions = ServiceActions(
      onOpenScores: onOpenScores,
      onOpenSports: onOpenSports,
      onOpenExams: onOpenExams,
      onOpenGuides: onOpenGuides,
      onOpenCatalog: onOpenCatalog,
    );
    final shortcuts = <Widget>[
      Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          children: [
            const Expanded(child: SectionHeader('常用功能')),
            TextButton.icon(
              onPressed: () => openHomeServicesEditor(context, controller),
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('编辑'),
            ),
          ],
        ),
      ),
      LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context)
              .scale(1)
              .clamp(1.0, 1.5);
          // 手机四列（大字号三列），像桌面图标一样一眼扫完；宽屏右栏同样四列。
          final columns = (constraints.maxWidth / (84 * scale)).floor().clamp(
            3,
            4,
          );
          final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
          final entries = <(String, IconData, VoidCallback?)>[
            for (final s in controller.homeServices)
              (
                s.title,
                serviceIcons[s]!,
                serviceAction(context, controller, actions, s),
              ),
            ('全部服务', Icons.apps_rounded, onOpenServices),
          ];
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in entries)
                SizedBox(
                  width: width,
                  child: _ShortcutCard(title: e.$1, icon: e.$2, onClick: e.$3),
                ),
            ],
          );
        },
      ),
      const SizedBox(height: 8),
    ];
    final modules = <HomeModule, Widget>{
      HomeModule.overview: overview,
      HomeModule.shortcuts: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: shortcuts,
      ),
      if (arrangements.isNotEmpty)
        HomeModule.arrangements: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: arrangements,
        ),
      if (exams.isNotEmpty)
        HomeModule.exams: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: exams,
        ),
      if (unscheduled.isNotEmpty)
        HomeModule.unscheduled: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: unscheduled,
        ),
    };
    Widget section(HomeModule module) => Padding(
      key: ValueKey('home-module-${module.name}'),
      padding: const EdgeInsets.only(bottom: 16),
      child: modules[module],
    );
    final order = controller.homeOrder
        .where((m) => !controller.hiddenModules.contains(m))
        .toList();
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < expandedWindowWidth) {
          return ListView(
            padding: withBottomInset(
              context,
              const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            children: [
              for (final module in order)
                if (modules.containsKey(module)) section(module),
              ...banner,
            ],
          );
        }
        final columns = homeModuleColumns(order, modules.keys.toSet());
        if (columns.any((column) => column.isEmpty)) {
          return ContentWidth(
            child: ListView(
              padding: withBottomInset(context, const EdgeInsets.all(24)),
              children: [
                for (final module in order)
                  if (modules.containsKey(module)) section(module),
                ...banner,
              ],
            ),
          );
        }
        return SingleChildScrollView(
          padding: withBottomInset(context, const EdgeInsets.all(24)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [for (final module in columns[0]) section(module)],
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final module in columns[1]) section(module),
                    ...banner,
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ShortcutCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final VoidCallback? onClick;

  const _ShortcutCard({
    required this.title,
    required this.icon,
    required this.onClick,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final enabled = onClick != null;
    return MorphInk(
      color: cs.surfaceContainerLow,
      radius: BorderRadius.circular(20),
      pressed: BorderRadius.circular(12),
      onTap: onClick,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: enabled
                    ? cs.primaryContainer
                    : cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                icon,
                size: 22,
                color: enabled ? cs.onPrimaryContainer : cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: enabled ? null : cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
