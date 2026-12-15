import 'package:flutter/material.dart';

import '../controllers/campus_controller.dart';
import '../models/service_catalog.dart';
import 'adaptive_layout.dart';
import 'service_catalog_view.dart';

/// 全部校园服务：按「学业 / 生活 / 官网与办事」分组，可搜索；右上角可调整首页常用入口。
class CampusServicesScreen extends StatefulWidget {
  final CampusController controller;
  final VoidCallback? onSearch;
  final VoidCallback? onOpenSports;
  final VoidCallback onOpenScores, onOpenExams, onOpenGuides, onOpenCatalog;
  const CampusServicesScreen({
    super.key,
    required this.controller,
    required this.onOpenScores,
    required this.onOpenExams,
    required this.onOpenGuides,
    required this.onOpenCatalog,
    this.onSearch,
    this.onOpenSports,
  });
  @override
  State<CampusServicesScreen> createState() => _CampusServicesScreenState();
}

class _CampusServicesScreenState extends State<CampusServicesScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final controller = widget.controller;
      final actions = ServiceActions(
        onOpenScores: widget.onOpenScores,
        onOpenExams: widget.onOpenExams,
        onOpenGuides: widget.onOpenGuides,
        onOpenCatalog: widget.onOpenCatalog,
        onOpenSports: widget.onOpenSports,
      );
      final cs = Theme.of(context).colorScheme;
      final query = _search.text;
      final groups = [
        for (final g in ServiceGroup.values)
          (
            g,
            ServiceEntry.values
                .where(
                  (s) =>
                      (catalogServices.contains(s) ||
                          (query.trim().isNotEmpty &&
                              !guideOnlyServices.contains(s))) &&
                      s.group == g &&
                      s.matches(query),
                )
                .toList(),
          ),
      ].where((g) => g.$2.isNotEmpty).toList();
      return Scaffold(
        appBar: AppBar(
          title: const Text('校园服务'),
          actions: [
            if (widget.onSearch != null)
              IconButton(
                tooltip: '搜索校园',
                onPressed: widget.onSearch,
                icon: const Icon(Icons.search_rounded),
              ),
            IconButton(
              tooltip: '调整首页常用入口',
              onPressed: () => openHomeServicesEditor(context, controller),
              icon: const Icon(Icons.dashboard_customize_outlined),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: ContentWidth(
            maxWidth: 1280,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 1100
                    ? 4
                    : constraints.maxWidth >= expandedWindowWidth
                    ? 3
                    : constraints.maxWidth >= mediumWindowWidth
                    ? 2
                    : 1;
                // Wrap lets cards grow with system text size; no fixed aspect ratio.
                final width =
                    (constraints.maxWidth - 40 - (columns - 1) * 12) / columns;
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Text('办事联系、报修和借阅说明见「校园攻略」。成绩、考试和体育见「学业」。'),
                      ),
                      SearchBar(
                        controller: _search,
                        hintText: '搜索服务，如宿舍电量、借阅、交通',
                        leading: const Icon(Icons.search_rounded),
                        trailing: [
                          if (query.isNotEmpty)
                            IconButton(
                              tooltip: '清除搜索',
                              onPressed: () => setState(_search.clear),
                              icon: const Icon(Icons.close_rounded),
                            ),
                        ],
                        elevation: const WidgetStatePropertyAll(0),
                        constraints: const BoxConstraints(minHeight: 48),
                        onChanged: (_) => setState(() {}),
                      ),
                      if (groups.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 32),
                          child: Center(
                            child: Text('没有找到「${query.trim()}」相关的服务'),
                          ),
                        ),
                      for (final g in groups) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
                          child: Text(
                            g.$1.label,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: cs.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            for (final s in g.$2)
                              SizedBox(
                                width: width,
                                child: ServiceTile(
                                  icon: serviceIcons[s]!,
                                  title: s.title,
                                  subtitle:
                                      serviceUnavailable(controller, s) ??
                                      s.description,
                                  onTap: serviceAction(
                                    context,
                                    controller,
                                    actions,
                                    s,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );
    },
  );
}
