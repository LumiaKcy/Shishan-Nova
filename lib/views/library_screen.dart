import 'package:flutter/material.dart';

import 'loans.dart';
import 'library_seats.dart';

import '../services/public_content.dart';
import '../services/official_library.dart';
import '../controllers/campus_controller.dart';
import '../controllers/library_clubs_controller.dart';
import '../models/library_clubs.dart';
import 'adaptive_layout.dart';
import 'components.dart';
import 'service_components.dart';

class LibraryScreen extends StatefulWidget {
  final CampusController controller;
  final OfficialLibrary? directory;
  const LibraryScreen({super.key, required this.controller, this.directory});
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  late final _data = LibraryController(
    directory: widget.directory ?? OfficialLibrary(),
    demo: widget.controller.state.demo,
  );
  bool seats = false;
  final _keyword = TextEditingController();
  final _scroll = ScrollController();
  BookSearchType _type = BookSearchType.keyword;
  void _submit() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _data.submit(_keyword.text, _type);
  }

  @override
  void dispose() {
    _keyword.dispose();
    _scroll.dispose();
    _data.dispose();
    super.dispose();
  }

  Widget _header() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 8,
        children: [
          for (final type in BookSearchType.values)
            ChoiceChip(
              showCheckmark: false,
              label: Text(type.label),
              selected: _type == type,
              onSelected: (_) {
                if (_type == type) return;
                setState(() => _type = type);
                _data.reset();
              },
            ),
        ],
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _keyword,
        decoration: InputDecoration(
          hintText: '输入${_type.label}',
          filled: true,
          fillColor: Theme.of(context).colorScheme.surfaceContainerHigh,
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: _keyword.text.isEmpty
              ? null
              : IconButton(
                  tooltip: '清空检索词',
                  onPressed: () {
                    _keyword.clear();
                    _data.reset();
                    setState(() {});
                  },
                  icon: const Icon(Icons.close),
                ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: BorderSide.none,
          ),
        ),
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _submit(),
        onChanged: (_) {
          _data.reset();
          setState(() {});
        },
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: _submit,
        icon: const Icon(Icons.search_rounded),
        label: Text(_data.search.busy ? '重新检索' : '检索图书'),
      ),
      ServiceFeedback(
        loadingLabel: '正在检索图书馆藏…',
        request: _data.search,
        retry: () {
          if (_data.search.value == null) {
            _submit();
          } else {
            _data.more();
          }
        },
      ),
      if (_data.search.value case final result?)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            '“${_data.query?.keyword ?? ''}” · ${_data.query?.type.label ?? ''}\n${result.total == null ? '已加载 ${result.books.length} 本' : '共 ${result.total} 本 · 已加载 ${result.books.length} 本'} · 第 ${result.page} 页',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
      if (!_data.search.requested) ...[
        const SizedBox(height: 18),
        Text('热门主题', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final topic in ['植物学', '动物医学', '食品科学', '园艺', '计算机', '文学'])
              ActionChip(
                label: Text(topic),
                onPressed: () {
                  setState(() {
                    _type = BookSearchType.keyword;
                    _keyword.text = topic;
                  });
                  _submit();
                },
              ),
          ],
        ),
      ],
      if (_data.search.value?.books.isEmpty == true)
        const EmptyState(
          icon: Icons.search_off_rounded,
          title: '没有找到图书',
          subtitle: '试试更短的检索词，或更换检索方式。',
        ),
    ],
  );
  Widget _list() {
    final result = _data.search.value, books = result?.books ?? <LibraryBook>[];
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(20),
      itemCount: books.length + 2,
      itemBuilder: (context, index) {
        if (index == 0) {
          return _header();
        }
        if (index == books.length + 1) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: result == null || books.isEmpty
                ? const SizedBox()
                : result.hasMore
                ? OutlinedButton.icon(
                    onPressed: _data.search.busy ? null : () => _data.more(),
                    icon: const Icon(Icons.expand_more_rounded),
                    label: Text(_data.search.busy ? '正在加载' : '加载下一页'),
                  )
                : const Center(child: Text('已显示全部查询结果')),
          );
        }
        final book = books[index - 1];
        return Card.filled(
          color: _data.selected?.key == book.key
              ? Theme.of(context).colorScheme.secondaryContainer
              : null,
          child: ListTile(
            contentPadding: const EdgeInsets.all(16),
            leading: CircleAvatar(
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: const Icon(Icons.auto_stories_rounded),
            ),
            title: Text(
              book.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              '${serviceValue(book.author)}\n${serviceValue(book.publish)}',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _data.choose(book),
          ),
        );
      },
    );
  }

  Widget _details() {
    final book = _data.selected!, detail = _data.detail.value;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          detail?.title.isNotEmpty == true ? detail!.title : book.name,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        ServiceFeedback(
          request: _data.detail,
          retry: () => _data.choose(book),
          skeletonRows: 2,
          loadingLabel: '正在读取馆藏位置与借阅状态…',
        ),
        if (detail != null) ...[
          ServiceField('作者', detail.author),
          ServiceField('出版信息', detail.publisher),
          ServiceField('ISBN', detail.isbn),
          ServiceField('分类号', detail.classification),
          if (detail.bookInfo.isNotEmpty)
            ServiceField('图书简介', libraryDescription(detail.bookInfo)),
          if (detail.authorInfo.isNotEmpty)
            ServiceField('作者简介', libraryDescription(detail.authorInfo)),
          const SectionHeader('馆藏位置与借阅状态'),
          if (detail.sites.isEmpty)
            const EmptyState(
              icon: Icons.inventory_2_outlined,
              title: '暂无馆藏记录',
              subtitle: '接口未提供馆藏位置和借阅状态，不代表可借。',
            ),
          for (final site in detail.sites)
            Card.outlined(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ServiceField('馆藏室', site.room),
                    ServiceField('位置', site.location),
                    ServiceField('借阅状态', site.status),
                    ServiceField('条码号', site.number),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          const Text('馆藏信息来自本次查询，借阅状态以图书馆现场和系统最新记录为准。'),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _data,
    builder: (context, _) => LayoutBuilder(
      builder: (context, available) {
        final wide = available.maxWidth >= expandedWindowWidth,
            compactDetail =
                !seats &&
                available.maxWidth < expandedWindowWidth &&
                _data.selected != null;
        return PopScope(
          canPop: !compactDetail,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && mounted) _data.closeDetail();
          },
          child: ServiceFrame(
            title: compactDetail ? '图书详情' : '图书馆',
            actions: compactDetail
                ? null
                : [
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              LoanScreen(controller: widget.controller),
                        ),
                      ),
                      child: const Text('我的借阅'),
                    ),
                  ],
            demo: widget.controller.state.demo,
            leading: compactDetail
                ? IconButton(
                    tooltip: '返回图书列表',
                    onPressed: _data.closeDetail,
                    icon: const Icon(Icons.arrow_back_rounded),
                  )
                : null,
            child: Column(
              children: [
                if (!compactDetail)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                    child: SizedBox(
                      width: 600,
                      child: SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: false,
                            label: Text('馆藏检索'),
                            icon: Icon(Icons.menu_book_rounded),
                          ),
                          ButtonSegment(
                            value: true,
                            label: Text('座位预约'),
                            icon: Icon(Icons.event_seat_outlined),
                          ),
                        ],
                        selected: {seats},
                        onSelectionChanged: (v) {
                          FocusScope.of(context).unfocus();
                          setState(() => seats = v.single);
                        },
                      ),
                    ),
                  ),
                Expanded(
                  child: IndexedStack(
                    index: seats ? 1 : 0,
                    children: [
                      wide
                          ? Row(
                              children: [
                                Expanded(flex: 5, child: _list()),
                                const VerticalDivider(width: 1),
                                Expanded(
                                  flex: 6,
                                  child: _data.selected == null
                                      ? const Center(
                                          child: EmptyState(
                                            icon: Icons.auto_stories_outlined,
                                            title: '馆藏详情',
                                            subtitle: '在左侧选择图书，查看馆藏位置与借阅状态。',
                                          ),
                                        )
                                      : _details(),
                                ),
                              ],
                            )
                          : compactDetail
                          ? _details()
                          : _list(),
                      LibrarySeats(controller: widget.controller),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
