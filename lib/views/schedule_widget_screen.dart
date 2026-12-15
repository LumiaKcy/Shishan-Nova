import 'package:flutter/material.dart';

import '../theme/theme.dart';

import '../controllers/campus_controller.dart';
import '../services/schedule_widget.dart';
import 'adaptive_layout.dart';
import 'components.dart';

/// 打开桌面小部件管理与小米/澎湃 OS 查找引导页。
void openScheduleWidgets(BuildContext context, CampusController controller) {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ScheduleWidgetScreen(controller: controller),
    ),
  );
}

class _WidgetSpec {
  final ScheduleWidgetSize size;
  final String title;
  final String dimensions;
  final String description;
  final IconData icon;

  const _WidgetSpec({
    required this.size,
    required this.title,
    required this.dimensions,
    required this.description,
    required this.icon,
  });
}

class _GuideStep {
  final IconData icon;
  final String title;
  final String desc;

  const _GuideStep({
    required this.icon,
    required this.title,
    required this.desc,
  });
}

const _widgetSpecs = <_WidgetSpec>[
  _WidgetSpec(
    size: ScheduleWidgetSize.small,
    title: '下一节课',
    dimensions: '2 × 2',
    description: '聚焦即将开始或正在进行的下一节课，显示时间、教室与倒计时。',
    icon: Icons.crop_square_rounded,
  ),
  _WidgetSpec(
    size: ScheduleWidgetSize.medium,
    title: '今日课表',
    dimensions: '4 × 2',
    description: '展示今日或下一教学日课程清单，不用打开应用就能核对全天安排。',
    icon: Icons.calendar_view_day_rounded,
  ),
];

const _xiaomiGuideSteps = <_GuideStep>[
  _GuideStep(
    icon: Icons.touch_app_rounded,
    title: '1. 在澎湃 OS / MIUI「安卓小部件」里找',
    desc: '双指捏合桌面 →「添加小部件」→「支持小部件应用」→「全部」→ 一直滑到最底部打开「安卓小部件」，即可看到「狮山日日新」（未上架小米应用商店时不会出现在上方小米小部件中心）。',
  ),
  _GuideStep(
    icon: Icons.app_shortcut_rounded,
    title: '2. 一键添加没反应？检查「桌面快捷方式」',
    desc: '小米系统默认可能拦截应用内添加桌面卡片的请求且不会弹窗提示；请点下方按钮打开应用信息，在权限管理中允许「桌面快捷方式」。',
  ),
  _GuideStep(
    icon: Icons.bolt_rounded,
    title: '3. 保持桌面课表按时自动翻页',
    desc: '如需节次切换时自动刷新，可在系统应用信息中允许「自启动」，并将省电策略改为「无限制」。',
  ),
];

/// 桌面小部件配置、状态查看与小米设备排查引导页。
class ScheduleWidgetScreen extends StatefulWidget {
  final CampusController controller;

  const ScheduleWidgetScreen({super.key, required this.controller});

  @override
  State<ScheduleWidgetScreen> createState() => _ScheduleWidgetScreenState();
}

class _ScheduleWidgetScreenState extends State<ScheduleWidgetScreen>
    with WidgetsBindingObserver {
  ScheduleWidgetStatus _status = const ScheduleWidgetStatus();
  bool _loadingStatus = true;
  ScheduleWidgetSize? _pinning;
  String? _notice;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshStatus();
    }
  }

  Future<void> _refreshStatus({bool syncData = false}) async {
    if (syncData) {
      await ScheduleWidgetSync.syncState(widget.controller.state);
    }
    final status = await ScheduleWidgetSync.fetchStatus();
    if (!mounted) return;
    setState(() {
      _status = status;
      _loadingStatus = false;
    });
  }

  Future<void> _pin(_WidgetSpec spec) async {
    if (_pinning != null) return;
    final beforeCount = _status.countFor(spec.size);
    setState(() {
      _pinning = spec.size;
      _notice = null;
    });
    final requested = await ScheduleWidgetSync.pinWidget(
      spec.size,
      state: widget.controller.state,
    );
    final updated = await ScheduleWidgetSync.fetchStatus();
    if (!mounted) return;
    final added = updated.countFor(spec.size) > beforeCount;
    setState(() {
      _pinning = null;
      _status = updated;
      _loadingStatus = false;
      if (!requested) {
        _notice = '当前桌面不支持应用内直接固定，请按下方步骤到系统小部件列表的「安卓小部件」中添加。';
      } else if (added) {
        _notice = '已将「${spec.title} (${spec.dimensions})」添加到桌面，课表变化或到点会自动更新。';
      } else {
        _notice =
            '已向系统桌面发起添加请求。若桌面未出现卡片，请点击下方「打开应用权限设置」开启「桌面快捷方式」，或在最底部「安卓小部件」手动拖出。';
      }
    });
  }

  Future<void> _openSettings() async {
    final opened = await ScheduleWidgetSync.openAppSettings();
    if (!mounted || opened) return;
    setState(() {
      _notice = '未能拉起系统应用信息页，请在系统设置 › 应用管理 › 狮山日日新 › 权限管理中允许「桌面快捷方式」。';
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('桌面小部件'),
        actions: [
          IconButton(
            tooltip: '刷新状态与桌面数据',
            onPressed: _pinning != null
                ? null
                : () => _refreshStatus(syncData: true),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ContentWidth(
          maxWidth: 720,
          child: AnimatedBuilder(
            animation: widget.controller,
            builder: (context, _) {
              final state = widget.controller.state;
              final hasSchedule =
                  !state.demo && (state.snapshot?.courses.isNotEmpty ?? false);
              final hasStartDate = state.snapshot?.startDate != null;

              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                children: [
                  _StateHintBanner(
                    hasSchedule: hasSchedule,
                    hasStartDate: hasStartDate,
                  ),
                  if (_notice != null) ...[
                    const SizedBox(height: 12),
                    Card.filled(
                      color: cs.secondaryContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 20,
                              color: cs.onSecondaryContainer,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _notice!,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: cs.onSecondaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SectionHeader(
                    '可用规格',
                    _loadingStatus
                        ? '检查中…'
                        : (_status.canPin
                              ? '本地只读 · 支持桌面固定'
                              : '本地只读 · 需从桌面列表添加'),
                  ),
                  ..._widgetSpecs.map(
                    (spec) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _WidgetSpecCard(
                        spec: spec,
                        count: _status.countFor(spec.size),
                        pinning: _pinning == spec.size,
                        busy: _pinning != null,
                        onPin: () => _pin(spec),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const SectionHeader('小米 / 澎湃 OS 找不到怎么办'),
                  ..._xiaomiGuideSteps.asMap().entries.map(
                    (entry) => SegmentItem(
                      index: entry.key,
                      count: _xiaomiGuideSteps.length,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: cs.secondaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              entry.value.icon,
                              size: 20,
                              color: cs.onSecondaryContainer,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  entry.value.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  entry.value.desc,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.45,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ).copyWith(shape: AppTheme.buttonShape(16)),
                    onPressed: _openSettings,
                    icon: const Icon(Icons.tune_rounded),
                    label: const Text('打开系统应用信息（桌面快捷方式 / 自启动）'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _StateHintBanner extends StatelessWidget {
  final bool hasSchedule;
  final bool hasStartDate;

  const _StateHintBanner({
    required this.hasSchedule,
    required this.hasStartDate,
  });

  @override
  Widget build(BuildContext context) {
    if (hasSchedule && hasStartDate) {
      return const SizedBox.shrink();
    }
    final cs = Theme.of(context).colorScheme;
    final text = !hasSchedule
        ? '当前还没有已导入的正式个人课表（或正处于访客预览），添加到桌面后卡片会引导先登录并导入课表。'
        : '当前尚未设置第 1 教学周开学日期，小部件会提示缺少开学日期；在「课表 › ⋮ › 设置开学日期」设定后会自动按周显示。';
    return Card.outlined(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.lightbulb_outline_rounded, size: 20, color: cs.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WidgetSpecCard extends StatelessWidget {
  final _WidgetSpec spec;
  final int count;
  final bool pinning;
  final bool busy;
  final VoidCallback onPin;

  const _WidgetSpecCard({
    required this.spec,
    required this.count,
    required this.pinning,
    required this.busy,
    required this.onPin,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final placed = count > 0;
    return Card.filled(
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: cs.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(spec.icon, color: cs.onPrimaryContainer),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            spec.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(width: 8),
                          StatusPill(spec.dimensions, tone: Tone.surface),
                        ],
                      ),
                      const SizedBox(height: 4),
                      StatusPill(
                        placed ? '桌面已放置 $count 个' : '桌面尚未添加',
                        tone: placed ? Tone.primary : Tone.surface,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              spec.description,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonalIcon(
                onPressed: busy ? null : onPin,
                icon: Icon(
                  pinning
                      ? Icons.hourglass_top_rounded
                      : Icons.add_to_home_screen_rounded,
                ),
                label: Text(pinning ? '正在请求…' : '添加到桌面'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
