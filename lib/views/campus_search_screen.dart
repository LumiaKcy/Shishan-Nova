import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../controllers/campus_controller.dart';
import '../controllers/guide_controller.dart';
import '../controllers/campus_search_controller.dart';
import '../models/guide_catalog.dart';
import '../models/service_catalog.dart';
import '../models/official_services.dart';
import 'adaptive_layout.dart';
import 'guide_topics.dart';
import 'official_feed_screen.dart';
import 'service_catalog_view.dart';

class CampusSearchScreen extends StatefulWidget {
  final CampusController campus;
  final GuideController guides;
  final ServiceActions actions;
  final VoidCallback onReadGuide;
  final CampusSearchController? controller;
  const CampusSearchScreen({
    super.key,
    required this.campus,
    required this.guides,
    required this.actions,
    required this.onReadGuide,
    this.controller,
  });
  @override
  State<CampusSearchScreen> createState() => _CampusSearchScreenState();
}

class _CampusSearchScreenState extends State<CampusSearchScreen> {
  late final _data = widget.controller ?? CampusSearchController();
  final _search = TextEditingController();
  String _scope = '全部';
  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _data.init();
    if (!mounted || widget.campus.state.demo) return;
    _data.refresh();
  }

  @override
  void dispose() {
    _search.dispose();
    if (widget.controller == null) _data.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_data, widget.guides]),
    builder: (context, _) {
      final q = _search.text.trim();
      final functions = ServiceEntry.values
          .where(
            (s) =>
                !guideOnlyServices.contains(s) &&
                searchMatches(
                  '${s.title} ${s.short} ${s.description} ${serviceAliases[s] ?? ''}',
                  q,
                ),
          )
          .toList();
      final showSchedule =
          widget.actions.onOpenSchedule != null &&
          searchMatches('课表 我的课表 今日课程 课程表 上课安排', q);
      final topics = guideTopics.where((t) => t.matches(q)).toList();
      final guides = [aiCampusGuide]
          .where((g) => searchMatches('${g.name} ${g.author} AI 狮耘', q))
          .toList();
      final official = _data.items
          .where(
            (i) => searchMatches('${i.title} ${i.place} ${i.feed.label}', q),
          )
          .toList();
      bool show(String scope) => _scope == '全部' || _scope == scope;
      Widget heading(String title, int count) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: Text(
          '$title · $count',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      );
      Widget empty() => const Padding(
        padding: EdgeInsets.all(12),
        child: Text('当前范围没有匹配项，试试其他关键词。'),
      );
      return Scaffold(
        appBar: AppBar(
          title: const Text('搜索校园'),
          actions: [
            IconButton(
              tooltip: '更新公开内容',
              onPressed: _data.busy
                  ? null
                  : () {
                      _data.refresh();
                    },
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: ContentWidth(
            maxWidth: 960,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                SearchBar(
                  controller: _search,
                  hintText: '功能、攻略、官方通知',
                  leading: const Icon(Icons.search_rounded),
                  trailing: [
                    if (q.isNotEmpty)
                      IconButton(
                        tooltip: '清除搜索',
                        onPressed: () => setState(_search.clear),
                        icon: const Icon(Icons.close_rounded),
                      ),
                  ],
                  onChanged: (_) => setState(() {}),
                  elevation: const WidgetStatePropertyAll(0),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final s in ['全部', '功能', '攻略', '官方内容'])
                      ChoiceChip(
                        label: Text(s),
                        selected: _scope == s,
                        onSelected: (_) => setState(() => _scope = s),
                      ),
                  ],
                ),
                if (q.isEmpty)
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final word in ['宿舍没电', '校园卡丢了', '补考', '还书', '校园网'])
                        ActionChip(
                          label: Text(word),
                          onPressed: () => setState(() => _search.text = word),
                        ),
                    ],
                  ),
                if (show('功能')) ...[
                  heading('功能', functions.length + (showSchedule ? 1 : 0)),
                  if (functions.isEmpty && !showSchedule) empty(),
                  if (showSchedule)
                    Card.filled(
                      child: ListTile(
                        leading: const Icon(Icons.calendar_month_rounded),
                        title: const Text('课表'),
                        subtitle: const Text('每周课程、时间地点与课程详情'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: widget.actions.onOpenSchedule,
                      ),
                    ),
                  for (final s in functions)
                    Card.filled(
                      child: ListTile(
                        leading: Icon(serviceIcons[s]),
                        title: Text(s.title),
                        subtitle: Text(
                          serviceUnavailable(widget.campus, s) ?? s.description,
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: serviceAction(
                          context,
                          widget.campus,
                          widget.actions,
                          s,
                        ),
                      ),
                    ),
                ],
                if (show('攻略')) ...[
                  heading('攻略与办事说明', topics.length + guides.length),
                  if (topics.isEmpty && guides.isEmpty) empty(),
                  for (final t in topics)
                    Card.filled(
                      child: ListTile(
                        title: Text(t.title),
                        subtitle: Text('${t.summary}\n来源：${t.source}'),
                        onTap: () => openGuideTopic(context, t),
                      ),
                    ),
                  for (final g in guides)
                    Card.filled(
                      child: ListTile(
                        title: Text(g.name),
                        subtitle: const Text('校园资源 · 华农官方资料整理'),
                        onTap: () {
                          widget.guides.open(g);
                          widget.onReadGuide();
                        },
                      ),
                    ),
                ],
                if (show('官方内容')) ...[
                  heading('官方内容', official.length),
                  const Text('仅搜索已缓存、收藏及本次加载的通知、活动和办事指南标题；不包含官网全部历史内容。'),
                  if (_data.busy) const LinearProgressIndicator(),
                  for (final error in _data.errors.values)
                    Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  if (official.isEmpty && !_data.busy) empty(),
                  if (_data.updatedAt.isNotEmpty)
                    Text(
                      '栏目缓存：${_data.updatedAt.entries.map((e) => '${e.key.label} ${DateFormat('MM-dd HH:mm').format(DateTime.fromMillisecondsSinceEpoch(e.value))}').join('；')}',
                    ),
                  for (final item in official)
                    Card.filled(
                      child: ListTile(
                        title: Text(item.title),
                        subtitle: Text(
                          '${item.feed.label} · ${item.feed == OfficialFeed.events ? '学校官网' : '本科生院'} ${item.published}',
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => OfficialFeedScreen(
                              initialFeed: item.feed,
                              initialItem: item,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton.icon(
                        onPressed: _data.busy ? null : () => _data.refresh(),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('更新官方内容'),
                      ),
                      for (final f in OfficialFeed.values)
                        if (_data.pages[f]?.next != null)
                          TextButton(
                            onPressed: _data.busy
                                ? null
                                : () => _data.refresh(more: f),
                            child: Text('加载更多${f.label}'),
                          ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}
