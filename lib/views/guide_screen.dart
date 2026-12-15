import 'package:flutter/material.dart';

import '../controllers/guide_controller.dart';

import 'adaptive_layout.dart';

import 'local_guide_article.dart';
import '../models/guide_catalog.dart';
import 'guide_topics.dart';

class GuideScreen extends StatefulWidget {
  final GuideController controller;
  final bool isDemo;
  final bool listOnly;
  final VoidCallback? onSearch;

  const GuideScreen({
    super.key,
    required this.controller,
    this.isDemo = false,
    this.listOnly = false,
    this.onSearch,
  });

  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> {
  String _category = '全部';
  late final _search = TextEditingController(text: widget.controller.query);
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    if (controller.selected != null && !widget.listOnly) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: controller.closeArticle,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: Text(controller.selected!.name),
        ),
        body: const ContentWidth(maxWidth: 840, child: LocalGuideArticle()),
      );
    }
    final query = controller.query;
    final showLocal =
        (_category == '全部' || _category == '校园资源') &&
        searchMatches('人工智能广场 狮小耘 狮耘 AI', query);
    return ListView(
      key: const PageStorageKey('integrated-guides'),
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.onSearch != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: widget.onSearch,
              icon: const Icon(Icons.travel_explore_rounded),
              label: const Text('搜索全部功能与官方内容'),
            ),
          ),
        SearchBar(
          controller: _search,
          hintText: '搜索攻略与办事说明',
          leading: const Icon(Icons.search_rounded),
          trailing: [
            if (query.isNotEmpty)
              IconButton(
                tooltip: '清除搜索',
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  _search.clear();
                  controller.updateQuery('');
                },
              ),
          ],
          onChanged: controller.updateQuery,
          elevation: const WidgetStatePropertyAll(0),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final category in ['全部', '生活入门', '学习办事', '校园资源'])
              FilterChip(
                label: Text(category),
                selected: _category == category,
                onSelected: (_) => setState(() => _category = category),
              ),
          ],
        ),
        const SizedBox(height: 12),
        for (final topic in guideTopics.where(
          (t) =>
              (_category == '全部' || _category == t.category) &&
              t.matches(query),
        ))
          Card.filled(
            child: ListTile(
              title: Text(topic.title),
              subtitle: Text('${topic.summary}\n来源：${topic.source}'),
              isThreeLine: true,
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => openGuideTopic(context, topic),
            ),
          ),
        if (showLocal)
          Card.filled(
            child: ListTile(
              leading: const Icon(Icons.auto_awesome_rounded),
              title: const Text('人工智能广场与狮小耘'),
              subtitle: const Text('本地补充攻略 · 官方入口与使用说明'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => controller.open(aiCampusGuide),
            ),
          ),

        if (!showLocal &&
            !guideTopics.any(
              (t) =>
                  (_category == '全部' || _category == t.category) &&
                  t.matches(query),
            ))
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('没有匹配的攻略，试试其他关键词或分类。'),
          ),
      ],
    );
  }
}
