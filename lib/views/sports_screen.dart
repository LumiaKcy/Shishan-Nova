import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/campus_controller.dart';
import '../models/models.dart';
import '../models/sports.dart';
import 'adaptive_layout.dart';
import 'components.dart';
import 'official_links.dart';
import 'southlake_screen.dart';
import 'sports_scores_section.dart';

class SportsScreen extends StatelessWidget {
  final CampusController controller;
  final VoidCallback onOpenAcademics;
  const SportsScreen({
    super.key,
    required this.controller,
    required this.onOpenAcademics,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final state = controller.state;
      final snapshot = state.snapshot;
      final term = snapshot?.scoreTerm ?? Term.latestGraded();
      final courses = (snapshot?.scores ?? <Score>[])
          .where(isSportsCourse)
          .toList();
      void open(Widget page) =>
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
      final cs = Theme.of(context).colorScheme;
      final note = TextStyle(fontSize: 12, color: cs.onSurfaceVariant);
      return ContentWidth(
        maxWidth: 1040,
        child: ListView(
          padding: withBottomInset(
            context,
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          children: [
            const SectionHeader('南湖跑与体测'),
            SegmentItem(
              index: 0,
              count: 2,
              onClick: () => open(SouthLakeScreen(controller: controller)),
              child: const _LinkRow(
                icon: Icons.directions_run_rounded,
                title: '南湖跑',
                desc: '本学期跑了几次 · 按日期查考勤',
              ),
            ),
            SegmentItem(
              index: 1,
              count: 2,
              onClick: () => open(const SportsOfficialScreen()),
              child: const _LinkRow(
                icon: Icons.monitor_heart_outlined,
                title: '年度体测与预约',
                desc: '健康云 / 狮山智慧体育 · 官方查询',
              ),
            ),
            const SizedBox(height: 24),
            SportsScoresSection(controller: controller),
            const SizedBox(height: 24),
            const SectionHeader('体育课总评', '教务系统 · 期末总成绩'),
            if (snapshot != null && snapshot.scoresAt != 0) ...[
              Text(term.label, style: note),
              if (courses.isEmpty)
                SegmentItem(
                  index: 0,
                  count: 1,
                  child: Text(
                    '该学期未识别到体育课，可在成绩页查看全部课程。',
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                ),
              for (final (i, score) in courses.indexed)
                SegmentItem(
                  index: i,
                  count: courses.length,
                  child: Row(
                    children: [
                      const _IconTile(Icons.sports_rounded),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              score.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [
                                if (score.credit != null) '${score.credit} 学分',
                                if (score.gpa != null) '绩点 ${score.gpa}',
                                if (score.category.isNotEmpty) score.category,
                              ].join(' · '),
                              style: note,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        score.value.isEmpty ? '未提供' : score.value,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: cs.primary,
                        ),
                      ),
                    ],
                  ),
                ),
            ] else
              SegmentItem(
                index: 0,
                count: 1,
                child: Text(
                  '在成绩页同步后，这里会显示该学期的体育课总评。',
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text('按课程名称与课程性质识别体育课；总评与体测各项分开展示。', style: note),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: onOpenAcademics,
                child: const Text('前往成绩页切换学期或同步'),
              ),
            ),
            const SizedBox(height: 20),
            const SectionHeader('体育规则与通知', '体育部官方资料'),
            SegmentItem(
              index: 0,
              count: 2,
              onClick: () =>
                  openOfficialLink(context, 'https://sport.hzau.edu.cn/'),
              child: const _LinkRow(
                icon: Icons.campaign_rounded,
                title: '体育部通知公告',
                desc: '体测安排、课程考核与运动活动，以当期通知为准',
                external: true,
              ),
            ),
            SegmentItem(
              index: 1,
              count: 2,
              onClick: () => openOfficialLink(
                context,
                'https://sport.hzau.edu.cn/info/1102/9728.htm',
              ),
              child: const _LinkRow(
                icon: Icons.rule_rounded,
                title: '2026–2027 第一学期环湖跑规定',
                desc: '来源：体育部 · 2026-08-28',
                external: true,
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _IconTile extends StatelessWidget {
  final IconData icon;
  const _IconTile(this.icon);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: cs.secondaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(icon, color: cs.onSecondaryContainer, size: 22),
    );
  }
}

/// 与「我的」页一致的入口行：图标色块 + 标题说明 + 箭头（外链用跳转图标）。
class _LinkRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String desc;
  final bool external;
  const _LinkRow({
    required this.icon,
    required this.title,
    required this.desc,
    this.external = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        _IconTile(icon),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                desc,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Icon(
          external ? Icons.open_in_new_rounded : Icons.chevron_right_rounded,
          size: external ? 20 : 24,
          color: cs.onSurfaceVariant,
        ),
      ],
    );
  }
}

class SportsOfficialScreen extends StatelessWidget {
  const SportsOfficialScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('年度体测与预约')),
    body: ContentWidth(
      maxWidth: 800,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            '健康云 · 狮山智慧体育',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          const Text('查看体测各项目成绩及官方提供的预约服务。登录和办理在学校官方页面完成。'),
          const SizedBox(height: 16),
          const SelectableText(
            '电脑：学校信息门户 → 生活服务 → 健康云\n手机：企业微信 → 工作台 → 狮山智慧体育',
          ),
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(
                const ClipboardData(
                  text: '学校信息门户 → 生活服务 → 健康云；企业微信 → 工作台 → 狮山智慧体育',
                ),
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('已复制操作路径')));
              }
            },
            icon: const Icon(Icons.copy_rounded),
            label: const Text('复制操作路径'),
          ),
          FilledButton.icon(
            onPressed: () => openOfficialLink(context, sportsLoginUrl),
            icon: const Icon(Icons.open_in_new_rounded),
            label: const Text('打开健康云'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () =>
                openOfficialLink(context, 'https://portal-paas.hzau.edu.cn/'),
            icon: const Icon(Icons.open_in_new_rounded),
            label: const Text('打开学校信息门户'),
          ),
          const SizedBox(height: 16),
          const Text('来源：体育部官方体测通知。年度体质测试及预约在官方页面查看；体育课的体测折算明细可在体育成绩中读取。'),
          TextButton(
            onPressed: () => openOfficialLink(
              context,
              'https://sport.hzau.edu.cn/info/1102/8788.htm',
            ),
            child: const Text('查看官方平台使用说明'),
          ),
        ],
      ),
    ),
  );
}
