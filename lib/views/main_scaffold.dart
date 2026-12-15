import 'school_account_screen.dart';

import 'package:flutter/material.dart';

import '../theme/theme.dart';

import 'package:flutter/services.dart';

import '../theme/motion.dart';
import 'navigation_icon.dart';

import '../controllers/campus_controller.dart';
import '../controllers/guide_controller.dart';
import '../models/models.dart';
import 'account_screen.dart';
import 'components.dart';
import 'course_catalog_screen.dart';
import 'campus_nav_bar.dart';
import 'glass_nav_bar.dart';
import 'guide_screen.dart';

import 'schedule_screen.dart';
import 'academic_screen.dart';
import 'today_screen.dart';
import 'adaptive_layout.dart';
import 'campus_services_screen.dart';
import 'home_layout_screen.dart';
import '../app_info.dart';
import 'campus_search_screen.dart';
import 'service_catalog_view.dart';

const _tabs = [
  NavTab(icon: NavSymbols.today, label: '今天'),
  NavTab(icon: NavSymbols.timetable, label: '课表'),
  NavTab(icon: NavSymbols.academics, label: '学业'),
];

class MainScaffold extends StatefulWidget {
  final CampusController controller;
  final GuideController guideController;

  const MainScaffold({
    super.key,
    required this.controller,
    required this.guideController,
  });

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  int _currentTab = 0;

  void _selectBottomTab(int index) {
    if (index == _currentTab) return;
    HapticFeedback.selectionClick();
    setState(() => _currentTab = index);
  }

  AcademicSection _academicSection = AcademicSection.scores;

  void _openAcademics(AcademicSection section) => setState(() {
    _currentTab = 2;
    _academicSection = section;
  });

  void _openAccount() {
    final controller = widget.controller;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '我的',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                Text('账号与隐私', style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
          body: SafeArea(
            child: ContentWidth(
              maxWidth: 720,
              child: AccountScreen(controller: controller),
            ),
          ),
        ),
      ),
    );
  }

  void _openCatalog() => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => CourseCatalogScreen(controller: widget.controller),
    ),
  );

  void _openSearch() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (searchContext) => CampusSearchScreen(
          campus: widget.controller,
          guides: widget.guideController,
          actions: ServiceActions(
            onOpenSports: () {
              Navigator.of(searchContext).pop();
              _openAcademics(AcademicSection.sports);
            },
            onOpenSchedule: () {
              Navigator.of(searchContext).pop();
              setState(() => _currentTab = 1);
            },
            onOpenScores: () {
              Navigator.of(searchContext).pop();
              _openAcademics(AcademicSection.scores);
            },
            onOpenExams: () {
              Navigator.of(searchContext).pop();
              _openAcademics(AcademicSection.exams);
            },
            onOpenGuides: () => openGuides(
              searchContext,
              widget.guideController,
              widget.controller.state.demo,
            ),
            onOpenCatalog: _openCatalog,
          ),
          onReadGuide: () => openGuides(
            searchContext,
            widget.guideController,
            widget.controller.state.demo,
          ),
        ),
      ),
    );
  }

  void _openServices() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (serviceContext) => CampusServicesScreen(
          controller: widget.controller,
          onSearch: _openSearch,
          onOpenSports: () {
            Navigator.of(serviceContext).pop();
            _openAcademics(AcademicSection.sports);
          },
          onOpenScores: () {
            Navigator.of(serviceContext).pop();
            _openAcademics(AcademicSection.scores);
          },
          onOpenExams: () {
            Navigator.of(serviceContext).pop();
            _openAcademics(AcademicSection.exams);
          },
          onOpenGuides: () => openGuides(
            serviceContext,
            widget.guideController,
            widget.controller.state.demo,
            onSearch: _openSearch,
          ),
          onOpenCatalog: () => Navigator.of(serviceContext).push(
            MaterialPageRoute(
              builder: (_) =>
                  CourseCatalogScreen(controller: widget.controller),
            ),
          ),
        ),
      ),
    );
  }

  bool _messagePendingOrVisible = false;

  void _scheduleMessage() {
    if (_messagePendingOrVisible || widget.controller.state.message == null) {
      return;
    }
    // Reserve before the next frame: rebuilds must not enqueue another route.
    _messagePendingOrVisible = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final message = widget.controller.state.message;
      if (message == null) {
        _messagePendingOrVisible = false;
        return;
      }
      // Consume when presenting, including barrier/back dismissal. A later
      // message remains pending until this dialog closes.
      widget.controller.dismissMessage();
      try {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.info_rounded),
                SizedBox(width: 8),
                Text('提示'),
              ],
            ),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('知道了'),
              ),
            ],
          ),
        );
      } finally {
        if (mounted) setState(() => _messagePendingOrVisible = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, widget.guideController]),
      builder: (context, _) {
        final state = widget.controller.state;

        _scheduleMessage();

        if (state.restoring) {
          // 启动时读取本机加密数据：显示品牌而不是一个孤零零的转圈。
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.asset(
                      'assets/app_icon.png',
                      width: 72,
                      height: 72,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '狮山日日新',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 20),
                  const SizedBox(width: 120, child: LinearProgressIndicator()),
                ],
              ),
            ),
          );
        }

        if (!state.demo &&
            !widget.controller.hasEntered &&
            widget.controller.localUsername == null) {
          return ColoredBox(
            color: Theme.of(context).colorScheme.surface,
            child: ContentWidth(
              maxWidth: 600,
              child: _WelcomeScreen(controller: widget.controller),
            ),
          );
        }

        final now = DateTime.now();
        final days = ['一', '二', '三', '四', '五', '六', '日'];
        final week = currentWeek(state.snapshot?.startDate, now);

        String title;
        String subtitle;

        switch (_currentTab) {
          case 0:
            title = '今天';
            subtitle =
                '${now.month} 月 ${now.day} 日 · 星期${days[now.weekday - 1]}${week != null ? " · 第 $week 周" : ""}';
            break;
          case 1:
            title = '课表';
            subtitle = state.snapshot != null && state.snapshot!.tableAt > 0
                ? state.snapshot!.term.label
                : '导入一次，离线也能看';
            break;
          case 2:
            title = '学业';
            subtitle = _academicSection == AcademicSection.sports
                ? '南湖跑、体测与体育课成绩'
                : _academicSection == AcademicSection.exams
                ? widget.controller.examScope.label
                : (state.snapshot?.scoreTerm?.label ?? '成绩、学分与绩点');
            break;

          default:
            throw StateError('未知导航项');
        }
        if (state.demo) subtitle = '演示数据 · $subtitle';
        if (_currentTab == 1) {
          final source = state.snapshot?.tableSource;
          subtitle = source == 'official'
              ? '$subtitle · 官方平台导入'
              : source == 'local'
              ? '$subtitle · 本机课表'
              : (state.snapshot?.tableAt ?? 0) == 0
              ? '$subtitle · 从官方页面导入'
              : '$subtitle · 离线课表';
        }

        final cs = Theme.of(context).colorScheme;
        final size = MediaQuery.sizeOf(context);
        final useRail = size.width >= mediumWindowWidth && size.height >= 480;
        final useGlass = !useRail && widget.controller.glassNavBarEnabled;
        return Scaffold(
          // 玻璃底栏悬浮在内容之上，内容需要延伸到底栏下面才有东西可透。
          extendBody: useGlass,
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: '搜索校园',
                onPressed: _openSearch,
                icon: const Icon(Icons.search_rounded),
              ),
              if (_currentTab == 0)
                IconButton(
                  tooltip: '首页管理',
                  onPressed: () => openHomeLayout(context, widget.controller),
                  icon: const Icon(Icons.swap_vert_rounded),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: IconButton(
                  tooltip: '我的',
                  onPressed: _openAccount,
                  icon: CircleAvatar(
                    radius: 17,
                    backgroundColor: cs.primaryContainer,
                    foregroundColor: cs.onPrimaryContainer,
                    child: const Icon(Icons.person_rounded, size: 22),
                  ),
                ),
              ),
            ],
            bottom: state.busy
                ? const PreferredSize(
                    preferredSize: Size.fromHeight(2),
                    child: LinearProgressIndicator(),
                  )
                : null,
          ),
          body: Row(
            children: [
              if (useRail) ...[
                SafeArea(
                  child: NavigationRail(
                    // 平板统一用 80dp 带标签的窄栏：展开式侧栏在 1280dp 下占 256dp 却只放四项。
                    selectedIndex: _currentTab,
                    labelType: NavigationRailLabelType.all,
                    groupAlignment: -0.85,
                    onDestinationSelected: _selectBottomTab,
                    destinations: [
                      for (final tab in _tabs)
                        NavigationRailDestination(
                          icon: Icon(tab.icon),
                          selectedIcon: Icon(tab.icon, fill: 1),
                          label: Text(tab.label),
                        ),
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),
              ],
              Expanded(
                key: const ValueKey('main-content'),
                child: FadeIndexedStack(
                  index: _currentTab,
                  children: [
                    ContentWidth(
                      maxWidth: 1120,
                      child: TodayScreen(
                        controller: widget.controller,
                        onOpenSchedule: () => setState(() => _currentTab = 1),
                        onOpenSports: () =>
                            _openAcademics(AcademicSection.sports),
                        onOpenScores: () =>
                            _openAcademics(AcademicSection.scores),
                        onOpenGuides: () => openGuides(
                          context,
                          widget.guideController,
                          state.demo,
                          onSearch: _openSearch,
                        ),
                        onOpenCatalog: _openCatalog,
                        onOpenServices: _openServices,
                        onOpenExams: () =>
                            _openAcademics(AcademicSection.exams),
                        onOpenUpcomingExam: () {
                          final result = widget.controller.examResult;
                          if (result != null) {
                            widget.controller.selectExamScope(result.scope);
                          }
                          _openAcademics(AcademicSection.exams);
                        },
                      ),
                    ),
                    ContentWidth(
                      maxWidth: 1400,
                      child: ScheduleScreen(controller: widget.controller),
                    ),
                    AcademicScreen(
                      controller: widget.controller,
                      section: _academicSection,
                      active: _currentTab == 2,
                      onSelect: (section) =>
                          setState(() => _academicSection = section),
                    ),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: useRail
              ? null
              : useGlass
              ? GlassNavBar(
                  tabs: _tabs,
                  selectedIndex: _currentTab,
                  onSelected: _selectBottomTab,
                )
              : CampusNavBar(
                  tabs: _tabs,
                  selectedIndex: _currentTab,
                  onSelected: _selectBottomTab,
                ),
        );
      },
    );
  }
}

class _WelcomeScreen extends StatelessWidget {
  final CampusController controller;

  const _WelcomeScreen({required this.controller});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    'assets/app_icon.png',
                    width: 40,
                    height: 40,
                  ),
                ),
                const Text(
                  '狮山日日新',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const StatusPill('PREVIEW $appVersion', tone: Tone.tertiary),
              ],
            ),
            const SizedBox(height: 28),

            // Hero collage banner
            Container(
              height: 180,
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    left: 24,
                    top: 24,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cs.onPrimaryContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Icon(
                        Icons.wb_sunny_rounded,
                        size: 40,
                        color: cs.primaryContainer,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 32,
                    bottom: 24,
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: cs.secondaryContainer,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Icon(
                        Icons.calendar_month_rounded,
                        size: 36,
                        color: cs.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            Text(
              '校园生活，\n从容一点。',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w900,
                color: cs.primary,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '课程、成绩与每一天的安排，在一个清爽的地方相遇。',
              style: TextStyle(fontSize: 15, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 24),

            ...[
              const _FeatureItem(
                icon: Icons.calendar_month_rounded,
                title: '课表随身带',
                desc: '导入一次，离线也能看',
              ),
              const _FeatureItem(
                icon: Icons.grade_rounded,
                title: '成绩与学分',
                desc: '筛选、勾选，绩点随之更新',
              ),
              const _FeatureItem(
                icon: Icons.lock_rounded,
                title: '密码不保存',
                desc: '令牌加密保存，离线数据留在本机',
              ),
            ].asMap().entries.map(
              (e) => SegmentItem(index: e.key, count: 3, child: e.value),
            ),
            const SizedBox(height: 24),

            FilledButton.icon(
              onPressed: controller.state.busy
                  ? null
                  : () => openSchoolAccount(context, controller),
              icon: const Icon(Icons.school_rounded),
              label: const Text('连接学校账号'),
            ),
            TextButton(
              onPressed: controller.state.busy
                  ? null
                  : () => controller.enterApp(),
              child: const Text('暂不登录'),
            ),

            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ).copyWith(shape: AppTheme.buttonShape(16)),
              onPressed: () => controller.demo(),
              child: const Text('先体验一下 · 演示模式', style: TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: 16),

            Text(
              '独立第三方验证版，与学校官方应用无隶属关系。连接账号后，请在校园网环境验证数据同步。',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String desc;

  const _FeatureItem({
    required this.icon,
    required this.title,
    required this.desc,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: cs.primaryContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: cs.onPrimaryContainer),
        ),
        const SizedBox(width: 14),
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
              Text(
                desc,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 攻略不再占底栏，作为独立页面打开（今天页快捷入口、统一搜索）。
void openGuides(
  BuildContext context,
  GuideController controller,
  bool demo, {
  VoidCallback? onSearch,
}) {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) => LayoutBuilder(
          builder: (context, constraints) {
            final reading = controller.selected != null;
            final wide = constraints.maxWidth >= expandedWindowWidth;
            final list = ContentWidth(
              maxWidth: 720,
              child: GuideScreen(
                controller: controller,
                isDemo: demo,
                listOnly: true,
                onSearch: onSearch,
              ),
            );
            return PopScope(
              canPop: wide || !reading,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop && reading) controller.closeArticle();
              },
              child: !wide && reading
                  ? GuideScreen(controller: controller, isDemo: demo)
                  : Scaffold(
                      appBar: AppBar(
                        title: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('校园攻略'),
                            Text(
                              '生活入门 · 学习办事 · 校园资源',
                              style: TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      body: !wide || !reading
                          ? list
                          : Row(
                              children: [
                                SizedBox(
                                  width: (constraints.maxWidth * .36).clamp(
                                    300,
                                    440,
                                  ),
                                  child: list,
                                ),
                                const VerticalDivider(width: 1),
                                Expanded(
                                  child: reading
                                      ? GuideScreen(
                                          controller: controller,
                                          isDemo: demo,
                                        )
                                      : const Center(
                                          child: Text('选择攻略，在这里阅读正文'),
                                        ),
                                ),
                              ],
                            ),
                    ),
            );
          },
        ),
      ),
    ),
  );
}
