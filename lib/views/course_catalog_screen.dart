import 'package:flutter/material.dart';

import 'course_glyph.dart';
import '../controllers/campus_controller.dart';
import 'components.dart';
import 'adaptive_layout.dart';
import 'platform_import_screen.dart';

class CourseCatalogScreen extends StatefulWidget {
  final CampusController controller;

  const CourseCatalogScreen({super.key, required this.controller});

  @override
  State<CourseCatalogScreen> createState() => _CourseCatalogScreenState();
}

class _CourseCatalogScreenState extends State<CourseCatalogScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.controller.state.snapshot;
    final cs = Theme.of(context).colorScheme;

    final courses = snapshot?.courses ?? [];
    final unscheduled = snapshot?.unscheduledCourses ?? [];

    // Distinct course list by name
    final allNames = <String>{};
    final items = <_CatalogItem>[];

    for (final c in courses) {
      if (allNames.add(c.name)) {
        items.add(
          _CatalogItem(
            name: c.name,
            room: c.room,
            teacher: c.teacher,
            assessment: c.assessment,
            credit: c.credit,
            isUnscheduled: false,
            weeks: c.weeks,
            periods: c.periods,
          ),
        );
      }
    }

    for (final u in unscheduled) {
      if (allNames.add(u.name)) {
        items.add(
          _CatalogItem(
            name: u.name,
            room: u.room,
            teacher: u.teacher,
            assessment: u.assessment,
            credit: u.credit,
            isUnscheduled: true,
            details: u.details,
          ),
        );
      }
    }

    final q = _query.trim().toLowerCase();
    final filtered = items.where((i) {
      return i.name.toLowerCase().contains(q) ||
          i.teacher.toLowerCase().contains(q) ||
          i.room.toLowerCase().contains(q);
    }).toList();

    final totalCredits = items.fold<double>(
      0.0,
      (acc, i) => acc + (i.credit ?? 0.0),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('本学期课程清单'),
        actions: [
          if (snapshot != null &&
              snapshot.tableAt > 0 &&
              !widget.controller.state.demo)
            IconButton(
              tooltip: '从本研平台补充考核方式与学分',
              icon: const Icon(Icons.fact_check_rounded),
              onPressed: () async {
                await openPlatformImport(context, widget.controller);
                if (mounted) setState(() {});
              },
            ),
        ],
      ),
      body: ContentWidth(
        maxWidth: 960,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          children: [
            // ─── Summary Hero Card ───
            HeroCard(
              glyph: Icons.menu_book_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    snapshot?.term.label ?? '本学期',
                    style: const TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${items.length} 门',
                            style: const TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '已排课 ${courses.map((e) => e.name).toSet().length} 门 · 无时间 ${unscheduled.length} 门',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                      if (totalCredits > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: cs.onPrimaryContainer,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            '${totalCredits.toStringAsFixed(1)} 学分',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: cs.primaryContainer,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ─── Search ───
            KeywordField(
              query: _query,
              hintText: '搜索课程、教师或教室',
              fillColor: cs.surfaceContainerLow,
              onChanged: (val) => setState(() => _query = val),
            ),
            const SizedBox(height: 16),

            SectionHeader('课程列表', '共 ${filtered.length} 门'),

            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: EmptyState(
                  icon: Icons.search_off_rounded,
                  title: '没有找到匹配课程',
                  subtitle: '试试搜索其他课程名称',
                ),
              )
            else
              ...filtered.asMap().entries.map((entry) {
                final item = entry.value;

                final metaList = [
                  if (item.credit != null) '${item.credit} 学分',
                  if (item.assessment.isNotEmpty) item.assessment,
                  if (item.teacher.isNotEmpty) item.teacher,
                  if (item.room.isNotEmpty) '@${item.room}',
                ];

                return SegmentItem(
                  index: entry.key,
                  count: filtered.length,
                  child: Row(
                    children: [
                      CourseGlyph(
                        item.name,
                        icon: item.isUnscheduled
                            ? Icons.assignment_rounded
                            : null,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.name,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                if (item.isUnscheduled)
                                  const StatusPill('无固定时间', tone: Tone.surface),
                              ],
                            ),
                            if (metaList.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                metaList.join(' · '),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: cs.primary,
                                ),
                              ),
                            ],
                            if (item.details != null &&
                                item.details!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                item.details!,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _CatalogItem {
  final String name;
  final String room;
  final String teacher;
  final String assessment;
  final double? credit;
  final bool isUnscheduled;
  final List<int>? weeks;
  final String? periods;
  final String? details;

  const _CatalogItem({
    required this.name,
    this.room = '',
    this.teacher = '',
    this.assessment = '',
    this.credit,
    this.isUnscheduled = false,
    this.weeks,
    this.periods,
    this.details,
  });
}
