import 'loans.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/campus_controller.dart';
import '../theme/motion.dart';
import '../models/official_services.dart';
import '../models/service_catalog.dart';
import 'charging.dart';
import '../services/reminders.dart';
import 'campus_bus_screen.dart';
import 'clubs_screen.dart';
import 'free_room_screen.dart';
import 'library_screen.dart';
import 'official_feed_screen.dart';
import 'official_service_screen.dart';
import 'platform_import_screen.dart';
import 'power_screen.dart';
import 'rub_screen.dart';
import 'school_calendar_screen.dart';
import 'southlake_screen.dart';

const serviceIcons = <ServiceEntry, IconData>{
  ServiceEntry.charging: Icons.ev_station_rounded,
  ServiceEntry.reminders: Icons.notifications_active_rounded,
  ServiceEntry.exams: Icons.assignment_rounded,
  ServiceEntry.scores: Icons.grade_rounded,
  ServiceEntry.calendar: Icons.date_range_rounded,
  ServiceEntry.freeRooms: Icons.meeting_room_outlined,
  ServiceEntry.rub: Icons.menu_book_rounded,
  ServiceEntry.catalog: Icons.school_rounded,
  ServiceEntry.platform: Icons.fact_check_rounded,
  ServiceEntry.power: Icons.bolt_rounded,
  ServiceEntry.card: Icons.credit_card_rounded,
  ServiceEntry.bus: Icons.directions_bus_rounded,
  ServiceEntry.southLake: Icons.directions_run_rounded,
  ServiceEntry.sports: Icons.sports_rounded,
  ServiceEntry.library: Icons.local_library_rounded,
  ServiceEntry.borrowing: Icons.auto_stories_rounded,
  ServiceEntry.repair: Icons.build_rounded,
  ServiceEntry.clubs: Icons.groups_rounded,
  ServiceEntry.notices: Icons.campaign_rounded,
  ServiceEntry.guides: Icons.assignment_ind_rounded,
  ServiceEntry.contacts: Icons.contact_phone_rounded,
  ServiceEntry.campusGuides: Icons.explore_rounded,
};

/// 需要主界面配合的入口（切到学业分区、打开攻略和课程清单）由调用方提供。
class ServiceActions {
  final VoidCallback? onOpenSchedule;
  final VoidCallback? onOpenSports;
  final VoidCallback onOpenScores, onOpenExams, onOpenGuides, onOpenCatalog;
  const ServiceActions({
    this.onOpenSchedule,
    this.onOpenSports,
    required this.onOpenScores,
    required this.onOpenExams,
    required this.onOpenGuides,
    required this.onOpenCatalog,
  });
}

/// 暂不可用时说明原因，界面据此置灰；可用时返回 null。
String? serviceUnavailable(CampusController controller, ServiceEntry service) {
  if (service != ServiceEntry.platform) return null;
  if (controller.state.demo) return '演示模式不可用';
  if ((controller.state.snapshot?.tableAt ?? 0) == 0) return '先导入课表，再连接本研平台';
  return null;
}

VoidCallback? serviceAction(
  BuildContext context,
  CampusController controller,
  ServiceActions actions,
  ServiceEntry service,
) {
  if (serviceUnavailable(controller, service) != null) return null;
  void open(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  return switch (service) {
    ServiceEntry.charging => () => open(const Charging()),
    ServiceEntry.reminders => () => open(ReminderPage(controller)),
    ServiceEntry.exams => actions.onOpenExams,
    ServiceEntry.scores => actions.onOpenScores,
    ServiceEntry.calendar => () => openSchoolCalendar(context),
    ServiceEntry.freeRooms => () => open(
      FreeRoomScreen(controller: controller),
    ),
    ServiceEntry.rub => () => open(RubScreen(controller: controller)),
    ServiceEntry.catalog => actions.onOpenCatalog,
    ServiceEntry.platform => () => openPlatformImport(context, controller),
    ServiceEntry.power => () => open(PowerScreen(controller: controller)),
    ServiceEntry.card => actions.onOpenGuides,
    ServiceEntry.bus => () => open(const CampusBusScreen()),
    ServiceEntry.southLake => () => open(
      SouthLakeScreen(controller: controller),
    ),
    ServiceEntry.sports => actions.onOpenSports,
    ServiceEntry.library => () => open(LibraryScreen(controller: controller)),
    ServiceEntry.borrowing => () => open(LoanScreen(controller: controller)),
    ServiceEntry.repair => () => open(
      const OfficialServiceScreen(kind: OfficialServiceKind.repair),
    ),
    ServiceEntry.clubs => () => open(ClubsScreen(controller: controller)),
    ServiceEntry.notices => () => open(const OfficialFeedScreen()),
    ServiceEntry.guides => () => open(
      const OfficialFeedScreen(initialFeed: OfficialFeed.guides),
    ),
    ServiceEntry.contacts => () => open(
      const OfficialServiceScreen(kind: OfficialServiceKind.contacts),
    ),
    ServiceEntry.campusGuides => actions.onOpenGuides,
  };
}

/// 图标 + 标题 + 说明的横向卡片（校园服务页、自定义面板共用）。
class ServiceTile extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  const ServiceTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.trailing,
  });
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme,
        text = Theme.of(context).textTheme;
    final enabled = onTap != null || trailing != null;
    return MorphInk(
      color: cs.surfaceContainerLow,
      radius: BorderRadius.circular(24),
      pressed: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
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
                color: enabled
                    ? cs.onPrimaryContainer
                    : cs.onSurfaceVariant.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: text.titleMedium?.copyWith(
                      color: enabled ? null : cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

void openHomeServicesEditor(
  BuildContext context,
  CampusController controller,
) => Navigator.of(context).push(
  MaterialPageRoute(builder: (_) => HomeServicesEditor(controller: controller)),
);

/// 自定义首页常用入口：上方是已选（可排序），下方按分组列出其余服务，点一下加入或移除。
class HomeServicesEditor extends StatefulWidget {
  final CampusController controller;
  const HomeServicesEditor({super.key, required this.controller});
  @override
  State<HomeServicesEditor> createState() => _HomeServicesEditorState();
}

class _HomeServicesEditorState extends State<HomeServicesEditor> {
  late List<ServiceEntry> _picked = List.of(widget.controller.homeServices);
  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.controller.setHomeServices(_picked);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('保存失败，请重试')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme,
        text = Theme.of(context).textTheme;
    Widget header(String label, [String? hint]) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Row(
        children: [
          Text(
            label,
            style: text.titleSmall?.copyWith(
              color: cs.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (hint != null) ...[
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                hint,
                style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('首页常用入口'),
        actions: [
          TextButton(
            onPressed: () =>
                setState(() => _picked = List.of(defaultHomeServices)),
            child: const Text('恢复默认'),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: const Text('保存'),
            ),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverToBoxAdapter(
                  child: header(
                    '已放在首页 · ${_picked.length}',
                    _picked.isEmpty ? '首页只保留「全部服务」入口' : '按住右侧把手拖动排序',
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverReorderableList(
                  onReorderStart: (_) => HapticFeedback.selectionClick(),
                  onReorderEnd: (_) => HapticFeedback.lightImpact(),
                  itemCount: _picked.length,
                  onReorderItem: (from, to) => setState(
                    () => _picked.insert(to, _picked.removeAt(from)),
                  ),
                  itemBuilder: (context, i) {
                    final s = _picked[i];
                    return Padding(
                      key: ValueKey('picked-${s.name}'),
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ServiceTile(
                        icon: serviceIcons[s]!,
                        title: s.title,
                        subtitle: s.short,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: '从首页移除${s.title}',
                              onPressed: () =>
                                  setState(() => _picked.remove(s)),
                              icon: const Icon(
                                Icons.remove_circle_outline_rounded,
                              ),
                            ),
                            ReorderableDragStartListener(
                              index: i,
                              child: const Padding(
                                padding: EdgeInsets.all(8),
                                child: Icon(Icons.drag_handle_rounded),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              for (final group in ServiceGroup.values)
                if (ServiceEntry.values.any(
                  (s) =>
                      !guideOnlyServices.contains(s) &&
                      s.group == group &&
                      !_picked.contains(s),
                ))
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList.list(
                      children: [
                        header(group.label),
                        for (final s in ServiceEntry.values.where(
                          (s) =>
                              !guideOnlyServices.contains(s) &&
                              s.group == group &&
                              !_picked.contains(s),
                        ))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: ServiceTile(
                              icon: serviceIcons[s]!,
                              title: s.title,
                              subtitle: s.short,
                              trailing: IconButton(
                                tooltip: '加到首页${s.title}',
                                onPressed: () => setState(() => _picked.add(s)),
                                icon: Icon(
                                  Icons.add_circle_rounded,
                                  color: cs.primary,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ),
        ),
      ),
    );
  }
}
