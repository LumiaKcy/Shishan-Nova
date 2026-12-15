import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../controllers/official_controller.dart';
import '../models/official_services.dart';
import '../services/official_reminder.dart';
import '../services/calendar_export.dart';
import 'adaptive_layout.dart';
import 'service_components.dart';
import 'official_links.dart';

class OfficialFeedScreen extends StatefulWidget {
  final OfficialFeed initialFeed;
  final OfficialController? controller;
  final OfficialItem? initialItem;
  const OfficialFeedScreen({
    super.key,
    this.initialFeed = OfficialFeed.notices,
    this.controller,
    this.initialItem,
  });
  @override
  State<OfficialFeedScreen> createState() => _OfficialFeedScreenState();
}

class _OfficialFeedScreenState extends State<OfficialFeedScreen> {
  late final _data =
      widget.controller ?? OfficialController(feed: widget.initialFeed);
  final _search = TextEditingController();
  bool _savedOnly = false;
  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    await _data.init(initialItem: widget.initialItem);
  }

  @override
  void dispose() {
    _search.dispose();
    if (widget.controller == null) _data.dispose();
    super.dispose();
  }

  Widget _list() {
    final scope = _savedOnly
        ? _data.saved.where((item) => item.feed == _data.feed)
        : _data.list.value?.items ?? <OfficialItem>[];
    final items = scope
        .where(
          (item) => item.title.toLowerCase().contains(
            _search.text.trim().toLowerCase(),
          ),
        )
        .toList();
    return ListView.builder(
      key: PageStorageKey('official-${_data.feed.name}-$_savedOnly'),
      padding: const EdgeInsets.all(20),
      itemCount: items.length + 2,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 栏目只有三个：分段按钮一眼可见，替代下拉框；刷新与官网入口移到顶栏。
              SegmentedButton<OfficialFeed>(
                showSelectedIcon: false,
                segments: [
                  for (final feed in OfficialFeed.values)
                    ButtonSegment(value: feed, label: Text(feed.label)),
                ],
                selected: {_data.feed},
                onSelectionChanged: (value) {
                  _search.clear();
                  _data.change(value.first);
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SearchBar(
                      controller: _search,
                      hintText: '搜索已加载内容',
                      leading: const Icon(Icons.search_rounded),
                      elevation: const WidgetStatePropertyAll(0),
                      constraints: const BoxConstraints(minHeight: 48),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    avatar: Icon(
                      _savedOnly
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      size: 18,
                    ),
                    showCheckmark: false,
                    label: const Text('仅看收藏'),
                    selected: _savedOnly,
                    onSelected: (value) {
                      setState(() => _savedOnly = value);
                      _data.closeDetail();
                    },
                  ),
                ],
              ),
              if (_data.feed == OfficialFeed.events)
                const Text('官网首页展示的近期活动；所示时间为活动说明，可能包含多日安排。'),
              ServiceFeedback(
                request: _data.list,
                retry: _data.retry,
                loadingLabel: '正在从学校官网加载最新内容…',
              ),
              if (items.isEmpty && !_data.list.busy)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    _savedOnly
                        ? '当前栏目暂无匹配的收藏'
                        : _data.list.value == null
                        ? '联网加载官方内容后可在此查看'
                        : '已加载内容中没有匹配项，可更换关键词或加载更多',
                  ),
                ),
            ],
          );
        }
        if (index == items.length + 1) {
          return !_savedOnly && _data.list.value?.next != null
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: OutlinedButton(
                    onPressed: _data.list.busy
                        ? null
                        : () => _data.refresh(more: true),
                    child: const Text('加载更多'),
                  ),
                )
              : const SizedBox(height: 20);
        }
        final item = items[index - 1];
        return Card.filled(
          color: _data.selected?.url == item.url
              ? Theme.of(context).colorScheme.secondaryContainer
              : null,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            title: Text(item.title),
            subtitle: Text(
              [
                if (item.published.isNotEmpty) '发布：${item.published}',
                if (item.time.isNotEmpty) item.time,
                if (item.place.isNotEmpty) item.place,
                item.feed == OfficialFeed.events ? '来源：学校官网' : '来源：本科生院',
              ].join(' · '),
            ),
            trailing: Icon(
              _data.isSaved(item)
                  ? Icons.bookmark_rounded
                  : Icons.chevron_right_rounded,
            ),
            onTap: () => _data.choose(item),
          ),
        );
      },
    );
  }

  Widget _detail() {
    final item = _data.selected!, article = _data.detail.value;
    return ListView(
      key: ValueKey(item.url),
      padding: const EdgeInsets.all(20),
      children: [
        Text(item.title, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        if (item.published.isNotEmpty) Text('发布日期：${item.published}'),
        if (item.time.isNotEmpty) ServiceField('活动时间（官网原文）', item.time),
        if (item.place.isNotEmpty) ServiceField('地点', item.place),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => _data.toggleSaved(item),
              icon: Icon(
                _data.isSaved(item)
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_outline_rounded,
              ),
              label: Text(_data.isSaved(item) ? '取消收藏' : '收藏'),
            ),
            OutlinedButton.icon(
              onPressed: () => _reminder(item),
              icon: const Icon(Icons.event_available_rounded),
              label: const Text('日历提醒'),
            ),
            TextButton(
              onPressed: () => openOfficialLink(context, item.url),
              child: const Text('打开原网页'),
            ),
          ],
        ),
        if (_data.bookmarkError != null)
          Text(
            _data.bookmarkError!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ServiceFeedback(
          request: _data.detail,
          retry: () => _data.choose(item),
          skeletonRows: 2,
          loadingLabel: '正在打开原文…',
        ),
        if (article != null) ...[
          SelectableText(
            article.text.isEmpty ? '正文以图片展示，请查看下方图片或原网页。' : article.text,
            style: const TextStyle(height: 1.7),
          ),
          for (final image in article.images)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('官方图片')),
                      body: InteractiveViewer(
                        minScale: 1,
                        maxScale: 6,
                        child: Center(child: _image(image)),
                      ),
                    ),
                  ),
                ),
                child: _image(image),
              ),
            ),
          for (final entry in article.links.entries)
            TextButton.icon(
              onPressed: () => openOfficialLink(context, entry.key),
              icon: const Icon(Icons.open_in_new_rounded),
              label: Text(entry.value),
            ),
          const SizedBox(height: 16),
          const Text('正文缓存可离线阅读，图片需联网。附件、报名条件和后续变更请核对原网页。'),
        ],
      ],
    );
  }

  Widget _image(String url) => Image.network(
    url,
    fit: BoxFit.contain,
    errorBuilder: (_, _, _) => const Padding(
      padding: EdgeInsets.all(20),
      child: Text('图片暂时无法加载，可打开原网页查看'),
    ),
  );
  Future<void> _reminder(OfficialItem item) async {
    final start = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: '核对原文，选择活动或截止事项日期',
    );
    if (start == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      helpText: '选择提醒事项的开始时间',
    );
    if (time == null || !mounted) return;
    final from = DateTime(
          start.year,
          start.month,
          start.day,
          time.hour,
          time.minute,
        ),
        until = DateTime(
          start.year,
          start.month,
          start.day,
          time.hour,
          time.minute,
        ).add(const Duration(hours: 1));
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('确认日历提醒'),
        content: Text(
          '${item.title}\n${DateFormat('yyyy-MM-dd HH:mm').format(from)}\n默认持续 1 小时，提前 15 分钟提醒。\n请核对官网原文；导入后可在系统日历调整。重复导入可能产生重复事项。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('导出到日历'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await shareIcsFile(
        officialReminderIcs(item, from, until),
        'official-${from.millisecondsSinceEpoch}.ics',
        subject: '官方事项日历提醒',
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('导出未完成，请稍后重试')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _data,
    builder: (context, _) => LayoutBuilder(
      builder: (context, available) {
        final wide = available.maxWidth >= expandedWindowWidth,
            detail = !wide && _data.selected != null;
        return PopScope(
          canPop: !detail,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && mounted) _data.closeDetail();
          },
          child: ServiceFrame(
            title: detail
                ? _data.selected!.feed.label
                : _data.feed == OfficialFeed.guides
                ? '官方办事指南'
                : '通知与活动',
            actions: detail
                ? null
                : [
                    IconButton(
                      tooltip: '刷新',
                      onPressed: _data.list.busy ? null : () => _data.refresh(),
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    IconButton(
                      tooltip: '打开官方栏目',
                      onPressed: () => openOfficialLink(
                        context,
                        _data.feed == OfficialFeed.events
                            ? 'https://www.hzau.edu.cn/zjhn/hdyg.htm'
                            : _data.feed.url,
                      ),
                      icon: const Icon(Icons.open_in_new_rounded),
                    ),
                  ],
            leading: detail
                ? IconButton(
                    tooltip: '返回列表',
                    onPressed: _data.closeDetail,
                    icon: const Icon(Icons.arrow_back_rounded),
                  )
                : null,
            child: wide
                ? Row(
                    children: [
                      Expanded(flex: 5, child: _list()),
                      const VerticalDivider(width: 1),
                      Expanded(
                        flex: 6,
                        child: _data.selected == null
                            ? const Center(child: Text('选择条目查看正文和收藏'))
                            : _detail(),
                      ),
                    ],
                  )
                : detail
                ? _detail()
                : _list(),
          ),
        );
      },
    ),
  );
}
